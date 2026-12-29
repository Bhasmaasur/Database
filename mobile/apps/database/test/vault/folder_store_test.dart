import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:database/vault/remote_store.dart';
import 'package:database/vault/stores/folder_store.dart';

import 'fake_drive_app.dart';
import 'vault_test_util.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeDriveApp app;
  late Directory directory;

  setUp(() async {
    app = FakeDriveApp()..install();
    directory = await temporaryDirectory();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => directory.path,
        );
  });

  FolderStore store() =>
      FolderStore('content://drive/tree/1', retryDelay: Duration.zero);

  File file(String name, List<int> bytes) =>
      File(inDirectory(directory, name))..writeAsBytesSync(bytes);

  final segment = ObjectNames.segment('a');
  final blob = ObjectNames.file('b');

  test('another phone finds the same objects by name', () async {
    final a = store();
    final source = file('source', List.generate(5000, (i) => i % 251));
    final progress = <int>[];
    final ref = await a.put(
      source,
      segment,
      offset: 0,
      length: 5000,
      onProgress: (done, _) => progress.add(done),
    );
    final blobRef = await a.put(source, blob, offset: 1000, length: 2000);
    expect(progress, [2500, 5000]);

    FakeDriveApp(folder: app.folder, phone: 2).install();
    final b = store();
    final listing = await b.listIndex(null);
    expect(listing.isComplete, isTrue);
    expect(listing.objects.single.ref, ref);
    expect(listing.objects.single.name, segment);
    final target = File(inDirectory(directory, 'target'));
    await b.get(blobRef, target, offset: 500, length: 100);
    expect(
      target.readAsBytesSync(),
      source.readAsBytesSync().sublist(1500, 1600),
    );
  });

  test('picking a folder', () async {
    final picked = await FolderStore.pick();
    expect(picked!.connection.kind, StoreKind.driveFolder);
    expect(picked.connection.label, 'Database');
    await picked.store.test();
    expect(app.folder, isEmpty, reason: 'the test file is removed');

    app.isPickerCancelled = true;
    expect(await FolderStore.pick(), isNull);
    app
      ..isPickerCancelled = false
      ..canCreate = false;
    await expectLater(
      FolderStore.pick(),
      throwsA(isA<ReadOnlyFolderException>()),
    );
    app.isDrive = false;
    await expectLater(
      FolderStore.pick(),
      throwsA(isA<NotADriveFolderException>()),
    );
  });

  test('a folder that cannot be used is noticed at once', () async {
    app.rejectsWrites = true;
    await expectLater(store().test(), throwsA(isA<FolderTestException>()));
    app
      ..rejectsWrites = false
      ..folder[1] = (name: ObjectNames.key(1, 'x'), bytes: Uint8List(1));
    await expectLater(store().test(), throwsA(isA<SignInBackupException>()));
  });

  test('an unfinished list is not taken for an empty folder', () async {
    app.isLoading = true;
    await expectLater(
      store().listIndex(null),
      throwsA(isA<StoreUnreachable>()),
    );
  });

  test('tells offline, deleted and no access apart', () async {
    final source = file('source', [1, 2, 3]);
    final target = File(inDirectory(directory, 'target'));
    final other = store();
    await other.put(source, blob, offset: 0, length: 3);
    app.isOffline = true;
    await expectLater(
      store().get(blob, target),
      throwsA(isA<StoreUnreachable>()),
    );
    app.isOffline = false;
    app.folder.clear();
    await expectLater(store().get(blob, target), throwsA(isA<ObjectMissing>()));
    app.hasAccess = false;
    await expectLater(store().listIndex(null), throwsA(isA<StoreSignedOut>()));
  });

  test('deletes only its own files', () async {
    final a = store();
    final source = file('source', [1, 2, 3]);
    await a.put(source, segment, offset: 0, length: 3);
    await a.put(source, blob, offset: 0, length: 3);
    app.folder[90] = (name: 'My holiday.jpg', bytes: Uint8List(5));
    await a.delete([blob, 'gone already']);
    expect(app.names, ['folder-$segment', 'My holiday.jpg']);
    await a.deleteAll();
    expect(app.names, ['My holiday.jpg']);
    await a.signOut();
    expect(app.released, ['content://drive/tree/1']);
  });

  test(
    'cleanup waits for listing and removes duplicates of exactly one ref',
    () async {
      final a = store();
      await a.put(file('source', [1, 2, 3]), blob, offset: 0, length: 3);
      app.folder[88] = (name: 'folder-$blob', bytes: Uint8List(2));
      app.folder[89] = (name: 'unrelated.txt', bytes: Uint8List(1));
      app.isLoading = true;
      await expectLater(a.delete([blob]), throwsA(isA<StoreUnreachable>()));
      expect(app.folder, hasLength(3));
      app.isLoading = false;
      await a.delete([blob]);
      expect(app.names, ['unrelated.txt']);
    },
  );

  test('an upload can be cancelled', () async {
    final control = TransferControl();
    await expectLater(
      store().put(
        file('source', List.filled(100, 1)),
        blob,
        offset: 0,
        length: 100,
        control: control,
        onProgress: (_, _) => control.cancel(),
      ),
      throwsA(isA<TransferCancelled>()),
    );
    expect(app.folder, isEmpty);
  });
}
