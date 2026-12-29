@Timeout(Duration(minutes: 8))
library;

import 'dart:async';
import 'dart:io';

import 'package:dbui_components/dbui_components.dart';
import 'package:vault_lock_screen/ui/custom_pin_keypad.dart';
import 'package:vault_lock_screen/ui/lock_screen_options.dart';
import 'package:vault_lock_screen/ui/lock_screen_pin_input.dart';
import 'package:vault_strings/vault_strings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:database/main.dart' as app;
import 'package:material_ui/material_ui.dart';

import 'app_driver.dart';

/// Goes through the lock pages, the sheets and the forms to take pictures of them, in
/// light and dark.
void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('a look at the lock, the sheets and the forms', (tester) async {
    final phone = await AppDriver.start(tester);
    tester.view.padding = const FakeViewPadding(top: 84, bottom: 48);
    tester.view.viewPadding = const FakeViewPadding(top: 84, bottom: 48);
    Future<void> tap(Object what) => phone.tap(what, last: true);
    Future<void> back() async {
      await phone.back();
      await phone.wait(500);
    }

    app.main();
    await phone.see('Connect Telegram');
    await phone.wait(2500);
    await tap('Use without an account');
    await phone.shot('no_account');
    await tap('Use without backup');
    await phone.see('Upload important files');
    final root = phone.directory.path;
    pickNext([
      File('$root/Insurance 2027.pdf')..writeAsStringSync('%PDF-1.4\n' * 9000),
    ]);
    await tap('Upload important files');
    await tap('Save');
    await phone.see('Insurance');

    Future<void> lookAround(String look) async {
      Future<void> shot(String name) => phone.shot('${look}_$name');
      await tap(find.byTooltip('Add item'));
      await tap('Save locations');
      await shot('thing');
      await back();
      await tap(find.byTooltip('Add item'));
      await tap('Preserve account');
      await shot('secret');
      await back();
      await tester.longPress(find.text('Insurance 2027.pdf').last);
      await phone.wait(800);
      await phone.act('Edit');
      await shot('edit');
      await back();
      await tester.longPress(find.text('Insurance 2027.pdf').last);
      await phone.wait(800);
      await tap('Delete');
      await shot('delete');
      await back();
      await tap('Done');
      await phone.openSettings();
      await shot('settings');
      await tap(find.byTooltip('Search'));
      await shot('settings_suggestions');
      await phone.type(-1, 'app');
      await phone.wait(500);
      await shot('settings_search');
      await back();
      await tap('General');
      await tap('Select language');
      await shot('language');
      await back();
      await back();
      await tap('Security');
      // A computer has no lock of its own to ask for first
      unawaited(
        Navigator.of(tester.element(find.text('App lock'))).push(
          MaterialPageRoute<void>(builder: (_) => const LockScreenOptions()),
        ),
      );
      await phone.wait(1000);
      await shot('lock_off');
      if (find.text('PIN lock').evaluate().isEmpty) {
        await tap(find.byType(GlassSwitch));
      }
      await phone.wait(600);
      await shot('lock_on');
      // Computers type the PIN with their own keyboard
      final pin = TextEditingController();
      unawaited(
        Navigator.of(tester.element(find.text('PIN lock'))).push(
          MaterialPageRoute<void>(
            builder: (context) => PageAurora(
              child: Scaffold(
                backgroundColor: Colors.transparent,
                appBar: const PlainBarComponent(),
                body: LockScreenPinInput(
                  title: context.strings.setNewPin,
                  length: 4,
                  controller: pin,
                  useNativeKeyboard: false,
                  forceErrorState: false,
                  onCompleted: (_) {},
                ),
                bottomNavigationBar: CustomPinKeypad(controller: pin),
              ),
            ),
          ),
        ),
      );
      await phone.wait(1000);
      await shot('pin');
      for (final digit in ['1', '2', '3']) {
        await tap(digit);
      }
      await shot('pin_typed');
      await back();
      await tap('Password');
      await phone.wait(600);
      await shot('lock_password');
      await back();
      await back();
      await back();
    }

    await lookAround('light');
    await tap('Appearance');
    await tap(find.text('Dark').first);
    await phone.wait(600);
    await back();
    await phone.openTab('Home');
    await lookAround('dark');
  });
}
