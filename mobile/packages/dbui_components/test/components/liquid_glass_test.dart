import 'package:dbui_components/dbui_components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _page(Widget child, {ThemeMode mode = ThemeMode.light}) => MaterialApp(
  theme: ComponentTheme.lightTheme(),
  darkTheme: ComponentTheme.darkTheme(),
  themeMode: mode,
  home: Scaffold(
    body: Center(child: SizedBox(width: 300, child: child)),
  ),
);

void main() {
  tearDown(() => LiquidGlass.clarity.value = GlassClarity.clear);

  testWidgets('tinted glass lets less through than clear glass', (
    tester,
  ) async {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      late BuildContext context;
      await tester.pumpWidget(
        _page(
          Builder(
            builder: (inner) {
              context = inner;
              return const SizedBox();
            },
          ),
          mode: mode,
        ),
      );
      await tester.pumpAndSettle();
      for (final kind in [GlassKind.control, GlassKind.panel]) {
        final clear = GlassLook.of(context, kind, clarity: GlassClarity.clear);
        final tinted = GlassLook.of(
          context,
          kind,
          clarity: GlassClarity.tinted,
        );
        expect(tinted.tint.a, greaterThan(clear.tint.a), reason: '$kind $mode');
      }
    }
  });

  testWidgets('glass follows the choice at once', (tester) async {
    await tester.pumpWidget(
      _page(const GlassSurface(child: SizedBox(height: 60))),
    );
    double tint() => tester.widget<RawGlass>(find.byType(RawGlass)).look.tint.a;
    final clear = tint();
    LiquidGlass.clarity.value = GlassClarity.tinted;
    await tester.pump();
    expect(tint(), greaterThan(clear));
  });

  testWidgets('the drop goes where it is tapped and dragged', (tester) async {
    var chosen = 0;
    await tester.pumpWidget(
      _page(
        StatefulBuilder(
          builder: (context, setState) => SegmentedComponent<int>(
            segments: const [(0, 'One'), (1, 'Two'), (2, 'Three')],
            selected: chosen,
            onChanged: (value) => setState(() => chosen = value),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Three').first);
    await tester.pumpAndSettle();
    expect(chosen, 2);

    // Taken along with the finger
    await tester.timedDragFrom(
      tester.getCenter(find.text('Three').first),
      tester.getCenter(find.text('One').first) -
          tester.getCenter(find.text('Three').first),
      const Duration(milliseconds: 400),
    );
    await tester.pumpAndSettle();
    expect(chosen, 0);
  });

  testWidgets('the switch can be tapped and dragged', (tester) async {
    var on = false;
    await tester.pumpWidget(
      _page(
        Center(
          widthFactor: 1,
          child: StatefulBuilder(
            builder: (context, setState) => GlassSwitch(
              value: on,
              onChanged: (value) => setState(() => on = value),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(GlassSwitch));
    await tester.pumpAndSettle();
    expect(on, isTrue);
    await tester.drag(find.byType(GlassSwitch), const Offset(-60, 0));
    await tester.pumpAndSettle();
    expect(on, isFalse);
    // A small push is not enough
    await tester.drag(find.byType(GlassSwitch), const Offset(21, 0));
    await tester.pumpAndSettle();
    expect(on, isFalse);
  });
}
