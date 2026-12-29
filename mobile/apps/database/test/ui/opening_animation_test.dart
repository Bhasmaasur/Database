import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:database/ui/opening/logo_drawing.dart';
import 'package:database/ui/opening/opening_animation.dart';
import 'package:material_ui/material_ui.dart';

Future<ui.Image> _picture(Size size, void Function(Canvas) paint) {
  final recorder = ui.PictureRecorder();
  paint(Canvas(recorder));
  return recorder.endRecording().toImage(
    size.width.round(),
    size.height.round(),
  );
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
      var clear = 0;
      for (var i = 3; i < data.lengthInBytes; i += 4) {
        if (data.getUint8(i) == 0) clear++;
      }
      return (clear * 100 / (size.width * size.height)).round();
    }

    // How much of the app can be seen, in percent
    expect(await visible(0), 0);
    expect(await visible(1100), 0);
    expect(await visible(1240), 0);
    expect(await visible(1700), 100);
  });

  testWidgets('opens up to the app, and lets it be used', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      OpeningAnimation(
        ready: Future.value(),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: GestureDetector(
            onTap: () => taps++,
            child: const ColoredBox(color: Color(0xFFFFFFFF)),
          ),
        ),
      ),
    );
    final painting = find.byWidgetPredicate(
      (widget) => widget is CustomPaint && widget.painter is LogoOpening,
    );
    await tester.pump();
    expect(painting, findsOneWidget);

    // A tap skips the rest instead of reaching the app that is still hidden.
    await tester.tapAt(const Offset(20, 20));
    expect(taps, 0);
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(painting, findsNothing);
    await expectLater(OpeningAnimation.shown, completes);
    await tester.tapAt(const Offset(20, 20));
    expect(taps, 1);
  });

  testWidgets('waits for late frames, but not forever', (tester) async {
    final painting = find.byWidgetPredicate(
      (widget) => widget is CustomPaint && widget.painter is LogoOpening,
    );
    double time() =>
        ((tester.widget(painting) as CustomPaint).painter! as LogoOpening)
            .time
            .value;
    await tester.pumpWidget(
      OpeningAnimation(ready: Future.value(), child: const SizedBox()),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    expect(time(), lessThan(.05));
    await tester.pump(const Duration(milliseconds: 100));
    expect(time(), lessThan(.05));
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(painting, findsNothing);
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
      await File(
        '$folder/${'$i'.padLeft(3, '0')}.png',
      ).writeAsBytes(png!.buffer.asUint8List());
    }
  });
}
