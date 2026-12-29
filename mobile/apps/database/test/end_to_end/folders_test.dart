@Timeout(Duration(minutes: 5))
library;

import 'dart:io';

import 'package:dbui_components/dbui_components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:database/main.dart' as app;
import 'package:database/services/collections/collections_service.dart';
import 'package:database/services/collections/models/collection.dart';
import 'package:database/services/files/sync/models/file.dart';
import 'package:database/services/trash/trash_service.dart';
import 'package:database/ui/pages/folder_browser_page.dart';
import 'package:database/vault/vault.dart';
import 'package:material_ui/material_ui.dart';

import '../vault/fake_drive_app.dart';
import 'app_driver.dart';

/// Needs the same as drive_folder_test.dart.
void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('folders in folders, on two phones', (tester) async {
    final phone = await AppDriver.start(tester);
    final drive = FakeDriveApp()..install();

    /// Every folder with the names of what is in it.
    Future<Map<String, Set<String>>> folders() async {
      final service = CollectionService.instance;
      final tree = await service.getFolderTree();
      return {
        for (final (folder, _) in tree.list())
          if (folder.type == CollectionType.folder)
            [?tree.placeOf(folder), folder.name].join(' / '): {
              for (final file in await service.getFilesInCollection(folder))
                file.displayName,
            },
      };
    }

    /// The pages below are still there on the computer that runs this.
    Future<void> tap(Object what) => phone.tap(what, last: true);

    Future<void> until(Future<bool> Function() test) async {
      for (var i = 0; i < 60 && !await test(); i++) {
        await phone.wait(250);
      }
      await phone.wait(700);
      expect(await test(), isTrue);
    }

    Future<void> newFolder(String name) async {
      await phone.type(-1, name);
      await tap('Create folder');
      await phone.see(name);
    }

    Future<void> inThisFolder(String what) async {
      await tap(find.byTooltip('Add item'));
      await tap(what);
    }

    Future<void> hold(String name) async {
      await tester.longPress(find.text(name).last);
      await phone.wait(700);
    }

    final browser = find.byType(FolderBrowserPage);
    Finder inBrowser(String text) =>
        find.descendant(of: browser, matching: find.text(text)).hitTestable();

    /// Where the browser is, by its large title.
    String? place() {
      final bars = find.descendant(
        of: browser,
        matching: find.byType(AppBarComponent),
      );
      return bars.evaluate().isEmpty
          ? null
          : (bars.evaluate().last.widget as AppBarComponent).title;
    }

    Future<void> isAt(String name) async {
      for (var i = 0; i < 20 && place() != name; i++) {
        await phone.wait(100);
      }
      if (place() != name) await phone.shot('NOT_THERE');
      expect(place(), name, reason: '${phone.texts()}');
      await phone.wait(500);
    }

    app.main();
    await phone.tap('Use Google Drive instead');
    await phone.tap('Choose folder', last: true);
    await phone.see('Set password');
    await phone.type(0, 'first password 1');
    await phone.type(1, 'first password 1');
    await phone.tap(find.widgetWithText(InkWell, 'Set password'), last: true);
    await phone.tap('Continue');
    await phone.see('Upload important files');

    await phone.openTab('Folders');
    expect(find.text('Collections'), findsNothing);
    await phone.see('No folders yet');
    await phone.shot('folders');
    await tap(find.byTooltip('Create folder'));
    await newFolder('Documents');

    // A main folder with no other to go to
    await hold('Documents');
    await tap(find.text('Move'));
    await phone.see('Moving “Documents”');
    await isAt('Home');
    await phone.see('Already here');
    // It cannot go into itself.
    expect(inBrowser('Documents'), findsNothing);
    await phone.shot('move_only_folder');
    await phone.back();
    expect(browser, findsNothing);
    // It is still selected.
    await phone.see('Rename');
    await phone.back();
    await phone.wait(500);

    // Folders in folders
    await tap(find.byTooltip('Create folder'));
    await newFolder('Bills');
    await tap('Bills');
    await phone.see('This folder is empty');
    await phone.shot('empty_folder');
    await tap(find.byTooltip('Add item'));
    await phone.shot('add_to_folder');
    await tap('New folder');
    await phone.see('New folder in “Bills”');
    await phone.shot('new_folder');
    await newFolder('2026');
    await tap('2026');
    await inThisFolder('New folder');
    await newFolder('Power');

    // A file and a note go where they are added
    final file = File('${phone.directory.path}/January.txt')
      ..writeAsStringSync('Paid.\n' * 100);
    pickNext([file]);
    await inThisFolder('Upload important files');
    await phone.shot('upload');
    await tap('Save');
    await phone.see('January');
    await inThisFolder('Write down thoughts');
    await phone.type(-2, 'Meter number');
    await phone.type(-1, '4711');
    await tap('Save');
    await phone.see('Meter number');
    await phone.shot('folder_in_folder');
    expect((await folders()).keys, [
      'Bills',
      'Bills / 2026',
      'Bills / 2026 / Power',
      'Documents',
    ]);
    expect((await folders())['Bills / 2026'], hasLength(2));

    Future<int> timeOf(String name) async =>
        (await CollectionService.instance.getAllFiles())
            .firstWhere((file) => file.displayName == name)
            .changedTime!;
    final time = await timeOf('January.txt');

    // A file moves into the folder next to it
    await hold('January.txt');
    await phone.shot('file_selected');
    await tap(find.text('Move'));
    await phone.see('Moving “January.txt”');
    // It begins where the file is, and shows what else is there.
    await isAt('2026');
    await phone.see('Already here');
    await phone.see('Meter number');
    await phone.shot('move_from_here');
    await tap('Power');
    await isAt('Power');
    await phone.shot('move_file');
    await tap('Move here');
    await until(() async => (await folders())['Bills / 2026']!.length == 1);
    expect((await folders())['Bills / 2026 / Power'], {'January.txt'});
    // It was moved, but nobody changed it.
    expect(await timeOf('January.txt'), time);
    await phone.see('Moved to Power');
    await phone.shot('moved_with_undo');
    await tap('Undo');
    await until(() async => (await folders())['Bills / 2026']!.length == 2);
    expect((await folders())['Bills / 2026 / Power'], isEmpty);
    await phone.see('Moved back');
    await phone.see('January.txt');
    expect(await timeOf('January.txt'), time);

    // Up and down through the folders, and to the top with one tap
    await hold('January.txt');
    await tap(find.text('Move'));
    await tap('Power');
    await tap(find.byType(BackButtonComponent));
    await isAt('2026');
    await phone.see('Already here');
    await phone.back();
    await isAt('Bills');
    await tap('2026');
    await tap(inBrowser('Home'));
    await isAt('Home');
    await tap('Bills');
    await tap('2026');
    await tap('Power');
    await tap('Move here');
    await until(() async => (await folders())['Bills / 2026']!.length == 1);
    await tap(find.text('Power'));
    await phone.see('January');
    await phone.shot('moved');
    await phone.back();

    // A folder moves with all that is in it, but not into itself
    await tap(find.byType(VaultPopupMenuButton<String>));
    await phone.shot('folder_menu');
    await tap(find.text('Move'));
    await phone.see('Moving “2026”');
    await isAt('Bills');
    expect(inBrowser('2026'), findsNothing);
    await phone.shot('move_folder');
    await phone.back();
    await tap('Documents');
    await tap('Move here');
    await phone.see('Moved to Documents');
    expect((await folders()).keys, contains('Documents / 2026 / Power'));
    await tap('Undo');
    await until(
      () async => (await folders()).containsKey('Bills / 2026 / Power'),
    );
    await tap(find.byType(VaultPopupMenuButton<String>));
    await tap(find.text('Move'));
    await phone.back();
    await tap('Documents');
    await tap('Move here');
    await phone.see('Moved to Documents');
    expect((await folders()).keys, [
      'Bills',
      'Documents',
      'Documents / 2026',
      'Documents / 2026 / Power',
    ]);

    // A new name
    await tap(find.byType(VaultPopupMenuButton<String>));
    await tap('Rename');
    await phone.type(-1, 'Year 2026');
    await tap('Save');
    await phone.see('Year 2026');
    await phone.back();
    await phone.back();
    await phone.see('1 folder');
    await phone.shot('folders_moved');
    await phone.back();

    // The search says where a folder is
    // The home screen has the main folders. What is in them is only there.
    await phone.see('Bills');
    await phone.see('Documents');
    await phone.wait(3000);
    await phone.shot('home');
    for (final elsewhere in [
      'Important',
      'Year 2026',
      'Power',
      'January.txt',
      'Meter number',
    ]) {
      expect(find.text(elsewhere), findsNothing, reason: elsewhere);
    }

    // Files outside of folders are there too, and folders can be made there
    final loose = File('${phone.directory.path}/Loose.txt')
      ..writeAsStringSync('Alone.');
    pickNext([loose]);
    await tap(find.byTooltip('Add item'));
    await phone.shot('add_on_home');
    await tap('Upload important files');
    await phone.see('items stay on the home screen');
    await tap('Save');
    await phone.see('Loose.txt');
    await tap(find.byTooltip('Add item'));
    await tap('New folder');
    await newFolder('Car');
    await phone.wait(1500);
    await phone.shot('home_with_file');

    // Into a folder and back
    await hold('Loose.txt');
    await tap(find.text('Move'));
    await phone.see('Moving “Loose.txt”');
    await phone.see('Already here');
    await phone.shot('move_from_home');
    await tap('Car');
    await tap('Move here');
    await until(() async => (await folders())['Car']!.length == 1);
    await phone.wait(3000);
    expect(find.text('Loose.txt'), findsNothing);
    await tap(find.text('Car'));
    await phone.see('Loose.txt');
    await hold('Loose.txt');
    await tap(find.text('Move'));
    await isAt('Car');
    await phone.back();
    await phone.shot('move_home');
    await tap('Move here');
    await until(() async => (await folders())['Car']!.isEmpty);
    await phone.back();
    await phone.see('Loose.txt');

    // After the arrow, it goes where the screen says
    await hold('Loose.txt');
    await phone.shot('selected_below_message');
    await tap(find.text('Move'));
    await phone.see('Moving “Loose.txt”');
    await tap('Documents');
    await tap('Year 2026');
    await isAt('Year 2026');
    await phone.shot('two_deep');
    await tap(find.byType(BackButtonComponent));
    await isAt('Documents');
    await tap('Move here');
    await until(
      () async => (await folders())['Documents']!.contains('Loose.txt'),
    );
    await tap('Undo');
    await until(() async => (await folders())['Documents']!.isEmpty);
    await phone.see('Loose.txt');

    // Into a folder that is made on the way, and back again
    await hold('Loose.txt');
    await tap(find.text('Move'));
    await tap('Car');
    await tap(find.byTooltip('New folder'));
    await phone.type(-1, 'Insurance');
    await tap('Create folder');
    await phone.wait(1200);
    await isAt('Insurance');
    await phone.shot('made_on_the_way');
    await tap('Move here');
    await until(
      () async =>
          (await folders())['Car / Insurance']?.contains('Loose.txt') ?? false,
    );
    await phone.wait(1500);
    expect(find.text('Loose.txt'), findsNothing);
    await tap('Undo');
    await phone.see('Loose.txt');
    await until(() async => (await folders())['Car / Insurance']!.isEmpty);
    await CollectionService.instance.deleteFolders(null, [
      for (final (folder, _)
          in (await CollectionService.instance.getFolderTree()).list())
        if (folder.name == 'Insurance') folder,
    ], keepFiles: true);
    await phone.wait(1000);

    // The same by editing the file: no folder means the home screen
    Future<void> toggleInEditor(String file) async {
      await hold(file);
      await phone.act('Edit');
      await phone.see('Folders');
      await tap(find.widgetWithText(TagChipComponent, 'Car'));
      await phone.shot('edit_file');
      await tap('Save');
    }

    await toggleInEditor('Loose.txt');
    await until(() async => (await folders())['Car']!.length == 1);
    await phone.wait(3000);
    expect(find.text('Loose.txt'), findsNothing);
    await tap(find.text('Car'));
    await toggleInEditor('Loose.txt');
    await until(() async => (await folders())['Car']!.isEmpty);
    await phone.back();
    await phone.wait(1000);
    await phone.see('Loose.txt');

    // A folder can be held there as well
    await hold('Car');
    await phone.shot('folder_on_home');
    await tap('Delete');
    await until(() async => !(await folders()).containsKey('Car'));
    await phone.wait(3000);
    expect(find.text('Car'), findsNothing);
    await tap('Search your documents');
    await phone.type(0, 'power');
    await phone.see('Documents / Year 2026');
    await phone.shot('search');
    await phone.back();
    await phone.wait(1500);

    // Another phone
    await phone.openSettings();
    await phone.wait(3000);
    expect(Vault.instance.status.value.state, BackupState.idle);
    await tap('Logout');
    await tap('Yes, logout');
    await phone.see('Connect Telegram');
    FakeDriveApp(folder: drive.folder, phone: 2).install();
    await tap('Use Google Drive instead');
    await tap('Choose folder');
    await phone.see('Forgot password');
    // Not into the code of the page before, which is still sliding out
    await phone.wait(700);
    await phone.type(0, 'first password 1');
    await tap('Log in');
    await phone.see('Loose.txt');
    await phone.see('Bills');
    expect(await folders(), {
      'Bills': <String>{},
      'Documents': <String>{},
      'Documents / Year 2026': hasLength(1),
      'Documents / Year 2026 / Power': {'January.txt'},
    });

    // A file that is in several folders ends up in one, and stays important
    await tester.runAsync(() async {
      final service = CollectionService.instance;
      Future<Collection> named(String name) async =>
          (await service.getCollections()).singleWhere(
            (folder) => folder.name == name,
          );
      Future<DatabaseFile> january() async => (await service.getAllFiles())
          .firstWhere((file) => file.displayName == 'January.txt');
      final bills = await named('Bills'), power = await named('Power');
      final important = await service.getOrCreateImportantCollection();
      await service.addToCollection(bills, await january());
      await service.addToCollection(important, await january());
      for (final target in [bills, power]) {
        await service.moveFilesToFolder([await january()], target);
        expect(
          {
            for (final folder in await service.getCollectionsForFile(
              await january(),
            ))
              folder.id,
          },
          {target.id, important.id},
        );
        // It can still be opened.
        await service.getFileKey(await january());
      }
      await service.removeFromCollection(important.id, [await january()]);

      // With its items, a folder goes to the trash
      final old = await service.createCollection('Old');
      final older = await service.createCollection('Older', parent: old);
      await service.moveFilesToFolder([await january()], older);
      await service.deleteFolders(null, [old], keepFiles: false);
      expect((await folders()).keys, isNot(contains('Old')));
      final trashed = await TrashService.instance.getTrashFiles();
      expect(trashed.single.displayName, 'January.txt');
      await TrashService.instance.restore(trashed, power);
      expect((await folders())['Documents / Year 2026 / Power'], {
        'January.txt',
      });
      await expectLater(
        service.moveFolders([await named('Documents')], power),
        throwsArgumentError,
      );
    });

    // Deleting a folder deletes those in it. The files stay, unless one says otherwise.
    await phone.openSettings();
    await phone.openTab('Folders');
    await phone.see('Documents');
    expect(find.text('Uncategorized'), findsNothing);
    await hold('Documents');
    await phone.shot('folder_selected');
    await tap('Delete');
    await phone.see('The 2 folders inside are deleted too');
    await phone.shot('delete_folder');
    await tap('Yes, delete folder');
    await until(() async => (await folders()).length == 1);
    expect(await folders(), {'Bills': <String>{}});
    // An empty one goes without a question, also from its own page
    await tap('Bills');
    await tap(find.byType(VaultPopupMenuButton<String>));
    await tap('Delete');
    await phone.see('No folders yet');
    await phone.shot('no_folders');
    expect(await folders(), isEmpty);
    await phone.back();
    await phone.back();

    // What was in the folders is on the home screen now
    await phone.see('January.txt');
    await phone.see('Meter number');
    await phone.see('Loose.txt');
    await phone.shot('home_without_folders');
  });
}
