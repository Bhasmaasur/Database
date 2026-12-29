import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:database/vault/remote_store.dart';
import 'package:database/vault/vault.dart';
import 'package:logging/logging.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

/// The user picked a folder that is not in Google Drive.
class NotADriveFolderException implements Exception {
  const NotADriveFolderException();
}

/// The folder cannot be written to, such as one that somebody else shared.
class ReadOnlyFolderException implements Exception {
  const ReadOnlyFolderException();
}

/// The folder holds a backup that was made with Google sign-in, which this store cannot read.
class SignInBackupException implements Exception {
  const SignInBackupException();
}

/// The phone has no file picker, or no Google Drive app.
class DriveAppMissingException implements Exception {
  const DriveAppMissingException();
}

/// The Drive app did not save a file in the folder.
class FolderTestException implements Exception {
  final Object cause;

  const FolderTestException(this.cause);

  @override
  String toString() => 'The folder does not work: $cause';
}

/// Keeps objects in a folder of the Google Drive app. The user picks it in Android's file picker, so
/// this works without registering the app with Google.
///
/// Objects are found by name, as the Drive app gives a file another ID on every phone.
class FolderStore implements RemoteStore {
  static const _channel = MethodChannel('app.database.vault/drive_folder');

  /// Keeps these files apart from those that [StoreKind.googleDrive] makes.
  static const _prefix = 'folder-';
  static const _testPrefix = '${_prefix}test-';
  static const _attempts = 3;
  static const _unreachable =
      'Google Drive did not answer. Check your connection and try again.';

  static final _logger = Logger('FolderStore');
  static final _progress = <String, TransferProgress>{};

  final String _tree;
  final Duration _retryDelay;

  /// The Drive app's IDs by object name, as last listed.
  final _ids = <String, String>{};

  /// What this phone wrote since the app started. The Drive app may not list it right away.
  final _written = <String, String>{};

  /// What this phone deleted since the app started. The Drive app may still list it for a while.
  final _deleted = <String>{};

  FolderStore(this._tree, {Duration retryDelay = const Duration(seconds: 1)})
    : _retryDelay = retryDelay {
    _channel.setMethodCallHandler(_onCall);
  }

  static Future<void> _onCall(MethodCall call) async {
    if (call.method != 'progress') return;
    final arguments = call.arguments as Map;
    _progress[arguments['transfer']]?.call(
      arguments['done'] as int,
      arguments['total'] as int,
    );
  }

  static Future<bool> hasDriveApp() async =>
      await _channel.invokeMethod<bool>('hasDriveApp') ?? false;

  /// Lets the user pick a folder. Returns null if they went back.
  static Future<({FolderStore store, VaultConnection connection})?>
  pick() async {
    final Map<String, dynamic>? picked;
    try {
      picked = await _channel.invokeMapMethod<String, dynamic>('pick');
    } on PlatformException catch (e) {
      if (e.code == 'NO_PICKER') throw const DriveAppMissingException();
      throw _translate(e);
    }
    if (picked == null) return null;
    if (picked['isDrive'] != true) throw const NotADriveFolderException();
    if (picked['canCreate'] != true) throw const ReadOnlyFolderException();
    final tree = picked['tree'] as String;
    return (
      store: FolderStore(tree),
      connection: VaultConnection(
        kind: StoreKind.driveFolder,
        accountID: 'folder',
        label: picked['name'] as String? ?? 'Google Drive',
        credentials: {'tree': tree},
      ),
    );
  }

  static FolderStore reopen(VaultConnection connection) =>
      FolderStore(connection.credentials['tree'] as String);

  static StoreException _translate(PlatformException e) => switch (e.code) {
    'CANCELLED' => const TransferCancelled(),
    'NO_ACCESS' => const StoreSignedOut(),
    'NOT_FOUND' => const ObjectMissing(),
    _ => StoreUnreachable(_unreachable, e.message),
  };

  Future<T?> _call<T>(String method, [Map<String, dynamic>? arguments]) async {
    try {
      return await _channel.invokeMethod<T>(method, {
        'tree': _tree,
        ...?arguments,
      });
    } on PlatformException catch (e) {
      throw _translate(e);
    }
  }

  @override
  StoreKind get kind => StoreKind.driveFolder;

  @override
  int get maxObjectSize => 1900 * 1024 * 1024;

  /// The Drive app sends files on its own time.
  @override
  Duration get deleteDelay => const Duration(days: 3);

  /// Makes sure that the folder can really be used, before anything depends on it.
  Future<void> test() async {
    final files = await _list();
    if (files.any((file) => ObjectNames.isKey(file.name)) &&
        !files.any((file) => file.name.startsWith(_prefix))) {
      throw const SignInBackupException();
    }
    final directory = await getTemporaryDirectory();
    final id = const Uuid().v4();
    final source = File('${directory.path}/$id');
    try {
      await source.writeAsString('Database can save here.');
      // This also reads the file back.
      final document = await _call<String>('write', {
        'name': '$_testPrefix$id.txt',
        'path': source.path,
        'offset': 0,
        'length': await source.length(),
        'transfer': id,
      });
      await _call<void>('delete', {
        'ids': [document],
      });
    } on StoreException catch (e) {
      throw FolderTestException(e);
    } finally {
      if (await source.exists()) await source.delete();
    }
  }

  Future<List<({String id, String name, int size})>> _list({
    bool requireComplete = false,
  }) async {
    final listing = (await _call<Map<Object?, Object?>>('list'))!;
    final files = [
      for (final file in (listing['files'] as List).cast<Map>())
        if (!_deleted.contains(file['id']))
          (
            id: file['id'] as String,
            name: file['name'] as String? ?? '',
            size: file['size'] as int? ?? 0,
          ),
    ];
    // An unfinished list could look like a folder without a backup.
    if (listing['isLoading'] == true &&
        (requireComplete ||
            !files.any((file) => file.name.startsWith(_prefix)))) {
      throw const StoreUnreachable(_unreachable, 'The folder is still loading');
    }
    _ids
      ..clear()
      ..addAll(_written)
      ..addEntries([
        // The largest, should an interrupted attempt have left another one.
        for (final file in files..sort((a, b) => a.size.compareTo(b.size)))
          if (file.name.startsWith(_prefix))
            MapEntry(file.name.substring(_prefix.length), file.id),
      ]);
    return files;
  }

  @override
  Future<StoreAccount> account() async {
    final info = await _call<Map<Object?, Object?>>('info');
    return StoreAccount(
      id: 'folder',
      label: info?['name'] as String? ?? 'Google Drive',
    );
  }

  @override
  Future<RemoteListing> listIndex(String? cursor) async {
    final files = await _list();
    final sizes = {for (final file in files) file.id: file.size};
    return RemoteListing(
      [
        for (final MapEntry(key: name, value: id) in _ids.entries)
          if (ObjectNames.isIndex(name))
            RemoteObject(ref: name, name: name, size: sizes[id] ?? 0),
      ],
      cursor: null,
      isComplete: true,
    );
  }

  @override
  Future<String> put(
    File source,
    String name, {
    required int offset,
    required int length,
    TransferProgress? onProgress,
    TransferControl? control,
  }) => _transfer(onProgress, control, (transfer) async {
    _ids[name] = _written[name] = (await _call<String>('write', {
      'name': '$_prefix$name',
      'path': source.path,
      'offset': offset,
      'length': length,
      'transfer': transfer,
    }))!;
    return name;
  });

  @override
  Future<void> get(
    String ref,
    File target, {
    int offset = 0,
    int? length,
    TransferProgress? onProgress,
    TransferControl? control,
  }) => _transfer(onProgress, control, (transfer) async {
    for (var attempt = 1; ; attempt++) {
      var id = _ids[ref];
      if (id == null) {
        await _list();
        id = _ids[ref] ?? (throw const ObjectMissing());
      }
      try {
        await _call<void>('read', {
          'id': id,
          'path': target.path,
          'offset': offset,
          'length': length,
          'transfer': transfer,
        });
        return;
      } on StoreException catch (e) {
        if (e is TransferCancelled || e is StoreSignedOut) rethrow;
        // The Drive app also says "not found" when it is offline, so the list decides.
        await _list();
        if (!_ids.containsKey(ref)) throw const ObjectMissing();
        if (attempt == _attempts) {
          throw StoreUnreachable(_unreachable, e.toString());
        }
        _logger.info('Reading again: $e');
        await Future<void>.delayed(_retryDelay * attempt);
      }
    }
  });

  Future<T> _transfer<T>(
    TransferProgress? onProgress,
    TransferControl? control,
    Future<T> Function(String transfer) action,
  ) async {
    if (control?.isCancelled ?? false) throw const TransferCancelled();
    final transfer = const Uuid().v4();
    if (onProgress != null) _progress[transfer] = onProgress;
    var isRunning = true;
    control?.onCancel(() {
      if (isRunning) {
        unawaited(
          _channel.invokeMethod<void>('cancel', {'transfer': transfer}),
        );
      }
    });
    try {
      return await action(transfer);
    } finally {
      isRunning = false;
      _progress.remove(transfer);
    }
  }

  @override
  Future<void> delete(List<String> refs) async {
    if (refs.isEmpty) return;
    final files = await _list(requireComplete: true);
    final names = refs.map((ref) => '$_prefix$ref').toSet();
    // A previous interrupted upload can leave two copies of a single ref.
    final ids = {
      for (final f in files)
        if (names.contains(f.name)) f.id,
      for (final ref in refs) ?_written[ref],
    }.toList();
    if (ids.isNotEmpty) await _call<void>('delete', {'ids': ids});
    _deleted.addAll(ids);
    for (final ref in refs) {
      _ids.remove(ref);
      _written.remove(ref);
    }
  }

  @override
  Future<void> deleteAll() async {
    await _list(requireComplete: true);
    await delete(_ids.keys.toList());
  }

  @override
  Future<void> signOut() => _call<void>('release');

  @override
  void dispose() {}
}
