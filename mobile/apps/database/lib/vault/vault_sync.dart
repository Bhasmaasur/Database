import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:database/vault/remote_store.dart';
import 'package:database/vault/stores/local_store.dart';
import 'package:database/vault/vault_database.dart';
import 'package:database/vault/vault_server.dart';
import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';
import 'package:vault_crypto_api/vault_crypto_api.dart';

/// The account's public record in the cloud. It holds the password-protected keys, so that a new
/// phone can unlock the vault with the password alone.
class VaultKeyRecord {
  final int revision;
  final int userID;
  final Map<String, dynamic> keyAttributes;

  /// The key that encrypts the index, itself encrypted with the account's master key.
  final String indexKey;
  final String indexKeyNonce;
  final String? proof;
  final String? proofNonce;

  const VaultKeyRecord({
    required this.revision,
    required this.userID,
    required this.keyAttributes,
    required this.indexKey,
    required this.indexKeyNonce,
    this.proof,
    this.proofNonce,
  });

  VaultKeyRecord withKeyAttributes(Map<String, dynamic> attributes) =>
      VaultKeyRecord(
        revision: revision + 1,
        userID: userID,
        keyAttributes: attributes,
        indexKey: indexKey,
        indexKeyNonce: indexKeyNonce,
      );

  // Bind the public password/recovery envelope to this vault using the
  // existing authenticated secret box. No password or raw key goes on wire.
  Uint8List get _payload => utf8.encode(
    jsonEncode([
      'Database/key-record/v2',
      revision,
      userID,
      keyAttributes,
      indexKey,
      indexKeyNonce,
    ]),
  );

  // Only fields emitted by AccountsKeyAttributesMap may be public.
  static const _fields = {
    'kekSalt',
    'encryptedKey',
    'keyDecryptionNonce',
    'publicKey',
    'encryptedSecretKey',
    'secretKeyDecryptionNonce',
    'memLimit',
    'opsLimit',
    'masterKeyEncryptedWithRecoveryKey',
    'masterKeyDecryptionNonce',
    'recoveryKeyEncryptedWithMasterKey',
    'recoveryKeyDecryptionNonce',
    'pqKeyAttributes',
  };

  void checkPublicFields() {
    const pq = {'publicKey', 'encryptedSecretKey', 'secretKeyDecryptionNonce'};
    for (final entry in keyAttributes.entries) {
      final value = entry.value;
      if (entry.key == 'pqKeyAttributes' &&
          value is Map &&
          value.entries.every((e) => pq.contains(e.key) && e.value is String)) {
        continue;
      }
      if (!_fields.contains(entry.key) ||
          (value != null && value is! String && value is! int)) {
        throw const FormatException('Unexpected public key attribute');
      }
    }
  }

  VaultKeyRecord authenticated(Uint8List key) {
    checkPublicFields();
    final box = CryptoUtil.encryptSync(_payload, key);
    return VaultKeyRecord(
      revision: revision,
      userID: userID,
      keyAttributes: keyAttributes,
      indexKey: indexKey,
      indexKeyNonce: indexKeyNonce,
      proof: CryptoUtil.bin2base64(box.encryptedData!),
      proofNonce: CryptoUtil.bin2base64(box.nonce!),
    );
  }

  void verify(Uint8List key, {bool allowLegacy = false}) {
    if (allowLegacy && proof == null && proofNonce == null) return;
    try {
      final opened = CryptoUtil.decryptSync(
        CryptoUtil.base642bin(proof!),
        key,
        CryptoUtil.base642bin(proofNonce!),
      );
      if (listEquals(opened, _payload)) return;
    } catch (_) {
      // Do not include the envelope or the key in diagnostics.
    }
    throw const StoreFailure('Could not verify the backup keys.');
  }

  bool sameVault(VaultKeyRecord other) =>
      other.userID == userID &&
      other.indexKey == indexKey &&
      other.indexKeyNonce == indexKeyNonce;

  Map<String, dynamic> toMap() => {
    'app': 'Database',
    'version': proof == null ? 1 : 2,
    if (proof != null) 'proof': proof,
    if (proofNonce != null) 'proofNonce': proofNonce,
    'note':
        'This file unlocks your Database vault together with your password. '
        'Do not delete it.',
    'revision': revision,
    'userID': userID,
    'keyAttributes': keyAttributes,
    'indexKey': indexKey,
    'indexKeyNonce': indexKeyNonce,
  };

  factory VaultKeyRecord.fromMap(Map<String, dynamic> map) {
    final version = map['version'];
    if (map['app'] != 'Database' ||
        (version != 1 && version != 2) ||
        (version == 1 &&
            (map.containsKey('proof') || map.containsKey('proofNonce')))) {
      throw const FormatException('Invalid key record');
    }
    return VaultKeyRecord(
      proof: version == 2 ? map['proof'] as String : null,
      proofNonce: version == 2 ? map['proofNonce'] as String : null,
      revision: map['revision'] as int,
      userID: map['userID'] as int,
      keyAttributes: map['keyAttributes'] as Map<String, dynamic>,
      indexKey: map['indexKey'] as String,
      indexKeyNonce: map['indexKeyNonce'] as String,
    );
  }
}

/// Encrypts index entries into small files, and back.
abstract final class IndexCodec {
  static final _magic = Uint8List.fromList(utf8.encode('DBX1'));
  static const _headerLength = 24;

  static Future<Uint8List> encode(
    List<VaultRecord> records,
    Uint8List key,
  ) async {
    final plain = await compute(_pack, [
      for (final record in records) record.toWire(),
    ]);
    final encrypted = await CryptoUtil.encryptData(plain, key);
    return (BytesBuilder(copy: false)
          ..add(_magic)
          ..add(encrypted.header!)
          ..add(encrypted.encryptedData!))
        .takeBytes();
  }

  static Future<List<VaultRecord>> decode(
    Uint8List bytes,
    Uint8List key,
  ) async {
    final start = _magic.length + _headerLength;
    if (bytes.length <= start || !listEquals(bytes.sublist(0, 4), _magic)) {
      throw const FormatException('Not an index file');
    }
    final plain = await CryptoUtil.decryptData(
      bytes.sublist(start),
      key,
      bytes.sublist(_magic.length, start),
    );
    return (await compute(_unpack, plain)).map(VaultRecord.fromWire).toList();
  }

  static Uint8List _pack(List<Map<String, dynamic>> records) =>
      Uint8List.fromList(
        gzip.encode(utf8.encode(jsonEncode({'v': 1, 'records': records}))),
      );

  static Future<List<Map<String, dynamic>>> _unpack(Uint8List plain) async {
    // Decode incrementally in the worker isolate. Avoid retaining both a
    // full uncompressed byte buffer and a second full UTF-8 string.
    final map =
        await Stream<List<int>>.fromIterable([
                  for (var i = 0; i < plain.length; i += 65536)
                    Uint8List.sublistView(
                      plain,
                      i,
                      min(i + 65536, plain.length),
                    ),
                ])
                .transform(gzip.decoder)
                .transform(utf8.decoder)
                .transform(json.decoder)
                .single
            as Map<String, dynamic>;
    if (map['v'] != 1) throw const FormatException('Unknown index format');
    return (map['records'] as List).cast<Map<String, dynamic>>();
  }
}

/// Keeps the vault's index on this phone and in the cloud the same.
///
/// Every phone only ever adds index files, each holding the entries it changed. Merging them gives
/// the same result in any order, so phones cannot overwrite each other. Now and then one phone
/// replaces the files it has merged by a single one.
class VaultSync {
  static const _maxSegments = 12;
  static const _cursorKey = 'cursor';

  final VaultDatabase _db;
  final RemoteStore Function() _store;
  final Uint8List Function() _indexKey;
  final Directory _workDirectory;
  final LocalStore _localStore;
  final _logger = Logger('VaultSync');

  Future<void> _lastRun = Future.value();

  VaultSync(
    this._db, {
    required RemoteStore Function() store,
    required Uint8List Function() indexKey,
    required Directory workDirectory,
    LocalStore? localStore,
  }) : _localStore = localStore ?? LocalStore(),
       _store = store,
       _indexKey = indexKey,
       _workDirectory = workDirectory;

  /// Only one pull or push runs at a time.
  Future<T> _exclusive<T>(Future<T> Function() action) {
    final result = _lastRun.then((_) => action());
    _lastRun = result.then((_) {}, onError: (_) {});
    return result;
  }

  File _temporaryFile() =>
      File(p.join(_workDirectory.path, 'vault_${const Uuid().v4()}'));

  /// Fetches changes that other phones made. Returns whether there were any, and the newest key
  /// record when one was seen.
  Future<({bool changed, VaultKeyRecord? keys})> pull({
    VaultKeyRecord? current,
  }) => _exclusive(() async {
    final store = _store();
    // Revisit segments that earlier versions silently marked unreadable.
    final known = await _db.segmentRefs(readableOnly: true);
    final all = await _db.segmentRefs();
    final listing = await store.listIndex(
      known.length == all.length ? await _db.getMeta(_cursorKey) : null,
    );
    // A full listing often contains the same key file on every sync.
    final keys = await newestKeys(
      listing.objects
          .where(
            (object) =>
                current == null ||
                (ObjectNames.keyRevision(object.name) ?? 0) > current.revision,
          )
          .toList(),
    );
    if (keys != null && current != null) {
      if (!current.sameVault(keys)) {
        throw const StoreFailure('Backup account mismatch.');
      }
      keys.verify(_indexKey());
    }
    // Already merged into another file, and waiting to be deleted.
    final replaced = {...await _db.garbage()};
    final fresh = listing.objects
        .where(
          (object) =>
              ObjectNames.isSegment(object.name) &&
              !known.contains(object.ref) &&
              !replaced.contains(object.ref),
        )
        .toList();

    var changed = false;
    for (final object in fresh) {
      final bytes = await _download(store, object.ref);
      // Another phone just merged it into a newer file, which the next pull finds.
      if (bytes == null) continue;
      final List<VaultRecord> records;
      try {
        records = await IndexCodec.decode(bytes, _indexKey());
      } catch (_) {
        // Leave the cursor unchanged so a retry can recover this exact segment.
        throw const StoreFailure(
          'Unable to verify the encrypted backup index.',
        );
      }
      changed |= await _db.write((writer) async {
        await writer.addSegment(object.ref);
        return writer.merge(records);
      });
    }

    if (listing.isComplete) {
      final present = {for (final object in listing.objects) object.ref};
      await _db.forgetSegments(all.difference(present));
    }
    await _db.setMeta(_cursorKey, listing.cursor);
    if (changed) _logger.info('Merged ${fresh.length} index files');
    return (changed: changed, keys: keys);
  });

  /// Reads the newest key record among [objects].
  Future<VaultKeyRecord?> newestKeys(
    List<RemoteObject> objects, {
    RemoteStore? from,
  }) async {
    final candidates =
        objects.where((object) => ObjectNames.isKey(object.name)).toList()
          ..sort(
            (a, b) => (ObjectNames.keyRevision(b.name) ?? 0).compareTo(
              ObjectNames.keyRevision(a.name) ?? 0,
            ),
          );
    for (final object in candidates) {
      // A key envelope contains only account keys, never document data.
      const maxEnvelope = 1024 * 1024;
      if (object.size > maxEnvelope) {
        throw const StoreFailure('Unexpected backup key record size');
      }
      final bytes = await _download(
        from ?? _store(),
        object.ref,
        maxBytes: maxEnvelope,
      );
      if (bytes == null) continue;
      try {
        final keys = VaultKeyRecord.fromMap(
          jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>,
        );
        if (keys.revision < 1 ||
            keys.revision != ObjectNames.keyRevision(object.name)) {
          throw const FormatException();
        }
        return keys;
      } catch (_) {
        throw const StoreFailure('Unable to read the latest backup keys.');
      }
    }
    return null;
  }

  Future<Uint8List?> _download(
    RemoteStore store,
    String ref, {
    int? maxBytes,
  }) async {
    final file = _temporaryFile();
    try {
      await store.get(ref, file);
      if (maxBytes != null && await file.length() > maxBytes) {
        throw const StoreFailure('Unexpected backup key record size');
      }
      return await file.readAsBytes();
    } on ObjectMissing {
      return null;
    } finally {
      await _deleteQuietly(file);
    }
  }

  Future<String> _upload(
    RemoteStore store,
    Uint8List bytes,
    String name, {
    bool verify = false,
  }) async {
    final file = _temporaryFile();
    try {
      await file.writeAsBytes(bytes, flush: true);
      final ref = await store.put(file, name, offset: 0, length: bytes.length);
      if (verify && !listEquals(await _download(store, ref), bytes)) {
        throw const StoreFailure(
          'Backup verification failed. Old copies kept.',
        );
      }
      return ref;
    } finally {
      await _deleteQuietly(file);
    }
  }

  static Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }

  /// Stores [keys] and removes the older ones.
  Future<void> uploadKeys(VaultKeyRecord keys, {RemoteStore? to}) =>
      _exclusive(() async {
        keys.checkPublicFields();
        final store = to ?? _store();
        final existing = (await store.listIndex(
          null,
        )).objects.where((object) => ObjectNames.isKey(object.name));
        await _upload(
          store,
          Uint8List.fromList(utf8.encode(jsonEncode(keys.toMap()))),
          ObjectNames.key(keys.revision, const Uuid().v4()),
          verify: true,
        );
        final outdated = existing
            .where(
              (object) =>
                  (ObjectNames.keyRevision(object.name) ?? 0) < keys.revision,
            )
            .map((object) => object.ref)
            .toList();
        if (outdated.isEmpty) return;
        if (store.deleteDelay == Duration.zero) {
          await store.delete(outdated);
        } else {
          await _db.write((writer) => writer.addGarbage(outdated));
        }
      });

  /// Sends the changes made on this phone. Returns how many entries were sent.
  Future<int> push() => _exclusive(() async {
    final store = _store();
    // A deletion committed while the index is uploading belongs to the
    // next push. Never remove its bytes before publishing that change.
    final pending = store.kind.isDrive
        ? (await _db.garbage(age: store.deleteDelay)).toSet()
        : null;
    final records = await _db.dirtyRecords();
    if (records.isNotEmpty) {
      final ref = await _upload(
        store,
        await IndexCodec.encode(records, _indexKey()),
        ObjectNames.segment(const Uuid().v4()),
      );
      await _db.write((writer) async {
        await writer.addSegment(ref);
        await writer.markUploaded(records);
      });
      _logger.info('Saved ${records.length} index entries');
    }
    await _compact(store);
    // Pending alternatives may still reference files queued for collection.
    if (await _db.conflictCount() == 0) await _collectGarbage(store, pending);
    return records.length;
  });

  Future<void> _compact(RemoteStore store) async {
    final segments = await _db.segmentRefs(readableOnly: true);
    if (segments.length < _maxSegments) return;
    final records = await _db.allRecords();
    final snapshot = await _upload(
      store,
      await IndexCodec.encode(records, _indexKey()),
      ObjectNames.segment(const Uuid().v4()),
      verify: true,
    );
    await _db.write((writer) async {
      await writer.replaceSegments(segments, snapshot);
      await writer.markUploaded(records);
    });
    _logger.info('Merged ${segments.length} index files into one');
  }

  /// Removes files from this phone that nothing needs any more.
  Future<void> tidyPhone() => _exclusive(_collectLocalGarbage);

  Future<void> _collectLocalGarbage() async {
    final garbage = (await _db.garbage()).where(LocalStore.isLocal).toList();
    if (garbage.isEmpty) return;
    await _localStore.delete(garbage);
    await _db.forgetGarbage(garbage);
  }

  Future<void> _collectGarbage(RemoteStore store, Set<String>? pending) async {
    await _collectLocalGarbage();
    final garbage = await _db.garbage(age: store.deleteDelay);
    if (pending != null) {
      garbage.removeWhere(
        (ref) => !pending.contains(ref) || LocalStore.isLocal(ref),
      );
      if (garbage.isNotEmpty) {
        final live = <String>{};
        for (final file in await _db.read(
          (reader) => reader.since(RecordKind.file, 0),
        )) {
          if (!file.isDeleted) {
            for (final part in StoredPart.values) {
              live.addAll(VaultServer.storedParts(file, part).refs);
            }
          }
        }
        garbage.removeWhere(live.contains);
      }
    }
    for (var i = 0; i < garbage.length; i += 100) {
      final batch = garbage.sublist(i, min(i + 100, garbage.length));
      await store.delete(batch);
      await _db.forgetGarbage(batch);
    }
  }

  /// Waits for a running pull or push to end.
  Future<void> settle() => _lastRun;
}
