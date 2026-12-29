import 'dart:io';
import 'dart:ui' as ui;

import 'package:dbui_components/dbui_components.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Every height has a colour of its own: red says where it is in steps of 8 points.
class _Ruler extends CustomPainter {
  const _Ruler();

  @override
  void paint(Canvas canvas, Size size) {
    for (var y = 0.0; y < size.height; y += 8) {
      canvas.drawRect(
        Rect.fromLTWH(0, y, size.width, 8),
        Paint()..color = Color.fromARGB(255, 20 + (y ~/ 8) * 5 % 230, 128, 90),
      );
    }
  }

  @override
  bool shouldRepaint(_Ruler oldDelegate) => false;
}

/// Glass that changes nothing but the size of what is behind it.
const _lens = GlassLook(
  blur: 0,
  tint: Color(0x00FFFFFF),
  bend: 0,
  dispersion: 0,
  zoom: 1.08,
  rim: 0,
  shade: 0,
  saturation: 1,
  glow: 0,
);

const _frost = GlassLook(blur: 26, tint: Color(0xFFFFFFFF));

/// With --enable-impeller. Glass finds what is behind it, whatever it lies in.
void main() {
  const ruler = CustomPaint(painter: _Ruler(), size: Size(300, 300));
  const glass = SizedBox(
    width: 160,
    height: 48,
    child: RawGlass(look: _lens, radius: 24),
  );
  const ruled = Stack(alignment: Alignment.center, children: [ruler, glass]);

  for (final (name, child) in [
    ('on a page', ruled),
    ('in a sheet', const RawGlass(look: _frost, radius: 40, child: ruled)),
    ('in something that fades', const Opacity(opacity: .9, child: ruled)),
    (
      'in a sheet that fades',
      const Opacity(
        opacity: .9,
        child: RawGlass(look: _frost, radius: 40, child: ruled),
      ),
    ),
    (
      'in rounded corners',
      ClipRRect(
        borderRadius: BorderRadius.circular(40),
        clipBehavior: Clip.antiAliasWithSaveLayer,
        child: ruled,
      ),
    ),
  ]) {
    testWidgets('glass $name', (tester) async {
      await tester.runAsync(LiquidGlass.load);
      expect(LiquidGlass.canBend, isTrue);
      tester.view
        ..physicalSize = const Size(800, 1600)
        ..devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          home: ColoredBox(
            color: Colors.white,
            child: Align(
              alignment: const Alignment(0, .9),
              child: SizedBox(width: 300, height: 300, child: child),
            ),
          ),
        ),
      );
      await tester.pump();
      final view = tester.binding.renderViews.first;
      final at = tester.getCenter(find.byType(RawGlass).last) * 2;
      final (bytes, width) = (await tester.runAsync(() async {
        final image = await (view.debugLayer! as OffsetLayer).toImage(
          view.paintBounds,
        );
        if (Platform.environment['SCREENSHOTS'] case final folder?) {
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$folder/glass_${name.replaceAll(' ', '_')}.png')
            ..createSync(recursive: true)
            ..writeAsBytesSync(png!.buffer.asUint8List());
        }
        return ((await image.toByteData())!, image.width);
      }))!;
      int red(double x, double y) =>
          bytes.getUint8((y.round() * width + x.round()) * 4);
      // Beside the glass and in its middle there is the same.
      expect(red(at.dx, at.dy + 3), closeTo(red(at.dx - 200, at.dy + 3), 3));
      // It makes larger what is behind it, from its middle. Not while it fades: then it cannot know
      // where its middle is.
      final by = name == 'in something that fades' ? 1 : 1.08;
      for (final y in [-40, 40]) {
        expect(
          red(at.dx, at.dy + y),
          closeTo(red(at.dx - 200, at.dy + y / by), 3),
        );
      }
    });
  }
}
