import 'package:dbui_components/dbui_components.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:database/pages/model/block.dart';
import 'package:database/pages/model/page_content.dart';
import 'package:database/pages/model/smart_table.dart';
import 'package:database/pages/model/styled_text.dart';
import 'package:database/pages/page_editor.dart';
import 'package:database/pages/ui/block_view.dart';
import 'package:database/pages/ui/editor_session.dart';
import 'package:database/pages/ui/editor_tools.dart';
import 'package:database/pages/ui/page_style.dart';
import 'package:material_ui/material_ui.dart';

import 'keyboard.dart';

class _Host implements PageHost {
  final opened = <String>[];

  @override
  List<({String id, String name, String icon})> findPages(String words) => [
    if ('hotels'.contains(words.toLowerCase()))
      (id: 'h', name: 'Hotels', icon: '🏨'),
  ];

  @override
  Listenable get news => ValueNotifier(0);

  @override
  Future<SmartTable>? tableIn(String page) => null;

  @override
  Future<List<Block>> makeBlocks(
    BuildContext context,
    BlockType type, {
    bool isSmartTable = false,
  }) async => [
    Block(type: type, data: const {'page': 'h', 'url': 'https://a.b'}),
  ];

  @override
  Future<void> openFile(BuildContext context, Block block) async {}

  @override
  Future<void> openLink(BuildContext context, String link) async =>
      opened.add(link);

  @override
  Future<void> openPage(BuildContext context, String page) async =>
      opened.add(page);

  @override
  ({String name, String icon})? pageName(String id) =>
      (name: 'Hotels', icon: '🏨');

  @override
  Future<bool> releasePages(BuildContext context, List<String> pages) async =>
      true;
}

void main() {
  late PageEditor editor;
  late EditorSession session;
  late _Host host;

  Future<TestKeyboard> open(
    WidgetTester tester, [
    List<Block> blocks = const [],
  ]) async {
    editor = PageEditor(blocks);
    host = _Host();
    session = EditorSession(
      editor: editor,
      host: host,
      style: const PageStyle(colors: ColorTokens.light, isDark: false),
    );
    addTearDown(() {
      session.dispose();
      editor.dispose();
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: ComponentTheme.lightTheme(app: ComponentApp.database),
        home: Builder(
          builder: (context) {
            session
              ..style = PageStyle.of(context, PageContent())
              ..pageContext = context;
            return Scaffold(
              body: Stack(
                children: [
                  CustomScrollView(slivers: [BlockList(session: session)]),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: EditorTools(session: session),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
    return TestKeyboard(tester);
  }

  Future<void> tapOn(WidgetTester tester, Finder what) async {
    // With a pen: Flutter closes the keyboard for a pen by itself, but not
    // for a finger.
    final finger = await tester.startGesture(
      tester.getCenter(what),
      kind: PointerDeviceKind.stylus,
    );
    await tester.pump(const Duration(milliseconds: 60));
    await finger.up();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
  }

  List<String> lines() => [
    for (final block in editor.blocks)
      '${'  ' * block.depth}${block.type.name}:${block.text.text}',
  ];

  testWidgets('writing a page', (tester) async {
    final keyboard = await open(tester);
    await tapOn(tester, find.byType(BlockView).first);
    await keyboard.write('Hello **big** world\n');
    expect(editor.blocks.first.text.runs, const [
      Run('Hello '),
      Run('big', Look(bold: true)),
      Run(' world'),
    ]);
    await keyboard.write('# Packing\n[] Passport\nCharger\n\nDone');
    expect(lines(), [
      'text:Hello big world',
      'heading1:Packing',
      'todo:Passport',
      'todo:Charger',
      'text:Done',
    ]);
    // Between lines
    await tapOn(tester, find.text('Passport', findRichText: true));
    await keyboard.mark(4, 4);
    await keyboard.write('\n');
    expect(lines().sublist(2, 4), ['todo:Pass', 'todo:port']);
    await keyboard.erase();
    // First it is no to-do any more, then it is part of the line above.
    expect(lines().sublist(2, 4), ['todo:Pass', 'text:port']);
    await keyboard.erase();
    expect(lines()[2], 'todo:Passport');
  });

  testWidgets('erasing at the start of lines', (tester) async {
    final keyboard = await open(tester, [
      Block(id: 'a', text: StyledText.plain('One')),
      Block(id: 'b', text: StyledText.plain('Two'), type: BlockType.bullet),
    ]);
    session.type('b', 0);
    await tester.pump();
    await tester.pump();
    await keyboard.erase();
    expect(lines(), ['text:One', 'text:Two']);
    await keyboard.erase();
    expect(lines(), ['text:OneTwo']);
    await keyboard.write('+');
    expect(lines(), ['text:One+Two']);
    await keyboard.erase(3);
    expect(lines(), ['text:OTwo']);
    await keyboard.erase(3);
    expect(lines(), ['text:Two']);
    // Everything marked, and typed over
    await keyboard.mark(0, 3);
    await keyboard.write('New');
    expect(lines(), ['text:New']);
    expect(session.isTyping, isTrue);
  });

  testWidgets('pasting lines', (tester) async {
    final keyboard = await open(tester);
    await tapOn(tester, find.byType(BlockView).first);
    await keyboard.write('Buy: ');
    await keyboard.paste('milk\n- eggs\n- bread');
    expect(lines(), ['text:Buy: milk', 'bullet:eggs', 'bullet:bread']);
    await keyboard.write('!');
    expect(lines().last, 'bullet:bread!');
    await keyboard.paste('one line');
    expect(lines().last, 'bullet:bread!one line');
  });

  testWidgets('/ and @ offer something', (tester) async {
    final keyboard = await open(tester);
    await tapOn(tester, find.byType(BlockView).first);
    await keyboard.write('/head');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Heading 2'), findsOneWidget);
    await tapOn(tester, find.text('Heading 2'));
    await keyboard.write('Plan');
    expect(lines(), ['heading2:Plan']);
    await keyboard.write('\nSee @hot');
    await tester.pump(const Duration(milliseconds: 300));
    await tapOn(tester, find.text('Hotels'));
    await keyboard.write('soon');
    expect(editor.blocks.last.text.runs, const [
      Run('See '),
      Run('Hotels', Look(link: 'page:h')),
      Run(' soon'),
    ]);
    await keyboard.write(' and/or a/b');
    await tester.pump(const Duration(milliseconds: 300));
    expect(session.asked, isNull);
    await keyboard.write('\n/div');
    await tester.pump(const Duration(milliseconds: 300));
    await tapOn(tester, find.text('Divider'));
    await keyboard.write('Below');
    expect(lines().sublist(1).map((line) => line.split(':').first), [
      'text',
      'divider',
      'text',
    ]);
    expect(lines().last, 'text:Below');
  });

  testWidgets('styles from the tools', (tester) async {
    final keyboard = await open(tester);
    await tapOn(tester, find.byType(BlockView).first);
    await keyboard.write('a ');
    await tapOn(tester, find.byTooltip('Bold'));
    await keyboard.write('b');
    await tapOn(tester, find.byTooltip('Bold'));
    await keyboard.write('c');
    expect(editor.blocks.first.text.runs, const [
      Run('a '),
      Run('b', Look(bold: true)),
      Run('c'),
    ]);
    await keyboard.mark(0, 3);
    await tapOn(tester, find.byTooltip('Italic'));
    expect(
      editor.blocks.first.text.runs.every((run) => run.ink.italic == true),
      isFalse,
    );
    expect(editor.blocks.first.text.isAll(0, 3, Mark.italic), isTrue);
    editor.undo();
    await tester.pump();
    expect(editor.blocks.first.text.isAll(0, 3, Mark.italic), isFalse);
  });

  testWidgets('addresses become links that can be tapped', (tester) async {
    final keyboard = await open(tester);
    await tapOn(tester, find.byType(BlockView).first);
    await keyboard.write('https://example.org ok');
    expect(
      editor.blocks.first.text.runs.first,
      const Run('https://example.org', Look(link: 'https://example.org')),
    );
    session.stopTyping();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tapAt(
      tester.getTopLeft(find.byType(BlockView).first) + const Offset(60, 14),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(host.opened, ['https://example.org']);
    expect(session.isTyping, isFalse);
  });

  testWidgets('holding and dragging a block', (tester) async {
    await open(tester, [
      for (final name in ['One', 'Two', 'Three'])
        Block(id: name, text: StyledText.plain(name)),
    ]);
    final one = tester.getCenter(find.byType(BlockView).first);
    final three = tester.getCenter(find.byType(BlockView).last);
    final finger = await tester.startGesture(Offset(60, one.dy));
    await tester.pump(const Duration(milliseconds: 700));
    for (var i = 1; i <= 10; i++) {
      await finger.moveTo(
        Offset(60, one.dy + (three.dy + 14 - one.dy) * i / 10),
      );
      await tester.pump(const Duration(milliseconds: 30));
    }
    await finger.up();
    await tester.pumpAndSettle();
    expect(editor.blocks.map((block) => block.id), ['Two', 'Three', 'One']);

    // Only held: it is marked, and others can be marked too.
    await tester.longPressAt(Offset(60, one.dy));
    await tester.pumpAndSettle();
    expect(editor.selected, {'Two'});
    await tester.tapAt(Offset(60, three.dy));
    await tester.pumpAndSettle();
    expect(editor.selected, {'Two', 'One'});

    // The phone's Back only gives up the selection.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(editor.selected, isEmpty);
    expect(find.byType(BlockView), findsNWidgets(3));

    await tester.longPressAt(Offset(60, one.dy));
    await tester.pumpAndSettle();
    await tester.tapAt(Offset(60, three.dy));
    await tester.pumpAndSettle();
    await tapOn(tester, find.byTooltip('Delete'));
    expect(editor.blocks.map((block) => block.id), ['Three']);
  });

  testWidgets('a long page', (tester) async {
    await open(tester, [
      for (var i = 0; i < 600; i++)
        Block(type: BlockType.values[i % 8], text: StyledText.plain('Line $i')),
    ]);
    expect(find.byType(BlockView).evaluate().length, lessThan(60));
    session.type(editor.blocks[3].id, 0);
    await tester.pump();
    await tester.pump();
    expect(find.byType(TextField), findsOneWidget);
  });
}
