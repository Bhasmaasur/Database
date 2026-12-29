import 'dart:async';
import 'dart:ui' as ui;

import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> pumpPopupMenu(
  WidgetTester tester,
  Widget child, {
  double width = 420,
  double height = 360,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: ComponentTheme.lightTheme(),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(width: width, height: height, child: child),
        ),
      ),
    ),
  );
}

void main() {
  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('text can be read on the glass of the menu in $mode', (
      tester,
    ) async {
      final boundaryKey = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundaryKey,
          child: MaterialApp(
            theme: ComponentTheme.lightTheme(),
            darkTheme: ComponentTheme.darkTheme(),
            themeMode: mode,
            home: Scaffold(
              backgroundColor: Colors.blue,
              body: Align(
                alignment: Alignment.topLeft,
                child: VaultPopupMenuButton<int>(
                  optionsBuilder: () => const [
                    VaultPopupMenuOption(value: 0, label: 'First'),
                    VaultPopupMenuOption(value: 1, label: 'Second'),
                    VaultPopupMenuOption(value: 2, label: 'Third'),
                    VaultPopupMenuOption(value: 3, label: 'Fourth'),
                  ],
                  onSelected: (_) {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byType(VaultPopupMenuButton<int>));
      await tester.pumpAndSettle();

      // The strong blue of the page shines through, but not so much that it gets in the way.
      final thirdRow = tester.getTopLeft(
        find.byKey(const ValueKey('vault-popup-menu-item-2')),
      );
      final colors = mode == ThemeMode.dark
          ? ColorTokens.dark
          : ColorTokens.light;
      final glass = await pixelColor(
        tester,
        boundaryKey,
        thirdRow + const Offset(8, 8),
      );
      expect(
        ColorChoice.contrast(glass, colors.textBase),
        greaterThan(4.5),
        reason: '$glass',
      );
      await tester.pumpAndSettle();
    });
  }

  testWidgets('open popup icons follow theme changes without changing sizes', (
    tester,
  ) async {
    var optionsBuildCount = 0;
    final boundaryKey = GlobalKey();

    Widget app(ThemeMode themeMode) {
      return RepaintBoundary(
        key: boundaryKey,
        child: MaterialApp(
          theme: ComponentTheme.lightTheme().copyWith(
            iconTheme: const IconThemeData(size: 30),
          ),
          darkTheme: ComponentTheme.darkTheme().copyWith(
            iconTheme: const IconThemeData(size: 30),
          ),
          themeMode: themeMode,
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: VaultPopupMenuButton<String>(
                optionsBuilder: () {
                  optionsBuildCount++;
                  return const [
                    VaultPopupMenuOption(
                      value: 'sort',
                      label: 'Sort',
                      secondaryLabel: 'Count',
                      leadingWidget: Icon(Icons.sort),
                      secondaryTrailingWidget: Icon(
                        Icons.info_outline,
                        size: 12,
                      ),
                      isActive: true,
                      activeTrailingWidget: HugeIcon(
                        icon: HugeIcons.strokeRoundedArrowUp02,
                        size: 12,
                        strokeWidth: 3,
                      ),
                    ),
                    VaultPopupMenuOption(
                      value: 'delete',
                      label: 'Delete',
                      leadingWidget: Icon(
                        Icons.delete,
                        color: Colors.red,
                        size: 20,
                      ),
                      trailingWidget: Icon(Icons.chevron_right),
                    ),
                  ];
                },
                onSelected: (_) {},
              ),
            ),
          ),
        ),
      );
    }

    TextStyle iconStyle(IconData icon) {
      return tester
          .widget<RichText>(
            find.descendant(
              of: find.byIcon(icon),
              matching: find.byType(RichText),
            ),
          )
          .text
          .style!;
    }

    await tester.pumpWidget(app(ThemeMode.light));
    await tester.tap(find.byType(VaultPopupMenuButton<String>));
    await tester.pumpAndSettle();

    for (final mode in [ThemeMode.light, ThemeMode.dark, ThemeMode.light]) {
      await tester.pumpWidget(app(mode));
      await tester.pumpAndSettle();
      final colors = mode == ThemeMode.dark
          ? ColorTokens.dark
          : ColorTokens.light;
      final firstRow = tester.getTopLeft(
        find.byKey(const ValueKey('vault-popup-menu-item-0')),
      );
      final glass = await pixelColor(
        tester,
        boundaryKey,
        firstRow + const Offset(100, 8),
      );
      expect(ColorChoice.contrast(glass, colors.textBase), greaterThan(7));

      for (final icon in [
        Icons.sort,
        Icons.info_outline,
        Icons.chevron_right,
      ]) {
        expect(iconStyle(icon).color, colors.textBase);
      }
      expect(iconStyle(Icons.sort).fontSize, IconSizes.small);
      expect(iconStyle(Icons.info_outline).fontSize, 12);
      expect(iconStyle(Icons.chevron_right).fontSize, 30);
      expect(iconStyle(Icons.delete).color, Colors.red);
      expect(iconStyle(Icons.delete).fontSize, 20);

      final arrow = find.descendant(
        of: find.byKey(const ValueKey('vault-popup-menu-item-0')),
        matching: find.byType(HugeIcon),
      );
      expect(IconTheme.of(tester.element(arrow)).color, colors.textBase);
      expect(tester.getSize(arrow), const Size.square(12));
      expect(optionsBuildCount, 1);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'VaultPopupMenuButton ignores async options after anchor unmounts',
    (tester) async {
      final optionsCompleter = Completer<List<VaultPopupMenuOption<String>>>();
      var selected = false;

      await pumpPopupMenu(
        tester,
        VaultPopupMenuButton<String>(
          child: const SizedBox.square(
            key: ValueKey('async-popup-anchor'),
            dimension: 48,
            child: Icon(Icons.more_vert),
          ),
          optionsBuilder: () => optionsCompleter.future,
          onSelected: (_) => selected = true,
        ),
      );

      await tester.tap(find.byKey(const ValueKey('async-popup-anchor')));
      await tester.pump();

      await pumpPopupMenu(tester, const SizedBox.shrink());
      optionsCompleter.complete(const [
        VaultPopupMenuOption(value: 'late', label: 'Late option'),
      ]);
      await tester.pumpAndSettle();

      expect(find.text('Late option'), findsNothing);
      expect(selected, isFalse);
    },
  );

  testWidgets('VaultPopupMenuButton does not select disabled options', (
    tester,
  ) async {
    String? selected;

    await pumpPopupMenu(
      tester,
      VaultPopupMenuButton<String>(
        child: const SizedBox.square(
          key: ValueKey('disabled-popup-anchor'),
          dimension: 48,
          child: Icon(Icons.more_vert),
        ),
        optionsBuilder: () => const [
          VaultPopupMenuOption(
            value: 'processing',
            label: 'Creating stream',
            enabled: false,
          ),
        ],
        onSelected: (value) => selected = value,
      ),
    );

    await tester.tap(find.byKey(const ValueKey('disabled-popup-anchor')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Creating stream'));
    await tester.pumpAndSettle();

    expect(selected, isNull);
    expect(find.text('Creating stream'), findsOneWidget);
  });
}

Future<Color> pixelColor(
  WidgetTester tester,
  GlobalKey boundaryKey,
  Offset point,
) async {
  final boundary =
      boundaryKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  return (await tester.runAsync(() async {
    final image = await boundary.toImage();
    final bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    final offset = (point.dy.toInt() * image.width + point.dx.toInt()) * 4;
    final color = Color.fromARGB(
      bytes.getUint8(offset + 3),
      bytes.getUint8(offset),
      bytes.getUint8(offset + 1),
      bytes.getUint8(offset + 2),
    );
    image.dispose();
    return color;
  }))!;
}
