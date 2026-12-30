import 'dart:async';
import 'dart:ui' as ui;

import 'package:dbui_components/dbui_components.dart';
import 'package:vault_strings/vault_strings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:database/services/pdf/pdf_engine.dart';
import 'package:database/ui/tools/catalog.dart';
import 'package:database/ui/tools/pdf_tool.dart';
import 'package:database/ui/tools/page_images.dart';
import 'package:database/ui/tools/tools_tab.dart';
import 'package:database/utils/refresh_queue.dart';
import 'package:material_ui/material_ui.dart';

class _Preview implements OpenPdf {
  @override
  final pages = const [Size(600, 800), Size(100, 4000)];
  final widths = <int>[];
  bool fail = true;
  @override
  Future<ui.Image> render(int page, {required int width}) async {
    widths.add(width);
    if (fail) throw StateError('Page unavailable');
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawColor(const Color(0xff119977), ui.BlendMode.src);
    final picture = recorder.endRecording();
    final image = picture.toImageSync(20, 20);
    picture.dispose();
    return image;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('Tools exposes exactly 19 cards, including both password actions', () {
    final cards = Shelf.values.expand((group) => group.cards).toList();
    expect(cards.map((card) => card.title), [
      'Open file', 'Scan', 'AI eraser', 'Organize', 'Merge', 'Split',
      'Crop & resize', 'Cut', 'Compress', 'Annotate', 'eSign', 'Watermark',
      'Images to PDF', 'From Office', 'Web page', 'Text files', 'To Office',
      'PDF to images', 'Passwords',
    ]);
    final passwords = cards.last;
    expect(passwords.commands, [PdfTool.protect, PdfTool.unprotect]);
    expect(passwords.filter('unlock', 'Privacy'), same(passwords));
    expect(passwords.filter('lock', 'Privacy'), same(passwords));
    expect(cards[6].commands, [PdfTool.crop, PdfTool.resize]);
    for (final group in Shelf.values) {
      for (final card in group.forViewer()) {
        expect(cards, contains(card));
      }
      for (final card in group.cards) {
        expect(card.filter('compare', group.title), isNull);
        expect(card.filter('billing', group.title), isNull);
        expect(card.filter('redact', group.title), isNull);
      }
    }
  });


  testWidgets(
    'failed preview can be retried and a cached page avoids another render',
    (tester) async {
      final doc = _Preview();
      final images = PageImages(doc);
      expect(images.previewWidth(1, 3600), lessThanOrEqualTo(200));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: PagePicture(images: images, page: 0)),
        ),
      );
      await tester.pumpAndSettle();
      expect(doc.widths.length, 2);
      expect(doc.widths.last, doc.widths.first ~/ 2);
      doc.fail = false;
      await tester.tap(find.byTooltip('Retry page preview'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Retry page preview'), findsNothing);
      expect(doc.widths.length, 3);
      final image = await images.of(0, doc.widths.first);
      image.dispose();
      expect(doc.widths.length, 3);
      images.close();
      await expectLater(images.of(0, 200), throwsStateError);
    },
  );
  test('a burst of folder events completes in two serial reads', () async {
    final queue = RefreshQueue();
    var reads = 0, active = 0;
    final gate = Completer<void>();
    Future<void> read() async {
      expect(++active, 1);
      reads++;
      await gate.future;
      active--;
    }

    final calls = List.generate(100, (_) => queue.run(read));
    expect(reads, 1);
    gate.complete();
    await Future.wait(calls);
    expect(reads, 2);
    expect(active, 0);
    await expectLater(
      queue.run(() async => throw StateError('read')),
      throwsStateError,
    );
    await queue.run(read);
    expect(reads, 3);
  });

  for (final width in [320.0, 390.0, 850.0]) {
    testWidgets('Tools search, reset and category selection at width $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 840);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: ComponentTheme.lightTheme(app: ComponentApp.database),
          localizationsDelegates: StringsLocalizations.localizationsDelegates,
          supportedLocales: const [Locale('en')],
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(width == 320 ? 1.6 : 1)),
              child: Scaffold(body: ToolsTab(onUploadFiles: (_) async => true)),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('AI eraser'), findsOneWidget);
      await tester.enterText(find.byType(EditableText), 'remove watermark');
      await tester.pumpAndSettle();
      expect(find.text('AI eraser'), findsOneWidget);
      expect(find.text('1 result'), findsOneWidget);
      await tester.ensureVisible(find.text('Pages').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pages').first);
      await tester.pumpAndSettle();
      expect(find.text('Merge'), findsOneWidget);
      expect(find.text('AI eraser'), findsNothing);
      await tester.ensureVisible(find.text('All').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('All').first);
      await tester.pumpAndSettle();
      expect(find.text('AI eraser'), findsOneWidget);
    });
  }
}
