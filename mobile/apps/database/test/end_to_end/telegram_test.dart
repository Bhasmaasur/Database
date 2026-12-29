@Timeout(Duration(minutes: 5))
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:database/main.dart' as app;
import 'package:database/services/collections/collections_service.dart';
import 'package:database/services/files/download/file_downloader.dart';
import 'package:database/services/files/working_copies.dart';
import 'package:database/vault/stores/telegram_store.dart';
import 'package:database/vault/vault.dart';
import 'package:material_ui/material_ui.dart';

import 'app_driver.dart';

/// Needs, from the `rust` folder:
///   cargo build --release -p database-frb --features flutter
///   cargo build -p telegram-store --example mock_telegram
void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('sign in, save, lose the phone, and get everything back', (
    tester,
  ) async {
    final telegram = await Process.start(
      '$rustDirectory/debug/examples/mock_telegram',
      ['127.0.0.1'],
    );
    addTearDown(telegram.kill);
    TelegramStore.newSession = await telegram.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .first;

    final phone = await AppDriver.start(tester);

    app.main();
    await phone.see('Connect Telegram');
    await phone.shot('welcome');

    await phone.tap('Connect Telegram');
    await phone.see('API hash');
    await phone.shot('telegram_empty');
    await signIn(phone);

    await phone.see('Set password');
    await phone.shot('set_password');
    await phone.type(0, password);
    await phone.type(1, password);
    await phone.shot('password_typed');
    await phone.tap(find.widgetWithText(InkWell, 'Set password'), last: true);
    await phone.see('Save key');
    await phone.shot('recovery_key');
    final recoveryKey = phone.texts().singleWhere(
      (text) => text.trim().split(' ').length == 24,
    );
    await phone.tap('Continue');

    await phone.see('Upload important files');
    await phone.shot('empty_home');

    // A note
    await phone.tap('Write down thoughts');
    await phone.type(0, 'Wifi at home');
    await phone.type(1, 'Network: Attic\nKey: 1234');
    await phone.shot('note');
    await phone.tap('Save', last: true);
    await phone.see('Wifi at home');
    await phone.shot('home_with_note');

    // A file, large enough for several parts
    final file = File('${phone.directory.path}/Passport scan.txt')
      ..writeAsStringSync('The quick brown fox.\n' * 100000);
    pickNext([file]);
    await phone.tap(find.byTooltip('Add item'));
    await phone.shot('add_sheet');
    await phone.tap('Upload important files');
    await phone.shot('upload');
    await phone.tap('Save', last: true);
    await phone.see('Passport scan');
    await phone.shot('home_with_file');
    // It is in Telegram, so nothing of it is left on the phone.
    expect(copiesOnPhone(phone.directory), isEmpty);
    final opened = <File>[];
    mockPlugin('app.database.vault/file_opener', (call) {
      opened.add(File((call.arguments as Map)['filePath'] as String));
      return {'resultType': 'done', 'message': 'done'};
    });
    await phone.tap('Passport scan');
    await phone.see('The quick brown fox.');
    await phone.shot('text_opened');
    // It is on the screen, and still not on the phone.
    expect(opened, isEmpty);
    expect(copiesOnPhone(phone.directory), isEmpty);
    await phone.openInAnotherApp();
    expect(opened.single.readAsBytesSync(), file.readAsBytesSync());
    // The other app still needs this one, but there is no second copy.
    expect(copiesOnPhone(phone.directory).single, contains('open_handoff'));
    await tester.runAsync(
      () => deleteHandedOverCopies(olderThan: Duration.zero),
    );
    expect(copiesOnPhone(phone.directory), isEmpty);
    await phone.back();
    await phone.tap('Wifi at home');
    await phone.shot('note_opened');
    await phone.back();

    // What the settings say
    await phone.openSettings();
    await phone.shot('drawer');
    await phone.tap('Account');
    await phone.shot('account');
    await phone.tap('Backup');
    await phone.see('Everything is backed up');
    await phone.shot('backup');
    await phone.back();
    await phone.back();

    await logOut(phone);
    await phone.see('Connect Telegram');
    expect(Vault.instance.connection, isNull);
    expect(await CollectionService.instance.getCollections(), isEmpty);

    // A new phone: a wrong password first
    await phone.tap('Connect Telegram');
    await signIn(phone);
    await phone.see('Forgot password');
    // Not into the code of the page before, which is still sliding out
    await phone.wait(700);
    await phone.type(0, 'wrong');
    await phone.tap('Log in', last: true);
    await phone.see('Incorrect password');
    await phone.shot('wrong_password');
    await phone.back();
    await phone.type(0, password);
    await phone.tap('Log in', last: true);
    await phone.see('Passport scan');
    await phone.see('Wifi at home');
    await phone.shot('restored');
    expect(await download('Passport scan.txt'), file.readAsBytesSync());

    // Another one: the password is forgotten
    await logOut(phone);
    await phone.tap('Connect Telegram');
    await signIn(phone);
    await phone.tap('Forgot password');
    await phone.see('Recover', seconds: 5);
    await phone.shot('recover_empty');
    await phone.type(0, recoveryKey);
    await phone.tap('Recover', last: true);
    await phone.see('Reset password');
    await phone.shot('new_password');
    await phone.type(0, newPassword);
    await phone.type(1, newPassword);
    await phone.tap(find.widgetWithText(InkWell, 'Reset password'), last: true);
    await phone.see('Passport scan');
    await phone.shot('recovered');

    await logOut(phone);
    await phone.tap('Connect Telegram');
    await signIn(phone);
    await phone.see('Forgot password');
    // Not into the code of the page before, which is still sliding out
    await phone.wait(700);
    await phone.type(0, newPassword);
    await phone.tap('Log in', last: true);
    await phone.see('Wifi at home');
    expect(await download('Passport scan.txt'), file.readAsBytesSync());
  });
}

Future<void> logOut(AppDriver phone) async {
  if (find.text('Logout').evaluate().isEmpty) await phone.openSettings();
  await phone.tap('Logout');
  await phone.shot('log_out');
  await phone.tap('Yes, logout');
  await phone.see('Connect Telegram');
}

Future<Uint8List> download(String name) async {
  for (final collection in await CollectionService.instance.getCollections()) {
    final files = await CollectionService.instance.getFilesInCollection(
      collection,
    );
    for (final file in files.where((file) => file.displayName == name)) {
      final result = await downloadAndDecrypt(
        file,
        await CollectionService.instance.getFileKey(file),
      );
      return result!.readAsBytes();
    }
  }
  fail('$name is not there');
}

const newPassword = 'a completely different one 42';
const password = 'correct horse battery staple';

Future<void> signIn(AppDriver phone) async {
  await phone.type(0, '12345');
  await phone.type(1, '0123456789abcdef0123456789abcdef');
  await phone.type(2, '+1 (555) 555-0100');
  await phone.shot('telegram_typed');
  await phone.tap('Log in', last: true);
  await phone.see('login code');
  await phone.shot('telegram_code');
  await phone.type(0, '24680');
}
