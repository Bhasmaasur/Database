@Timeout(Duration(minutes: 5))
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:database/main.dart' as app;
import 'package:database/vault/vault.dart';
import 'package:material_ui/material_ui.dart';

import '../vault/fake_drive_app.dart';
import 'app_driver.dart';

/// Needs, from the `rust` folder:
///   cargo build --release -p database-frb --features flutter
void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('a folder in Google Drive, on two phones', (tester) async {
    final phone = await AppDriver.start(tester);
    final drive = FakeDriveApp()..install();

    app.main();
    await phone.tap('Use Google Drive instead');
    await phone.see('Choose a folder');
    await phone.shot('folder');

    // What can go wrong
    drive.isInstalled = false;
    await phone.tap('Choose folder', last: true);
    await phone.see('Install the Google Drive app');
    await phone.back();
    drive
      ..isInstalled = true
      ..isDrive = false;
    await phone.tap('Choose folder', last: true);
    await phone.see('not in Google Drive');
    await phone.shot('not_drive');
    await phone.back();
    drive
      ..isDrive = true
      ..rejectsWrites = true;
    await phone.tap('Choose folder', last: true);
    await phone.see('did not save a test file');
    await phone.back();
    drive
      ..rejectsWrites = false
      ..isPickerCancelled = true;
    await phone.tap('Choose folder', last: true);
    await phone.see('Choose a folder');
    drive.isPickerCancelled = false;

    await phone.tap('Choose folder', last: true);
    await phone.see('Set password');
    await phone.type(0, 'first password 1');
    await phone.type(1, 'first password 1');
    await phone.tap(find.widgetWithText(InkWell, 'Set password'), last: true);
    await phone.tap('Continue');

    final file = File('${phone.directory.path}/Contract.txt')
      ..writeAsStringSync('Signed and sealed.\n' * 50000);
    pickNext([file]);
    await phone.tap('Upload important files');
    await phone.tap('Save', last: true);
    await phone.see('Contract');
    expect(copiesOnPhone(phone.directory), isEmpty);

    // Sharing and saving hand out the document, and leave nothing behind
    final handedOut = <String, List<int>>{};
    final said = <String>[];
    mockPlugin('dev.fluttercommunity.plus/share', (call) {
      final arguments = call.arguments as Map;
      final path = (arguments['paths'] as List).single as String;
      handedOut['share'] = File(path).readAsBytesSync();
      said.add('${{...arguments}..remove('paths')}');
      return 'done';
    });
    mockPlugin('app.database.vault/phone_files', (call) {
      if (call.method != 'save') return null;
      final arguments = call.arguments as Map;
      said.add(arguments['name'] as String);
      handedOut['save'] = File(arguments['path'] as String).readAsBytesSync();
      return true;
    });
    for (final (action, label) in [('share', 'Share'), ('save', 'Download')]) {
      await tester.longPress(find.textContaining('Contract').last);
      await phone.wait();
      await phone.tap(label, last: true);
      await phone.wait(2500);
      expect(handedOut[action], file.readAsBytesSync(), reason: action);
      expect(copiesOnPhone(phone.directory), isEmpty, reason: action);
    }
    expect(said.last, 'Contract.txt');
    expect(said.where((value) => value.endsWith('.txt')), everyElement('Contract.txt'));
    await phone.openSettings();
    await phone.shot('drawer');
    await phone.openBackup();
    await phone.see('Everything is backed up');
    await phone.shot('backup');
    for (final stored in drive.folder.values) {
      expect(stored.name, startsWith('folder-db1-'));
      expect(String.fromCharCodes(stored.bytes), isNot(contains('sealed')));
      expect(String.fromCharCodes(stored.bytes), isNot(contains('Contract')));
    }
    await phone.back();

    // Access is taken away and given again
    drive.hasAccess = false;
    await phone.openBackup();
    await phone.tap('Back up now');
    await phone.tap('Connect again');
    drive.hasAccess = true;
    final folder = Map.of(drive.folder);
    drive.folder.clear();
    await phone.tap('Choose folder', last: true);
    await phone.see('another account');
    await phone.back();
    drive.folder.addAll(folder);
    await phone.tap('Choose folder', last: true);
    await phone.see('Logout');
    await phone.wait(1500);
    expect(Vault.instance.status.value.state, BackupState.idle);

    // Another phone, where the Drive app has other IDs
    await phone.tap('Logout');
    await phone.tap('Yes, logout');
    await phone.see('Connect Telegram');
    FakeDriveApp(folder: drive.folder, phone: 2).install();
    await phone.tap('Use Google Drive instead');
    await phone.tap('Choose folder', last: true);
    await phone.see('Forgot password');
    // Not into the code of the page before, which is still sliding out
    await phone.wait(700);
    await phone.type(0, 'first password 1');
    await phone.tap('Log in', last: true);
    await phone.see('Contract');

    final opened = <Uint8List>[];
    mockPlugin('app.database.vault/file_opener', (call) {
      final path = (call.arguments as Map)['filePath'] as String;
      opened.add(File(path).readAsBytesSync());
      return {'resultType': 'done', 'message': 'done'};
    });
    await phone.tap('Contract');
    await phone.see('Signed and sealed.');
    expect(copiesOnPhone(phone.directory), isEmpty);
    await phone.openInAnotherApp();
    expect(opened.single, file.readAsBytesSync());
  });
}
