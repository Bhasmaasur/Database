import 'dart:io';
import 'dart:math';

import 'package:database/vault/remote_store.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Keeps encrypted files on this phone only, for people who use the app without an account.
///
/// Files that wait to be moved to a cloud stay here too, so its refs can be told from all others.
class LocalStore implements RemoteStore {
  static const _refPrefix = 'local-';
  static const accountID = 'local';
  static const _noSpaceLeft = 28;

  static bool isLocal(String ref) => ref.startsWith(_refPrefix);

  /// Private to the app, and not in its cache, which Android may clear.
  static Future<Directory> _open() async {
    final support = await getApplicationSupportDirectory();
    return Directory(
      p.join(support.path, 'vault_files'),
    ).create(recursive: true);
  }

  Future<File> fileOf(String ref) async =>
      File(p.join((await _open()).path, ref.substring(_refPrefix.length)));

  @override
  StoreKind get kind => StoreKind.local;

  @override
  Duration get deleteDelay => Duration.zero;

  /// Files are never split here.
  @override
  int get maxObjectSize => 1 << 50;

  @override
  Future<StoreAccount> account() async =>
      const StoreAccount(id: accountID, label: '');

  @override
  Future<RemoteListing> listIndex(String? cursor) async =>
      const RemoteListing([], cursor: null, isComplete: true);

  @override
  Future<String> put(
    File source,
    String name, {
    required int offset,
    required int length,
    TransferProgress? onProgress,
    TransferControl? control,
  }) async {
    final ref = '$_refPrefix$name';
    final target = await fileOf(ref);
    // Renamed when complete, so that a crash cannot leave half a file.
    final partial = File('${target.path}.partial');
    try {
      await _copy(source, partial, offset, length, onProgress, control);
      await partial.rename(target.path);
    } on FileSystemException catch (e) {
      if (e.osError?.errorCode == _noSpaceLeft) throw const StoreFull();
      rethrow;
    } finally {
      if (await partial.exists()) await partial.delete();
    }
    return ref;
  }

  @override
  Future<void> get(
    String ref,
    File target, {
    int offset = 0,
    int? length,
    TransferProgress? onProgress,
    TransferControl? control,
  }) async {
    final source = await fileOf(ref);
    if (!await source.exists()) throw const ObjectMissing();
    final available = max(0, await source.length() - offset);
    await _copy(
      source,
      target,
      offset,
      min(length ?? available, available),
      onProgress,
      control,
    );
  }

  static Future<void> _copy(
    File source,
    File target,
    int offset,
    int length,
    TransferProgress? onProgress,
    TransferControl? control,
  ) async {
    final output = await target.open(mode: FileMode.write);
    try {
      var done = 0;
      await for (final chunk in source.openRead(offset, offset + length)) {
        if (control?.isCancelled ?? false) throw const TransferCancelled();
        await output.writeFrom(chunk);
        done += chunk.length;
        onProgress?.call(done, length);
      }
      await output.flush();
    } finally {
      await output.close();
    }
  }

  @override
  Future<void> delete(List<String> refs) async {
    for (final ref in refs) {
      final file = await fileOf(ref);
      if (await file.exists()) await file.delete();
    }
  }

  @override
  Future<void> deleteAll() async {
    await (await _open()).delete(recursive: true);
  }

  /// Nothing is left without an account to come back to.
  @override
  Future<void> signOut() => deleteAll();

  @override
  void dispose() {}
}
