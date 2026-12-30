import 'dart:io';
import 'dart:ui' as ui;
import 'package:dbui_components/dbui_components.dart';
import 'package:vault_strings/vault_strings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:database/services/pdf/pdf_engine.dart';
import 'package:database/ui/tools/split_page.dart';
import 'package:database/ui/tools/split_plan.dart';
import 'package:database/ui/tools/tool_file.dart';
import 'package:database/ui/tools/tool_page.dart';
import 'package:material_ui/material_ui.dart';

class _Book implements OpenPdf {
  @override
  final pages = List.filled(132, const Size(600, 800));
  @override
  Future<ui.Image> render(int page, {required int width}) async {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawColor(Colors.white, ui.BlendMode.src);
    final pic = recorder.endRecording();
    final image = pic.toImageSync(16, 16);
    pic.dispose();
    return image;
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  test('custom ranges preserve order, boundaries and gaps', () {
    final p = SplitPlan.custom(132, '1-5, 7–8, 10');
    expect(p.selectedPages, 8);
    expect(p.outputs(merge: false), [
      [0, 1, 2, 3, 4],
      [6, 7],
      [9],
    ]);
    expect(p.marked(5), false);
    expect(SplitPlan.custom(132, '132, 1 — 3').outputs(merge: true), [
      [131, 0, 1, 2],
    ]);
  });
  test('bad ranges and intervals fail before assembly', () {
    for (final raw in [
      '',
      ',',
      '1,',
      '-1',
      '1--4',
      '2a',
      '0',
      '8-3',
      '133',
      '1-4,4',
      '1,1',
      '1-3,2-4',
      '99999999999999999999999',
    ]) {
      expect(
        () => SplitPlan.custom(132, raw),
        throwsFormatException,
        reason: raw,
      );
    }
    for (final raw in ['0', '-1', '2.5', '133', '']) {
      expect(() => SplitPlan.every(132, raw), throwsFormatException);
    }
  });
  test('every N, every page and split points handle the final page', () {
    final p = SplitPlan.every(132, '10');
    expect(p.count, 14);
    expect(p.outputs(merge: false).last, [130, 131]);
    expect(SplitPlan.every(1, '1').outputs(merge: false), [
      [0],
    ]);
    expect(SplitPlan.every(1000000, '1').outputs(merge: false).take(2), [
      [0],
      [1],
    ]);
    expect(SplitPlan.at(6, {4, 1}).outputs(merge: false), [
      [0],
      [1, 2, 3],
      [4, 5],
    ]);
  });
  testWidgets(
    'split panel validates, preserves ranges and offers both save choices',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          theme: ComponentTheme.lightTheme(app: ComponentApp.database),
          localizationsDelegates: StringsLocalizations.localizationsDelegates,
          home: SplitPage(
            file: ToolFile.phone(File('example.pdf')),
            document: _Book(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      ToolFrame frame() => tester.widget<ToolFrame>(find.byType(ToolFrame));
      expect(find.text('Pages in this PDF: 132'), findsOneWidget);
      expect(frame().onAction, isNull);
      await tester.enterText(find.byType(EditableText), '133');
      await tester.pumpAndSettle();
      expect(frame().onAction, isNull);
      await tester.enterText(find.byType(EditableText), '1-5, 7-8, 10');
      await tester.pumpAndSettle();
      expect(frame().onAction, isNotNull);
      for (final s in [
        'Every N pages',
        'Every page',
        'Pick visually',
        'Enter ranges',
        'Custom ranges',
      ]) {
        await tester.tap(find.text(s));
        await tester.pumpAndSettle();
      }
      expect(find.textContaining('3 PDFs'), findsOneWidget);
      await tester.tap(find.text('Split'));
      await tester.pumpAndSettle();
      expect(find.text('Save 3 separate PDFs'), findsOneWidget);
      expect(find.text('Merge into one PDF'), findsOneWidget);
    },
  );
}
