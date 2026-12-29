import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<void> pump(
    WidgetTester tester,
    Widget page, {
    double textScale = 1,
    bool isBold = false,
    ThemeData? theme,
  }) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? ComponentTheme.lightTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            boldText: isBold,
          ),
          child: child!,
        ),
        home: Scaffold(body: page),
      ),
    );
    await tester.pumpAndSettle();
  }

  Widget rows(int count) => SliverList.builder(
    itemCount: count,
    itemBuilder: (_, index) => SizedBox(height: 60, child: Text('Row $index')),
  );

  AppBarComponent page({
    String title = 'Documents',
    String? subtitle,
    bool isMainPage = false,
    VoidCallback? onBack,
    VoidCallback? onTitleLongPress,
  }) => AppBarComponent(
    key: UniqueKey(),
    title: title,
    subtitle: subtitle,
    isMainPage: isMainPage,
    onBack: onBack,
    onTitleLongPress: onTitleLongPress,
    actions: [
      RoundButtonComponent(
        tooltip: 'Search',
        onTap: () {},
        icon: const HugeIcon(icon: HugeIcons.strokeRoundedSearch01),
      ),
    ],
    slivers: [rows(30)],
  );

  testWidgets('the title gets small when the page is scrolled', (tester) async {
    await pump(tester, page(onBack: () {}));
    final title = find.text('Documents');
    expect(title, findsOneWidget);
    expect(
      tester.widget<Text>(title).style!.fontSize,
      TextStyles.display1.fontSize,
    );
    final before = tester.getRect(find.byTooltip('Search'));

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(title.last).style!.fontSize,
      TextStyles.large.fontSize,
    );
    expect(tester.getRect(find.byTooltip('Search')), before);
    expect(tester.getCenter(title.last).dx, closeTo(180, 1));
  });

  testWidgets('does not stay with half a title', (tester) async {
    await pump(tester, page(onBack: () {}));
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    Future<void> letGoAt(double offset) async {
      position.jumpTo(0);
      await tester.pumpAndSettle();
      await tester.timedDrag(
        find.byType(CustomScrollView),
        Offset(0, -offset),
        const Duration(seconds: 2),
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();
    }

    await letGoAt(22);
    expect(position.pixels, 0);
    await letGoAt(60);
    final collapsed = position.pixels;
    expect(collapsed, greaterThan(40));
    await letGoAt(300);
    expect(position.pixels, greaterThan(200));
  });

  testWidgets('goes back, and main pages do not', (tester) async {
    var went = 0;
    await pump(tester, page(onBack: () => went++));
    await tester.tap(find.byTooltip('Back'));
    expect(went, 1);

    await pump(tester, page(title: 'Files', isMainPage: true));
    expect(find.byTooltip('Back'), findsNothing);
    // The title is beside the button instead of under it.
    expect(
      tester.getCenter(find.text('Files')).dy,
      closeTo(tester.getCenter(find.byTooltip('Search')).dy, 6),
    );
  });

  testWidgets('has room for long titles in large letters', (tester) async {
    for (final isMainPage in [true, false]) {
      await pump(
        tester,
        page(
          title: 'Certificates of the whole family since 1987',
          subtitle: '12 items in this folder and the ones that are in it',
          isMainPage: isMainPage,
          onBack: () {},
        ),
        textScale: 2,
        isBold: true,
      );
      expect(tester.takeException(), isNull);
      expect(
        tester.getBottomLeft(find.textContaining('12 items')).dy,
        lessThanOrEqualTo(tester.getTopLeft(find.text('Row 0')).dy),
      );
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('the title can be held', (tester) async {
    var held = 0;
    await pump(tester, page(onTitleLongPress: () => held++));
    await tester.longPress(find.text('Documents'));
    expect(held, 1);
  });

  testWidgets('follows the theme', (tester) async {
    Color? colorOfTitle() =>
        tester.widget<Text>(find.text('Documents')).style!.color;
    await pump(tester, page());
    final light = colorOfTitle();
    await pump(tester, page(), theme: ComponentTheme.darkTheme());
    expect(colorOfTitle(), isNot(light));
  });

  testWidgets('the bar at the bottom changes pages', (tester) async {
    var selected = 0;
    Widget bar() => StatefulBuilder(
      builder: (context, setState) => Align(
        alignment: Alignment.bottomCenter,
        child: FloatingBarComponent(
          items: const [
            FloatingBarItem(icon: HugeIcons.strokeRoundedHome01, label: 'Home'),
            FloatingBarItem(
              icon: HugeIcons.strokeRoundedFolder01,
              label: 'Folders',
            ),
            FloatingBarItem(
              icon: HugeIcons.strokeRoundedSettings01,
              label: 'Einstellungen',
            ),
          ],
          selected: selected,
          onSelected: (index) => setState(() => selected = index),
          action: const SizedBox.square(dimension: 62),
        ),
      ),
    );
    final semantics = tester.ensureSemantics();
    for (final textScale in [1.0, 2.0]) {
      selected = 0;
      await pump(tester, bar(), textScale: textScale);
      // Only symbols are seen. The names are read out.
      expect(find.text('Folders'), findsNothing);
      final folders = find.bySemanticsLabel('Folders');
      await tester.tap(folders);
      await tester.pumpAndSettle();
      expect(selected, 1);
      expect(
        tester.getSemantics(folders),
        isSemantics(label: 'Folders', isSelected: true, isButton: true),
      );
      expect(tester.takeException(), isNull);
      await tester.longPress(folders);
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Folders'), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 2));
    }
    semantics.dispose();
  });
}
