import 'dart:io';
import 'dart:math';

import 'package:database/vault/remote_store.dart';
import 'package:database/vault/stores/drive_store.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_drive.dart';
import 'vault_test_util.dart';

class FakeAuthorizer extends DriveAuthorizer {
  int _next = 1;
  bool hasAccess = true;
  final forgotten = <String>[];

  FakeAuthorizer();

  @override
  Future<String> authorize({String? email, required bool isInteractive}) async {
    if (!hasAccess) throw const StoreSignedOut();
    return 'token-${_next++}';
  }

  @override
  Future<void> forget(String token) async => forgotten.add(token);
}

void main() {
  late FakeDrive drive;
  late FakeAuthorizer authorizer;
  late DriveStore store;
  late Directory directory;

  setUp(() async {
    drive = await FakeDrive.start();
    authorizer = FakeAuthorizer();
    store = DriveStore(
      authorizer: authorizer,
      dio: drive.dio(),
      retryDelay: const Duration(milliseconds: 1),
    );
    directory = await temporaryDirectory();
  });

  tearDown(() async {
    store.dispose();
    await drive.stop();
  });

  File file(String name, int size) {
    final random = Random(size);
    return File(inDirectory(directory, name))
      ..writeAsBytesSync(List.generate(size, (_) => random.nextInt(256)));
  }

  final segment = ObjectNames.segment('a');
  final blob = ObjectNames.file('b');

  test('account', () async {
    final account = await store.account();
    expect(account.id, 'drive:42');
    expect(account.label, 'me@example.com');
    expect(account.totalBytes, 16106127360);
    expect(account.usedBytes, 1000);
  });

  test('stores, lists and returns objects', () async {
    final source = file('source', 3000);
    final index = await store.put(source, segment, offset: 0, length: 3000);
    await store.put(source, blob, offset: 0, length: 3000);
    final listing = await store.listIndex(null);
    expect(listing.isComplete, isTrue);
    expect(listing.objects.map((object) => object.ref), [index]);
    expect(listing.objects.single.name, segment);
    expect(listing.objects.single.size, 3000);

    final target = File(inDirectory(directory, 'target'));
    await store.get(index, target);
    expect(target.readAsBytesSync(), source.readAsBytesSync());
    await store.get(index, target, offset: 100, length: 50);
    expect(
      target.readAsBytesSync(),
      source.readAsBytesSync().sublist(100, 150),
    );
    // One folder, made once.
    expect(
      drive.files.values.where((file) => file['name'] == 'Database').length,
      1,
    );
  });

  test('a file of several upload chunks, taken from the middle', () async {
    const size = 20 * 1024 * 1024;
    final source = file('source', size);
    final progress = <int>[];
    final ref = await store.put(
      source,
      blob,
      offset: 1000,
      length: size - 3000,
      onProgress: (done, _) => progress.add(done),
    );
    final target = File(inDirectory(directory, 'target'));
    await store.get(ref, target);
    expect(
      target.readAsBytesSync(),
      source.readAsBytesSync().sublist(1000, size - 2000),
    );
    expect(progress.last, size - 3000);
    expect(progress, orderedEquals([...progress]..sort()));
  });

  test('rejects a different upload host', () async {
    drive.uploadHost = 'unexpected.invalid';
    await expectLater(
      store.put(file('src', 50), blob, offset: 0, length: 50),
      throwsA(isA<StoreFailure>()),
    );
  });

  test('refuses shifted and unavailable ranges', () async {
    final ref = await store.put(file('src', 50), blob, offset: 0, length: 50);
    drive.wrongRange = true;
    for (final offset in [2, 100]) {
      await expectLater(
        store.get(ref, file('dst', 0), offset: offset, length: 4),
        throwsA(isA<StoreFailure>()),
      );
    }
  });

  test('goes on after the connection broke', () async {
    const size = 10 * 1024 * 1024;
    final source = file('source', size);
    drive.cutUploadAfter = 3 * 1024 * 1024;
    final ref = await store.put(source, blob, offset: 0, length: size);
    drive.cutDownloadAfter = 4 * 1024 * 1024;
    final target = File(inDirectory(directory, 'target'));
    await store.get(ref, target);
    expect(target.readAsBytesSync(), source.readAsBytesSync());
  });

  test('waits when Google is busy, and renews its access', () async {
    drive.failures.addAll([
      (status: 429, reason: 'rateLimitExceeded'),
      (status: 403, reason: 'userRateLimitExceeded'),
      (status: 503, reason: 'backendError'),
    ]);
    await store.account();
    drive.validTokens = {'token-2'};
    await store.account();
    expect(authorizer.forgotten, ['token-1']);
  });

  test('says what is wrong', () async {
    await store.account();
    drive.isFull = true;
    final source = file('source', 10);
    await expectLater(
      store.put(source, blob, offset: 0, length: 10),
      throwsA(isA<StoreFull>()),
    );
    await expectLater(
      store.get('nothing', File(inDirectory(directory, 'x'))),
      throwsA(isA<ObjectMissing>()),
    );
    authorizer.hasAccess = false;
    drive.validTokens = {};
    await expectLater(store.account(), throwsA(isA<StoreSignedOut>()));
    await drive.stop();
    authorizer.hasAccess = true;
    await expectLater(store.account(), throwsA(isA<StoreUnreachable>()));
  });

  test('a deleted folder is made again', () async {
    final source = file('source', 10);
    await store.put(source, segment, offset: 0, length: 10);
    drive.files.clear();
    await store.put(source, segment, offset: 0, length: 10);
    expect((await store.listIndex(null)).objects, hasLength(1));
  });

  test('lists long vaults page by page, and deletes', () async {
    drive.pageSize = 2;
    final source = file('source', 10);
    final refs = [
      for (var i = 0; i < 5; i++)
        await store.put(
          source,
          ObjectNames.segment('$i'),
          offset: 0,
          length: 10,
        ),
    ];
    await store.put(source, blob, offset: 0, length: 10);
    expect((await store.listIndex(null)).objects, hasLength(5));
    await store.delete([refs.first, 'gone already']);
    expect((await store.listIndex(null)).objects, hasLength(4));
    await store.deleteAll();
    expect(drive.files, isEmpty);
  });

  test('an upload can be cancelled', () async {
    final control = TransferControl();
    final result = store.put(
      file('source', 10 * 1024 * 1024),
      blob,
      offset: 0,
      length: 10 * 1024 * 1024,
      control: control,
      onProgress: (_, _) => control.cancel(),
    );
    await expectLater(result, throwsA(isA<TransferCancelled>()));
  });
}
