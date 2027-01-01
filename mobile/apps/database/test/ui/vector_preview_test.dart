import 'package:database/ui/viewer/vector_preview.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('switch between a drawing, its source and an invalid edit', (
    tester,
  ) async {
    const svg =
        '<svg viewBox="0 0 8 8"><rect width="8" height="8" fill="red"/></svg>';
    final controller = TextEditingController(text: svg);
    addTearDown(controller.dispose);
    Future<void> waitFor(Finder target) async {
      for (var i = 0; i < 100 && target.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump();
      }
      expect(target, findsOneWidget);
    }

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: VectorPreview(
            source: () => controller.text,
            editor: TextField(controller: controller),
          ),
        ),
      ),
    );
    await waitFor(find.byType(SvgPicture));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
    await tester.tap(find.byTooltip('Switch canvas color'));
    await tester.pump();
    await tester.tap(find.text('Source'));
    await tester.pumpAndSettle();
    expect(controller.text, svg);
    await tester.enterText(find.byType(TextField), '<broken>');
    await tester.tap(find.text('Preview'));
    await waitFor(find.textContaining('Preview unavailable'));
    await tester.tap(find.textContaining('Preview unavailable'));
    await tester.pumpAndSettle();
    expect(controller.text, '<broken>');
  });
}
