@Timeout(Duration(minutes: 6))
library;

import 'package:dbui_components/dbui_components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:database/main.dart' as app;
import 'package:database/pages/model/block.dart';
import 'package:database/pages/page_store.dart';
import 'package:database/pages/ui/block_view.dart';
import 'package:database/services/collections/collections_service.dart';
import 'package:database/services/files/sync/models/file.dart';
import 'package:material_ui/material_ui.dart';

import '../pages/keyboard.dart';
import 'app_driver.dart';

extension on AppDriver {
  Future<void> tool(String label) async {
    final tip = find.byTooltip(label);
    await tester.ensureVisible(tip);
    await wait(200);
    await tester.tap(tip);
    await wait(500);
  }
}

void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('pages', (tester) async {
    final phone = await AppDriver.start(tester);
    final store = PageStore.instance;
    final keyboard = TestKeyboard(tester);

    List<String> blocks(String title) => [
      for (final page in store.pages)
        if (page.name == title) page.words,
    ];
    Future<List<DatabaseFile>> files() => CollectionService.instance.getAllFiles();
    Future<void> uploaded() async {
      final until = DateTime.now().add(const Duration(seconds: 30));
      while (store.pages.any((page) => page.isWaiting || page.file == null)) {
        if (DateTime.now().isAfter(until)) fail('Still waiting');
        await phone.wait(200);
      }
    }

    app.main();
    await phone.tap('Use without an account');
    await phone.tap('Use without backup', last: true);
    await phone.see('Upload important files');
    await phone.openTab('Pages');
    await phone.see('Write notes, plans');
    expect(find.text('Expenses'), findsNothing);
    await phone.shot('empty');

    // A page with most kinds of blocks
    await phone.tap(find.widgetWithText(ButtonComponent, 'New page'));
    await phone.wait(600);
    await phone.shot('new_page');
    await keyboard.write('Trip to Goa');
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await phone.wait(400);
    await keyboard.write('We leave on **Friday** after work.\n');
    await keyboard.write('# Packing\n');
    await keyboard.write('[] Passport\nCharger\nSun glasses\n\n');
    await phone.shot('typed');
    expect(find.text('Trip to Goa'), findsWidgets);
    expect(blocks('Trip to Goa').single, contains('Charger'));

    await keyboard.write('- Beach\nMarket\n');
    await phone.tool('Move in');
    await keyboard.write('Spices\nCashews');
    await phone.shot('list');
    await keyboard.write('\n');
    // Twice: out, and then no list
    await keyboard.write('\n\n');
    await keyboard.write('/cal');
    await phone.see('Callout');
    await phone.shot('offers');
    await phone.tap('Callout', last: true);
    await keyboard.write('Book the train early');
    await keyboard.write('\n---');
    await keyboard.write('> Ideas');
    await keyboard.write('\nDolphin tour');
    await phone.shot('callout');

    // Marked text in colour, then a wrong step and back
    await keyboard.mark(0, 7);
    await phone.shot('marked');
    await phone.tool('Bold');
    await phone.tool('Colour');
    await phone.wait(400);
    await phone.shot('colours');
    await phone.tap(find.bySemanticsLabel('Blue').first);
    await phone.wait(500);
    await keyboard.write('X');
    await phone.tap(find.byTooltip('Undo'));
    await phone.see('Dolphin tour');

    // Another page in it, and a picture
    await phone.tool('Close the keyboard');
    final bottom = tester.getSize(find.byType(Scaffold).last).height - 120;
    await tester.tapAt(Offset(200, bottom));
    await phone.wait(600);
    await phone.shot('end');
    await keyboard.write('/page');
    await phone.tap('A page in this one');
    await phone.see('New page');
    await phone.wait(700);
    await keyboard.write('Hotels');
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await phone.wait(300);
    await keyboard.write('Sea View\nPalm House');
    await phone.shot('sub_page');
    await phone.back();
    await phone.see('Hotels');
    pickNext([await takePhoto('${phone.directory.path}/Beach.png')]);
    await phone.tool('Image');
    await phone.tap('From this phone');
    await phone.see(find.byType(BlockList));
    await phone.wait(2500);
    await phone.shot('picture');
    await phone.back();
    await uploaded();
    await phone.shot('tab');

    // What is in the vault: two pages and a picture, of which the lists show one page
    expect((await files()).where((file) => file.isPage).length, 2);
    expect((await files()).where((file) => file.isPagePart).length, 1);
    await phone.openTab('Home');
    await phone.see('Trip to Goa');
    expect(find.text('Hotels'), findsNothing);
    expect(find.text('Beach.png'), findsNothing);
    await phone.shot('home');

    // From the backup again, with everything
    await phone.tap('Trip to Goa');
    await phone.see('Packing');
    final info = store.pages.firstWhere((page) => page.name == 'Trip to Goa');
    final content = await store.open(info.id);
    final kinds = {for (final block in content.blocks) block.type};
    expect(
      kinds,
      containsAll([
        BlockType.heading1,
        BlockType.todo,
        BlockType.bullet,
        BlockType.callout,
        BlockType.divider,
        BlockType.toggle,
        BlockType.page,
        BlockType.image,
      ]),
    );
    expect(
      content.blocks.first.text.runs.any(
        (run) => run.text == 'Friday' && run.ink.bold,
      ),
      isTrue,
    );
    await phone.shot('again');
    await phone.tap(find.text('Passport'));
    await phone.wait(300);
    await tester.tap(find.bySemanticsLabel('Block').first);
    await phone.wait(700);
    await phone.shot('block_menu');
    await phone.tap('Select more blocks');
    await phone.wait(400);
    await phone.tap(find.text('Charger', findRichText: true));
    await phone.shot('selected');
    await phone.tool('Move down');
    await phone.tap('2 blocks');
    await phone.tap(find.byTooltip('More'));
    await phone.shot('menu');
    await phone.tap('Icon', last: true);
    await phone.wait(500);
    await phone.shot('icons');
    await phone.type(-1, 'beach');
    await phone.tap(find.bySemanticsLabel(RegExp('^beach')).first);
    await phone.tap(find.byTooltip('More'));
    await phone.tap('Cover', last: true);
    await phone.shot('covers');
    await phone.tap(find.bySemanticsLabel('Cover sea'));
    await phone.wait(500);
    await phone.shot('covered');
    await phone.back();
    await uploaded();
    await phone.shot('home_icon');

    await phone.openTab('Pages');
    await phone.type(0, 'palm');
    await phone.see('Palm House');
    await phone.shot('found');
    await phone.type(0, '');
    await phone.wait(300);

    // To the trash with everything in it, and back
    await tester.longPress(find.text('Trip to Goa').last);
    await phone.wait(700);
    await phone.shot('page_menu');
    await phone.tap('Delete', last: true);
    await phone.see('the page in it');
    await phone.tap('Move to trash');
    await phone.see('Write notes, plans');
    expect((await files()).where((f) => f.isPage || f.isPagePart), isEmpty);
    expect(
      copiesOnPhone(phone.directory).where((f) => f.contains('draft')),
      isEmpty,
    );
  });

  testWidgets('smart tables', (tester) async {
    final phone = await AppDriver.start(tester);
    final store = PageStore.instance;
    final keyboard = TestKeyboard(tester);
    Future<void> press(String label) =>
        phone.tap(find.widgetWithText(ButtonComponent, label), last: true);

    app.main();
    await phone.tap('Use without an account');
    await phone.tap('Use without backup', last: true);
    await phone.see('Upload important files');
    await phone.openTab('Pages');
    await phone.tap(find.byTooltip('New page'));
    await phone.wait(400);
    await phone.shot('sheet');
    await phone.tap('Templates');
    await phone.wait(400);
    await phone.shot('templates');
    await phone.tap('Expenses');
    await phone.see('By kind');
    await phone.shot('table_empty');

    Future<void> add(String name, String amount, String kind) async {
      await phone.tap(find.byTooltip('New entry'));
      await phone.wait(500);
      await keyboard.write(name);
      await phone.tap(find.text('Empty').first);
      await phone.wait(500);
      await keyboard.write(amount);
      await press('Done');
      await phone.tap(find.text('Empty').first);
      await phone.wait(500);
      if (name == 'Rice') await phone.shot('options');
      await phone.tap(find.text(kind).last);
      await phone.wait(500);
      await phone.tap(find.text('Empty').first);
      await phone.wait(500);
      if (name == 'Rice') await phone.shot('date');
      await phone.tap(find.text('12').last);
      await phone.wait(300);
      await phone.tap(find.textContaining('12 ').last);
      await phone.wait(500);
      if (name == 'Rice') await phone.shot('entry');
      await phone.back();
    }

    await add('Rice', '420.5', 'Food');
    await add('Train', '1250', 'Travel');
    await add('Cinema', '300', 'Fun');
    await phone.see('1,970.5');
    await phone.shot('table');

    // Sideways, with the names staying where they are
    await tester.drag(find.text('Train'), const Offset(-180, 0));
    await phone.wait(600);
    await phone.shot('table_sideways');
    await tester.drag(find.text('Train'), const Offset(300, 0));
    await phone.wait(600);

    // As a board, where a card is dragged to another column
    await phone.tap('By kind');
    await phone.wait(400);
    await phone.shot('board');
    final finger = await tester.startGesture(
      tester.getCenter(find.text('Rice')),
    );
    await phone.wait(700);
    final home = tester.getCenter(find.text('Home').first);
    await finger.moveTo(home + const Offset(-60, 30));
    await phone.wait(100);
    await finger.moveTo(home + const Offset(0, 40));
    await phone.wait(300);
    await phone.shot('board_drag');
    await finger.up();
    await phone.wait(600);
    final table = (await store.open(store.pages.first.id)).table!;
    final kind = table.fields.firstWhere((field) => field.name == 'Kind');
    final rice = table.entries.firstWhere((entry) => entry.name == 'Rice');
    expect(kind.option(rice.values[kind.id])!.name, 'Home');

    // The settings of a view, a filter, and more views
    await phone.tap('All');
    await phone.tap(find.bySemanticsLabel('View').last);
    await phone.shot('view');
    await phone.tap('Filters');
    await press('Add a filter');
    await phone.shot('filter_field');
    await phone.tap('Amount', last: true);
    await phone.tap('is more than');
    await phone.wait(400);
    await keyboard.write('400');
    await press('Done');
    await phone.shot('filters');
    await phone.back();
    await phone.back();
    await phone.see('Amount is more than 400');
    expect(find.text('Cinema'), findsNothing);
    await phone.shot('filtered');
    for (final (label, shot) in [
      ('Calendar', 'calendar'),
      ('Gallery', 'gallery'),
      ('List', 'list'),
    ]) {
      await phone.tap(find.bySemanticsLabel('New view'));
      await phone.tap(label, last: true);
      await phone.wait(500);
      await phone.shot(shot);
    }

    // Writing in an entry, and another field
    await phone.tap('Cinema');
    await phone.wait(500);
    await tester.tapAt(const Offset(200, 700));
    await phone.wait(500);
    await keyboard.write('With **Asha**\n[] Buy tickets');
    await phone.shot('entry_page');
    await phone.tool('Close the keyboard');
    await phone.tap('New field');
    await phone.shot('field_types');
    await phone.tap('Checkbox');
    await phone.wait(500);
    await press('Done');
    await phone.see('Checkbox');
    await phone.back();
    await phone.shot('list_after');
    await phone.tap(find.byTooltip('More'));
    await phone.shot('table_menu');
    await phone.tap('Lock');
    await phone.wait(500);
    expect(find.byTooltip('New entry'), findsNothing);
    await phone.back();
    await phone.wait(1500);

    final saved = (await store.open(store.pages.first.id)).table!;
    final cinema = saved.entries.firstWhere((entry) => entry.name == 'Cinema');
    expect(cinema.blocks.map((block) => block.text.text), [
      'With Asha',
      'Buy tickets',
    ]);
    expect(saved.layouts.length, 6);

    // The other templates open too.
    for (final name in ['Tasks', 'Habits', 'Reading list', 'Journal']) {
      await phone.tap(find.byTooltip('New page'));
      await phone.tap('Templates');
      await phone.tap(name, last: true);
      await phone.wait(700);
      await phone.shot(name.toLowerCase().replaceAll(' ', '_'));
      await phone.back();
      await phone.wait(300);
    }
    await phone.see('Reading list');
    await phone.shot('tab_full');

    // A table in a page, with its first entries
    await phone.tap(find.widgetWithText(GestureDetector, 'Journal').last);
    await phone.see('How was today');
    await tester.tapAt(const Offset(200, 780));
    await phone.wait(500);
    await keyboard.write('/smart');
    await phone.tap('Smart table', last: true);
    await phone.see('New table');
    await phone.wait(700);
    await keyboard.write('Guests');
    await phone.tap(find.byTooltip('New entry'));
    await phone.wait(600);
    await keyboard.write('Asha');
    await phone.back();
    await phone.back();
    await phone.see('Asha');
    await phone.shot('table_in_page');

    // Everything in the dark
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await phone.wait(600);
    await phone.shot('dark_page');
    await phone.back();
    await phone.wait(500);
    await phone.shot('dark_tab');
    await phone.tap('Tasks', last: true);
    await phone.wait(900);
    await phone.shot('dark_board');
    await phone.tap('All');
    await phone.shot('dark_table');
    await phone.tap('Tap me to open the task');
    await phone.wait(600);
    await phone.shot('dark_entry');
  });
}
