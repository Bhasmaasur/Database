@Timeout(Duration(minutes: 5))
library;

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:database/main.dart' as app;
import 'package:database/vault/stores/drive_store.dart';
import 'package:database/vault/vault.dart';
import 'package:material_ui/material_ui.dart';

import '../vault/fake_drive.dart';
import 'app_driver.dart';

/// Needs, from the `rust` folder:
///   cargo build --release -p database-frb --features flutter
void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('Google Drive, from set-up to deleting everything', (
    tester,
  ) async {
    final phone = await AppDriver.start(tester);
    HttpOverrides.global = null;
    final drive = await FakeDrive.start();
    addTearDown(drive.stop);
    DriveStore.newDio = drive.dio;

    var isRegistered = false;
    mockPlugin('app.database.vault/drive_auth', (call) {
      switch (call.method) {
        case 'identity':
          return {'package': 'app.database.vault', 'sha1': 'BE:3E:F4:14'};
        case 'authorize':
          if (!isRegistered) {
            throw PlatformException(
              code: 'NOT_CONFIGURED',
              message: '8: [8] Unknown error',
            );
          }
          return 'token-1';
      }
      return null;
    });

    app.main();
    await phone.tap('Use Google Drive instead');
    await phone.tap('Is Drive not in that list?');
    await phone.see('app.database.vault');
    await phone.shot('drive_setup');
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -900));
    await phone.tap('Connect Google Drive');
    await phone.see('Google refused the sign-in');
    await phone.see('[8] Unknown error');
    await phone.shot('drive_refused');

    isRegistered = true;
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -1200));
    await phone.tap('Connect Google Drive');
    await phone.see('Set password');
    await phone.type(0, 'first password 1');
    await phone.type(1, 'first password 1');
    await phone.tap(find.widgetWithText(InkWell, 'Set password'), last: true);
    await phone.tap('Continue');

    // A secret
    await phone.tap('Preserve account credentials');
    await phone.type(0, 'Library card');
    await phone.type(1, 'reader');
    await phone.type(2, 'hunter2');
    await phone.shot('secret');
    await phone.tap('Save', last: true);
    await phone.see('Library card');
    await phone.wait(3000);
    expect(drive.files, isNotEmpty);
    for (final file in drive.contents.values) {
      expect(String.fromCharCodes(file), isNot(contains('hunter2')));
      expect(String.fromCharCodes(file), isNot(contains('Library')));
    }

    // Google cannot be reached
    drive.failures.addAll(
      List.filled(500, (status: 503, reason: 'backendError')),
    );
    await phone.tap(find.byTooltip('Add item'));
    await phone.tap('Save locations of real-world items');
    await phone.type(0, 'Spare key');
    await phone.type(1, 'Under the pot');
    await phone.tap('Save', last: true);
    await phone.see('Spare key');
    await phone.openSettings();
    await phone.see('Waiting for a connection', seconds: 60);
    await phone.shot('drawer_offline');
    await phone.openBackup();
    await phone.shot('backup_offline');
    drive.failures.clear();
    await phone.tap('Back up now');
    await phone.see('Everything is backed up');
    await phone.back();

    expect(find.text('About'), findsNothing);
    expect(find.text('Help & Support'), findsNothing);
    await phone.openBackup();
    await phone.tap('How backup works');
    await phone.shot('how_backup_works');
    await phone.back();
    await phone.back();
    await phone.tap('Account');
    await phone.tap('Delete everything');
    await phone.shot('delete_everything');
    // The button waits, so that nobody presses it by accident.
    await phone.gone('Delete everything (');
    await phone.tap('Delete everything', last: true);
    await phone.see('Connect Telegram');
    expect(drive.files, isEmpty);
    expect(Vault.instance.connection, isNull);
  });
}
