import 'dart:io';
import 'dart:math';

import 'package:database/vault/remote_store.dart';
import 'package:database/vault/stores/local_store.dart';
import 'package:database/vault/vault.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault_crypto_api/vault_crypto_api.dart';

import 'vault_test_util.dart';

const _local = VaultConnection(
  kind: StoreKind.local,
  accountID: LocalStore.accountID,
  label: 'This phone',
  credentials: {},
);

const _cloud = VaultConnection(
  kind: StoreKind.telegram,
  accountID: 'fake:1',
  label: '+15555550100',
  credentials: {},
);

void main() {
  late Directory directory;
  late FakeCloud cloud;
  final vault = Vault.instance;

  setUpAll(() async {
    await useHostLibraries();
    mockSecureStorage();
  });

  Future<void> open() => vault.init(
    createStore: (connection, _) async =>
        connection.kind == StoreKind.local ? LocalStore() : FakeStore(cloud),
    workDirectory: directory,
    databasePath: inDirectory(directory, 'vault.db'),
  );

  setUp(() async {
    secureStorage.clear();
    cloud = FakeCloud();
    directory = await temporaryDirectory();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => directory.path,
        );
    await open();
    await vault.connect(_local, LocalStore());
    await vault.create({'encryptedKey': 'made up'}, CryptoUtil.generateKey());
  });

  tearDown(vault.close);

  final contents = [
    for (var i = 0; i < 4; i++)
      List.generate(3000 + i, (j) => Random(i * j).nextInt(256)),
  ];

  Future<Map<String, dynamic>> call(
    String path,
    Map<String, dynamic> body,
  ) async {
    final response = await vault.server.handle('POST', path, const {}, body);
    expect(response.status, 200, reason: '${response.body}');
    return response.body as Map<String, dynamic>;
  }

  Future<(int, List<int>)> addFiles() async {
    final collection = await call('/collections', {
      'encryptedKey': 'k',
      'keyDecryptionNonce': 'n',
      'encryptedName': 'Box',
      'nameDecryptionNonce': 'n',
      'type': 'folder',
      'attributes': {'version': 0},
    });
    final id = (collection['collection'] as Map)['id'] as int;
    final files = <int>[];
    for (final content in contents) {
      final source = File(inDirectory(directory, 'source'))
        ..writeAsBytesSync(content);
      final file = await call('/files', {
        'collectionID': id,
        'encryptedKey': 'key',
        'keyDecryptionNonce': 'n',
        'metadata': {'encryptedData': 'm', 'decryptionHeader': 'h'},
        'file': {
          'objectKey': await vault.putFile(source),
          'decryptionHeader': 'fh',
          'size': content.length,
        },
        'thumbnail': {'objectKey': '', 'decryptionHeader': 'th', 'size': 1},
      });
      files.add(file['id'] as int);
    }
    return (id, files);
  }

  List<File> onPhone() =>
      Directory(inDirectory(directory, 'vault_files')).existsSync()
      ? Directory(
          inDirectory(directory, 'vault_files'),
        ).listSync().whereType<File>().toList()
      : [];

  Future<void> expectReadable(List<int> files) async {
    for (final (index, file) in files.indexed) {
      final target = File(inDirectory(directory, 'target'));
      await vault.getFile(file, target);
      expect(target.readAsBytesSync(), contents[index]);
      await vault.getFile(file, target, offset: 1000, length: 500);
      expect(target.readAsBytesSync(), contents[index].sublist(1000, 1500));
    }
  }

  test('creation cannot overwrite a populated phone', () async {
    await addFiles();
    await expectLater(
      vault.create({'encryptedKey': 'other'}, CryptoUtil.generateKey()),
      throwsA(isA<VaultExistsException>()),
    );
    expect(onPhone(), hasLength(contents.length));
  });

  test('keeps everything on the phone', () async {
    final (_, files) = await addFiles();
    await vault.syncNow();
    expect(vault.status.value.state, BackupState.phoneOnly);
    expect(vault.status.value.pending, 0);
    expect(onPhone(), hasLength(4));
    await expectLater(vault.disconnect(), throwsStateError);
    await expectReadable(files);
    await vault.close();
    await open();
    expect(vault.isUnlocked, isTrue);
    expect(vault.isPhoneOnly, isTrue);
    await expectReadable(files);
    expect(cloud.objects, isEmpty);
  });

  test('deleted files leave the phone', () async {
    final (collection, files) = await addFiles();
    await call('/files/trash', {
      'items': [
        {'fileID': files.first, 'collectionID': collection},
      ],
    });
    await vault.syncNow();
    expect(onPhone(), hasLength(4));
    await call('/trash/delete', {
      'fileIDs': [files.first],
    });
    await vault.syncNow();
    expect(onPhone(), hasLength(3));
  });

  test('moves to a cloud, also when the connection breaks', () async {
    final (_, files) = await addFiles();
    await vault.prepareBackup(_cloud, FakeStore(cloud));
    expect(vault.isPhoneOnly, isTrue);

    // The keys and one file get through.
    cloud.uploadsUntilOffline = 2;
    await vault.changeKeys({'encryptedKey': 'real'});
    expect(vault.isPhoneOnly, isFalse);
    await vault.syncNow();
    expect(vault.status.value.state, BackupState.offline);
    expect(vault.status.value.pending, greaterThan(0));
    await expectLater(
      vault.flush(),
      completion(greaterThan(0)),
      reason: 'logging out must be refused',
    );

    await expectLater(vault.disconnect(), throwsStateError);
    expect(vault.isUnlocked, isTrue);
    // Closed and opened again in the middle of it
    await vault.close();
    cloud
      ..isOffline = false
      ..uploadsUntilOffline = null;
    await open();
    expect(vault.connection!.kind, StoreKind.telegram);
    await expectReadable(files);
    expect(onPhone(), isNotEmpty);
    expect(await vault.syncNow(), isTrue);
    expect(vault.status.value.pending, 0);
    await expectReadable(files);
    expect(onPhone(), isEmpty);
    expect(
      cloud.names((name) => !ObjectNames.isIndex(name)),
      hasLength(4),
      reason: 'each file once',
    );
    expect(vault.keyAttributes, {'encryptedKey': 'real'});
  });

  test('never mixes with another backup', () async {
    await vault.prepareBackup(_cloud, FakeStore(cloud));
    // An attempt that broke off after the keys were saved can be repeated.
    cloud.uploadsUntilOffline = 1;
    await expectLater(
      vault.changeKeys({'encryptedKey': 'real'}),
      throwsA(isA<StoreUnreachable>()),
    );
    expect(vault.isPhoneOnly, isTrue);
    cloud.isOffline = false;
    cloud.uploadsUntilOffline = null;
    await vault.changeKeys({'encryptedKey': 'real'});
    await expectLater(
      vault.disconnect(hasDrafts: () async => true),
      throwsStateError,
    );
    expect(vault.isUnlocked, isTrue);
    await vault.disconnect();

    await vault.connect(_local, LocalStore());
    await vault.create({'encryptedKey': 'x'}, CryptoUtil.generateKey());
    await expectLater(
      vault.prepareBackup(_cloud, FakeStore(cloud)),
      throwsA(isA<AccountInUseException>()),
    );
    expect(vault.isPhoneOnly, isTrue);
  });
}
