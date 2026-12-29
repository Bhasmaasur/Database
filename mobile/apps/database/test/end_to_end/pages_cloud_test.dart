@Timeout(Duration(minutes: 5))
library;

import 'dart:convert';
import 'dart:io';

import 'package:dbui_components/dbui_components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:database/main.dart' as app;
import 'package:database/pages/page_store.dart';
import 'package:database/services/collections/collections_service.dart';
import 'package:database/vault/stores/telegram_store.dart';
import 'package:database/vault/vault.dart';
import 'package:material_ui/material_ui.dart';

import '../pages/keyboard.dart';
import 'app_driver.dart';
import 'telegram_test.dart' show logOut, password, signIn;

/// Pages in a backup in Telegram: written, changed, without a connection, and on another phone.
void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('pages in the backup', (tester) async {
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
    final keyboard = TestKeyboard(tester);
    final store = PageStore.instance;

    Future<void> until(bool Function() isDone, String what) async {
      final end = DateTime.now().add(const Duration(seconds: 40));
      while (!isDone()) {
        if (DateTime.now().isAfter(end)) fail('Not in time: $what');
        await phone.wait(100);
      }
    }

    List<File> drafts() => [
      for (final file
          in phone.directory.listSync(recursive: true).whereType<File>())
        if (file.path.contains('page_drafts')) file,
    ];

    app.main();
    await phone.tap('Connect Telegram');
    await signIn(phone);
    await phone.see('Set password');
    await phone.type(0, password);
    await phone.type(1, password);
    await phone.tap(find.widgetWithText(InkWell, 'Set password'), last: true);
    await phone.see('Save key');
    await phone.tap('Continue');
    await phone.see('Upload important files');

    await phone.openTab('Pages');
    await phone.tap(find.widgetWithText(ButtonComponent, 'New page'));
    await phone.wait(600);
    await keyboard.write('Garden');
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await phone.wait(300);
    await keyboard.write('Tomatoes');
    await phone.back();
    await phone.see('All pages');
    await until(() => !store.pages.single.isWaiting, 'the first upload');
    final first = store.pages.single.file!;
    expect(drafts(), isEmpty);

    // Changed twice: still the same file, and nothing old stays behind.
    for (final word in ['Beans', 'Peas']) {
      await phone.tap('Garden');
      await phone.see('Tomatoes');
      await tester.tapAt(const Offset(200, 600));
      await phone.wait(400);
      await keyboard.write(word);
      await phone.back();
      await phone.wait(300);
      await until(() => !store.pages.single.isWaiting, 'saving $word');
    }
    expect(store.pages.single.file!.uploadedFileID, first.uploadedFileID);
    expect((await CollectionService.instance.getAllFiles()).length, 1);

    // No connection: it stays on the phone, encrypted, and goes up later.
    telegram.kill(ProcessSignal.sigstop);
    await phone.tap('Garden');
    await phone.see('Peas');
    await tester.tapAt(const Offset(200, 600));
    await phone.wait(400);
    await keyboard.write('Secret carrots');
    await phone.back();
    await phone.wait(2500);
    expect(store.pages.single.isWaiting, isTrue);
    await phone.shot('waiting');
    final draft = drafts().single.readAsBytesSync();
    expect(latin1.decode(draft), isNot(contains('carrots')));
    expect(latin1.decode(draft), isNot(contains('Garden')));
    // It can be read meanwhile, also after the app was started again.
    await store.init();
    await phone.tap('Garden');
    await phone.see('Secret carrots');
    await phone.back();
    telegram.kill(ProcessSignal.sigcont);
    await until(() => !store.pages.single.isWaiting, 'the late upload');
    expect(drafts(), isEmpty);
    await until(
      () => Vault.instance.status.value.pending == 0,
      'the list of files',
    );

    // Another phone
    await logOut(phone);
    await phone.see('Connect Telegram');
    expect(store.pages, isEmpty);
    await phone.tap('Connect Telegram');
    await signIn(phone);
    await phone.see('Forgot password');
    await phone.wait(700);
    await phone.type(0, password);
    await phone.tap('Log in', last: true);
    await phone.see('Garden');
    await phone.openTab('Pages');
    await phone.tap('Garden');
    await phone.see('Secret carrots');
    await phone.see('Tomatoes');
    await phone.shot('other_phone');
    final content = await store.open(store.pages.single.id);
    expect(content.blocks.map((block) => block.text.text), [
      'Tomatoes',
      'Beans',
      'Peas',
      'Secret carrots',
    ]);
  });
}
