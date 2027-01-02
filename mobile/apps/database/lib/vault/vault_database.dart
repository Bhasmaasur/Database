import 'dart:convert';
import 'dart:math';

import 'package:database/vault/stores/local_store.dart';
import 'package:database/vault/vault_server.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Kinds of [VaultRecord].
abstract final class RecordKind {
  static const collection = 'c';
  static const file = 'f';

  /// A file's place in a collection.
  static const membership = 'm';
  static const trash = 't';
}

/// One versioned entry of the vault's index. The newest version of an entry wins when phones
/// disagree, so entries can be merged in any order and any number of times.
class VaultRecord {
  final String kind;
  final String key;
  final int? collectionID;
  final int? fileID;

  /// Microseconds since the epoch, made to always increase on one phone.
  final int version;
  final String device;

  /// When this phone learned of the change. The app's own sync compares against this.
  final int seq;
  final bool isDeleted;
  final Map<String, dynamic> data;

  const VaultRecord({
    required this.kind,
    required this.key,
    required this.version,
    required this.device,
    required this.seq,
    required this.isDeleted,
    required this.data,
    this.collectionID,
    this.fileID,
  });

  Map<String, dynamic> toWire() => {
    'k': kind,
    'i': key,
    if (collectionID != null) 'c': collectionID,
    if (fileID != null) 'f': fileID,
    'v': version,
    'd': device,
    if (isDeleted) 'x': 1,
    'j': data,
  };

  factory VaultRecord.fromWire(Map<String, dynamic> map) => VaultRecord(
    kind: map['k'] as String,
    key: map['i'] as String,
    collectionID: map['c'] as int?,
    fileID: map['f'] as int?,
    version: map['v'] as int,
    device: map['d'] as String,
    seq: 0,
    isDeleted: map['x'] == 1,
    data: map['j'] as Map<String, dynamic>,
  );

  /// Whether this entry replaces one of [otherVersion] that [otherDevice] wrote.
  bool isNewerThan(int otherVersion, String otherDevice) =>
      version > otherVersion ||
      (version == otherVersion && device.compareTo(otherDevice) > 0);
}

/// What this phone knows of the vault: the merged index, plus what must still go to the cloud.
class VaultDatabase {
  static const _fileName = 'vault.db';

  late Database _db;
  late String _device;
  int _lastVersion = 0;
  int _lastSeq = 0;

  String get device => _device;

  Future<void> open({String? path}) async {
    _db = await openDatabase(
      path ?? p.join(await getDatabasesPath(), _fileName),
      version: 2,
      onUpgrade: (db, from, _) async {
        if (from < 2) {
          await db.execute(
            'ALTER TABLE garbage ADD COLUMN time INTEGER NOT NULL DEFAULT 0',
          );
        }
      },
      onCreate: (db, _) async {
        final batch = db.batch()
          ..execute('CREATE TABLE meta (name TEXT PRIMARY KEY, value TEXT)')
          ..execute('''
            CREATE TABLE records (
              kind TEXT NOT NULL,
              id TEXT NOT NULL,
              cid INTEGER,
              fid INTEGER,
              version INTEGER NOT NULL,
              device TEXT NOT NULL,
              seq INTEGER NOT NULL,
              deleted INTEGER NOT NULL,
              dirty INTEGER NOT NULL,
              data TEXT NOT NULL,
              PRIMARY KEY (kind, id)
            )''')
          ..execute('CREATE INDEX records_cid ON records (kind, cid, seq)')
          ..execute('CREATE INDEX records_fid ON records (kind, fid)')
          ..execute('CREATE INDEX records_seq ON records (kind, seq)')
          ..execute('CREATE INDEX records_dirty ON records (dirty)')
          // Index objects in the cloud whose entries are already merged here.
          ..execute(
            'CREATE TABLE segments (ref TEXT PRIMARY KEY, readable INTEGER NOT NULL)',
          )
          // Objects in the cloud that nothing needs any more, and since when.
          ..execute(
            'CREATE TABLE garbage (ref TEXT PRIMARY KEY, time INTEGER NOT NULL)',
          );
        await batch.commit(noResult: true);
      },
    );
    await _load();
  }

  Future<void> _load() async {
    final device = await getMeta('device');
    if (device == null) {
      final random = Random.secure();
      _device = List.generate(
        8,
        (_) => random.nextInt(16).toRadixString(16),
      ).join();
      await setMeta('device', _device);
    } else {
      _device = device;
    }
    final row = (await _db.rawQuery(
      'SELECT MAX(version) AS version, MAX(seq) AS seq FROM records',
    )).first;
    _lastVersion = row['version'] as int? ?? 0;
    _lastSeq = row['seq'] as int? ?? 0;
  }

  Future<void> close() => _db.close();

  // Keep the original encrypted payload, without changing the cloud format.
  Future<List<VaultRecord>> conflicts() async => [
    for (final row in await _db.query(
      'meta',
      where: "name GLOB 'conflict/*'",
      orderBy: 'name',
    ))
      VaultRecord.fromWire(
        jsonDecode(row['value'] as String) as Map<String, dynamic>,
      ),
  ];

  Future<int> conflictCount() async => Sqflite.firstIntValue(
    await _db.rawQuery(
      "SELECT COUNT(*) FROM meta WHERE name GLOB 'conflict/*'",
    ),
  )!;

  Future<bool> hasIndex() async => (await _db.rawQuery(
    'SELECT 1 FROM records UNION ALL SELECT 1 FROM segments '
    'UNION ALL SELECT 1 FROM garbage LIMIT 1',
  )).isNotEmpty;

  Future<void> clear() async {
    await _db.transaction((txn) async {
      for (final table in ['meta', 'records', 'segments', 'garbage']) {
        await txn.delete(table);
      }
    });
    _lastVersion = 0;
    _lastSeq = 0;
    await _load();
  }

  Future<String?> getMeta(String name) async {
    final rows = await _db.query('meta', where: 'name = ?', whereArgs: [name]);
    return rows.firstOrNull?['value'] as String?;
  }

  Future<void> setMeta(String name, String? value) => value == null
      ? _db.delete('meta', where: 'name = ?', whereArgs: [name])
      : _db.insert('meta', {
          'name': name,
          'value': value,
        }, conflictAlgorithm: ConflictAlgorithm.replace);

  Future<T> read<T>(Future<T> Function(VaultReader reader) action) =>
      _db.readTransaction((txn) => action(VaultReader._(txn)));

  /// Runs [action] as one change: either all of it is kept, or none.
  Future<T> write<T>(Future<T> Function(VaultWriter writer) action) =>
      _db.transaction((txn) => action(VaultWriter._(txn, this)));

  int _nextVersion() {
    final now = DateTime.now().microsecondsSinceEpoch;
    return _lastVersion = max(now, _lastVersion + 1);
  }

  /// Entries keep their real time when that is still later than all others, so dates in the app stay
  /// right after restoring onto a new phone.
  int _nextSeq(int version) => _lastSeq = max(version, _lastSeq + 1);

  Future<List<VaultRecord>> dirtyRecords() =>
      read((reader) => reader._query('dirty = 1', const [], order: 'version'));

  Future<int> dirtyCount() async => Sqflite.firstIntValue(
    await _db.rawQuery('SELECT COUNT(*) FROM records WHERE dirty = 1'),
  )!;

  /// Files whose content is still only on this phone.
  Future<List<VaultRecord>> localFiles() async {
    final files = await read(
      (reader) => reader._query(
        'kind = ? AND deleted = 0 AND data LIKE ?',
        const [RecordKind.file, '%local-%'],
        order: 'version',
      ),
    );
    return [
      for (final file in files)
        if (StoredPart.values.any(
          (part) =>
              VaultServer.storedParts(file, part).refs.any(LocalStore.isLocal),
        ))
          file,
    ];
  }

  Future<List<VaultRecord>> allRecords() =>
      read((reader) => reader._query('1 = 1', const [], order: 'version'));

  Future<Set<String>> segmentRefs({bool readableOnly = false}) async {
    final rows = await _db.query(
      'segments',
      where: readableOnly ? 'readable = 1' : null,
    );
    return {for (final row in rows) row['ref'] as String};
  }

  /// Objects that nothing has needed for at least [age].
  Future<List<String>> garbage({Duration age = Duration.zero}) async => [
    for (final row in await _db.query(
      'garbage',
      where: 'time <= ?',
      whereArgs: [DateTime.now().subtract(age).millisecondsSinceEpoch],
    ))
      row['ref'] as String,
  ];

  Future<void> forgetGarbage(List<String> refs) => _deleteRefs('garbage', refs);

  Future<void> forgetSegments(Iterable<String> refs) =>
      _deleteRefs('segments', refs);

  Future<void> _deleteRefs(String table, Iterable<String> refs) async {
    final batch = _db.batch();
    for (final ref in refs) {
      batch.delete(table, where: 'ref = ?', whereArgs: [ref]);
    }
    await batch.commit(noResult: true);
  }
}

class VaultReader {
  final DatabaseExecutor _db;

  VaultReader._(this._db);

  Future<List<VaultRecord>> _query(
    String where,
    List<Object?> args, {
    String? order,
    int? limit,
  }) async {
    final rows = await _db.query(
      'records',
      where: where,
      whereArgs: args,
      orderBy: order,
      limit: limit,
    );
    return rows.map(_fromRow).toList();
  }

  static VaultRecord _fromRow(Map<String, Object?> row) => VaultRecord(
    kind: row['kind'] as String,
    key: row['id'] as String,
    collectionID: row['cid'] as int?,
    fileID: row['fid'] as int?,
    version: row['version'] as int,
    device: row['device'] as String,
    seq: row['seq'] as int,
    isDeleted: row['deleted'] == 1,
    data: jsonDecode(row['data'] as String) as Map<String, dynamic>,
  );

  Future<VaultRecord?> get(String kind, Object key) async =>
      (await _query('kind = ? AND id = ?', [kind, '$key'])).firstOrNull;

  Future<List<VaultRecord>> since(String kind, int seq, {int? limit}) =>
      _query('kind = ? AND seq > ?', [kind, seq], order: 'seq', limit: limit);

  Future<List<VaultRecord>> live(String kind) =>
      _query('kind = ? AND deleted = 0', [kind], order: 'seq');

  Future<List<VaultRecord>> membershipsSince(
    int collectionID,
    int seq, {
    int? limit,
  }) => _query(
    'kind = ? AND cid = ? AND seq > ?',
    [RecordKind.membership, collectionID, seq],
    order: 'seq',
    limit: limit,
  );

  Future<List<VaultRecord>> liveMembershipsOf(int fileID) => _query(
    'kind = ? AND fid = ? AND deleted = 0',
    [RecordKind.membership, fileID],
  );

  Future<List<VaultRecord>> liveMembershipsIn(int collectionID) => _query(
    'kind = ? AND cid = ? AND deleted = 0',
    [RecordKind.membership, collectionID],
  );
}

class VaultWriter extends VaultReader {
  final VaultDatabase _vault;

  VaultWriter._(Transaction super.txn, this._vault) : super._();

  /// Saves a change made on this phone, which then still has to reach the cloud.
  Future<VaultRecord> put(
    String kind,
    Object key,
    Map<String, dynamic> data, {
    int? collectionID,
    int? fileID,
    bool isDeleted = false,
  }) async {
    final version = _vault._nextVersion();
    final record = VaultRecord(
      kind: kind,
      key: '$key',
      collectionID: collectionID,
      fileID: fileID,
      version: version,
      device: _vault._device,
      seq: _vault._nextSeq(version),
      isDeleted: isDeleted,
      data: data,
    );
    final batch = _db.batch();
    _store(batch, record, isDirty: true);
    _touchDependents(batch, record);
    await batch.commit(noResult: true);
    return record;
  }

  /// Merges entries that came from the cloud. Returns whether any of them were news.
  Future<bool> merge(List<VaultRecord> incoming) async {
    final known = await _versionsOf(incoming);
    final sorted = [...incoming]
      ..sort((a, b) => a.version.compareTo(b.version));
    // One batch, as a new phone merges every entry of the vault at once.
    final batch = _db.batch();
    var changed = false;
    for (final record in sorted) {
      final key = (record.kind, record.key);
      final current = known[key];
      if (current != null &&
          !record.isNewerThan(current.version, current.device)) {
        continue;
      }
      if (current != null && current.dirty) {
        final pending = (await get(record.kind, record.key))!;
        if (pending.isDeleted != record.isDeleted ||
            jsonEncode(pending.data) != jsonEncode(record.data)) {
          batch.insert('meta', {
            'name': _conflictName(pending),
            'value': jsonEncode(pending.toWire()),
          }, conflictAlgorithm: ConflictAlgorithm.abort);
        }
      }
      changed = true;
      known[key] = (
        version: record.version,
        device: record.device,
        dirty: false,
      );
      _vault._lastVersion = max(_vault._lastVersion, record.version);
      final stored = VaultRecord(
        kind: record.kind,
        key: record.key,
        collectionID: record.collectionID,
        fileID: record.fileID,
        version: record.version,
        device: record.device,
        seq: _vault._nextSeq(record.version),
        isDeleted: record.isDeleted,
        data: record.data,
      );
      _store(batch, stored, isDirty: false);
      _touchDependents(batch, stored);
    }
    await batch.commit(noResult: true);
    return changed;
  }

  Future<Map<(String, String), ({int version, String device, bool dirty})>>
  _versionsOf(List<VaultRecord> records) async {
    final keys = <String, List<String>>{};
    for (final record in records) {
      (keys[record.kind] ??= []).add(record.key);
    }
    final versions =
        <(String, String), ({int version, String device, bool dirty})>{};
    for (final MapEntry(key: kind, value: ids) in keys.entries) {
      // SQLite allows 999 values in one query on older phones.
      for (var i = 0; i < ids.length; i += 500) {
        final some = ids.sublist(i, min(i + 500, ids.length));
        final rows = await _db.query(
          'records',
          columns: ['id', 'version', 'device', 'dirty'],
          where:
              'kind = ? AND id IN (${List.filled(some.length, '?').join(',')})',
          whereArgs: [kind, ...some],
        );
        for (final row in rows) {
          versions[(kind, row['id'] as String)] = (
            version: row['version'] as int,
            device: row['device'] as String,
            dirty: row['dirty'] == 1,
          );
        }
      }
    }
    return versions;
  }

  static String _conflictName(VaultRecord r) =>
      'conflict/${r.version}/${r.kind}/${r.key}';

  Future<void> resolveConflict(
    VaultRecord pending,
    VaultRecord expected, {
    required bool useLocal,
  }) async {
    final current = await get(pending.kind, pending.key);
    if (current == null ||
        current.version != expected.version ||
        current.device != expected.device) {
      throw StateError('The record changed. Review it again.');
    }
    if (useLocal) {
      final versions = await _versionsOf([current]);
      if (versions[(current.kind, current.key)]!.dirty) {
        throw StateError('Back up the current edit before replacing it.');
      }
    }
    final removed = await _db.delete(
      'meta',
      where: 'name = ? AND value = ?',
      whereArgs: [_conflictName(pending), jsonEncode(pending.toWire())],
    );
    if (removed != 1) throw StateError('Conflict no longer available');
    if (useLocal) {
      if (pending.isDeleted || current.isDeleted) {
        throw StateError('Restore deleted items from Trash first');
      }
      await put(
        pending.kind,
        pending.key,
        pending.data,
        collectionID: pending.collectionID,
        fileID: pending.fileID,
      );
    }
  }

  static void _store(
    Batch batch,
    VaultRecord record, {
    required bool isDirty,
  }) => batch.insert('records', {
    'kind': record.kind,
    'id': record.key,
    'cid': record.collectionID,
    'fid': record.fileID,
    'version': record.version,
    'device': record.device,
    'seq': record.seq,
    'deleted': record.isDeleted ? 1 : 0,
    'dirty': isDirty ? 1 : 0,
    'data': jsonEncode(record.data),
  }, conflictAlgorithm: ConflictAlgorithm.replace);

  /// The app asks which collections changed, then which files in them did. So a changed file must
  /// mark its places in collections, and those must mark the collections.
  static void _touchDependents(Batch batch, VaultRecord record) {
    switch (record.kind) {
      case RecordKind.file:
        batch.rawUpdate(
          'UPDATE records SET seq = ? WHERE kind = ? AND id IN '
          '(SELECT CAST(cid AS TEXT) FROM records WHERE kind = ? AND fid = ?)',
          [
            record.seq,
            RecordKind.collection,
            RecordKind.membership,
            record.fileID,
          ],
        );
        batch.rawUpdate(
          'UPDATE records SET seq = ? WHERE kind = ? AND fid = ?',
          [record.seq, RecordKind.membership, record.fileID],
        );
      case RecordKind.membership:
        batch.rawUpdate(
          'UPDATE records SET seq = ? WHERE kind = ? AND id = ?',
          [record.seq, RecordKind.collection, '${record.collectionID}'],
        );
    }
  }

  /// Notes that [records] are now in the cloud, unless they changed again meanwhile.
  /// Makes every entry go to a cloud that has none of them yet.
  Future<void> startOver() async {
    await _db.update('records', {'dirty': 1});
    await _db.delete('segments');
    await _db.delete('meta', where: 'name = ?', whereArgs: ['cursor']);
  }

  Future<void> markUploaded(List<VaultRecord> records) async {
    final batch = _db.batch();
    for (final record in records) {
      batch.update(
        'records',
        {'dirty': 0},
        where: 'kind = ? AND id = ? AND version = ? AND device = ?',
        whereArgs: [record.kind, record.key, record.version, record.device],
      );
    }
    await batch.commit(noResult: true);
  }

  Future<void> addSegment(String ref, {bool isReadable = true}) => _db.insert(
    'segments',
    {'ref': ref, 'readable': isReadable ? 1 : 0},
    conflictAlgorithm: ConflictAlgorithm.replace,
  );

  /// Replaces merged index objects by one that holds everything.
  Future<void> replaceSegments(Set<String> old, String snapshot) async {
    for (final ref in old) {
      await _db.delete('segments', where: 'ref = ?', whereArgs: [ref]);
    }
    await addGarbage(old);
    await addSegment(snapshot);
  }

  Future<void> addGarbage(
    Iterable<String> refs, {
    bool permanent = false,
  }) async {
    for (final ref in refs) {
      await _db.insert(
        'garbage',
        {
          'ref': ref,
          // Only obsolete backup revisions need a safety window. A permanent
          // deletion is eligible as soon as the tombstone has been uploaded.
          'time': permanent ? 0 : DateTime.now().millisecondsSinceEpoch,
        },
        conflictAlgorithm: permanent
            ? ConflictAlgorithm.replace
            : ConflictAlgorithm.ignore,
      );
    }
  }
}
