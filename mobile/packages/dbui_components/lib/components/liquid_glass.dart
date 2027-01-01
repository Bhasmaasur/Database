import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:dbui_components/theme/theme.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

/// How much can be seen through the glass of the app.
enum GlassClarity {
  /// Like water: everything behind it can be seen.
  clear,

  /// Like milk glass: calmer behind text.
  tinted,
}

/// What a piece of glass is for.
enum GlassKind {
  /// Buttons and bars that lie on a page.
  control,

  /// Menus and messages. There is text on them, so less comes through.
  panel,

  /// What comes up from the bottom and covers much of the page.
  sheet,

  /// A drop that glides over something else and makes it larger.
  lens,
}

/// What all glass in the app has in common.
class LiquidGlass {
  const LiquidGlass._();

  static ui.FragmentProgram? _program;

  /// What the user chose.
  static final clarity = ValueNotifier(GlassClarity.clear);

  /// Whether the glass can bend light on this phone. Otherwise it is frosted.
  static bool get canBend => _program != null;

  /// To be called before the first page is shown.
  static Future<void> load({
    String asset = 'packages/dbui_components/shaders/liquid_glass.frag',
  }) async {
    if (_program != null || !ui.ImageFilter.isShaderFilterSupported) return;
    try {
      _program = await ui.FragmentProgram.fromAsset(asset);
    } catch (e) {
      debugPrint('Glass stays frosted: $e');
    }
  }
}

/// How a piece of glass looks. Lengths are in points of the design.
@immutable
class GlassLook {
  const GlassLook({
    required this.blur,
    required this.tint,
    this.bevel = 20,
    this.bend = 22,
    this.dispersion = .10,
    this.zoom = 1,
    this.rim = .95,
    this.shade = .10,
    this.saturation = 1.35,
    this.glow = .10,
  });

  factory GlassLook.of(
    BuildContext context,
    GlassKind kind, {
    Color? tint,
    GlassClarity? clarity,
  }) {
    final colors = context.componentColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isClear =
        (clarity ?? LiquidGlass.clarity.value) == GlassClarity.clear &&
        !MediaQuery.highContrastOf(context);
    final canBend = LiquidGlass.canBend;
    // On black, clear glass would not be seen at all.
    final ground = isDark
        ? Color.lerp(colors.fillLight, Colors.white, .13)!
        : colors.fillLight;
    final rim = isDark ? .50 : .95;
    final shade = isDark ? .16 : .10;
    if (tint != null) {
      return GlassLook(
        blur: 3,
        tint: tint.withValues(alpha: isClear ? .86 : .95),
        rim: isDark ? .55 : .7,
        shade: .06,
        glow: .20,
      );
    }
    return switch (kind) {
      GlassKind.control => GlassLook(
        blur: isClear ? (canBend ? 3.4 : 9) : 18,
        tint: ground.withValues(
          alpha: isClear ? (canBend ? .30 : .52) : (isDark ? .72 : .76),
        ),
        rim: rim,
        shade: shade,
        glow: isDark ? .05 : .10,
      ),
      GlassKind.panel => GlassLook(
        blur: isClear ? 20 : 30,
        tint: ground.withValues(
          alpha: isClear ? (isDark ? .66 : .62) : (isDark ? .88 : .90),
        ),
        bevel: 22,
        bend: 20,
        rim: rim,
        shade: shade * .7,
        saturation: 1.5,
        glow: isDark ? .03 : .06,
      ),
      GlassKind.sheet => GlassLook(
        blur: isClear ? 26 : 30,
        // The page behind it is darkened, which would make it grey.
        tint:
            (isDark
                    ? colors.backgroundBase
                    : Color.lerp(colors.backgroundBase, Colors.white, .6)!)
                .withValues(alpha: isClear ? (isDark ? .74 : .82) : .95),
        bevel: 26,
        bend: 26,
        rim: rim,
        shade: shade * .5,
        saturation: 1.6,
        glow: isDark ? .03 : .05,
      ),
      GlassKind.lens => GlassLook(
        blur: 0,
        tint: Colors.white.withValues(alpha: isDark ? .05 : .08),
        bevel: 15,
        bend: 17,
        dispersion: .15,
        zoom: 1.08,
        rim: isDark ? .7 : 1,
        shade: isDark ? .10 : .12,
        saturation: 1.1,
        glow: isDark ? .08 : .12,
      ),
    };
  }

  final double blur;
  final Color tint;
  final double bevel;
  final double bend;
  final double dispersion;
  final double zoom;
  final double rim;
  final double shade;
  final double saturation;
  final double glow;

  @override
  bool operator ==(Object other) =>
      other is GlassLook &&
      other.blur == blur &&
      other.tint == tint &&
      other.bevel == bevel &&
      other.bend == bend &&
      other.dispersion == dispersion &&
      other.zoom == zoom &&
      other.rim == rim &&
      other.shade == shade &&
      other.saturation == saturation &&
      other.glow == glow;

  @override
  int get hashCode => Object.hash(
    blur,
    tint,
    bevel,
    bend,
    dispersion,
    zoom,
    rim,
    shade,
    saturation,
    glow,
  );
}

/// Pieces of glass that do not cover each other can look at the same picture of the page, which is
/// much less work for the phone.
class GlassGroup extends StatefulWidget {
  const GlassGroup({super.key, required this.child});

  final Widget child;

  @override
  State<GlassGroup> createState() => _GlassGroupState();
}

class _GlassGroupState extends State<GlassGroup> {
  // The engine only needs them to differ, also from those of [BackdropKey].
  static int _next = 1 << 40;
  final _id = _next++;

  @override
  Widget build(BuildContext context) =>
      _GlassGroupId(id: _id, child: widget.child);
}

class _GlassGroupId extends InheritedWidget {
  const _GlassGroupId({required this.id, required super.child});

  final int id;

  @override
  bool updateShouldNotify(_GlassGroupId oldWidget) => oldWidget.id != id;
}

/// Bends and lights what is behind [child] within a rounded rectangle. [GlassSurface] adds the
/// shadow.
class RawGlass extends StatelessWidget {
  const RawGlass({
    super.key,
    required this.look,
    required this.radius,
    this.stationary = false,
    this.child,
  });

  final GlassLook look;

  /// A fixed dialog can sample the backdrop once it settles on Android.
  final bool stationary;

  /// Of the corners. More than half of the height makes a capsule.
  final double radius;
  final Widget? child;

  /// The lens can blur a little by itself. Where more is wanted, nothing could be seen bending.
  static const _mostInLens = 6.0;

  /// Colours behind frosted glass look a little stronger.
  static ui.ImageFilter _frost(double blur) => ui.ImageFilter.compose(
    outer: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
    inner: const ColorFilter.matrix([
      1.24, -.20, -.04, 0, 0, //
      -.08, 1.12, -.04, 0, 0, //
      -.08, -.20, 1.28, 0, 0, //
      0, 0, 0, 1, 0, //
    ]),
  );

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(radius);
    final android = Theme.of(context).platform == TargetPlatform.android;
    final contrast = MediaQuery.highContrastOf(context);
    // Avoid a live filter on every button, especially in scrolling lists.
    // A transparent selector lens must leave the label underneath visible.
    if (contrast || (!stationary && android)) {
      final tint = look.blur == 0
          ? look.tint
          : look.tint.withValues(alpha: contrast ? 1 : .54 + .46 * look.tint.a);
      return ClipRRect(
        borderRadius: shape,
        child: CustomPaint(
          foregroundPainter: GlassRimPainter(
            radius: radius,
            strength: look.rim,
          ),
          child: DecoratedBox(
            decoration: contrast || look.blur == 0
                ? BoxDecoration(color: tint)
                : _surface(tint),
            child: child,
          ),
        ),
      );
    }
    final program = LiquidGlass._program;
    if (program != null && look.blur <= _mostInLens) {
      return ClipRRect(
        borderRadius: shape,
        child: _LiquidGlass(
          program: program,
          look: look,
          radius: radius,
          group: context
              .dependOnInheritedWidgetOfExactType<_GlassGroupId>()
              ?.id,
          child: child,
        ),
      );
    }
    final sigma = math.max(look.blur, look.zoom > 1 ? 2.0 : 9.0);
    final filter = _frost(android ? math.min(sigma, 14.0) : sigma);
    final content = CustomPaint(
      foregroundPainter: GlassRimPainter(radius: radius, strength: look.rim),
      child: DecoratedBox(decoration: _surface(look.tint), child: child),
    );
    final animation = android ? ModalRoute.of(context)?.animation : null;
    return ClipRRect(
      borderRadius: shape,
      child: animation == null
          ? BackdropFilter(filter: filter, child: content)
          : _SettledGlass(animation: animation, filter: filter, child: content),
    );
  }

  // BoxDecoration ignores its color when a gradient is present. Include the
  // selected tint in every stop, even where the highlight fades to zero.
  BoxDecoration _surface(Color tint) => BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      stops: const [0, .34, .78, 1],
      colors: [
        Color.alphaBlend(Colors.white.withValues(alpha: look.glow), tint),
        tint,
        Color.alphaBlend(
          Colors.black.withValues(alpha: look.shade * .26),
          tint,
        ),
        Color.alphaBlend(Colors.white.withValues(alpha: look.glow * .58), tint),
      ],
    ),
  );
}

/// The light on the edge of glass, where no lens can be used.
class GlassRimPainter extends CustomPainter {
  const GlassRimPainter({required this.radius, required this.strength});

  final double radius;
  final double strength;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final shape = RRect.fromRectAndRadius(
      bounds.deflate(.6),
      Radius.circular(radius),
    );
    canvas.drawRRect(
      shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..shader = LinearGradient(
          begin: const Alignment(-.55, -1),
          end: const Alignment(.55, 1),
          colors: [
            for (final light in [1.0, .30, .22, .72])
              Colors.white.withValues(
                alpha: (strength * light).clamp(0.0, 1.0),
              ),
          ],
          stops: const [0, .38, .66, 1],
        ).createShader(bounds),
    );
  }

  @override
  bool shouldRepaint(GlassRimPainter oldDelegate) =>
      oldDelegate.radius != radius || oldDelegate.strength != strength;
}

class _LiquidGlass extends SingleChildRenderObjectWidget {
  const _LiquidGlass({
    required this.program,
    required this.look,
    required this.radius,
    required this.group,
    super.child,
  });

  final ui.FragmentProgram program;
  final GlassLook look;
  final double radius;
  final int? group;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderLiquidGlass(program, look, radius, group);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderLiquidGlass renderObject,
  ) {
    renderObject
      ..look = look
      ..radius = radius
      ..group = group;
  }
}

class _RenderLiquidGlass extends RenderProxyBox {
  _RenderLiquidGlass(this._program, this._look, this._radius, this._group);

  final ui.FragmentProgram _program;

  GlassLook _look;
  set look(GlassLook value) {
    if (value == _look) return;
    _look = value;
    markNeedsPaint();
  }

  double _radius;
  set radius(double value) {
    if (value == _radius) return;
    _radius = value;
    markNeedsPaint();
  }

  int? _group;
  set group(int? value) {
    if (value == _group) return;
    _group = value;
    markNeedsPaint();
  }

  @override
  bool get alwaysNeedsCompositing => true;

  @override
  void performLayout() {
    if (child == null) {
      size = constraints.biggest;
    } else {
      super.performLayout();
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (size.isEmpty) return;
    final glass = (layer as _GlassLayer?) ?? _GlassLayer(_program);
    layer = glass;
    glass
      ..shape = offset & size
      ..radius = math.min(_radius, size.shortestSide / 2)
      ..look = _look
      ..group = _group;
    context.pushLayer(glass, super.paint, offset);
  }
}

/// The lens has to know where it is on the screen. Pages and lists move without being painted
/// again, so it looks every time that the screen is put together.
class _GlassLayer extends ContainerLayer {
  _GlassLayer(ui.FragmentProgram program) : _shader = program.fragmentShader();

  final ui.FragmentShader _shader;

  Rect shape = Rect.zero;
  double radius = 0;
  int? group;
  GlassLook look = const GlassLook(blur: 0, tint: Colors.transparent);

  @override
  bool get alwaysNeedsAddToScene => true;

  /// Where the glass is on the screen, and where the picture begins in which it is painted.
  ///
  /// Mostly that is the whole screen. But for a sheet the engine first makes a picture that is only
  /// as large as the clip around it, and the shader counts from the corner of that picture. While
  /// something fades, that picture is as large as what is painted in it, which is not known here:
  /// then the place is null.
  (Matrix4, Offset?) _place() {
    final layers = <ContainerLayer>[];
    for (ContainerLayer? layer = parent; layer != null; layer = layer.parent) {
      layers.add(layer);
    }
    final transform = Matrix4.identity();
    Rect? clip;
    Offset? picture = Offset.zero;
    for (var i = layers.length - 1; i >= 0; i--) {
      final layer = layers[i];
      final bounds = switch (layer) {
        ClipRectLayer(:final clipRect) => clipRect,
        ClipRRectLayer(:final clipRRect) => clipRRect?.outerRect,
        ClipRSuperellipseLayer(:final clipRSuperellipse) =>
          clipRSuperellipse?.outerRect,
        ClipPathLayer(:final clipPath) => clipPath?.getBounds(),
        _ => null,
      };
      if (bounds != null) {
        final onScreen = MatrixUtils.transformRect(transform, bounds);
        clip = clip?.intersect(onScreen) ?? onScreen;
      }
      if (_isAsLargeAsClip(layer)) {
        picture = Offset(
          math.max(0.0, (clip?.left ?? 0.0).floorToDouble()),
          math.max(0.0, (clip?.top ?? 0.0).floorToDouble()),
        );
      } else if (_isAsLargeAsContent(layer)) {
        picture = null;
      }
      layer.applyTransform(i == 0 ? this : layers[i - 1], transform);
    }
    return (transform, picture);
  }

  static bool _isAsLargeAsClip(ContainerLayer layer) => switch (layer) {
    BackdropFilterLayer() || _GlassLayer() => true,
    ClipRectLayer(:final clipBehavior) ||
    ClipRRectLayer(:final clipBehavior) ||
    ClipRSuperellipseLayer(:final clipBehavior) ||
    ClipPathLayer(
      :final clipBehavior,
    ) => clipBehavior == Clip.antiAliasWithSaveLayer,
    _ => false,
  };

  static bool _isAsLargeAsContent(ContainerLayer layer) => switch (layer) {
    OpacityLayer(:final alpha) => alpha != 255,
    ColorFilterLayer() || ImageFilterLayer() || ShaderMaskLayer() => true,
    _ => false,
  };

  @override
  void addToScene(ui.SceneBuilder builder) {
    final (toScreen, picture) = _place();
    final screen = MatrixUtils.transformRect(toScreen, shape);
    final scale = screen.width / shape.width;
    if (!scale.isFinite || scale <= 0) {
      addChildrenToScene(builder);
      return;
    }
    final bevel = math.min(look.bevel, shape.shortestSide * .46);
    // Small pieces are thinner.
    final bend = look.bend * bevel / look.bevel;
    // Without a place it is plain glass in its colour.
    final isPlaced = picture != null;
    // The first two are the size, which the engine sets.
    var i = 2;
    for (final value in [
      screen.center.dx - (picture?.dx ?? 0.0),
      screen.center.dy - (picture?.dy ?? 0.0),
      screen.width / 2,
      screen.height / 2,
      radius * scale,
      bevel * scale,
      isPlaced ? bend * scale : 0.0,
      look.dispersion,
      isPlaced ? look.zoom : 1.0,
      scale,
      look.blur * scale,
      look.tint.r,
      look.tint.g,
      look.tint.b,
      look.tint.a,
      isPlaced ? look.rim : 0.0,
      isPlaced ? look.shade : 0.0,
      look.saturation,
      isPlaced ? look.glow : 0.0,
    ]) {
      _shader.setFloat(i++, value);
    }
    engineLayer = builder.pushBackdropFilter(
      ui.ImageFilter.shader(
        _shader,
        // Letters would have steps where the glass bends them.
        filterQuality: ui.FilterQuality.low,
      ),
      backdropId: group,
      oldLayer: engineLayer as ui.BackdropFilterEngineLayer?,
    );
    addChildrenToScene(builder);
    builder.pop();
  }

  @override
  void dispose() {
    _shader.dispose();
    super.dispose();
  }
}

/// Blur changes only at transition boundaries, never on each animation tick.
class _SettledGlass extends StatusTransitionWidget {
  const _SettledGlass({
    required super.animation,
    required this.filter,
    required this.child,
  });
  final ui.ImageFilter filter;
  final Widget child;

  @override
  Widget build(BuildContext context) => BackdropFilter(
    enabled: animation.isCompleted,
    filter: filter,
    child: child,
  );
}
