@Timeout(Duration(minutes: 5))
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:database/main.dart' as app;
import 'package:database/services/collections/collections_service.dart';
import 'package:database/services/configuration.dart';
import 'package:database/services/documents/document.dart';
import 'package:database/services/files/sync/metadata_updater_service.dart';
import 'package:database/services/files/sync/models/file.dart';
import 'package:database/services/files/working_copies.dart';
import 'package:database/ui/components/file_preview_icon.dart';
import 'package:database/vault/remote_store.dart';
import 'package:database/vault/stores/telegram_store.dart';
import 'package:database/vault/vault.dart';
import 'package:dbui_components/dbui_components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_lock_screen/lock_screen_settings.dart';

import '../vault/fake_drive_app.dart';
import 'app_driver.dart';

/// Needs the same as telegram_test.dart.
void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('without an account, and with a backup later', (tester) async {
    final phone = await AppDriver.start(tester);
    final drive = FakeDriveApp()..install();
    final telegram = await Process.start(
      '$rustDirectory/debug/examples/mock_telegram',
      ['127.0.0.1'],
    );
    addTearDown(telegram.kill);
    TelegramStore.newSession = await telegram.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .first;
    final opened = <Uint8List>[];
    mockPlugin('app.database.vault/file_opener', (call) {
      final path = (call.arguments as Map)['filePath'] as String;
      opened.add(File(path).readAsBytesSync());
      return {'resultType': 'done', 'message': 'done'};
    });
    List<File> storedFiles() =>
        Directory('${phone.directory.path}/getApplicationSupportDirectory')
            .listSync(recursive: true)
            .whereType<File>()
            .where((file) => file.path.contains('vault_files'))
            .toList();

    app.main();
    await phone.see('Use without an account');
    await phone.shot('welcome');
    await phone.tap('Use without an account');
    await phone.see('Keep everything on this phone?');
    await phone.shot('warning');
    await phone.tap('Use without backup', last: true);
    await phone.see('Upload important files');
    expect(Vault.instance.isPhoneOnly, isTrue);

    await phone.tap('Write down thoughts');
    await phone.type(0, 'Wifi at home');
    await phone.type(1, 'Attic 1234');
    await phone.tap('Save', last: true);
    await phone.see('Wifi at home');
    final file = File('${phone.directory.path}/Contract.txt')
      ..writeAsStringSync('Signed and sealed.\n' * 50000);
    final photo = await takePhoto('${phone.directory.path}/Holiday.png');
    pickNext([file, photo]);
    await phone.tap(find.byTooltip('Add item'));
    await phone.tap('Import file');
    await phone.see(picture, seconds: 5);
    await phone.shot('picked');
    await phone.tap('Save', last: true);
    await phone.see('Holiday');
    await phone.see(picture, seconds: 5);
    await phone.shot('home');
    await phone.tap('Contract');
    await phone.see('Signed and sealed.');
    await phone.openInAnotherApp();
    expect(opened.removeLast(), file.readAsBytesSync());
    await phone.back();

    // The photo opens as a lighter copy. The original is only fetched to look closer.
    final photoID = await idOf('Holiday.png');
    await phone.tap('Holiday');
    await phone.wait(2500);
    await phone.shot('photo');
    expect(DocumentMemory.instance[photoID], isNull);
    await tester.tapAt(const Offset(200, 400));
    await phone.wait(60);
    await tester.tapAt(const Offset(200, 400));
    // Wait for authenticated decryption, which can outlast a fixed sleep
    // on a busy host. Still require the exact original after zoom.
    for (var i = 0; i < 60 && DocumentMemory.instance[photoID] == null; i++) {
      await phone.wait(250);
    }
    expect(DocumentMemory.instance[photoID], photo.readAsBytesSync());
    await phone.shot('photo_closer');
    await phone.back();

    // Encrypted on the phone, and nowhere else.
    expect(storedFiles(), hasLength(3));
    for (final stored in storedFiles()) {
      final content = stored.readAsStringSync(encoding: latin1);
      expect(content.contains('sealed'), isFalse);
      expect(content.contains('IHDR'), isFalse);
    }
    expect(drive.folder, isEmpty);

    // Nothing here can delete it by accident.
    expect(Configuration.instance.holdsOnlyCopy, isTrue);
    await phone.openSettings();
    await phone.see('Only on this phone');
    await phone.shot('drawer');
    expect(find.text('Logout'), findsNothing);
    await phone.tap('Account');
    await phone.shot('account');
    expect(find.text('Recovery key'), findsNothing);
    expect(find.text('Change password'), findsNothing);

    // Changing one's mind while adding a backup
    await phone.tap('Backup');
    await phone.see('There is no backup');
    await phone.shot('backup');
    await phone.tap('Connect Google Drive');
    drive.folder[1] = (
      name: 'folder-${ObjectNames.segment('other')}',
      bytes: Uint8List(9),
    );
    await phone.tap('Choose folder', last: true);
    await phone.see('already holds a backup');
    await phone.back();
    drive.folder.clear();
    await phone.tap('Choose folder', last: true);
    await phone.see('Set password');
    await phone.wait(900);
    await phone.back();
    await phone.wait(500);
    expect(Vault.instance.isPhoneOnly, isTrue);
    expect(drive.released, hasLength(1));
    expect(drive.folder, isEmpty);
    await phone.back();

    // Now for real
    await phone.see('There is no backup');
    await phone.tap(find.text('Connect Telegram'));
    await phone.see('API hash');
    await phone.type(0, '12345');
    await phone.type(1, '0123456789abcdef0123456789abcdef');
    await phone.type(2, '+15555550100');
    await phone.tap('Log in', last: true);
    await phone.see('login code');
    await phone.type(0, '24680');
    await phone.see('Set password');
    await phone.wait(900);
    await phone.type(0, 'my real password 7');
    await phone.type(1, 'my real password 7');
    await phone.shot('set_password');
    await phone.tap(find.widgetWithText(InkWell, 'Set password'), last: true);
    await phone.see('Save key');
    final recoveryKey = phone.texts().singleWhere(
      (text) => text.trim().split(' ').length == 24,
    );
    await phone.tap('Continue');
    await phone.wait(5000);
    expect(Vault.instance.connection!.kind, StoreKind.telegram);
    expect(Vault.instance.status.value.state, BackupState.idle);
    expect(Vault.instance.status.value.pending, 0);
    expect(storedFiles(), isEmpty, reason: 'moved to Telegram');
    await phone.see(picture, seconds: 5);
    await phone.shot('home_backed_up');
    DocumentMemory.instance.clear();
    await phone.tap('Contract');
    await phone.see('Signed and sealed.');
    await phone.openInAnotherApp();
    expect(opened.removeLast(), file.readAsBytesSync());
    await phone.back();
    await tester.runAsync(
      () => deleteHandedOverCopies(olderThan: Duration.zero),
    );

    // The same documents on another phone, with the new password
    await phone.openSettings();
    await phone.tap('Logout');
    await phone.tap('Yes, logout');
    await phone.tap('Connect Telegram');
    await phone.type(0, '12345');
    await phone.type(1, '0123456789abcdef0123456789abcdef');
    await phone.type(2, '+15555550100');
    await phone.tap('Log in', last: true);
    await phone.see('login code');
    await phone.type(0, '24680');
    await phone.see('Forgot password');
    // Not into the code of the page before, which is still sliding out
    await phone.wait(700);
    await phone.type(0, 'my real password 7');
    await phone.tap('Log in', last: true);
    await phone.see('Wifi at home');
    await phone.see(picture, seconds: 5);
    await phone.tap('Contract');
    await phone.see('Signed and sealed.');
    await phone.back();
    expect(await idOf('Holiday.png'), photoID);
    await phone.tap('Holiday');
    await phone.wait(2500);
    await phone.shot('photo_from_telegram');
    expect(copiesOnPhone(phone.directory), isEmpty);
    await phone.back();
    expect(recoveryKey, isNotEmpty);

    // A photo from before there were previews gets one by itself, and stays where it is
    final changed = (await fileNamed('Holiday.png')).changedTime;
    await tester.runAsync(() async {
      await MetadataUpdaterService.instance.savePreview(
        await fileNamed('Holiday.png'),
        null,
      );
      await CollectionService.instance.sync();
    });
    for (var i = 0; i < 40; i++) {
      await phone.wait(500);
      final file = await fileNamed('Holiday.png');
      if (file.pubMagicMetadata.preview != null) break;
    }
    expect(
      (await fileNamed('Holiday.png')).pubMagicMetadata.preview,
      isNotEmpty,
    );
    expect((await fileNamed('Holiday.png')).changedTime, changed);
    await phone.see(picture);
    expect(copiesOnPhone(phone.directory), isEmpty);

    // Screenshots of the app
    expect(LockScreenSettings.instance.getShouldHideAppContent(), isTrue);
    await phone.openSettings();
    await phone.tap('General');
    await phone.see('Select language');
    await phone.shot('general');
    expect(find.text('Allow screenshots'), findsNothing);
    await phone.back();
    await phone.tap('Security');
    await phone.see('Allow screenshots');
    await phone.shot('security');
    // Turning it on needs a phone.
    expect(find.byType(ToggleSwitchComponent), findsOneWidget);
  });
}

/// A preview of a file, not just an icon.
final picture = find.descendant(
  of: find.byType(FilePreviewIcon),
  matching: find.byType(Image),
);

Future<DatabaseFile> fileNamed(String name) async {
  for (final collection in await CollectionService.instance.getCollections()) {
    for (final file in await CollectionService.instance.getFilesInCollection(
      collection,
    )) {
      if (file.displayName == name) return file;
    }
  }
  fail('$name is not there');
}

Future<int> idOf(String name) async => (await fileNamed(name)).uploadedFileID!;
