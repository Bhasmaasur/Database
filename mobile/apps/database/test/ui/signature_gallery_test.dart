import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:database/services/pdf/pdf_engine.dart';
import 'package:database/services/pdf/signature_matte.dart';
import 'package:database/ui/pages/home_page.dart';
import 'package:database/ui/tools/sign_page.dart';
import 'package:database/ui/tools/tool_file.dart';
import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/components/liquid_selector.dart'
    show LiquidSelector;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:vault_strings/vault_strings.dart';

class _Document implements OpenPdf {
  @override
  final pages = const [Size(600, 800)];
  @override
  Future<ui.Image> render(int page, {required int width}) async {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawColor(Colors.white, ui.BlendMode.src);
    final picture = recorder.endRecording();
    final image = picture.toImageSync(16, 16);
    picture.dispose();
    return image;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Uint8List sample({bool transparent = false, bool blank = false}) {
  final px = Uint8List(320 * 150 * 4);
  for (int y = 0; y < 150; y++) {
    for (int x = 0; x < 320; x++) {
      final pos = (320 * y + x) * 4;
      final paper = 175 + x ~/ 5;
      final ink =
          !blank && x > 48 && x < 275 && y >= 59 + x ~/ 12 && y <= 61 + x ~/ 12;
      px[pos] = ink ? 16 : paper;
      px[pos + 1] = ink ? 40 : paper;
      px[pos + 2] = ink ? 115 : paper;
      px[pos + 3] = transparent && !ink ? 0 : 255;
    }
  }
  return px;
}

void main() {
  for (final clear in [false, true]) {
    test('transparent input $clear preserves fine ink with clear margins', () {
      final cut = extractSignature(sample(transparent: clear), 320, 150)!;
      expect(cut.width, inInclusiveRange(225, 245));
      expect(cut.height, lessThan(45));
      final image = img.decodePng(cut.png)!;
      expect(image.getPixel(0, 0).a, 0);
      expect(image.where((p) => p.a > 180).length, greaterThan(540));
    });
  }
  test('blank paper and empty transparent images have no ink', () {
    expect(extractSignature(sample(blank: true), 320, 150), isNull);
    expect(
      extractSignature(sample(blank: true, transparent: true), 320, 150),
      isNull,
    );
  });
  test('file decoder runs offline and preserves the source', () async {
    final dir = await Directory.systemTemp.createTemp('signature-test');
    addTearDown(() => dir.delete(recursive: true));
    final image = img.Image.fromBytes(
      width: 320,
      height: 150,
      bytes: sample().buffer,
      numChannels: 4,
    );
    final jpg = img.encodeJpg(image, quality: 92);
    final photo = await File('${dir.path}/test.jpg').writeAsBytes(jpg);
    final output = await cleanSignatureFile(photo);
    expect(output, isNotNull);
    expect(img.decodePng(output!.png)!.numChannels, 4);
    expect(await photo.readAsBytes(), jpg);
  });

  Future<void> show(WidgetTester tester, Widget child) async {
    await tester.binding.setSurfaceSize(const Size(340, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: ComponentTheme.lightTheme(app: ComponentApp.database),
        localizationsDelegates: StringsLocalizations.localizationsDelegates,
        home: Scaffold(body: child),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('only Home, Tools and Settings, plus independent Add', (
    tester,
  ) async {
    int selected = 0;
    bool added = false;
    await show(
      tester,
      DatabaseNavigationBar(
        selected: 0,
        onSelected: (i) => selected = i,
        onAdd: () => added = true,
      ),
    );
    final bar = tester.widget<FloatingBarComponent>(
      find.byType(FloatingBarComponent),
    );
    expect(bar.items.map((item) => item.label), ['Home', 'Tools', 'Settings']);
    final tabs = tester.getRect(find.byType(LiquidSelector));
    await tester.tapAt(tabs.center);
    await tester.pumpAndSettle();
    expect(selected, 1);
    await tester.tapAt(tabs.centerRight - Offset(tabs.width / 6, 0));
    await tester.pumpAndSettle();
    expect(selected, 2);
    await tester.tap(find.byType(RoundButtonComponent));
    await tester.pumpAndSettle();
    expect(added, isTrue);
  });
  testWidgets(
    'gallery cancellation can be retried or switched back to Draw and Type',
    (tester) async {
      const channel = MethodChannel('app.database.vault/phone_files');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      int picks = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'pick');
        picks++;
        return [];
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await show(
        tester,
        SignPage(
          file: ToolFile.phone(File('sample.pdf')),
          document: _Document(),
        ),
      );
      await tester.tap(find.text('Gallery'));
      await tester.pumpAndSettle();
      expect(picks, 1);
      expect(find.text('Choose photo'), findsOneWidget);
      await tester.tap(find.text('Choose photo'));
      await tester.pumpAndSettle();
      expect(picks, 2);
      await tester.tap(find.text('Type'));
      await tester.pumpAndSettle();
      expect(find.byType(EditableText), findsOneWidget);
      await tester.tap(find.text('Draw'));
      await tester.pumpAndSettle();
      expect(find.byType(EditableText), findsNothing);
    },
  );
}
