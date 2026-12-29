@Timeout(Duration(minutes: 6))
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:database/main.dart' as app;
import 'package:database/pages/page_store.dart';
import 'package:database/services/collections/collections_service.dart';

import 'app_driver.dart';

/// A page goes into a folder by its own menu, also one that is in another page.
void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('pages into folders', (tester) async {
    final phone = await AppDriver.start(tester);
    final store = PageStore.instance;
    final service = CollectionService.instance;

    app.main();
    await phone.tap('Use without an account');
    await phone.tap('Use without backup', last: true);
    await phone.see('Upload important files');

    await service.createCollection('School');
    final notes = PageStore.fresh().copyWith(title: 'Notes');
    final inner = PageStore.fresh().copyWith(title: 'Inner');
    store.save(notes);
    await store.upload(notes.id);
    store.save(inner, parent: notes.id);
    await store.upload(inner.id);

    Future<List<String?>> placeOf(String id) async => [
      for (final folder in await service.foldersOf(store.page(id)!.file!))
        folder.name,
    ];
    Future<void> until(Future<bool> Function() test) async {
      for (var i = 0; i < 80 && !await test(); i++) {
        await phone.wait(250);
      }
      expect(await test(), isTrue);
      await phone.wait(500);
    }

    Future<void> moveToSchool(String page) async {
      await tester.longPress(find.text(page).last);
      await phone.wait(700);
      await phone.tap('Move to', last: true);
      await phone.wait(500);
      await phone.shot('move_$page');
      await phone.tap(find.text('Folder'));
      await phone.see('Moving “$page”');
      await phone.shot('browse_$page');
      await phone.tap('School', last: true);
      await phone.wait(500);
      await phone.tap('Move here');
    }

    await phone.openTab('Pages');
    await phone.see('Notes');
    await moveToSchool('Notes');
    await phone.see('Moved to School');
    expect(await placeOf(notes.id), ['School']);
    // What is in the page goes with it, and stays in it.
    expect(await placeOf(inner.id), ['School']);
    expect(store.page(inner.id)!.parent, notes.id);
    await phone.tap('Undo');
    await until(() async => (await placeOf(notes.id)).isEmpty);
    expect(await placeOf(inner.id), isEmpty);

    // Out of the other page
    await phone.wait(1500);
    await moveToSchool('Inner');
    await phone.see('Moved to School');
    expect(store.page(inner.id)!.parent, isNull);
    expect(await placeOf(inner.id), ['School']);
    expect(await placeOf(notes.id), isEmpty);
    await phone.tap('Undo');
    await until(() async => store.page(inner.id)!.parent == notes.id);
    expect(await placeOf(inner.id), isEmpty);
    await phone.shot('undone');
  });
}
