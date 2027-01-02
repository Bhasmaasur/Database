import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:database/services/db/vault_db.dart';
import 'package:database/services/files/sync/metadata_updater_service.dart';
import 'package:database/services/files/sync/models/file.dart';
import 'package:database/vault/remote_store.dart';
import 'package:database/vault/vault_database.dart';
import 'package:database/vault/vault_server.dart';
import 'package:database/vault/vault_sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' show openDatabase;
import 'package:vault_crypto_api/vault_crypto_api.dart';

import 'vault_test_util.dart';

/// One phone: its own index, and its own connection to the shared cloud.
class Phone {
  final VaultDatabase db;
  final VaultServer server;
  final VaultSync sync;
  final FakeStore store;

  Phone._(this.db, this.server, this.sync, this.store);

  static Future<Phone> create(
    FakeCloud cloud,
    Uint8List key, {
    bool isIncremental = true,
    StoreKind kind = StoreKind.telegram,
    Duration deleteDelay = Duration.zero,
  }) async {
    final directory = await temporaryDirectory();
    final db = VaultDatabase();
    await db.open(path: inDirectory(directory, 'vault.db'));
    addTearDown(db.close);
    final store = FakeStore(
      cloud,
      isIncremental: isIncremental,
      kind: kind,
      deleteDelay: deleteDelay,
    );
    return Phone._(
      db,
      VaultServer(db, userID: () => 7, userLabel: () => 'me', onChanged: () {}),
      VaultSync(
        db,
        store: () => store,
        indexKey: () => key,
        workDirectory: directory,
      ),
      store,
    );
  }

  Future<Map<String, dynamic>> call(
    String method,
    String path, {
    Map<String, String> query = const {},
    Map<String, dynamic> body = const {},
    int status = 200,
  }) async {
    // As it would travel, so that nothing depends on Dart objects.
    final response = await server.handle(
      method,
      path,
      query,
      jsonDecode(jsonEncode(body)) as Map<String, dynamic>,
    );
    expect(response.status, status, reason: '$path: ${response.body}');
    return jsonDecode(jsonEncode(response.body)) as Map<String, dynamic>;
  }

  Future<int> addCollection(String name, {String type = 'folder'}) async {
    final result = await call(
      'POST',
      '/collections',
      body: {
        'encryptedKey': 'k',
        'keyDecryptionNonce': 'n',
        'encryptedName': name,
        'nameDecryptionNonce': 'n',
        'type': type,
        'attributes': {'version': 0},
      },
    );
    return (result['collection'] as Map)['id'] as int;
  }

  Future<int> addFile(int collectionID, String metadata, {String? ref}) async {
    final result = await call(
      'POST',
      ref == null ? '/files/meta' : '/files',
      body: {
        'collectionID': collectionID,
        'encryptedKey': 'key of $metadata',
        'keyDecryptionNonce': 'n',
        'metadata': {'encryptedData': metadata, 'decryptionHeader': 'h'},
        if (ref != null) ...{
          'file': {
            'objectKey': '1024:$ref',
            'decryptionHeader': 'fh',
            'size': 9,
          },
          'thumbnail': {'objectKey': '', 'decryptionHeader': 'th', 'size': 3},
        },
        'pubMagicMetadata': {
          'version': 1,
          'count': 1,
          'data': 'd',
          'header': 'h',
        },
      },
    );
    return result['id'] as int;
  }

  Future<List<Map<String, dynamic>>> collections({int since = 0}) async =>
      ((await call(
                'GET',
                '/collections/v2',
                query: {'sinceTime': '$since'},
              ))['collections']
              as List)
          .cast();

  Future<List<Map<String, dynamic>>> diff(int id, {int since = 0}) async =>
      ((await call(
                'GET',
                '/collections/v2/diff',
                query: {'collectionID': '$id', 'sinceTime': '$since'},
              ))['diff']
              as List)
          .cast();

  Future<Set<int>> files(int id) async => {
    for (final file in await diff(id))
      if (file['isDeleted'] == false) file['id'] as int,
  };

  Future<List<Map<String, dynamic>>> trash({int since = 0}) async =>
      ((await call(
                'GET',
                '/trash/v2/diff',
                query: {'sinceTime': '$since'},
              ))['diff']
              as List)
          .cast();

  Future<void> trashFile(int file, int collection) => call(
    'POST',
    '/files/trash',
    body: {
      'items': [
        {'fileID': file, 'collectionID': collection},
      ],
    },
  );

  /// Everything the app could see, in a form that can be compared between phones.
  Future<String> view() async {
    final view = <String, Object?>{};
    for (final collection in await collections()) {
      final id = collection['id'] as int;
      view['$id'] = [
        collection['encryptedName'],
        collection['isDeleted'],
        {
          for (final file in await diff(id))
            '${file['id']}': file['isDeleted'] == true
                ? null
                : [file['encryptedKey'], file['pubMagicMetadata']],
        }.entries.map((e) => '${e.key}=${e.value}').toList()..sort(),
      ];
    }
    view['trash'] =
        (await trash())
            .map(
              (item) =>
                  '${(item['file'] as Map)['id']} ${item['isDeleted']} '
                  '${item['isRestored']}',
            )
            .toList()
          ..sort();
    return jsonEncode(
      (view.entries.toList()..sort((a, b) => a.key.compareTo(b.key)))
          .map((entry) => [entry.key, entry.value])
          .toList(),
    );
  }

  Future<void> exchange() async {
    await sync.pull();
    await sync.push();
  }
}

void main() {
  late FakeCloud cloud;
  late Uint8List key;

  setUpAll(useHostLibraries);

  test('Home batches preserve key ownership and requested memberships', () async {
    final db = await openDatabase(':memory:');
    addTearDown(db.close);
    await db.execute('CREATE TABLE files (uploaded_file_id INTEGER PRIMARY KEY, collection_id INTEGER)');
    await db.execute('CREATE TABLE collection_files (collection_id INTEGER, uploaded_file_id INTEGER, PRIMARY KEY(collection_id, uploaded_file_id))');
    await db.execute('INSERT INTO files VALUES (10, 1), (11, 2), (12, 3)');
    await db.execute('INSERT INTO collection_files VALUES (1, 10), (2, 10), (2, 11), (3, 12)');
    final rows = await VaultDB.homeRows(db, [1, 2, 4]);
    expect(rows.map((r) => r['membership_id']), [1, 2, 2]);
    expect(rows.map((r) => r['collection_id']), [1, 1, 2]);
    expect(rows.map((r) => r['uploaded_file_id']), [10, 10, 11]);
    expect(await VaultDB.homeRows(db, []), isEmpty);
  });

  setUp(() {
    cloud = FakeCloud();
    key = CryptoUtil.generateKey();
  });

  for (final isIncremental in [true, false]) {
    group(isIncremental ? 'like Telegram:' : 'like Drive:', () {
      Future<Phone> phone() =>
          Phone.create(cloud, key, isIncremental: isIncremental);

      test('a new phone gets everything back', () async {
        final a = await phone();
        final documents = await a.addCollection('Documents');
        final taxes = await a.addCollection('Taxes');
        final passport = await a.addFile(documents, 'passport', ref: '901');
        final note = await a.addFile(documents, 'note');
        final old = await a.addFile(taxes, 'old', ref: '902');
        await a.trashFile(old, taxes);
        await a.exchange();

        final b = await phone();
        expect((await b.sync.pull()).changed, isTrue);

        expect(await b.view(), await a.view());
        expect(await b.files(documents), {passport, note});
        expect((await b.trash()).single['isDeleted'], isFalse);
        // Dates stay as they were.
        final times = {
          for (final file in await a.diff(documents))
            file['id']: file['updationTime'],
        };
        for (final file in await b.diff(documents)) {
          expect(file['updationTime'], times[file['id']]);
        }
      });

      test('changes on two phones at once are all kept', () async {
        final a = await phone();
        final box = await a.addCollection('Box');
        final shared = await a.addFile(box, 'shared');
        await a.exchange();
        final b = await phone();
        await b.exchange();

        // Neither phone hears of the other before both have saved.
        final fromA = await a.addFile(box, 'from a');
        final fromB = await b.addFile(box, 'from b');
        await a.call(
          'POST',
          '/collections/rename',
          body: {
            'collectionID': box,
            'encryptedName': 'Renamed',
            'nameDecryptionNonce': 'n',
          },
        );
        await b.trashFile(shared, box);
        await Future.wait([a.sync.push(), b.sync.push()]);
        await a.exchange();
        await b.exchange();

        expect(await a.view(), await b.view());
        expect(await a.files(box), {fromA, fromB});
        expect((await b.collections()).single['encryptedName'], 'Renamed');
      });

      test('the last change of the same thing wins on both phones', () async {
        final a = await phone();
        final box = await a.addCollection('Box');
        await a.exchange();
        final b = await phone();
        await b.exchange();
        for (final (phone, name) in [(b, 'first'), (a, 'second')]) {
          await phone.call(
            'POST',
            '/collections/rename',
            body: {
              'collectionID': box,
              'encryptedName': name,
              'nameDecryptionNonce': 'n',
            },
          );
          await Future<void>.delayed(const Duration(milliseconds: 2));
        }
        await a.exchange();
        await b.exchange();
        await a.exchange();
        expect((await a.collections()).single['encryptedName'], 'second');
        expect((await b.collections()).single['encryptedName'], 'second');
        final pending = (await b.db.conflicts()).single;
        expect(pending.data['encryptedName'], 'first');
        final current = await b.db.read(
          (r) => r.get(pending.kind, pending.key),
        );
        await b.db.write((w) => w.startOver());
        await expectLater(
          b.db.write(
            (w) => w.resolveConflict(pending, current!, useLocal: true),
          ),
          throwsStateError,
        );
        expect(await b.db.conflictCount(), 1);
        expect((await b.collections()).single['encryptedName'], 'second');
        await b.db.write((w) => w.markUploaded([current!]));
        await b.db.write(
          (w) => w.resolveConflict(pending, current!, useLocal: true),
        );
        expect(await b.db.conflictCount(), 0);
        expect((await b.collections()).single['encryptedName'], 'first');
      });

      test('index files are merged, and phones that slept catch up', () async {
        final a = await phone();
        final sleeper = await phone();
        final box = await a.addCollection('Box');
        await a.exchange();
        await sleeper.exchange();
        for (var i = 0; i < 40; i++) {
          await a.addFile(box, 'note $i');
          await a.exchange();
        }
        expect(cloud.names(ObjectNames.isSegment).length, lessThan(13));

        await sleeper.addFile(box, 'written while asleep');
        await sleeper.exchange();
        await a.exchange();
        expect(await sleeper.view(), await a.view());
        expect((await sleeper.files(box)).length, 41);
        final fresh = await phone();
        await fresh.exchange();
        expect(await fresh.view(), await a.view());
      });

      test('nothing is lost while offline', () async {
        final a = await phone();
        final box = await a.addCollection('Box');
        cloud.isOffline = true;
        final note = await a.addFile(box, 'note');
        await expectLater(a.sync.push(), throwsA(isA<StoreUnreachable>()));
        expect(await a.db.dirtyCount(), greaterThan(0));
        expect(await a.files(box), {note});
        cloud.isOffline = false;
        await a.exchange();
        expect(await a.db.dirtyCount(), 0);
        final b = await phone();
        await b.exchange();
        expect(await b.files(box), {note});
      });
    });
  }

  test('deleting for good removes the file from the cloud', () async {
    final a = await Phone.create(cloud, key);
    final source = File(inDirectory(await temporaryDirectory(), 'f'));
    await source.writeAsBytes(List.filled(9, 1));
    final ref = await a.store.put(source, 'db1-b-1.bin', offset: 0, length: 9);
    final box = await a.addCollection('Box');
    final file = await a.addFile(box, 'secret', ref: ref);
    await a.exchange();

    await a.trashFile(file, box);
    await a.exchange();
    expect(cloud.objects, contains(ref), reason: 'still in the trash');
    final (item) = (await a.trash()).single;
    expect(
      (item['deleteBy'] as int) - (item['createdAt'] as int),
      VaultServer.trashDuration.inMicroseconds,
    );

    await a.call(
      'POST',
      '/trash/delete',
      body: {
        'fileIDs': [file],
      },
    );
    await a.exchange();
    expect(cloud.objects, isNot(contains(ref)));
    expect((await a.trash()).single['isDeleted'], isTrue);
    final b = await Phone.create(cloud, key);
    await b.exchange();
    expect(await b.files(box), isEmpty);
    expect(await b.view(), await a.view());
  });

  for (final kind in [StoreKind.googleDrive, StoreKind.driveFolder]) {
    test(
      'Drive deletion keeps trash recoverable, then retries after interruption ($kind)',
      () async {
        final a = await Phone.create(
          cloud,
          key,
          kind: kind,
          deleteDelay: kind == StoreKind.driveFolder
              ? const Duration(days: 3)
              : Duration.zero,
        );
        final source = File(
          inDirectory(await temporaryDirectory(), 'document'),
        );
        await source.writeAsBytes(List.filled(9, 1));
        final ref = await a.store.put(
          source,
          ObjectNames.file('one'),
          offset: 0,
          length: 9,
        );
        final keep = await a.store.put(
          source,
          ObjectNames.file('two'),
          offset: 0,
          length: 9,
        );
        final folder = await a.addCollection('Home');
        final id = await a.addFile(folder, 'gone', ref: ref);
        await a.addFile(folder, 'still here', ref: keep);
        await a.exchange();
        await a.trashFile(id, folder);
        await a.exchange();
        expect(cloud.objects, contains(ref));
        await a.call(
          'POST',
          '/trash/delete',
          body: {
            'fileIDs': [id],
          },
        );
        cloud.uploadsUntilOffline = 1;
        await expectLater(a.sync.push(), throwsA(isA<StoreUnreachable>()));
        expect(await a.db.garbage(), contains(ref));
        expect(cloud.objects, contains(ref));
        cloud.isOffline = false;
        cloud.uploadsUntilOffline = null;
        await a.exchange();
        expect(cloud.objects, isNot(contains(ref)));
        expect(cloud.objects, contains(keep));
        expect(await a.db.garbage(), isNot(contains(ref)));
      },
    );
  }

  test('replaced index files stay while uploads may be waiting', () async {
    final a = await Phone.create(
      cloud,
      key,
      isIncremental: false,
      deleteDelay: const Duration(days: 3),
    );
    final box = await a.addCollection('Box');
    for (var i = 0; i < 30; i++) {
      await a.addFile(box, 'note $i');
      await a.exchange();
    }
    // Every change is in the cloud twice: on its own, and merged.
    expect(cloud.names(ObjectNames.isSegment).length, greaterThanOrEqualTo(31));
    expect(await a.db.garbage(), isNotEmpty);
    final uploads = a.store.uploads;
    for (var i = 0; i < 5; i++) {
      await a.exchange();
    }
    expect(a.store.uploads, uploads, reason: 'nothing changed');
    final b = await Phone.create(cloud, key, isIncremental: false);
    await b.exchange();
    expect(await b.view(), await a.view());
    await b.addFile(box, 'from b');
    await b.exchange();
    await a.exchange();
    expect(await a.view(), await b.view());
  });

  test('keeps working after an update from the first version', () async {
    final directory = await temporaryDirectory();
    final path = inDirectory(directory, 'old.db');
    final old = await openDatabase(
      path,
      version: 1,
      onCreate: (db, _) async {
        await db.execute(
          'CREATE TABLE meta (name TEXT PRIMARY KEY, value TEXT)',
        );
        await db.execute('''
          CREATE TABLE records (kind TEXT NOT NULL, id TEXT NOT NULL,
            cid INTEGER, fid INTEGER, version INTEGER NOT NULL,
            device TEXT NOT NULL, seq INTEGER NOT NULL,
            deleted INTEGER NOT NULL, dirty INTEGER NOT NULL,
            data TEXT NOT NULL, PRIMARY KEY (kind, id))''');
        await db.execute('CREATE TABLE garbage (ref TEXT PRIMARY KEY)');
        await db.insert('garbage', {'ref': '12'});
      },
    );
    await old.close();
    final db = VaultDatabase();
    await db.open(path: path);
    addTearDown(db.close);
    expect(await db.garbage(age: const Duration(days: 3)), ['12']);
    await db.write((writer) => writer.addGarbage(['13']));
    expect(await db.garbage(age: const Duration(days: 3)), ['12']);
    expect(await db.garbage(), ['12', '13']);
  });

  test('trash can be restored and emptied', () async {
    final a = await Phone.create(cloud, key);
    final box = await a.addCollection('Box');
    final other = await a.addCollection('Other');
    final kept = await a.addFile(box, 'kept');
    final gone = await a.addFile(box, 'gone');
    await a.call(
      'POST',
      '/collections/add-files',
      body: {
        'collectionID': other,
        'files': [
          {'id': kept, 'encryptedKey': 'ek', 'keyDecryptionNonce': 'n'},
        ],
      },
    );
    await a.trashFile(kept, box);
    await a.trashFile(gone, box);
    expect(await a.files(box), isEmpty);
    expect(await a.files(other), isEmpty, reason: 'trashed everywhere');

    await a.call(
      'POST',
      '/collections/restore-files',
      body: {
        'collectionID': other,
        'files': [
          {'id': kept, 'encryptedKey': 'new', 'keyDecryptionNonce': 'n'},
        ],
      },
    );
    expect(await a.files(other), {kept});
    expect((await a.diff(other)).single['encryptedKey'], 'new');

    final until = (await a.trash())
        .map((item) => item['updatedAt'] as int)
        .reduce((x, y) => x > y ? x : y);
    await a.call('POST', '/trash/empty', body: {'lastUpdatedAt': until});
    final states = {
      for (final item in await a.trash())
        (item['file'] as Map)['id']: item['isDeleted'],
    };
    expect(states, {kept: false, gone: true});
    expect(await a.files(other), {kept});
  });

  test(
    'archive and restore keep the content, memberships and private fields across devices',
    () async {
      final a = await Phone.create(cloud, key);
      final box = await a.addCollection('Box');
      final other = await a.addCollection('Important');
      final id = await a.addFile(box, 'original', ref: 'original');
      await a.call(
        'POST',
        '/collections/add-files',
        body: {
          'collectionID': other,
          'files': [
            {'id': id, 'encryptedKey': 'ek', 'keyDecryptionNonce': 'n'},
          ],
        },
      );
      final original = (await a.diff(box)).single;
      final fileKey = CryptoUtil.generateKey();
      final file = DatabaseFile()
        ..uploadedFileID = id
        ..mMdEncodedJson = '{"extra":"preserve"}';
      Future<void> update(Phone phone, bool archived) async {
        final request = await MetadataUpdaterService.archiveUpdate(
          file,
          fileKey,
          archived: archived,
        );
        expect(jsonEncode(request), isNot(contains('preserve')));
        expect(file.isArchived, isNot(archived));
        await phone.call(
          'PUT',
          '/files/magic-metadata',
          body: {
            'metadataList': [request],
          },
        );
        await phone.exchange();
      }

      Future<void> check(Phone phone, bool archived, int version) async {
        await phone.sync.pull();
        final entry = (await phone.diff(box)).single;
        final md = entry['magicMetadata'] as Map;
        expect(md['version'], version);
        expect((await phone.diff(other)).single['magicMetadata'], md);
        for (final field in [
          'id',
          'file',
          'metadata',
          'pubMagicMetadata',
          'encryptedKey',
        ]) {
          expect(entry[field], original[field]);
        }
        expect(await phone.trash(), isEmpty);
        final plain = await CryptoUtil.decryptData(
          CryptoUtil.base642bin(md['data'] as String),
          fileKey,
          CryptoUtil.base642bin(md['header'] as String),
        );
        file
          ..mMdEncodedJson = utf8.decode(plain)
          ..mMdVersion = version;
        expect(
          jsonDecode(file.mMdEncodedJson!),
          containsPair('extra', 'preserve'),
        );
        expect(file.isArchived, archived);
      }

      await update(a, true);
      final b = await Phone.create(cloud, key);
      await check(b, true, 1);
      await update(b, false);
      await check(a, false, 2);
    },
  );

  test(
    'a missing or stale archive target leaves the entire batch untouched',
    () async {
      final a = await Phone.create(cloud, key);
      final box = await a.addCollection('Box');
      final first = await a.addFile(box, 'first');
      final second = await a.addFile(box, 'second');
      Map<String, dynamic> change(int id, int version) => {
        'id': id,
        'magicMetadata': {
          'version': version,
          'count': 1,
          'data': 'sealed',
          'header': 'h',
        },
      };
      for (final (id, version, status) in [
        (-1, 0, 404),
        (second, 1, 409),
        (first, 0, 409),
        (second, 0, 200),
      ]) {
        await a.call(
          'PUT',
          '/files/magic-metadata',
          body: {
            'metadataList': [change(first, 0), change(id, version)],
          },
          status: status,
        );
        final changed = (await a.diff(
          box,
        )).where((entry) => entry.containsKey('magicMetadata'));
        expect(changed, hasLength(status == 200 ? 2 : 0));
      }
    },
  );

  test(
    'folder archive survives sync without changing its files or parent',
    () async {
      final a = await Phone.create(cloud, key);
      final box = await a.addCollection('Documents');
      final file = await a.addFile(box, 'photo');
      await a.call(
        'PUT',
        '/collections/public-magic-metadata',
        body: {
          'id': box,
          'magicMetadata': {
            'version': 0,
            'count': 1,
            'data': 'parent',
            'header': 'h',
          },
        },
      );
      Future<void> write(
        Phone phone,
        int version,
        String data, {
        int status = 200,
      }) => phone.call(
        'PUT',
        '/collections/magic-metadata',
        status: status,
        body: {
          'metadataList': [
            {
              'id': box,
              'magicMetadata': {
                'version': version,
                'count': 1,
                'data': data,
                'header': 'h',
              },
            },
          ],
        },
      );
      await write(a, 0, 'archived');
      await write(a, 0, 'stale', status: 409);
      await a.exchange();
      final b = await Phone.create(cloud, key);
      await b.sync.pull();
      expect(
        (await b.collections()).single['magicMetadata'],
        containsPair('data', 'archived'),
      );
      expect(await b.files(box), {file});
      await write(b, 1, 'restored');
      await b.exchange();
      await a.sync.pull();
      final restored = (await a.collections()).single;
      expect(restored['magicMetadata'], containsPair('data', 'restored'));
      expect(restored['pubMagicMetadata'], containsPair('data', 'parent'));
      expect(await a.files(box), {file});
      expect(await a.trash(), isEmpty);
    },
  );

  test('a changed file shows up in the next partial sync', () async {
    final a = await Phone.create(cloud, key);
    final box = await a.addCollection('Box');
    final quiet = await a.addCollection('Quiet');
    final file = await a.addFile(box, 'file');
    final since = (await a.collections())
        .map((collection) => collection['updationTime'] as int)
        .reduce((x, y) => x > y ? x : y);
    final fileSince = (await a.diff(box)).single['updationTime'] as int;
    expect(await a.collections(since: since), isEmpty);

    await a.call(
      'PUT',
      '/files/public-magic-metadata',
      body: {
        'metadataList': [
          {
            'id': file,
            'magicMetadata': {
              'version': 1,
              'count': 1,
              'data': 'renamed',
              'header': 'h',
            },
          },
        ],
      },
    );
    final changed = await a.collections(since: since);
    expect(changed.map((collection) => collection['id']), [box]);
    expect(changed.map((collection) => collection['id']), isNot([quiet]));
    final item = (await a.diff(box, since: fileSince)).single;
    expect(item['pubMagicMetadata'], containsPair('data', 'renamed'));
    expect(item['pubMagicMetadata'], containsPair('version', 2));
  });

  test('collections: moving, removing and deleting', () async {
    final a = await Phone.create(cloud, key);
    final from = await a.addCollection('From');
    final to = await a.addCollection('To');
    final file = await a.addFile(from, 'file');
    final keys = {'id': file, 'encryptedKey': 'ek', 'keyDecryptionNonce': 'n'};
    await a.call(
      'POST',
      '/collections/v3/remove-files',
      body: {
        'collectionID': from,
        'fileIDs': [file],
      },
      status: 400,
    );
    await a.call(
      'DELETE',
      '/collections/v3/$from',
      query: {'keepFiles': 'True'},
      status: 409,
    );
    await a.call(
      'POST',
      '/collections/move-files',
      body: {
        'fromCollectionID': from,
        'toCollectionID': to,
        'files': [keys],
      },
    );
    expect(await a.files(from), isEmpty);
    expect(await a.files(to), {file});
    await a.call(
      'DELETE',
      '/collections/v3/$from',
      query: {'keepFiles': 'True'},
    );
    await a.call(
      'DELETE',
      '/collections/v3/$to',
      query: {'keepFiles': 'False'},
    );
    expect(
      (await a.collections()).map((collection) => collection['isDeleted']),
      everyElement(isTrue),
    );
    final item = (await a.trash()).single;
    expect((item['file'] as Map)['id'], file);
    expect(item['isDeleted'], isFalse);
  });

  test('where a folder is reaches the other phone', () async {
    final cloud = FakeCloud();
    final key = CryptoUtil.generateKey();
    final one = await Phone.create(cloud, key);
    final two = await Phone.create(cloud, key);
    final id = await one.addCollection('Bills');
    for (final place in ['in Documents', 'at the top']) {
      await one.call(
        'PUT',
        '/collections/public-magic-metadata',
        body: {
          'id': id,
          'magicMetadata': {
            'version': 1,
            'count': 1,
            'data': place,
            'header': 'h',
          },
        },
      );
      await one.sync.push();
      await two.sync.pull();
      final result = await two.call(
        'GET',
        '/collections/v2',
        query: {'sinceTime': '0'},
      );
      final folder = (result['collections'] as List).single as Map;
      expect(folder['encryptedName'], 'Bills');
      expect((folder['pubMagicMetadata'] as Map)['data'], place);
    }
    await one.call(
      'PUT',
      '/collections/public-magic-metadata',
      body: {'id': 5, 'magicMetadata': <String, dynamic>{}},
      status: 404,
    );
  });

  test('there is only one favorites collection', () async {
    final a = await Phone.create(cloud, key);
    final first = await a.addCollection('Important', type: 'favorites');
    expect(await a.addCollection('Important', type: 'favorites'), first);
  });

  test('the cloud sees no names, and other keys open nothing', () async {
    final a = await Phone.create(cloud, key);
    await a.addCollection('VERY-SECRET-NAME');
    await a.exchange();
    for (final object in cloud.objects.values) {
      expect(latin1.decode(object.bytes), isNot(contains('SECRET')));
      expect(object.name, isNot(contains('SECRET')));
    }
    final stranger = await Phone.create(cloud, CryptoUtil.generateKey());
    await expectLater(stranger.sync.pull(), throwsA(isA<StoreFailure>()));
    expect(await stranger.collections(), isEmpty);
  });

  test('an unreadable index is retried without advancing the cursor', () async {
    final a = await Phone.create(cloud, key);
    await a.addCollection('Recovered');
    await a.exchange();
    final b = await Phone.create(cloud, key);
    final bytes = cloud.objects.values.single.bytes;
    bytes.last ^= 1;
    await expectLater(b.sync.pull(), throwsA(isA<StoreFailure>()));
    expect(await b.db.getMeta('cursor'), isNull);
    expect(await b.db.segmentRefs(), isEmpty);
    bytes.last ^= 1;
    expect((await b.sync.pull()).changed, isTrue);
    expect((await b.collections()).single['encryptedName'], 'Recovered');
  });

  test(
    'key rotation is bound to the unlocked vault and its revision',
    () async {
      final a = await Phone.create(cloud, key);
      const legacy = VaultKeyRecord(
        revision: 1,
        userID: 7,
        keyAttributes: {'encryptedKey': 'old'},
        indexKey: 'wrapped',
        indexKeyNonce: 'nonce',
      );
      expect(
        () =>
            legacy.withKeyAttributes({'password': 'secret'}).authenticated(key),
        throwsFormatException,
      );
      legacy.verify(key, allowLegacy: true);
      expect(() => legacy.verify(key), throwsA(isA<StoreFailure>()));
      final next = legacy
          .withKeyAttributes({'encryptedKey': 'new'})
          .authenticated(key);
      final decoded = VaultKeyRecord.fromMap(next.toMap());
      decoded.verify(key);
      expect(
        () => decoded.verify(CryptoUtil.generateKey()),
        throwsA(isA<StoreFailure>()),
      );
      final tampered = VaultKeyRecord.fromMap({...next.toMap(), 'revision': 3});
      await a.sync.uploadKeys(tampered);
      await expectLater(
        a.sync.pull(current: legacy),
        throwsA(isA<StoreFailure>()),
      );
      expect(await a.db.getMeta('cursor'), isNull);
      cloud.objects.clear();
      await a.sync.uploadKeys(next);
      expect((await a.sync.pull(current: legacy)).keys?.revision, 2);
    },
  );

  test('large vaults stay quick', () async {
    final a = await Phone.create(cloud, key);
    final box = await a.addCollection('Box');
    final setup = Stopwatch()..start();
    for (var i = 0; i < 3000; i++) {
      await a.addFile(box, 'file $i');
    }
    // ignore: avoid_print
    print('adding: ${setup.elapsed}');
    await a.exchange();
    final b = await Phone.create(cloud, key);
    final watch = Stopwatch()..start();
    await b.sync.pull();
    // ignore: avoid_print
    print('restoring: ${watch.elapsed}');
    expect(watch.elapsed, lessThan(const Duration(seconds: 20)));
    final first = await b.call(
      'GET',
      '/collections/v2/diff',
      query: {'collectionID': '$box', 'sinceTime': '0'},
    );
    expect(first['hasMore'], isTrue);
    expect(first['diff'], hasLength(2500));
    final last = (first['diff'] as List).last as Map;
    expect(
      await b.diff(box, since: last['updationTime'] as int),
      hasLength(500),
    );
  }, timeout: const Timeout(Duration(minutes: 4)));
}
