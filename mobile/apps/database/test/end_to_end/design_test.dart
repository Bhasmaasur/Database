@Timeout(Duration(minutes: 8))
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:database/main.dart' as app;
import 'package:material_ui/material_ui.dart';

import '../vault/fake_drive_app.dart';
import 'app_driver.dart';

/// Goes through the pages to take pictures of them, in light and dark. Needs the same as
/// drive_folder_test.dart.
void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('a look at every page', (tester) async {
    final phone = await AppDriver.start(tester);
    // As much room for the clock and the gestures as phones have
    tester.view.padding = const FakeViewPadding(top: 84, bottom: 48);
    tester.view.viewPadding = const FakeViewPadding(top: 84, bottom: 48);
    FakeDriveApp().install();
    Future<void> tap(Object what) => phone.tap(what, last: true);
    Future<void> back() async {
      await phone.back();
      await phone.wait(500);
    }

    app.main();
    await phone.see('Connect Telegram');
    await phone.wait(2500);
    await phone.shot('welcome');
    await tap('Connect Telegram');
    await phone.shot('telegram');
    await back();
    await tap('Use Google Drive instead');
    await phone.shot('drive');
    await tap('Choose folder');
    await phone.see('Set password');
    await phone.shot('password');
    await phone.type(0, 'first password 1');
    await phone.type(1, 'first password 1');
    await phone.shot('password_typed');
    await tap(find.widgetWithText(InkWell, 'Set password'));
    await phone.see('Continue');
    await phone.shot('recovery_key');
    await tap('Continue');
    await phone.see('Upload important files');
    await phone.shot('home_empty');

    // Some things to look at
    for (final name in ['Travel', 'House', 'Certificates', 'Bills']) {
      await tap(find.byTooltip('Add item'));
      if (name == 'Travel') await phone.shot('add');
      await tap('New folder');
      await phone.type(-1, name);
      if (name == 'Travel') await phone.shot('new_folder');
      await tap('Create folder');
      await phone.see(name);
    }
    final root = phone.directory.path;
    final files = [
      await takePhoto('$root/Mountain view.png'),
      File('$root/Insurance 2027.pdf')..writeAsStringSync('%PDF-1.4\n' * 9000),
      File('$root/Shopping list.txt')..writeAsStringSync('Milk\nBread\n' * 40),
      File('$root/Budget.xlsx')..writeAsStringSync('x' * 48210),
    ];
    pickNext(files);
    await tap(find.byTooltip('Add item'));
    await tap('Upload important files');
    await phone.shot('upload');
    await tap('Save');
    await phone.see('Budget');
    for (final (folder, names) in [
      ('Travel', ['Passport.pdf', 'Tickets.pdf', 'Hotel.pdf']),
      ('House', ['Rent agreement.pdf', 'Electricity.pdf']),
      ('Bills', ['Phone bill.pdf']),
    ]) {
      pickNext([
        for (final name in names)
          File('$root/$name')..writeAsStringSync('%PDF-1.4\n' * 7000),
      ]);
      await tap(find.byTooltip('Add item'));
      await tap('Upload important files');
      await tap(folder);
      await tap('Save');
      await phone.see('Mountain view');
      await phone.wait(1500);
    }
    await tap(find.byTooltip('Add item'));
    await tap('Write down thoughts');
    await phone.type(-2, 'Wifi at home');
    await phone.type(-1, 'Network: Attic\nKey: 1234');
    await phone.shot('note');
    await tap('Save');
    await phone.see('Wifi at home');
    await phone.wait(3500);

    Future<void> lookAround(String look) async {
      await phone.shot('${look}_home');
      await tester.longPress(find.text('Budget.xlsx').last);
      await phone.wait(800);
      await phone.shot('${look}_selected');
      await tap('More');
      await phone.shot('${look}_selected_more');
      await back();
      await tap(find.text('Move'));
      await phone.shot('${look}_move');
      await back();
      await back();
      await tester.longPress(find.text('House').last);
      await phone.wait(800);
      await phone.shot('${look}_folder_selected');
      await back();
      await tap('House');
      await phone.shot('${look}_folder');
      await tap(find.byTooltip('More'));
      await phone.shot('${look}_menu');
      await back();
      await back();
      await tap('Mountain view');
      await phone.wait(1500);
      await phone.shot('${look}_photo');
      await back();
      await tap('Wifi at home');
      await phone.shot('${look}_note');
      await back();
      await tap('Search your documents');
      await phone.type(0, 'i');
      await phone.wait(500);
      await phone.shot('${look}_search');
      await tap('Cancel');
      await phone.openTab('Folders');
      await phone.shot('${look}_folders');
      await phone.openSettings();
      await phone.shot('${look}_settings');
      for (final page in ['Trash', 'Account', 'Security', 'General']) {
        await tap(page);
        await phone.shot('${look}_${page.toLowerCase()}');
        await back();
      }
      await tap('Everything is backed up');
      await phone.shot('${look}_backup');
      await tap('How backup works');
      await phone.shot('${look}_backup_help');
      await back();
      await back();
      await tap('Appearance');
      await phone.shot('${look}_appearance');
      await tap(find.text('Background').last);
      await phone.shot('${look}_backgrounds');
      await tester.drag(find.byType(Scrollable).last, const Offset(0, -900));
      await phone.wait(600);
      await phone.shot('${look}_glass');
      await tester.drag(find.byType(Scrollable).last, const Offset(0, 900));
      await phone.wait(600);
    }

    await lookAround('light');
    await tap(find.text('Dark').first);
    await phone.wait(600);
    await phone.shot('dark_appearance');
    await back();
    await phone.openTab('Home');
    await lookAround('dark');
  });
}
