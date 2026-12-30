import 'package:dbui_components/hugeicons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_parsing/path_parsing.dart';

/// Stroke-only icons used by Tools and Add. Cache geometry, never the theme,
/// screen density or raster pixels. Fall back for more complex SVG artwork.
class ActionGlyph extends StatelessWidget {
  const ActionGlyph(
    this.icon, {
    super.key,
    required this.size,
    this.tint,
    this.ink = Colors.white,
    this.sparkle = false,
  });
  final List<List<dynamic>> icon;
  final double size;
  final Color? tint;
  final Color ink;
  final bool sparkle;

  // Only the finite set of bundled constant icons is passed in here.
  static final _paths = Map<List<List<dynamic>>, Path?>.identity();

  static Path? _compile(List<List<dynamic>> icon) {
    final pen = _Outline();
    for (final node in icon) {
      final props = node[1] as Map;
      if (props['fill'] != null ||
          props['transform'] != null ||
          props['stroke'] != 'currentColor') {
        return null;
      }
      switch (node.first) {
        case 'path':
          writeSvgPathDataToPath(props['d'] as String, pen);
        case 'circle':
          double number(String key) => double.parse(props[key].toString());
          pen.path.addOval(
            Rect.fromCircle(
              center: Offset(number('cx'), number('cy')),
              radius: number('r'),
            ),
          );
        default:
          return null;
      }
    }
    return pen.path;
  }

  @override
  Widget build(BuildContext context) {
    final outline = _paths.putIfAbsent(icon, () => _compile(icon));
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _GlyphPainter(outline, tint, ink, sparkle),
        child: outline == null
            ? Center(
                child: HugeIcon(
                  icon: icon,
                  size: tint == null ? size : size * .59,
                  strokeWidth: 1.9,
                  color: ink,
                ),
              )
            : null,
      ),
    );
  }
}

class _Outline implements PathProxy {
  final path = Path();
  @override
  void moveTo(double x, double y) => path.moveTo(x, y);
  @override
  void lineTo(double x, double y) => path.lineTo(x, y);
  @override
  void cubicTo(double a, double b, double c, double d, double x, double y) =>
      path.cubicTo(a, b, c, d, x, y);
  @override
  void close() => path.close();
}

class _GlyphPainter extends CustomPainter {
  const _GlyphPainter(this.outline, this.tint, this.ink, this.sparkle);
  final Path? outline;
  final Color? tint;
  final Color ink;
  final bool sparkle;

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.width;
    if (tint case final color?) {
      final bounds = Offset.zero & size;
      final tile = RRect.fromRectAndRadius(
        bounds.deflate(.5),
        Radius.circular(side * .29),
      );
      canvas.drawRRect(
        tile,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.lerp(color, Colors.white, .55)!,
              color,
              Color.lerp(color, const Color(0xff210968), .23)!,
            ],
            stops: const [0, .44, 1],
          ).createShader(bounds),
      );
      canvas.drawRRect(
        tile,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = const Color(0x72ffffff),
      );
    }
    if (outline case final path?) {
      canvas.save();
      canvas.translate(side / 2, side / 2);
      canvas.scale(side * (tint == null ? 1 : .59) / 24);
      canvas.translate(-12, -12);
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.9
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = ink,
      );
      canvas.restore();
    }
    if (sparkle) {
      canvas.save();
      canvas.translate(side * .81, side * .19);
      canvas.scale(side * .095);
      canvas.drawPath(
        Path()
          ..moveTo(0, -1)
          ..quadraticBezierTo(.12, -.12, 1, 0)
          ..quadraticBezierTo(.12, .12, 0, 1)
          ..quadraticBezierTo(-.12, .12, -1, 0)
          ..quadraticBezierTo(-.12, -.12, 0, -1)
          ..close(),
        Paint()..color = ink,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter old) =>
      old.outline != outline ||
      old.tint != tint ||
      old.ink != ink ||
      old.sparkle != sparkle;
}
