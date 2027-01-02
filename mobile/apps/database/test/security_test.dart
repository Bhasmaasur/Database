import 'package:dbui_screen_cover/dbui_screen_cover.dart';
import 'dart:async';
import 'dart:io';

import 'package:database/pages/page_store.dart';
import 'package:database/services/configuration.dart';
import 'package:database/services/files/working_copies.dart';
import 'package:database/utils/safe_links.dart';
import 'package:database/vault/remote_store.dart';
import 'package:database/vault/stores/drive_store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vault_configuration/private_transfer.dart';
import 'package:vault_lock_screen/lock_screen_settings.dart';
import 'package:vault_secure_storage/secure_storage.dart';

import 'test_utils/configuration_test_util.dart';

class _DelayedSignIn extends DriveAuthorizer {
  final started = Completer<void>();
  final response = Completer<String>();
  final forgotten = <String>[];

  @override
  Future<String> authorize({String? email, required bool isInteractive}) {
    started.complete();
    return response.future;
  }

  @override
  Future<void> forget(String token) async => forgotten.add(token);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel('app.database.vault/device_secrets');
  const legacy = FlutterSecureStorage();
  final storage = DeviceStorage(legacy, android: true);
  const key = 'token';
  final records = <String, String>{};
  var loseWrite = false;
  var failRead = false;

  group('device records', () {
    setUp(() {
      records.clear();
      failRead = loseWrite = false;
      FlutterSecureStorage.setMockInitialValues({key: 'sample'});
      messenger.setMockMethodCallHandler(channel, (call) async {
        final id = call.arguments['key'] as String;
        switch (call.method) {
          case 'read':
            if (failRead) throw PlatformException(code: 'unavailable');
            return records[id];
          case 'write':
            if (!loseWrite) records[id] = call.arguments['value'] as String;
            return null;
          case 'delete':
            records.remove(id);
            return null;
          default:
            throw UnsupportedError(call.method);
        }
      });
    });
    tearDown(() => messenger.setMockMethodCallHandler(channel, null));
    test('verify before removing the original', () async {
      loseWrite = true;
      await expectLater(storage.read(key: key), throwsStateError);
      expect(await legacy.read(key: key), 'sample');
      loseWrite = false;
      expect(await storage.read(key: key), 'sample');
      expect(records[key], 'sample');
      expect(await legacy.read(key: key), isNull);
    });
    test('a failed device read cannot revive old credentials', () async {
      records[key] = 'latest';
      failRead = true;
      await expectLater(
        storage.read(key: key),
        throwsA(isA<PlatformException>()),
      );
      expect(records[key], 'latest');
      expect(await legacy.read(key: key), 'sample');
      failRead = false;
      expect(await storage.read(key: key), 'latest');
      expect(await legacy.read(key: key), isNull);
    });
    test('sign out waits for migration and removes both copies', () async {
      final migrating = storage.read(key: key);
      final logout = storage.delete(key: key);
      await migrating;
      await logout;
      expect(await storage.read(key: key), isNull);
      expect(await legacy.read(key: key), isNull);
      expect(records, isEmpty);
    });
  });
  group('account', () {
    final config = Configuration.instance;
    setUp(() async {
      final root = await setupDatabaseConfigurationForTest('account_privacy');
      addTearDown(() async {
        clearDatabaseConfigurationTestHandlers();
        await root.delete(recursive: true);
      });
      expect(
        getOpenHandoffDirectoryPath(),
        '${root.path}/temp_root/cache/open_handoff',
      );
    });
    test(
      'unreadable and interrupted drafts survive ordinary cleanup',
      () async {
        final support = await const MethodChannel(
          'plugins.flutter.io/path_provider',
        ).invokeMethod<String>('getApplicationSupportDirectory');
        final folder = Directory('$support/page_drafts');
        await folder.create(recursive: true);
        for (final name in ['unfinished.new', 'unreadable']) {
          final file = await File('${folder.path}/$name').writeAsBytes([1, 2]);
          expect(await PageStore.instance.hasLocalDrafts(), isTrue);
          await PageStore.instance.clear();
          expect(await file.readAsBytes(), [1, 2]);
          await file.delete();
        }
        expect(await PageStore.instance.hasLocalDrafts(), isFalse);
      },
    );
    test('temporary recovery source is removed when sharing fails', () async {
      late File source;
      await expectLater(
        withRecoveryExport(config.getTempDirectory(), 'sample', (path) async {
          source = File(path);
          expect(await source.readAsString(), 'sample');
          throw StateError('cancelled');
        }),
        throwsStateError,
      );
      expect(await source.exists(), isFalse);
    });
    test('account label migrates and survives a restart', () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('email', 'test@example.invalid');
      await config.init([]);
      expect(prefs.containsKey('email'), isFalse);
      await config.init([]);
      expect(config.getEmail(), 'test@example.invalid');
    });
    test('a missing device key leaves the protected login intact', () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('has_secure_token', true);
      FlutterSecureStorage.setMockInitialValues({'token': 'preserve'});
      await expectLater(Configuration.instance.init([]), throwsStateError);
      expect(prefs.getBool('has_secure_token'), isTrue);
      expect(await const FlutterSecureStorage().read(key: 'token'), 'preserve');
    });

    test(
      'a stale plain preference cannot overwrite a protected session',
      () async {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('token', 'old');
        await prefs.setBool('has_secure_token', true);
        FlutterSecureStorage.setMockInitialValues({
          'token': 'latest',
          'key': 'device',
        });
        await config.init([]);
        expect(config.getToken(), 'latest');
        expect(prefs.containsKey('token'), isFalse);
      },
    );
    test(
      'legacy session moves only after its device key is available',
      () async {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('token', 'old');
        FlutterSecureStorage.setMockInitialValues({});
        await expectLater(config.init([]), throwsStateError);
        expect(prefs.getString('token'), 'old');
        FlutterSecureStorage.setMockInitialValues({'key': 'device'});
        await config.init([]);
        expect(await legacy.read(key: 'token'), 'old');
        expect(prefs.containsKey('token'), isFalse);
      },
    );
    testWidgets('capture follows preference except during overlapping recovery windows', (
      tester,
    ) async {
      const cover = MethodChannel('dbui_screen_cover');
      final calls = <String>[];
      messenger.setMockMethodCallHandler(cover, (call) async {
        calls.add(call.method);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(cover, null));
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(LockScreenSettings.keyHideAppContent, false);
      final privacy = LockScreenSettings.instance;
      await privacy.init(config, hideAppContentDefault: true);
      // The Linux test host skips device initialization. Exercise the
      // Android channel policy directly with the stored preference.
      await VaultScreenCover.setHidden(privacy.getShouldHideAppContent());
      expect(calls.last, 'disable');
      calls.clear();
      await VaultScreenCover.enterRecovery();
      await VaultScreenCover.enterRecovery();
      await VaultScreenCover.setHidden(false);
      await VaultScreenCover.leaveRecovery();
      await VaultScreenCover.leaveRecovery();
      expect(calls, ['enable', 'enable', 'enable', 'enable', 'disable']);
      await VaultScreenCover.setHidden(true);
      await VaultScreenCover.enterRecovery();
      await VaultScreenCover.leaveRecovery();
      expect(calls.last, 'enable');
      await privacy.setArchiveLocked(true);
      await privacy.init(config, hideAppContentDefault: true);
      expect(privacy.archiveLocked, isTrue);
      await privacy.setArchiveLocked(false);
      expect(privacy.archiveLocked, isFalse);
    });
  });
  test('late Google authorization is discarded after logout', () async {
    final auth = _DelayedSignIn();
    final store = DriveStore(authorizer: auth);
    addTearDown(store.dispose);
    final reading = expectLater(
      store.account(),
      throwsA(isA<StoreSignedOut>()),
    );
    await auth.started.future;
    await store.signOut();
    auth.response.complete('late');
    await reading;
    expect(auth.forgotten, ['late']);
    await expectLater(store.account(), throwsA(isA<StoreSignedOut>()));
  });
  test('logout forgets the existing Google token once', () async {
    final auth = _DelayedSignIn();
    final store = DriveStore(authorizer: auth, token: 'current');
    addTearDown(store.dispose);
    await store.signOut();
    await store.signOut();
    expect(auth.forgotten, ['current']);
    expect(auth.started.isCompleted, isFalse);
  });
  test('reject unsupported input without sending a search', () {
    for (final value in [
      'file:///local',
      'content://app/doc',
      'javascript:void(0)',
      'https://name:password@example.com',
      'https://127.0.0.1',
      'http://localhost',
      'https://',
      'https://bad host',
      'name@host',
      'data:text/plain,hello',
    ]) {
      expect(webAddress(value), isNull, reason: value);
    }
    expect(
      webAddress('example.org/path').toString(),
      'https://example.org/path',
    );
    expect(webAddress('find my book')!.host, 'duckduckgo.com');
  });
  testWidgets('HTTP requires a choice and can only upgrade to HTTPS', (
    tester,
  ) async {
    Uri? opened;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              opened = await confirmSecureLink(
                context,
                Uri.parse('http://example.org/page'),
              );
            },
            child: const Text('Open'),
          ),
        ),
      ),
    );
    for (final choice in ['Cancel', 'Use HTTPS']) {
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(opened, isNull);
      await tester.tap(find.text(choice));
      await tester.pumpAndSettle();
      expect(
        opened?.toString(),
        choice == 'Cancel' ? null : 'https://example.org/page',
      );
    }
  });
}
