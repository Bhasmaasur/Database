import 'package:database/ui/opening/logo_drawing.dart';
import 'package:material_ui/material_ui.dart';

/// The logo as it is on the home screen of a phone.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 88});

  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * .235),
        boxShadow: [
          BoxShadow(
            color: logoGround.withValues(alpha: .28),
            blurRadius: size * .3,
            offset: Offset(0, size * .1),
          ),
        ],
      ),
      child: ClipRSuperellipse(
        borderRadius: BorderRadius.circular(size * .235),
        child: RepaintBoundary(
          child: CustomPaint(
            size: Size.square(size),
            painter: const _LogoPainter(),
          ),
        ),
      ),
    ),
  );
}

class _LogoPainter extends CustomPainter {
  const _LogoPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const all = Rect.fromLTWH(0, 0, LogoDrawing.size, LogoDrawing.size);
    canvas
      ..scale(size.width / LogoDrawing.size)
      ..drawRect(all, Paint()..shader = LogoDrawing.ground(all))
      ..translate(LogoDrawing.middle.dx, LogoDrawing.middle.dy)
      ..scale(LogoDrawing.zoom)
      ..translate(-LogoDrawing.zoomMiddle.dx, -LogoDrawing.zoomMiddle.dy);
    LogoDrawing.paintBehind(canvas, LogoDrawing.places);
    LogoDrawing.paintFront(canvas, LogoDrawing.places.first);
  }

  @override
  bool shouldRepaint(_LogoPainter oldDelegate) => false;
}
