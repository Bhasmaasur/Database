import 'dart:math' as math;

import 'package:dbui_components/components/liquid_glass.dart';
import 'package:dbui_components/theme/theme.dart';
import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';

/// A piece of glass that floats over the page. What is behind it shines through, and bends at its
/// edge.
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(100)),
    this.hasShadow = true,
    this.stationary,
    this.kind = GlassKind.control,
    this.tint,
    this.look,
  });

  final Widget child;

  /// The same at all corners.
  final BorderRadius borderRadius;
  final bool hasShadow;

  /// Floating windows can sample the backdrop. Repeated scrolling controls
  /// keep the lighter treatment to avoid a separate blur for every row.
  final bool? stationary;
  final GlassKind kind;

  /// For glass in a colour, like the one button that a page is about.
  final Color? tint;

  /// Instead of the usual one for [kind].
  final GlassLook? look;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: LiquidGlass.clarity,
    builder: (context, _, child) {
      final isDark = Theme.of(context).brightness == Brightness.dark;
      final radius = borderRadius.topLeft.x;
      final glass = RawGlass(
        look: look ?? GlassLook.of(context, kind, tint: tint),
        radius: radius,
        stationary:
            stationary ?? (kind == GlassKind.sheet || kind == GlassKind.panel),
        child: child,
      );
      if (!hasShadow) return glass;
      if (Theme.of(context).platform == TargetPlatform.android) {
        return DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: borderRadius,
            boxShadow: [
              BoxShadow(
                color: (tint ?? Colors.black).withValues(
                  alpha: isDark ? .22 : .10,
                ),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: glass,
        );
      }
      return CustomPaint(
        painter: GlassShadowPainter(
          radius: radius,
          color: tint == null
              ? Colors.black.withValues(alpha: isDark ? .42 : .15)
              : tint!.withValues(alpha: isDark ? .30 : .38),
          blur: kind == GlassKind.panel ? 22 : 13,
          offset: Offset(0, kind == GlassKind.panel ? 14 : 7),
        ),
        child: glass,
      );
    },
    child: child,
  );
}

/// The shadow around a piece of glass, but not under it, as it would be seen through it.
class GlassShadowPainter extends CustomPainter {
  const GlassShadowPainter({
    required this.radius,
    required this.color,
    this.blur = 13,
    this.offset = const Offset(0, 7),
  });

  final double radius;
  final Color color;
  final double blur;
  final Offset offset;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    canvas
      ..save()
      ..clipPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(shape.outerRect.inflate(blur * 3 + offset.distance))
          ..addRRect(shape),
      )
      ..drawRRect(
        shape.shift(offset),
        Paint()
          ..color = color
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur),
      )
      // A fine line that it stands on.
      ..drawRRect(
        shape.inflate(.4),
        Paint()
          ..color = color.withValues(alpha: color.a * .5)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(GlassShadowPainter oldDelegate) =>
      oldDelegate.radius != radius ||
      oldDelegate.color != color ||
      oldDelegate.blur != blur ||
      oldDelegate.offset != offset;
}

/// Makes something feel like a drop: it grows under the finger, lights up where it is touched,
/// leans towards the finger, and springs back.
class LiquidTouch extends StatefulWidget {
  const LiquidTouch({
    super.key,
    required this.child,
    this.isEnabled = true,
    this.radius = 100,
    this.growth = 5,
  });

  final Widget child;
  final bool isEnabled;

  /// Of the corners, for the light.
  final double radius;

  /// By how many points it gets larger at most.
  final double growth;

  @override
  State<LiquidTouch> createState() => _LiquidTouchState();
}

class _LiquidTouchState extends State<LiquidTouch>
    with SingleTickerProviderStateMixin {
  late final _press = AnimationController.unbounded(vsync: this);
  final _finger = ValueNotifier(Offset.zero);
  Offset _start = Offset.zero;
  bool _isDown = false;

  static final _spring = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 420,
    ratio: .52,
  );

  void _to(double target) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _press.value = target;
      return;
    }
    if (Theme.of(context).platform == TargetPlatform.android) {
      _press.animateTo(
        target,
        duration: Duration(milliseconds: target == 1 ? 60 : 100),
        curve: Curves.easeOut,
      );
      return;
    }
    _press.animateWith(
      SpringSimulation(
        _spring,
        _press.value,
        target,
        _press.isAnimating ? _press.velocity : 0,
        tolerance: const Tolerance(distance: .004, velocity: .04),
        snapToEnd: true,
      ),
    );
  }

  void _down(PointerDownEvent event) {
    if (!widget.isEnabled) return;
    _isDown = true;
    _start = _finger.value = event.localPosition;
    _to(1);
  }

  void _move(PointerMoveEvent event) {
    if (!_isDown) return;
    if (Theme.of(context).platform != TargetPlatform.android) {
      _finger.value = event.localPosition;
    }
    // Then the page is scrolled instead.
    if ((event.localPosition - _start).dy.abs() > 26) _release();
  }

  void _release() {
    if (!_isDown) return;
    _isDown = false;
    _to(0);
  }

  @override
  void dispose() {
    _press.dispose();
    _finger.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: _down,
    onPointerMove: _move,
    onPointerUp: (_) => _release(),
    onPointerCancel: (_) => _release(),
    child: AnimatedBuilder(
      animation: Listenable.merge([_press, _finger]),
      builder: (context, child) {
        final pressed = _press.value;
        if (Theme.of(context).platform == TargetPlatform.android) {
          return Transform.scale(scale: 1 + pressed * .025, child: child);
        }
        final box = context.findRenderObject();
        final size = box is RenderBox && box.hasSize
            ? box.size
            : const Size(44, 44);
        final lean = _finger.value - size.center(Offset.zero);
        return Transform.translate(
          offset: Offset(
            (lean.dx * .05).clamp(-4.0, 4.0) * pressed,
            (lean.dy * .05).clamp(-4.0, 4.0) * pressed,
          ),
          child: Transform.scale(
            scale:
                1 + pressed * 2 * widget.growth / math.max(size.longestSide, 1),
            child: CustomPaint(
              foregroundPainter: _FingerLight(
                at: _finger.value,
                strength: pressed.clamp(0.0, 1.0),
                radius: widget.radius,
              ),
              child: child,
            ),
          ),
        );
      },
      child: widget.child,
    ),
  );
}

/// Something to tap that feels like a drop.
class LiquidPress extends StatelessWidget {
  const LiquidPress({
    super.key,
    required this.child,
    required this.onTap,
    this.radius = 100,
    this.growth = 5,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double radius;
  final double growth;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
    child: LiquidTouch(
      isEnabled: onTap != null,
      radius: radius,
      growth: growth,
      child: child,
    ),
  );
}

class _FingerLight extends CustomPainter {
  const _FingerLight({
    required this.at,
    required this.strength,
    required this.radius,
  });

  final Offset at;
  final double strength;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    if (strength <= 0) return;
    final reach = math.max(46.0, size.shortestSide * .95);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)),
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.white.withValues(alpha: .42 * strength),
            Colors.white.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: at, radius: reach)),
    );
  }

  @override
  bool shouldRepaint(_FingerLight oldDelegate) =>
      oldDelegate.at != at ||
      oldDelegate.strength != strength ||
      oldDelegate.radius != radius;
}

/// Light on something in one colour, so that it looks like a piece of glass as well. Nothing has to
/// be seen through it.
class GlassGloss extends StatelessWidget {
  const GlassGloss({
    super.key,
    required this.child,
    this.radius = 100,
    this.isStrong = true,
  });

  final Widget child;
  final double radius;

  /// For dark and strong colours.
  final bool isStrong;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return CustomPaint(
      foregroundPainter: _GlossPainter(
        radius: radius,
        light: isStrong ? .16 : (isDark ? .05 : .45),
        rim: isStrong ? .62 : (isDark ? .28 : .95),
      ),
      child: child,
    );
  }
}

class _GlossPainter extends CustomPainter {
  const _GlossPainter({
    required this.radius,
    required this.light,
    required this.rim,
  });

  final double radius;
  final double light;
  final double rim;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    canvas.drawRRect(
      RRect.fromRectAndRadius(bounds, Radius.circular(radius)),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: light),
            Colors.white.withValues(alpha: 0),
            Colors.white.withValues(alpha: light * .3),
          ],
          stops: const [0, .55, 1],
        ).createShader(bounds),
    );
    GlassRimPainter(radius: radius, strength: rim).paint(canvas, size);
  }

  @override
  bool shouldRepaint(_GlossPainter oldDelegate) =>
      oldDelegate.radius != radius ||
      oldDelegate.light != light ||
      oldDelegate.rim != rim;
}

/// A round button that floats over the page.
class RoundButtonComponent extends StatelessWidget {
  const RoundButtonComponent({
    super.key,
    required this.icon,
    required this.onTap,
    required this.tooltip,
    this.size = 44,
    this.isFilled = false,
    this.color,
  });

  final Widget icon;
  final VoidCallback? onTap;
  final String tooltip;
  final double size;

  /// In the app colour, for the one thing that a page is about.
  final bool isFilled;

  /// Of the icon.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        enabled: onTap != null,
        child: LiquidPress(
          onTap: onTap,
          child: GlassSurface(
            tint: isFilled ? colors.primary : null,
            child: SizedBox.square(
              dimension: size,
              child: Center(
                child: IconTheme.merge(
                  data: IconThemeData(
                    color:
                        color ??
                        (isFilled ? colors.onPrimary : colors.textBase),
                    size: size * .5,
                  ),
                  child: icon,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A word on glass, for what stands beside round buttons.
class GlassTextButton extends StatelessWidget {
  const GlassTextButton({
    super.key,
    required this.label,
    required this.onTap,
    this.height = 44,
  });

  final String label;
  final VoidCallback? onTap;
  final double height;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onTap != null,
    child: Center(
      widthFactor: 1,
      child: LiquidPress(
        onTap: onTap,
        child: GlassSurface(
          child: SizedBox(
            height: height,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 17),
              child: Center(
                widthFactor: 1,
                child: MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.3,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: context.componentColors.textBase,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
