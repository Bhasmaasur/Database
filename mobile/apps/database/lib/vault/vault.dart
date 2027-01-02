import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:database/vault/remote_store.dart';
import 'package:database/vault/stores/local_store.dart';
import 'package:database/vault/vault_database.dart';
import 'package:database/vault/vault_server.dart';
import 'package:database/vault/vault_sync.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:logging/logging.dart';
import 'package:synchronized/synchronized.dart';
import 'package:uuid/uuid.dart';
import 'package:vault_crypto_api/vault_crypto_api.dart';
import 'package:vault_secure_storage/secure_storage.dart';

/// What is needed to use the cloud account again after a restart. Kept in the phone's secure
/// storage, because it gives access to the account.
class VaultConnection {
  final StoreKind kind;

  /// See [StoreAccount.id].
  final String accountID;
  final String label;

  /// Only meaningful to the store of this [kind].
  final Map<String, dynamic> credentials;

  const VaultConnection({
    required this.kind,
    required this.accountID,
    required this.label,
    required this.credentials,
  });

  String toJson() => jsonEncode({
    'kind': kind.name,
    'accountID': accountID,
    'label': label,
    'credentials': credentials,
  });

  factory VaultConnection.fromJson(String json) {
    final map = jsonDecode(json) as Map<String, dynamic>;
    return VaultConnection(
      kind: StoreKind.values.byName(map['kind'] as String),
      accountID: map['accountID'] as String,
      label: map['label'] as String,
      credentials: map['credentials'] as Map<String, dynamic>,
    );
  }

  VaultConnection withCredentials(Map<String, dynamic> credentials) =>
      VaultConnection(
        kind: kind,
        accountID: accountID,
        label: label,
        credentials: credentials,
      );
}

enum BackupState {
  idle,
  syncing,
  offline,
  signedOut,
  storageFull,
  failed,

  /// There is no backup: everything is only on this phone.
  phoneOnly,
}

class BackupStatus {
  final BackupState state;

  /// Changes that only exist on this phone.
  final int pending;
  final int conflicts;
  final DateTime? lastSynced;

  const BackupStatus(
    this.state, {
    this.pending = 0,
    this.conflicts = 0,
    this.lastSynced,
  });
}

typedef StoreFactory =
    Future<RemoteStore> Function(
      VaultConnection connection,
      Future<void> Function(Map<String, dynamic> credentials) saveCredentials,
    );

/// The user's vault: the cloud account it lives in, its index on this phone, and the traffic
/// between the two.
class Vault {
  Vault._();

  static final Vault instance = Vault._();

  static const connectionKey = 'vault_connection';
  static const _indexKeyKey = 'vault_index_key';
  static const secureStorageKeys = [connectionKey, _indexKeyKey];

  static const _keysMeta = 'keys';
  static const _lastSyncedMeta = 'last_synced';
  static const _pushDelay = Duration(seconds: 2);
  static const _pullInterval = Duration(seconds: 20);

  final _logger = Logger('Vault');
  final _db = VaultDatabase();
  final _lock = Lock();
  final _secureStorage = DeviceStorage(const FlutterSecureStorage());

  late VaultServer server;
  late VaultSync _sync;
  late StoreFactory _createStore;

  VaultConnection? _connection;
  RemoteStore? _store;
  final _localStore = LocalStore();

  /// The cloud account that a vault on this phone is about to be backed up to.
  ({VaultConnection connection, RemoteStore store})? _target;
  Uint8List? _indexKey;
  VaultKeyRecord? _keys;

  Timer? _pushTimer;
  DateTime? _lastPull;
  int _failures = 0;
  bool _pendingPull = false;
  bool _isRestoring = false;

  final status = ValueNotifier(const BackupStatus(BackupState.idle));

  /// Called when a pull brought changes from another phone.
  void Function()? onRemoteChange;

  /// Called when the password was changed on another phone.
  Future<void> Function(Map<String, dynamic> keyAttributes)? onKeysChanged;

  VaultConnection? get connection => _connection;

  int get userID => _keys!.userID;

  /// Whether everything is only on this phone, without any account.
  bool get isPhoneOnly => _connection?.kind == StoreKind.local;

  Future<void> init({
    required StoreFactory createStore,
    required Directory workDirectory,
    String? databasePath,
  }) async {
    _createStore = createStore;
    await _db.open(path: databasePath);
    server = VaultServer(
      _db,
      userID: () => userID,
      userLabel: () => _connection?.label ?? '',
      onChanged: _onLocalChange,
    );
    _sync = VaultSync(
      _db,
      store: () => _store ?? (throw const StoreSignedOut()),
      indexKey: () => _indexKey ?? (throw StateError('The vault is locked')),
      workDirectory: workDirectory,
      localStore: _localStore,
    );
    final keys = await _db.getMeta(_keysMeta);
    if (keys != null) {
      _keys = VaultKeyRecord.fromMap(jsonDecode(keys) as Map<String, dynamic>);
    }
    final connection = await _secureStorage.read(key: connectionKey);
    final indexKey = await _secureStorage.read(key: _indexKeyKey);
    if (indexKey != null) _indexKey = CryptoUtil.base642bin(indexKey);
    if (connection != null) {
      _connection = VaultConnection.fromJson(connection);
      try {
        await _openStore();
      } catch (e, s) {
        // The vault on this phone still works, and the user can sign in again.
        _logger.severe('Could not reopen the cloud account', e, s);
      }
    }
    await _refreshStatus(
      connection != null && _store == null
          ? BackupState.signedOut
          : BackupState.idle,
    );
    if (isUnlocked) _schedulePush();
  }

  Future<void> _openStore() async {
    _store?.dispose();
    _store = null;
    _store = await _createStore(_connection!, saveCredentials);
  }

  Future<void> saveCredentials(Map<String, dynamic> credentials) async {
    if (_target case final target?) {
      _target = (
        connection: target.connection.withCredentials(credentials),
        store: target.store,
      );
      return;
    }
    final connection = _connection;
    if (connection == null || isPhoneOnly) return;
    final updated = connection.withCredentials(credentials);
    await _secureStorage.write(key: connectionKey, value: updated.toJson());
    if (identical(connection, _connection)) _connection = updated;
  }

  bool get isUnlocked =>
      _connection != null && _indexKey != null && _keys != null;

  // Connecting

  /// Uses a cloud account that the user just signed in to. Returns whether it already has a vault,
  /// which then needs its password.
  ///
  /// When the vault on this phone was only disconnected, the same account must be used again.
  Future<bool> connect(VaultConnection connection, RemoteStore store) async {
    if (isUnlocked && _connection!.accountID != connection.accountID) {
      throw const WrongAccountException();
    }
    final wasUnlocked = isUnlocked;
    if (wasUnlocked && connection.kind == StoreKind.driveFolder) {
      // A folder has no lasting ID, but its keys tell whose vault it holds.
      final listing = await store.listIndex(null);
      final keys = await _sync.newestKeys(listing.objects, from: store);
      if (keys == null || !_keys!.sameVault(keys)) {
        throw const WrongAccountException();
      }
      keys.verify(_indexKey!, allowLegacy: _keys!.proof == null);
    }
    if (!identical(_store, store)) _store?.dispose();
    _store = store;
    _connection = connection;
    await _secureStorage.write(key: connectionKey, value: connection.toJson());
    if (wasUnlocked) {
      _failures = 0;
      unawaited(syncNow());
      return true;
    }
    return checkForVault();
  }

  /// Looks for a vault in the connected account.
  Future<bool> checkForVault() async {
    final listing = await _store!.listIndex(null);
    final keys = await _sync.newestKeys(listing.objects);
    if (keys == null &&
        listing.objects.any((object) => ObjectNames.isSegment(object.name))) {
      // Making a new vault now would hide the old one for good.
      throw const VaultKeysMissingException();
    }
    _keys = keys;
    return keys != null;
  }

  Map<String, dynamic>? get keyAttributes => _keys?.keyAttributes;

  /// Makes a new vault in the connected account. Fails unless its keys are safely in the cloud.
  Future<int> create(
    Map<String, dynamic> keyAttributes,
    Uint8List masterKey,
  ) async {
    if (!isPhoneOnly && await checkForVault()) {
      throw const VaultExistsException();
    }
    if (await _db.getMeta(_keysMeta) != null || await _db.hasIndex()) {
      throw const VaultExistsException();
    }
    final indexKey = CryptoUtil.generateKey();
    final encrypted = CryptoUtil.encryptSync(indexKey, masterKey);
    final keys = VaultKeyRecord(
      revision: 1,
      userID: Random.secure().nextInt(1 << 32) + 1,
      keyAttributes: keyAttributes,
      indexKey: CryptoUtil.bin2base64(encrypted.encryptedData!),
      indexKeyNonce: CryptoUtil.bin2base64(encrypted.nonce!),
    ).authenticated(indexKey);
    if (!isPhoneOnly) await _sync.uploadKeys(keys);
    await _keep(keys, indexKey);
    await _refreshStatus(BackupState.idle);
    return keys.userID;
  }

  /// Checks that the vault on this phone can be backed up to a cloud account, which the next
  /// [changeKeys] then does.
  Future<void> prepareBackup(
    VaultConnection connection,
    RemoteStore store,
  ) async {
    final listing = await store.listIndex(null);
    final keys = await _sync.newestKeys(listing.objects, from: store);
    // Its own keys are there if an earlier attempt was interrupted.
    if (keys == null ? listing.objects.isNotEmpty : !_keys!.sameVault(keys)) {
      throw const AccountInUseException();
    }
    keys?.verify(_indexKey!, allowLegacy: _keys!.proof == null);
    _target = (connection: connection, store: store);
  }

  /// Forgets the account of [prepareBackup], if it was not used after all.
  Future<void> cancelBackup() async {
    final target = _target;
    _target = null;
    if (target == null) return;
    try {
      await target.store.signOut();
    } catch (e, s) {
      _logger.warning('Could not end the cloud session', e, s);
    }
    target.store.dispose();
  }

  Future<void> _startBackup(VaultKeyRecord keys) =>
      _lock.synchronized(() async {
        final target = _target!;
        await _sync.uploadKeys(keys, to: target.store);
        await _db.write((writer) => writer.startOver());
        _store?.dispose();
        _store = target.store;
        _connection = _target!.connection;
        _target = null;
        await _secureStorage.write(
          key: connectionKey,
          value: _connection!.toJson(),
        );
        await _keep(keys, _indexKey!);
        _failures = 0;
        _lastPull = DateTime.now();
        await _refreshStatus(BackupState.idle);
        _schedulePush(Duration.zero);
      });

  /// Sends files that were saved before there was a backup.
  Future<void> _moveLocalFiles() async {
    for (final record in await _db.localFiles()) {
      for (final part in StoredPart.values) {
        final refs = VaultServer.storedParts(record, part).refs;
        if (refs.isEmpty || !LocalStore.isLocal(refs.single)) continue;
        final file = await _localStore.fileOf(refs.single);
        if (!await file.exists()) {
          _logger.severe('The content of file ${record.fileID} is gone');
          continue;
        }
        await server.moveFile(record, part, await putFile(file));
      }
      await _refreshStatus(BackupState.syncing);
    }
  }

  /// Opens the existing vault and brings its index to this phone.
  Future<void> restore(Uint8List masterKey) async {
    final keys = _keys!;
    final indexKey = CryptoUtil.decryptSync(
      CryptoUtil.base642bin(keys.indexKey),
      masterKey,
      CryptoUtil.base642bin(keys.indexKeyNonce),
    );
    // Legacy accounts may bootstrap with the password-wrapped key. Remote
    // changes on an already unlocked phone always require authentication.
    keys.verify(indexKey, allowLegacy: !isUnlocked || _keys!.proof == null);
    final wasHere = isUnlocked;
    _isRestoring = true;
    try {
      // Resume only the same vault. Each authenticated segment and its
      // marker are committed together, so a failed pull can be retried.
      final saved = await _db.getMeta(_keysMeta);
      if (saved == null) {
        if (await _db.hasIndex()) throw const VaultKeysMissingException();
        await _db.setMeta(_keysMeta, jsonEncode(keys.toMap()));
      } else {
        final prior = VaultKeyRecord.fromMap(
          jsonDecode(saved) as Map<String, dynamic>,
        );
        if (!prior.sameVault(keys) || prior.revision > keys.revision) {
          throw const WrongAccountException();
        }
        prior.verify(indexKey, allowLegacy: true);
      }
      _indexKey = indexKey;
      final pulled = await _sync.pull(current: keys);
      if (pulled.keys != null) {
        throw const StoreFailure('Backup keys changed. Please retry.');
      }
      await _keep(keys, indexKey);
      _lastPull = DateTime.now();
      await _onSynced();
    } catch (_) {
      if (!wasHere) _indexKey = null;
      rethrow;
    } finally {
      _isRestoring = false;
    }
  }

  Future<void> _keep(VaultKeyRecord keys, Uint8List indexKey) async {
    _keys = keys;
    _indexKey = indexKey;
    await _db.setMeta(_keysMeta, jsonEncode(keys.toMap()));
    await _secureStorage.write(
      key: _indexKeyKey,
      value: CryptoUtil.bin2base64(indexKey),
    );
  }

  Future<void> changeKeys(Map<String, dynamic> keyAttributes) async {
    final keys = _keys!
        .withKeyAttributes(keyAttributes)
        .authenticated(_indexKey!);
    if (_target != null) return _startBackup(keys);
    if (!isPhoneOnly) await _sync.uploadKeys(keys);
    await _keep(keys, _indexKey!);
  }

  // Syncing

  void _onLocalChange() {
    unawaited(_refreshStatus(status.value.state));
    _schedulePush();
  }

  void _schedulePush([Duration delay = _pushDelay]) {
    _pushTimer?.cancel();
    _pushTimer = Timer(delay, () => unawaited(syncNow(pull: false)));
  }

  /// Checks for changes from other phones, unless that was done moments ago.
  void pullSoon() {
    if (!isUnlocked || _isRestoring) return;
    final last = _lastPull;
    if (last != null && DateTime.now().difference(last) < _pullInterval) return;
    _lastPull = DateTime.now();
    unawaited(syncNow());
  }

  /// Sends and fetches changes. Never throws: [status] tells how it went.
  Future<bool> syncNow({bool pull = true}) => _lock.synchronized(() async {
    if (!isUnlocked) return false;
    _pushTimer?.cancel();
    try {
      if (isPhoneOnly) {
        await server.deleteExpiredTrash();
        await _sync.tidyPhone();
        await _refreshStatus(BackupState.phoneOnly);
        return true;
      }
      await _refreshStatus(BackupState.syncing);
      // A local edit can replace the retry timer. Keep the failed pull
      // pending until it succeeds, even if the next sync was a push.
      _pendingPull |= pull;
      await _exchange(pull: _pendingPull);
      return true;
    } on StoreException catch (e, s) {
      _logger.warning('Sync failed', e, s);
      await _refreshStatus(switch (e) {
        StoreUnreachable() => BackupState.offline,
        StoreSignedOut() => BackupState.signedOut,
        StoreFull() => BackupState.storageFull,
        _ => BackupState.failed,
      });
      if (e is! StoreSignedOut) _retryLater(pull: pull);
    } catch (e, s) {
      _logger.severe('Sync failed', e, s);
      await _refreshStatus(BackupState.failed);
      _retryLater(pull: pull);
    }
    return false;
  });

  Future<void> _exchange({required bool pull}) async {
    if (pull) {
      final (:changed, :keys) = await _sync.pull(current: _keys);
      _lastPull = DateTime.now();
      if (keys != null && keys.revision > _keys!.revision) {
        await _keep(keys, _indexKey!);
        await onKeysChanged?.call(keys.keyAttributes);
      }
      _pendingPull = false;
      if (changed) onRemoteChange?.call();
      await server.deleteExpiredTrash();
    }
    await _moveLocalFiles();
    await _sync.push();
    _failures = 0;
    await _onSynced();
  }

  Future<void> _onSynced() async {
    await _db.setMeta(_lastSyncedMeta, DateTime.now().toIso8601String());
    await _refreshStatus(BackupState.idle);
  }

  void _retryLater({required bool pull}) {
    _failures++;
    final seconds = min(15 << min(_failures - 1, 6), 15 * 60);
    _pushTimer?.cancel();
    _pushTimer = Timer(
      Duration(seconds: seconds),
      () => unawaited(syncNow(pull: pull)),
    );
  }

  Future<void> _refreshStatus(BackupState state) async {
    final lastSynced = await _db.getMeta(_lastSyncedMeta);
    status.value = BackupStatus(
      isPhoneOnly ? BackupState.phoneOnly : state,
      pending: isPhoneOnly ? 0 : await _db.dirtyCount(),
      conflicts: await _db.conflictCount(),
      lastSynced: lastSynced == null ? null : DateTime.tryParse(lastSynced),
    );
  }

  Future<(VaultRecord, VaultRecord)?> nextConflict() async {
    final local = (await _db.conflicts()).firstOrNull;
    if (local == null) return null;
    final current = await _db.read(
      (reader) => reader.get(local.kind, local.key),
    );
    return current == null ? null : (local, current);
  }

  Future<void> resolveConflict(
    VaultRecord local,
    VaultRecord current, {
    required bool useLocal,
  }) => _lock.synchronized(() async {
    if (!isUnlocked) throw StateError('Vault locked');
    await _db.write(
      (writer) => writer.resolveConflict(local, current, useLocal: useLocal),
    );
    await _refreshStatus(status.value.state);
    if (useLocal) {
      onRemoteChange?.call();
      _schedulePush();
    }
  });

  // Files

  RemoteStore get _openedStore => _store ?? (throw const StoreSignedOut());

  /// Uploads an encrypted file, and returns the key to find it by.
  Future<String> putFile(
    File file, {
    TransferProgress? onProgress,
    TransferControl? control,
  }) async {
    final store = _openedStore;
    final total = await file.length();
    final partSize = store.maxObjectSize;
    final id = const Uuid().v4();
    final refs = <String>[];
    try {
      for (var offset = 0; offset < total; offset += partSize) {
        final part = offset ~/ partSize;
        final isOnly = total <= partSize;
        final done = offset;
        refs.add(
          await store.put(
            file,
            ObjectNames.file(isOnly ? id : '$id.${part + 1}'),
            offset: offset,
            length: min(partSize, total - offset),
            onProgress: (bytes, _) => onProgress?.call(done + bytes, total),
            control: control,
          ),
        );
      }
    } catch (_) {
      if (refs.isNotEmpty) {
        await _db.write((writer) => writer.addGarbage(refs));
      }
      rethrow;
    }
    return VaultServer.objectKey(partSize, refs);
  }

  /// Downloads an encrypted file, or [length] bytes of it from [offset], to [target].
  Future<void> getFile(
    int fileID,
    File target, {
    StoredPart part = StoredPart.file,
    int offset = 0,
    int? length,
    TransferProgress? onProgress,
    TransferControl? control,
  }) async {
    final record = await server.file(fileID);
    if (record == null) throw const ObjectMissing();
    final (:partSize, :refs) = VaultServer.storedParts(record, part);
    if (refs.isEmpty) throw const ObjectMissing();
    final size = (record.data[part.field] as Map)['size'] as int;
    final end = length == null ? size : min(offset + length, size);
    final total = end - offset;

    if (refs.length == 1) {
      await (LocalStore.isLocal(refs.single) ? _localStore : _openedStore).get(
        refs.single,
        target,
        offset: offset,
        length: total,
        onProgress: onProgress,
        control: control,
      );
      return;
    }

    final store = _openedStore;
    final piece = File('${target.path}.part');
    final output = target.openWrite();
    try {
      var done = 0;
      for (var i = 0; i < refs.length; i++) {
        final start = i * partSize;
        final from = max(offset, start) - start;
        final to = min(end, start + partSize) - start;
        if (to <= from) continue;
        final before = done;
        await store.get(
          refs[i],
          piece,
          offset: from,
          length: to - from,
          onProgress: (bytes, _) => onProgress?.call(before + bytes, total),
          control: control,
        );
        await output.addStream(piece.openRead());
        done += to - from;
      }
    } finally {
      await output.close();
      if (await piece.exists()) await piece.delete();
    }
  }

  /// The size of an encrypted file.
  Future<int> sizeOf(int fileID) async {
    final file = (await server.file(fileID))?.data['file'] as Map?;
    return file?['size'] as int? ?? (throw const ObjectMissing());
  }

  Future<StoreAccount> account() => _openedStore.account();

  // Kept only long enough for the sign-out screen to warn about revocation.
  bool remoteLogoutUnconfirmed = false;

  // Leaving

  /// Deletes the backup from the cloud. The caller then has to log out.
  Future<void> deleteEverything() => _lock.synchronized(() async {
    _pushTimer?.cancel();
    await _sync.settle();
    await _openedStore.deleteAll();
    await _localStore.deleteAll();
    // Nothing may be sent again after this.
    await _db.clear();
  });

  /// Sends what is not in the cloud yet. Returns how many changes could not be sent.
  Future<int> flush() async {
    if (!isUnlocked || isPhoneOnly || await _db.dirtyCount() == 0) return 0;
    await syncNow(pull: false);
    return _db.dirtyCount();
  }

  /// Forgets the vault on this phone. It stays in the cloud, if there is one.
  Future<void> disconnect({
    bool afterDeletion = false,
    Future<bool> Function()? hasDrafts,
  }) => _lock.synchronized(() async {
    // A sync or edit can finish while the browser is clearing its cookies.
    // Recheck before removing any key, account record or local file.
    if (!afterDeletion) {
      await _sync.settle();
      if (isPhoneOnly ||
          _target != null ||
          (_connection != null && !isUnlocked) ||
          await _db.conflictCount() > 0 ||
          await _db.dirtyCount() > 0 ||
          (await _db.localFiles()).isNotEmpty ||
          (hasDrafts != null && await hasDrafts())) {
        throw StateError('Backup required before sign-out');
      }
    }
    _pushTimer?.cancel();
    final store = _store;
    _store = null;
    _connection = null;
    _indexKey = null;
    _keys = null;
    _lastPull = null;
    _pendingPull = false;
    _failures = 0;
    for (final key in secureStorageKeys) {
      await _secureStorage.delete(key: key);
    }
    await _db.clear();
    status.value = const BackupStatus(BackupState.idle);
    remoteLogoutUnconfirmed = store == null;
    try {
      await store?.signOut();
    } catch (e, s) {
      remoteLogoutUnconfirmed = true;
      _logger.warning('Could not end the cloud session', e, s);
    }
    store?.dispose();
    await _localStore.deleteAll();
  });

  @visibleForTesting
  Future<void> close() async {
    _pushTimer?.cancel();
    await _lock.synchronized(() async {});
    await _sync.settle();
    _store?.dispose();
    _store = null;
    _connection = null;
    _indexKey = null;
    _keys = null;
    _lastPull = null;
    _pendingPull = false;
    _failures = 0;
    await _db.close();
  }
}

/// The vault on this phone belongs to another cloud account.
class WrongAccountException implements Exception {
  const WrongAccountException();
}

/// The account already has a backup of other documents.
class AccountInUseException implements Exception {
  const AccountInUseException();
}

/// The account has backed up files, but the record that unlocks them was deleted.
class VaultKeysMissingException implements Exception {
  const VaultKeysMissingException();
}

/// Another phone made a vault in this account a moment ago.
class VaultExistsException implements Exception {
  const VaultExistsException();
}
