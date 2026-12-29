import 'package:dbui_components/dbui_components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('what was held is let go when a sheet opens', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ComponentTheme.lightTheme(),
        home: Builder(
          builder: (context) => Center(
            child: LiquidPress(
              onTap: () {},
              child: GestureDetector(
                onLongPress: () => showBottomSheetComponent<void>(
                  context: context,
                  builder: (_) => const BottomSheetComponent(title: 'Menu'),
                ),
                child: const ColoredBox(
                  color: Colors.white,
                  child: SizedBox(width: 150, height: 100),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    double scale() => tester
        .widgetList<Transform>(
          find.descendant(
            of: find.byType(LiquidTouch).first,
            matching: find.byType(Transform),
          ),
        )
        .map((transform) => transform.transform.getMaxScaleOnAxis())
        .reduce((a, b) => a > b ? a : b);

    final finger = await tester.startGesture(
      tester.getCenter(find.byType(LiquidPress).first),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(scale(), greaterThan(1.01));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Menu'), findsOneWidget);
    // The finger is still there.
    expect(scale(), closeTo(1, .001));
    await finger.up();
    await tester.pumpAndSettle();
    expect(scale(), closeTo(1, .001));
  });
}
