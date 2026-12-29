@Timeout(Duration(minutes: 5))
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:database/main.dart' as app;
import 'package:database/vault/stores/telegram_store.dart';

import 'app_driver.dart';

/// Needs the same as telegram_test.dart.
void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('signs in with two-step verification', (tester) async {
    final telegram = await Process.start(
      '$rustDirectory/debug/examples/mock_telegram',
      ['127.0.0.1', 'two-step'],
    );
    addTearDown(telegram.kill);
    TelegramStore.newSession = await telegram.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .first;
    final phone = await AppDriver.start(tester);

    app.main();
    await phone.tap('Connect Telegram');
    await phone.type(0, '12345');
    await phone.type(1, '0123456789abcdef0123456789abcdef');
    await phone.type(2, '+15555550100');
    await phone.tap('Log in', last: true);
    await phone.see('login code');
    await phone.type(0, '11111');
    await phone.see('incorrect');
    await phone.shot('wrong_code');
    await phone.back();
    await phone.type(0, '24680');
    await phone.see('two-step verification');
    await phone.shot('two_step');
    await phone.type(0, 'wrong');
    await phone.tap('Log in', last: true);
    await phone.see('is not right');
    await phone.shot('two_step_wrong');
    await phone.back();
    await phone.type(0, 'right');
    await phone.tap('Log in', last: true);
    await phone.see('Set password');
    await phone.shot('two_step_done');
  });
}
