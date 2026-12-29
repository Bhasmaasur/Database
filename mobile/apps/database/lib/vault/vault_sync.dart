import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:vault_crypto_api/vault_crypto_api.dart';
import 'package:flutter/foundation.dart';
import 'package:database/vault/remote_store.dart';
import 'package:database/vault/stores/local_store.dart';
import 'package:database/vault/vault_database.dart';
import 'package:database/vault/vault_server.dart';
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

/// The account's public record in the cloud. It holds the password-protected keys, so that a new
/// phone can unlock the vault with the password alone.
class VaultKeyRecord {
  final int revision;
  final int userID;
  final Map<String, dynamic> keyAttributes;

  /// The key that encrypts the index, itself encrypted with the account's master key.
  final String indexKey;
  final String indexKeyNonce;

  const VaultKeyRecord({
    required this.revision,
    required this.userID,
    required this.keyAttributes,
    required this.indexKey,
    required this.indexKeyNonce,
  });

  VaultKeyRecord withKeyAttributes(Map<String, dynamic> attributes) =>
      VaultKeyRecord(
        revision: revision + 1,
        userID: userID,
        keyAttributes: attributes,
        indexKey: indexKey,
        indexKeyNonce: indexKeyNonce,
      );

  Map<String, dynamic> toMap() => {
    'app': 'Database',
    'version': 1,
    'note':
        'This file unlocks your Database vault together with your password. '
        'Do not delete it.',
    'revision': revision,
    'userID': userID,
    'keyAttributes': keyAttributes,
    'indexKey': indexKey,
    'indexKeyNonce': indexKeyNonce,
  };

  factory VaultKeyRecord.fromMap(Map<String, dynamic> map) => VaultKeyRecord(
    revision: map['revision'] as int,
    userID: map['userID'] as int,
    keyAttributes: map['keyAttributes'] as Map<String, dynamic>,
    indexKey: map['indexKey'] as String,
    indexKeyNonce: map['indexKeyNonce'] as String,
  );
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

  static List<Map<String, dynamic>> _unpack(Uint8List plain) {
    final map =
        jsonDecode(utf8.decode(gzip.decode(plain))) as Map<String, dynamic>;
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
  Future<({bool changed, VaultKeyRecord? keys})> pull() => _exclusive(() async {
    final store = _store();
    final listing = await store.listIndex(await _db.getMeta(_cursorKey));
    final known = await _db.segmentRefs();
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
      List<VaultRecord>? records;
      try {
        records = await IndexCodec.decode(bytes, _indexKey());
      } catch (e, s) {
        // Kept in the cloud and never merged away, as a newer app may be able to read it.
        _logger.severe('Skipping unreadable index file ${object.name}', e, s);
      }
      changed |= await _db.write((writer) async {
        await writer.addSegment(object.ref, isReadable: records != null);
        return records != null && await writer.merge(records);
      });
    }

    final keys = await newestKeys(listing.objects);
    if (listing.isComplete) {
      final present = {for (final object in listing.objects) object.ref};
      await _db.forgetSegments(known.difference(present));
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
      final bytes = await _download(from ?? _store(), object.ref);
      if (bytes == null) continue;
      try {
        return VaultKeyRecord.fromMap(
          jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>,
        );
      } catch (e, s) {
        _logger.severe('Skipping unreadable key file ${object.name}', e, s);
      }
    }
    return null;
  }

  Future<Uint8List?> _download(RemoteStore store, String ref) async {
    final file = _temporaryFile();
    try {
      await store.get(ref, file);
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
    String name,
  ) async {
    final file = _temporaryFile();
    try {
      await file.writeAsBytes(bytes, flush: true);
      return await store.put(file, name, offset: 0, length: bytes.length);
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
        final store = to ?? _store();
        final existing = (await store.listIndex(
          null,
        )).objects.where((object) => ObjectNames.isKey(object.name));
        await _upload(
          store,
          Uint8List.fromList(utf8.encode(jsonEncode(keys.toMap()))),
          ObjectNames.key(keys.revision, const Uuid().v4()),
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
    await _collectGarbage(store, pending);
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
