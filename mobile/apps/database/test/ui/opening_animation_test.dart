import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:database/ui/opening/logo_drawing.dart';
import 'package:database/ui/opening/opening_animation.dart';
import 'package:material_ui/material_ui.dart';

Future<ui.Image> _picture(Size size, void Function(Canvas) paint) async {
  final recorder = ui.PictureRecorder();
  paint(Canvas(recorder));
  final picture = recorder.endRecording();
  final image = await picture.toImage(size.width.round(), size.height.round());
  picture.dispose();
  return image;
}

void main() {
  test('the drawn logo looks like the picture of it', () async {
    final codec = await ui.instantiateImageCodec(
      await File('../../../art/logo.png').readAsBytes(),
      targetWidth: 512,
    );
    final given = (await codec.getNextFrame()).image;
    final drawn = await _picture(const Size(512, 512), (canvas) {
      const all = Rect.fromLTWH(0, 0, LogoDrawing.size, LogoDrawing.size);
      canvas
        ..scale(.5)
        ..drawRect(all, Paint()..shader = LogoDrawing.ground(all))
        ..translate(LogoDrawing.middle.dx, LogoDrawing.middle.dy)
        ..scale(LogoDrawing.zoom)
        ..translate(-LogoDrawing.zoomMiddle.dx, -LogoDrawing.zoomMiddle.dy);
      LogoDrawing.paintBehind(canvas, LogoDrawing.places);
      LogoDrawing.paintFront(canvas, LogoDrawing.places.first);
    });
    final a = (await given.toByteData())!, b = (await drawn.toByteData())!;
    given.dispose();
    drawn.dispose();
    codec.dispose();
    var different = 0;
    for (var i = 0; i < a.lengthInBytes; i += 4) {
      var difference = 0;
      for (var c = 0; c < 3; c++) {
        difference += (a.getUint8(i + c) - b.getUint8(i + c)).abs();
      }
      if (difference > 60) different++;
    }
    expect(different / (512 * 512), lessThan(.004));
  });

  test('the front sheet becomes the app', () async {
    const size = Size(360, 800);
    Future<int> visible(int milliseconds) async {
      final image = await _picture(size, (canvas) {
        LogoOpening(
          AlwaysStoppedAnimation(
            milliseconds / OpeningAnimation.duration.inMilliseconds,
          ),
        ).paint(canvas, size);
      });
      final data = (await image.toByteData())!;
      image.dispose();
      var clear = 0;
      for (var i = 3; i < data.lengthInBytes; i += 4) {
        if (data.getUint8(i) == 0) clear++;
      }
      return (clear * 100 / (size.width * size.height)).round();
    }

    // How much of the app can be seen, in percent
    expect(await visible(0), 0);
    expect(await visible(420), 0);
    expect(await visible(540), 0);
    expect(await visible(OpeningAnimation.duration.inMilliseconds), 100);
  });

  final painting = find.byWidgetPredicate(
    (widget) => widget is CustomPaint && widget.painter is LogoOpening,
  );

  testWidgets('opens once and reports the unobscured frame only once', (
    tester,
  ) async {
    var shown = 0;
    Widget opening() => OpeningAnimation(
      onShown: () {
        expect(painting, findsNothing);
        shown++;
      },
      child: const ColoredBox(color: Colors.white),
    );
    await tester.pumpWidget(opening());
    expect(painting, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 200));
    expect(shown, 0);
    await tester.pumpAndSettle(const Duration(milliseconds: 16));
    expect(shown, 1);
    await tester.pumpWidget(opening());
    expect(painting, findsNothing);
    expect(shown, 1);
  });

  testWidgets('a tap skips the intro without acting on the app', (
    tester,
  ) async {
    var taps = 0;
    var shown = 0;
    await tester.pumpWidget(
      OpeningAnimation(
        onShown: () => shown++,
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: GestureDetector(
            onTap: () => taps++,
            child: const ColoredBox(color: Colors.white),
          ),
        ),
      ),
    );
    await tester.tapAt(const Offset(20, 20));
    await tester.pump();
    expect(taps, 0);
    expect(painting, findsNothing);
    expect(shown, 1);
    await tester.tapAt(const Offset(20, 20));
    expect(taps, 1);
  });

  testWidgets('holds the logo without ticking until the vault is ready', (
    tester,
  ) async {
    var shown = 0;
    Widget opening(Widget? child) =>
        OpeningAnimation(onShown: () => shown++, child: child);
    await tester.pumpWidget(opening(null));
    await tester.pumpAndSettle();
    final paint = tester.widget<CustomPaint>(painting).painter! as LogoOpening;
    expect(paint.time.value, LogoOpening.complete);
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pump(const Duration(seconds: 8));
    expect(shown, 0);
    await tester.pumpWidget(opening(const SizedBox.expand()));
    await tester.pumpAndSettle(const Duration(milliseconds: 16));
    expect(painting, findsNothing);
    expect(shown, 1);
  });

  testWidgets('skipping before readiness never opens a blank page', (
    tester,
  ) async {
    var shown = 0;
    Widget opening(Widget? child) =>
        OpeningAnimation(onShown: () => shown++, child: child);
    await tester.pumpWidget(opening(null));
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(painting, findsOneWidget);
    expect(shown, 0);
    await tester.pumpWidget(opening(const SizedBox.expand()));
    expect(painting, findsNothing);
    expect(shown, 1);
  });

  testWidgets('reduced motion reveals the ready app immediately', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    var shown = 0;
    await tester.pumpWidget(
      OpeningAnimation(onShown: () => shown++, child: const SizedBox.expand()),
    );
    expect(painting, findsNothing);
    expect(shown, 1);
    expect(tester.binding.transientCallbackCount, 0);
  });

  // Saves the pictures to look at: FRAMES=/some/folder flutter test ...
  final folder = Platform.environment['FRAMES'];
  test('saves pictures', skip: folder == null, () async {
    await Directory(folder!).create(recursive: true);
    const size = Size(360, 800);
    final milliseconds = OpeningAnimation.duration.inMilliseconds;
    for (var i = 0; i * 25 <= milliseconds; i++) {
      final image = await _picture(size, (canvas) {
        canvas.drawColor(const Color(0xFFF4F4F4), BlendMode.src);
        LogoOpening(
          AlwaysStoppedAnimation(i * 25 / milliseconds),
        ).paint(canvas, size);
      });
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      await File(
        '$folder/${'$i'.padLeft(3, '0')}.png',
      ).writeAsBytes(png!.buffer.asUint8List());
    }
  });
}
