import 'dart:math';

import 'package:database/vault/vault_database.dart';
import 'package:flutter/foundation.dart' show listEquals;

/// The answer to a request, in the shape that the original server would give it.
class VaultResponse {
  final int status;
  final Object? body;

  const VaultResponse(this.body, {this.status = 200});

  const VaultResponse.ok() : this(const <String, dynamic>{});

  VaultResponse.error(int status, String code)
    : this({'code': code, 'message': code}, status: status);
}

/// What the cloud holds of a file. The names are those of the original server.
enum StoredPart {
  file('file'),

  /// A lighter version of a photo, to look at.
  viewCopy('thumbnail');

  final String field;

  const StoredPart(this.field);
}

/// Answers the requests that the app used to send to its server, from the vault on this phone.
///
/// Everything in here is encrypted by the app before it arrives: this class never sees names or
/// contents.
class VaultServer {
  static const _filePageSize = 2500;
  static const trashDuration = Duration(days: 30);

  final VaultDatabase _db;
  final int Function() _userID;
  final String Function() _userLabel;

  /// Called after every change made on this phone.
  final void Function() onChanged;

  final _random = Random.secure();

  VaultServer(
    this._db, {
    required int Function() userID,
    required String Function() userLabel,
    required this.onChanged,
  }) : _userID = userID,
       _userLabel = userLabel;

  Future<VaultResponse> handle(
    String method,
    String path,
    Map<String, String> query,
    Map<String, dynamic> body,
  ) async {
    final segments = path.split('/').where((part) => part.isNotEmpty).toList();
    switch ((method, segments)) {
      case ('GET', ['collections', 'v2']):
        return _collections(_int(query['sinceTime']));
      case ('GET', ['collections', 'v2', 'diff']):
        return _collectionDiff(
          _int(query['collectionID']),
          _int(query['sinceTime']),
        );
      case ('POST', ['collections']):
        return _changed(_createCollection(body));
      case ('POST', ['collections', 'rename']):
        return _changed(_renameCollection(body));
      case ('PUT', ['collections', 'magic-metadata']):
        return _changed(
          _updateMetadata(body, 'magicMetadata', kind: RecordKind.collection),
        );
      case ('PUT', ['collections', 'public-magic-metadata']):
        return _changed(_updateCollectionMetadata(body));
      case ('POST', ['collections', 'add-files']):
        return _changed(_addFiles(body['collectionID'] as int, _items(body)));
      case ('POST', ['collections', 'move-files']):
        return _changed(_moveFiles(body));
      case ('POST', ['collections', 'v3', 'remove-files']):
        return _changed(_removeFiles(body));
      case ('POST', ['collections', 'restore-files']):
        return _changed(_restoreFiles(body));
      case ('DELETE', ['collections', 'v3', final id]):
        return _changed(
          _deleteCollection(
            int.parse(id),
            keepFiles: query['keepFiles']?.toLowerCase() == 'true',
          ),
        );
      case ('GET', ['collections', final id]):
        return _collection(int.parse(id));
      case ('POST', ['files']) || ('POST', ['files', 'meta']):
        return _changed(_createFile(body));
      case ('PUT', ['files', 'content']):
        return _changed(_replaceContent(body));
      case ('PUT', ['files', 'public-magic-metadata']):
        return _changed(_updateMetadata(body, 'pubMagicMetadata'));
      case ('PUT', ['files', 'magic-metadata']):
        return _changed(_updateMetadata(body, 'magicMetadata'));
      case ('POST', ['files', 'trash']):
        return _changed(_trashFiles(body));
      case ('GET', ['trash', 'v2', 'diff']):
        return _trashDiff(_int(query['sinceTime']));
      case ('POST', ['trash', 'delete']):
        return _changed(_deleteForever((body['fileIDs'] as List).cast<int>()));
      case ('POST', ['trash', 'empty']):
        return _changed(_emptyTrash(body['lastUpdatedAt'] as int));
      default:
        return VaultResponse.error(404, 'NOT_SUPPORTED');
    }
  }

  static int _int(String? value) => int.tryParse(value ?? '') ?? 0;

  static List<Map<String, dynamic>> _items(Map<String, dynamic> body) =>
      (body['files'] as List).cast<Map<String, dynamic>>();

  Future<VaultResponse> _changed(Future<VaultResponse> change) async {
    final response = await change;
    if (response.status == 200) onChanged();
    return response;
  }

  /// Unique across phones without asking anyone, and in order of time.
  int _newID() {
    final millis =
        DateTime.now().millisecondsSinceEpoch -
        DateTime.utc(2026).millisecondsSinceEpoch;
    return (max(millis, 1) << 20) | _random.nextInt(1 << 20);
  }

  static String _membershipKey(int collectionID, int fileID) =>
      '$collectionID:$fileID';

  // Collections

  Map<String, dynamic> _collectionJson(VaultRecord record) => {
    ...record.data,
    'id': int.parse(record.key),
    'owner': {'id': _userID(), 'email': _userLabel()},
    'attributes': record.data['attributes'] ?? {'version': 0},
    'sharees': const <Object>[],
    'publicURLs': const <Object>[],
    'updationTime': record.seq,
    'isDeleted': record.isDeleted,
  };

  Future<VaultResponse> _collections(int since) => _db.read((reader) async {
    final records = await reader.since(RecordKind.collection, since);
    return VaultResponse({
      'collections': records.map(_collectionJson).toList(),
    });
  });

  Future<VaultResponse> _collection(int id) => _db.read((reader) async {
    final record = await reader.get(RecordKind.collection, id);
    return record == null
        ? VaultResponse.error(404, 'NOT_FOUND')
        : VaultResponse({'collection': _collectionJson(record)});
  });

  Future<VaultResponse> _createCollection(Map<String, dynamic> body) =>
      _db.write((writer) async {
        // There is one of each of these, however many phones try to make one.
        final type = body['type'] as String;
        if (type == 'favorites' || type == 'uncategorized') {
          final existing = (await writer.live(
            RecordKind.collection,
          )).where((record) => record.data['type'] == type).firstOrNull;
          if (existing != null) {
            return VaultResponse({'collection': _collectionJson(existing)});
          }
        }
        final record = await writer.put(RecordKind.collection, _newID(), {
          ...body,
        });
        return VaultResponse({'collection': _collectionJson(record)});
      });

  Future<VaultResponse> _renameCollection(Map<String, dynamic> body) =>
      _db.write((writer) async {
        final id = body['collectionID'] as int;
        final record = await writer.get(RecordKind.collection, id);
        if (record == null || record.isDeleted) {
          return VaultResponse.error(404, 'NOT_FOUND');
        }
        await writer.put(RecordKind.collection, id, {
          ...record.data,
          'encryptedName': body['encryptedName'],
          'nameDecryptionNonce': body['nameDecryptionNonce'],
        });
        return const VaultResponse.ok();
      });

  Future<VaultResponse> _updateCollectionMetadata(Map<String, dynamic> body) =>
      _db.write((writer) async {
        final id = body['id'] as int;
        final record = await writer.get(RecordKind.collection, id);
        if (record == null || record.isDeleted) {
          return VaultResponse.error(404, 'NOT_FOUND');
        }
        const field = 'pubMagicMetadata';
        final current = (record.data[field] as Map?)?['version'] as int? ?? 0;
        await writer.put(RecordKind.collection, id, {
          ...record.data,
          field: {
            ...body['magicMetadata'] as Map<String, dynamic>,
            'version': current + 1,
          },
        });
        return const VaultResponse.ok();
      });

  Future<VaultResponse> _deleteCollection(int id, {required bool keepFiles}) =>
      _db.write((writer) async {
        final record = await writer.get(RecordKind.collection, id);
        if (record == null) return VaultResponse.error(404, 'NOT_FOUND');
        final memberships = await writer.liveMembershipsIn(id);
        if (keepFiles && memberships.isNotEmpty) {
          return VaultResponse.error(409, 'COLLECTION_NOT_EMPTY');
        }
        for (final membership in memberships) {
          await _moveToTrash(writer, membership.fileID!, id);
        }
        await writer.put(
          RecordKind.collection,
          id,
          record.data,
          isDeleted: true,
        );
        return const VaultResponse.ok();
      });

  // Files

  Map<String, dynamic> _fileJson(
    VaultRecord file,
    Map<String, dynamic> keys, {
    required int collectionID,
    required int updationTime,
    bool isDeleted = false,
  }) {
    final data = file.data;
    Map<String, dynamic> header(String part) => {
      'decryptionHeader': (data[part] as Map?)?['decryptionHeader'] ?? '',
    };
    return {
      'id': file.fileID,
      'ownerID': _userID(),
      'collectionID': collectionID,
      'collectionOwnerID': _userID(),
      'encryptedKey': keys['encryptedKey'],
      'keyDecryptionNonce': keys['keyDecryptionNonce'],
      'file': header('file'),
      'thumbnail': header('thumbnail'),
      'metadata': data['metadata'],
      'isDeleted': isDeleted,
      'updationTime': updationTime,
      'magicMetadata': ?data['magicMetadata'],
      'pubMagicMetadata': ?data['pubMagicMetadata'],
      if (data['file'] != null)
        'info': {'fileSize': (data['file'] as Map)['size']},
    };
  }

  Future<VaultResponse> _collectionDiff(int id, int since) =>
      _db.read((reader) async {
        final memberships = await reader.membershipsSince(
          id,
          since,
          limit: _filePageSize + 1,
        );
        final diff = <Map<String, dynamic>>[];
        for (final membership in memberships.take(_filePageSize)) {
          final file = await reader.get(RecordKind.file, membership.fileID!);
          if (file == null || file.isDeleted || membership.isDeleted) {
            diff.add({
              'id': membership.fileID,
              'collectionID': id,
              'updationTime': membership.seq,
              'isDeleted': true,
            });
          } else {
            diff.add(
              _fileJson(
                file,
                membership.data,
                collectionID: id,
                updationTime: membership.seq,
              ),
            );
          }
        }
        return VaultResponse({
          'diff': diff,
          'hasMore': memberships.length > _filePageSize,
        });
      });

  Future<VaultResponse> _createFile(Map<String, dynamic> body) => _db.write((
    writer,
  ) async {
    final collectionID = body['collectionID'] as int;
    final collection = await writer.get(RecordKind.collection, collectionID);
    if (collection == null || collection.isDeleted) {
      return VaultResponse.error(404, 'NOT_FOUND');
    }
    final id = _newID();
    await writer.put(RecordKind.file, id, {
      'file': ?body['file'],
      // Only large photos have a second version. The app expects a header for all others too.
      if (body['thumbnail'] case final Map<String, dynamic> thumbnail)
        'thumbnail': (thumbnail['objectKey'] as String? ?? '').isEmpty
            ? {'decryptionHeader': thumbnail['decryptionHeader']}
            : thumbnail,
      'metadata': body['metadata'],
      if (body['pubMagicMetadata'] case final Map<String, dynamic> metadata)
        'pubMagicMetadata': {...metadata, 'version': 1},
      if (body['magicMetadata'] case final Map<String, dynamic> metadata)
        'magicMetadata': {...metadata, 'version': 1},
    }, fileID: id);
    final membership = await _addMembership(writer, collectionID, id, body);
    return VaultResponse({
      'id': id,
      'ownerID': _userID(),
      'updationTime': membership.seq,
    });
  });

  /// The same file with something else in it. What was in it before is deleted from the backup.
  Future<VaultResponse> _replaceContent(Map<String, dynamic> body) => _db.write(
    (writer) async {
      final id = body['id'] as int;
      final file = await writer.get(RecordKind.file, id);
      final added = VaultRecord(
        kind: RecordKind.file,
        key: '$id',
        data: {'file': body['file'], 'thumbnail': ?body['thumbnail']},
        version: 0,
        device: '',
        seq: 0,
        isDeleted: false,
      );
      List<String> refsOf(VaultRecord record) => [
        for (final part in StoredPart.values) ...storedParts(record, part).refs,
      ];
      if (file == null || file.isDeleted) {
        await writer.addGarbage(refsOf(added));
        return VaultResponse.error(404, 'NOT_FOUND');
      }
      final version =
          (file.data['pubMagicMetadata'] as Map?)?['version'] as int? ?? 0;
      await writer.put(RecordKind.file, id, {
        ...file.data,
        'file': body['file'],
        'thumbnail':
            body['thumbnail'] ??
            {
              'decryptionHeader':
                  (file.data['thumbnail'] as Map?)?['decryptionHeader'] ?? '',
            },
        'pubMagicMetadata': {
          ...body['pubMagicMetadata'] as Map<String, dynamic>,
          'version': version + 1,
        },
      }, fileID: id);
      await writer.addGarbage(refsOf(file));
      return const VaultResponse.ok();
    },
  );

  Future<VaultResponse> _updateMetadata(
    Map<String, dynamic> body,
    String field, {
    String kind = RecordKind.file,
  }) => _db.write((writer) async {
    final updates = (body['metadataList'] as List).cast<Map<String, dynamic>>();
    // Validate a selection in full before writing. Returning an error from a
    // database transaction would otherwise commit the first part of the batch.
    final pending = <int, Map<String, dynamic>>{};
    for (final update in updates) {
      final id = update['id'] as int;
      final record = await writer.get(kind, id);
      if (record == null || record.isDeleted) {
        return VaultResponse.error(404, 'NOT_FOUND');
      }
      final metadata = update['magicMetadata'] as Map<String, dynamic>;
      final current = (record.data[field] as Map?)?['version'] as int? ?? 0;
      if (field == 'magicMetadata' &&
          (metadata['version'] != current || pending.containsKey(id))) {
        return VaultResponse.error(409, 'STALE_METADATA');
      }
      pending[id] = {
        ...record.data,
        field: {...metadata, 'version': current + 1},
      };
    }
    for (final MapEntry(key: id, value: data) in pending.entries) {
      await writer.put(
        kind,
        id,
        data,
        fileID: kind == RecordKind.file ? id : null,
      );
    }
    return const VaultResponse.ok();
  });

  // Files in collections

  static Future<VaultRecord> _addMembership(
    VaultWriter writer,
    int collectionID,
    int fileID,
    Map<String, dynamic> keys,
  ) => writer.put(
    RecordKind.membership,
    _membershipKey(collectionID, fileID),
    {
      'encryptedKey': keys['encryptedKey'],
      'keyDecryptionNonce': keys['keyDecryptionNonce'],
    },
    collectionID: collectionID,
    fileID: fileID,
  );

  static Future<void> _removeMembership(
    VaultWriter writer,
    int collectionID,
    int fileID,
  ) async {
    final key = _membershipKey(collectionID, fileID);
    final membership = await writer.get(RecordKind.membership, key);
    if (membership == null || membership.isDeleted) return;
    await writer.put(
      RecordKind.membership,
      key,
      membership.data,
      collectionID: collectionID,
      fileID: fileID,
      isDeleted: true,
    );
  }

  Future<VaultResponse> _addFiles(
    int collectionID,
    List<Map<String, dynamic>> items,
  ) => _db.write((writer) async {
    final collection = await writer.get(RecordKind.collection, collectionID);
    if (collection == null || collection.isDeleted) {
      return VaultResponse.error(404, 'NOT_FOUND');
    }
    for (final item in items) {
      await _addMembership(writer, collectionID, item['id'] as int, item);
    }
    return const VaultResponse.ok();
  });

  Future<VaultResponse> _moveFiles(Map<String, dynamic> body) =>
      _db.write((writer) async {
        final from = body['fromCollectionID'] as int;
        final to = body['toCollectionID'] as int;
        for (final item in _items(body)) {
          final id = item['id'] as int;
          await _addMembership(writer, to, id, item);
          await _removeMembership(writer, from, id);
        }
        return const VaultResponse.ok();
      });

  Future<VaultResponse> _removeFiles(Map<String, dynamic> body) => _db.write((
    writer,
  ) async {
    final collectionID = body['collectionID'] as int;
    final fileIDs = (body['fileIDs'] as List).cast<int>();
    for (final id in fileIDs) {
      final others = await writer.liveMembershipsOf(id);
      // The original server refuses this too, as the file could never be found again.
      if (!others.any((other) => other.collectionID != collectionID)) {
        return VaultResponse.error(400, 'NON_REMOVABLE');
      }
      await _removeMembership(writer, collectionID, id);
    }
    return const VaultResponse.ok();
  });

  // Trash

  Future<void> _moveToTrash(
    VaultWriter writer,
    int fileID,
    int collectionID,
  ) async {
    final existing = await writer.get(RecordKind.trash, fileID);
    final memberships = await writer.liveMembershipsOf(fileID);
    if (memberships.isEmpty && existing?.data['state'] == 'trashed') return;
    final now = DateTime.now().microsecondsSinceEpoch;
    for (final membership in memberships) {
      await _removeMembership(writer, membership.collectionID!, fileID);
    }
    await writer.put(RecordKind.trash, fileID, {
      'state': 'trashed',
      'collectionID': collectionID,
      'createdAt': now,
      'deleteBy': now + trashDuration.inMicroseconds,
    }, fileID: fileID);
  }

  Future<VaultResponse> _trashFiles(Map<String, dynamic> body) =>
      _db.write((writer) async {
        final items = (body['items'] as List).cast<Map<String, dynamic>>();
        for (final item in items) {
          await _moveToTrash(
            writer,
            item['fileID'] as int,
            item['collectionID'] as int,
          );
        }
        return const VaultResponse.ok();
      });

  Future<VaultResponse> _restoreFiles(Map<String, dynamic> body) =>
      _db.write((writer) async {
        final collectionID = body['collectionID'] as int;
        for (final item in _items(body)) {
          final id = item['id'] as int;
          final trash = await writer.get(RecordKind.trash, id);
          if (trash == null || trash.data['state'] != 'trashed') {
            return VaultResponse.error(404, 'NOT_IN_TRASH');
          }
          await _addMembership(writer, collectionID, id, item);
          await writer.put(RecordKind.trash, id, {
            ...trash.data,
            'state': 'restored',
          }, fileID: id);
        }
        return const VaultResponse.ok();
      });

  Future<VaultResponse> _trashDiff(int since) => _db.read((reader) async {
    final records = await reader.since(
      RecordKind.trash,
      since,
      limit: _filePageSize + 1,
    );
    final diff = <Map<String, dynamic>>[];
    for (final trash in records.take(_filePageSize)) {
      final id = trash.fileID!;
      final collectionID = trash.data['collectionID'] as int;
      final file = await reader.get(RecordKind.file, id);
      final membership = await reader.get(
        RecordKind.membership,
        _membershipKey(collectionID, id),
      );
      final isGone =
          trash.data['state'] == 'deleted' ||
          file == null ||
          file.isDeleted ||
          membership == null;
      diff.add({
        'file': isGone
            ? {'id': id}
            : _fileJson(
                file,
                membership.data,
                collectionID: collectionID,
                updationTime: file.seq,
              ),
        'isDeleted': isGone,
        'isRestored': trash.data['state'] == 'restored',
        'deleteBy': trash.data['deleteBy'],
        'createdAt': trash.data['createdAt'],
        'updatedAt': trash.seq,
      });
    }
    return VaultResponse({
      'diff': diff,
      'hasMore': records.length > _filePageSize,
    });
  });

  Future<VaultResponse> _deleteForever(List<int> fileIDs) =>
      _db.write((writer) async {
        for (final id in fileIDs) {
          await _delete(writer, id);
        }
        return const VaultResponse.ok();
      });

  static Future<void> _delete(VaultWriter writer, int fileID) async {
    final trash = await writer.get(RecordKind.trash, fileID);
    if (trash == null || trash.data['state'] != 'trashed') return;
    final file = await writer.get(RecordKind.file, fileID);
    if (file != null) {
      await writer.addGarbage([
        for (final part in StoredPart.values) ...storedParts(file, part).refs,
      ], permanent: true);
      // Only the fact that it is gone is kept, for the other phones.
      await writer.put(
        RecordKind.file,
        fileID,
        const {},
        fileID: fileID,
        isDeleted: true,
      );
    }
    await writer.put(RecordKind.trash, fileID, {
      ...trash.data,
      'state': 'deleted',
    }, fileID: fileID);
  }

  Future<VaultResponse> _emptyTrash(int until) => _db.write((writer) async {
    for (final trash in await writer.since(RecordKind.trash, 0)) {
      if (trash.seq <= until) await _delete(writer, trash.fileID!);
    }
    return const VaultResponse.ok();
  });

  /// Deletes what has been in the trash for longer than [trashDuration].
  Future<void> deleteExpiredTrash() async {
    final now = DateTime.now().microsecondsSinceEpoch;
    final expired = await _db.read(
      (reader) async => (await reader.since(RecordKind.trash, 0)).where(
        (trash) =>
            trash.data['state'] == 'trashed' &&
            (trash.data['deleteBy'] as int) < now,
      ),
    );
    if (expired.isEmpty) return;
    await _deleteForever(expired.map((trash) => trash.fileID!).toList());
    onChanged();
  }

  // For the rest of the app

  /// The cloud objects that hold a file, in order. All but the last have [partSize] bytes.
  static ({int partSize, List<String> refs}) storedParts(
    VaultRecord file, [
    StoredPart part = StoredPart.file,
  ]) {
    final key = (file.data[part.field] as Map?)?['objectKey'] as String? ?? '';
    final colon = key.indexOf(':');
    if (colon < 0) return (partSize: 0, refs: const []);
    return (
      partSize: int.parse(key.substring(0, colon)),
      refs: key.substring(colon + 1).split(','),
    );
  }

  static String objectKey(int partSize, List<String> refs) =>
      '$partSize:${refs.join(',')}';

  /// Notes that a part of a file moved from this phone to the cloud.
  Future<void> moveFile(VaultRecord file, StoredPart part, String objectKey) =>
      _db.write((writer) async {
        final current = await writer.get(RecordKind.file, file.fileID!);
        final refs = storedParts(file, part).refs;
        if (current == null ||
            current.isDeleted ||
            !listEquals(storedParts(current, part).refs, refs)) {
          // Deleted while it was being sent.
          await writer.addGarbage(
            objectKey.substring(objectKey.indexOf(':') + 1).split(','),
          );
          return;
        }
        await writer.put(
          RecordKind.file,
          file.fileID!,
          {
            ...current.data,
            part.field: {
              ...current.data[part.field] as Map,
              'objectKey': objectKey,
            },
          },
          collectionID: current.collectionID,
          fileID: current.fileID,
        );
        await writer.addGarbage(refs);
      });

  Future<VaultRecord?> file(int id) =>
      _db.read((reader) => reader.get(RecordKind.file, id));

  Future<({int items, int bytes})> usage() => _db.read((reader) async {
    final active = {
      for (final membership in await reader.live(RecordKind.membership))
        membership.fileID,
    };
    var bytes = 0;
    for (final file in await reader.live(RecordKind.file)) {
      for (final part in StoredPart.values) {
        bytes += (file.data[part.field] as Map?)?['size'] as int? ?? 0;
      }
    }
    return (items: active.length, bytes: bytes);
  });
}
