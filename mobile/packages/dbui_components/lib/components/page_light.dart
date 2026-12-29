import 'package:dbui_components/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// A little of the app colour at the top of a page, so that the glass there has something to play
/// with.
class PageGlow extends StatelessWidget {
  const PageGlow({
    super.key,
    required this.child,
    this.strength = 1,
    this.ground,
  });

  final Widget child;

  /// For pages that have nothing else behind them.
  final Color? ground;
  final double strength;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _GlowPainter(
      ground: ground,
      color: context.componentColors.primary,
      strength:
          strength *
          (Theme.of(context).brightness == Brightness.dark ? .30 : .17),
    ),
    child: child,
  );
}

class _GlowPainter extends CustomPainter {
  const _GlowPainter({
    required this.color,
    required this.strength,
    this.ground,
  });

  final Color? ground;
  final Color color;
  final double strength;

  @override
  void paint(Canvas canvas, Size size) {
    final hsl = HSLColor.fromColor(color);
    void light(Offset at, double radius, double turn, double alpha) {
      final tone = hsl
          .withHue((hsl.hue + turn) % 360)
          .toColor()
          .withValues(alpha: alpha);
      drawSoftLight(canvas, at, radius, tone);
    }

    if (ground case final ground?) {
      canvas.drawRect(Offset.zero & size, Paint()..color = ground);
    }
    canvas
      ..save()
      ..clipRect(Offset.zero & size);
    light(Offset(size.width * .12, -30), size.width * .86, 0, strength);
    light(Offset(size.width * .95, -50), size.width * .74, 38, strength * .8);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GlowPainter oldDelegate) =>
      oldDelegate.ground != ground ||
      oldDelegate.color != color ||
      oldDelegate.strength != strength;
}

/// What is scrolled under the edge of a page fades away there.
class ScrollEdge extends StatelessWidget {
  const ScrollEdge({super.key, this.isTop = true, this.strength = 1});

  final bool isTop;
  final double strength;

  @override
  Widget build(BuildContext context) {
    final ground = context.componentColors.backgroundBase;
    return IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: isTop ? Alignment.topCenter : Alignment.bottomCenter,
            end: isTop ? Alignment.bottomCenter : Alignment.topCenter,
            colors: [
              for (final alpha in [.98, .97, .88, .4, .0])
                ground.withValues(alpha: alpha * strength),
            ],
            stops: const [0, .46, .68, .85, 1],
          ),
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}

/// Soft lights in the app colour on a whole page, for pages where nothing else is behind the glass.
class PageAurora extends StatelessWidget {
  const PageAurora({super.key, required this.child, this.ground});

  final Widget child;
  final Color? ground;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return CustomPaint(
      painter: _AuroraPainter(
        ground: ground ?? context.componentColors.backgroundBase,
        color: context.componentColors.primary,
        strength: isDark ? .55 : .42,
      ),
      child: child,
    );
  }
}

class _AuroraPainter extends CustomPainter {
  const _AuroraPainter({
    required this.ground,
    required this.color,
    required this.strength,
  });

  final Color ground;
  final Color color;
  final double strength;

  /// Where, how large, how far around the colour wheel, and how strong.
  static const _lights = [
    (Offset(.05, .02), .78, 0.0, 1.0),
    (Offset(1.02, .14), .66, 46.0, .85),
    (Offset(-.08, .52), .60, -34.0, .60),
    (Offset(1.05, .68), .82, 8.0, .90),
    (Offset(.10, 1.0), .80, 60.0, .80),
    (Offset(.78, 1.08), .60, -28.0, .75),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final hsl = HSLColor.fromColor(color);
    canvas
      ..drawRect(Offset.zero & size, Paint()..color = ground)
      ..save()
      ..clipRect(Offset.zero & size);
    for (final (at, reach, turn, alpha) in _lights) {
      final center = Offset(at.dx * size.width, at.dy * size.height);
      final radius = reach * size.width;
      final tone = hsl.withHue((hsl.hue + turn) % 360).toColor();
      drawSoftLight(
        canvas,
        center,
        radius,
        tone.withValues(alpha: strength * alpha),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_AuroraPainter oldDelegate) =>
      oldDelegate.ground != ground ||
      oldDelegate.color != color ||
      oldDelegate.strength != strength;
}

/// Paints one soft light around [center] that is strongest there and gone at [radius].
///
/// It is made of two plain lights, because some phones draw a dotted line where a round gradient
/// with a third colour passes that colour.
void drawSoftLight(
  Canvas canvas,
  Offset center,
  double radius,
  Color color, {
  double middle = .47,
}) {
  for (final (reach, share) in [(1.0, .78), (middle, .22)]) {
    canvas.drawCircle(
      center,
      radius * reach,
      Paint()
        ..shader = RadialGradient(
          colors: [
            color.withValues(alpha: color.a * share),
            color.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: center, radius: radius * reach)),
    );
  }
}
