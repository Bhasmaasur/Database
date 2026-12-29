import 'dart:math' as math;

import 'package:dbui_components/components/glass_component.dart';
import 'package:dbui_components/components/liquid_glass.dart';
import 'package:dbui_components/theme/text_styles.dart';
import 'package:dbui_components/theme/theme.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

final _glide = SpringDescription.withDampingRatio(
  mass: 1,
  stiffness: 260,
  ratio: .74,
);
final _lift = SpringDescription.withDampingRatio(
  mass: 1,
  stiffness: 330,
  ratio: .8,
);

const _tolerance = Tolerance(distance: .002, velocity: .02);

/// The look of a drop that is lifted by [lift], from 0 for lying flat.
GlassLook _dropLook(BuildContext context, double lift) {
  final full = GlassLook.of(context, GlassKind.lens);
  final by = lift.clamp(0.0, 1.0);
  return GlassLook(
    blur: 0,
    tint: full.tint.withValues(alpha: full.tint.a * by),
    bevel: full.bevel,
    bend: full.bend * by,
    dispersion: full.dispersion,
    zoom: 1 + (full.zoom - 1) * by,
    rim: full.rim * by,
    shade: full.shade * by,
    saturation: 1 + (full.saturation - 1) * by,
    glow: full.glow * by,
  );
}

class _Drop extends StatelessWidget {
  const _Drop({required this.lift});

  final double lift;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: CustomPaint(
      painter: GlassShadowPainter(
        radius: 100,
        color: Colors.black.withValues(alpha: .17 * lift.clamp(0.0, 1.0)),
        blur: 9,
        offset: const Offset(0, 5),
      ),
      child: RawGlass(look: _dropLook(context, lift), radius: 100),
    ),
  );
}

/// Several things of which one is chosen. The choice is marked by a drop of glass. It lifts off,
/// glides over the others and settles, or follows the finger.
class LiquidSelector extends StatefulWidget {
  const LiquidSelector({
    super.key,
    required this.count,
    required this.selected,
    required this.onSelected,
    required this.itemBuilder,
    required this.surface,
    required this.height,
    this.inset = 5,
    this.swell = 7,
    this.markColor,
    this.markShadow = false,
  });

  final int count;
  final int selected;
  final ValueChanged<int> onSelected;
  final Widget Function(BuildContext context, int index, bool isSelected)
  itemBuilder;

  /// What the items lie on.
  final Widget Function(BuildContext context, Widget items) surface;
  final double height;

  /// The space around the mark while it lies flat.
  final double inset;

  /// How much the drop is larger than that on each side when it is lifted.
  final double swell;
  final Color? markColor;
  final bool markShadow;

  @override
  State<LiquidSelector> createState() => _LiquidSelectorState();
}

class _LiquidSelectorState extends State<LiquidSelector>
    with TickerProviderStateMixin {
  late final _at = AnimationController.unbounded(
    vsync: this,
    value: widget.selected.toDouble(),
  );
  late final _lifted = AnimationController.unbounded(vsync: this);

  /// What the finger is over while it is dragging.
  int? _over;
  bool _isGliding = false;

  @override
  void initState() {
    super.initState();
    _at.addListener(_settleWhenNear);
  }

  @override
  void didUpdateWidget(LiquidSelector oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected != widget.selected && _over == null) {
      _glideTo(widget.selected);
    }
  }

  @override
  void dispose() {
    _at.dispose();
    _lifted.dispose();
    super.dispose();
  }

  void _liftTo(double target) {
    if (MediaQuery.disableAnimationsOf(context) ||
        Theme.of(context).platform == TargetPlatform.android) {
      _lifted.value = 0;
      return;
    }
    _lifted.animateWith(
      SpringSimulation(
        _lift,
        _lifted.value,
        target,
        _lifted.isAnimating ? _lifted.velocity : 0,
        tolerance: _tolerance,
        snapToEnd: true,
      ),
    );
  }

  void _glideTo(int index) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _at.value = index.toDouble();
      return;
    }
    if (Theme.of(context).platform == TargetPlatform.android) {
      _at.animateTo(
        index.toDouble(),
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOutCubic,
      );
      return;
    }
    if ((_at.value - index).abs() > .05) {
      _isGliding = true;
      _liftTo(1);
    } else {
      _liftTo(0);
    }
    _at.animateWith(
      SpringSimulation(
        _glide,
        _at.value,
        index.toDouble(),
        _at.isAnimating ? _at.velocity : 0,
        tolerance: _tolerance,
        snapToEnd: true,
      ),
    );
  }

  void _settleWhenNear() {
    if (_isGliding && (_at.value - widget.selected).abs() < .12) {
      _isGliding = false;
      _liftTo(0);
    }
  }

  void _dragTo(double x, double width) {
    final step = width / widget.count;
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final along = (isRtl ? width - x : x) / step - .5;
    // It can be pulled a little over the ends.
    final last = widget.count - 1.0;
    _at.value = along < 0
        ? -.12 * (1 - math.exp(along))
        : along > last
        ? last + .12 * (1 - math.exp(last - along))
        : along;
    final over = along.round().clamp(0, widget.count - 1);
    if (over != _over) {
      HapticFeedback.selectionClick();
      setState(() => _over = over);
    }
  }

  void _drop() {
    final over = _over;
    if (over == null) return;
    setState(() => _over = null);
    if (over != widget.selected) widget.onSelected(over);
    _isGliding = false;
    _glideTo(over);
    _isGliding = false;
    _liftTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final marked = _over ?? widget.selected;
    final items = Row(
      children: [
        for (var i = 0; i < widget.count; i++)
          Expanded(
            child: Semantics(
              button: true,
              selected: i == marked,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (i != widget.selected) HapticFeedback.selectionClick();
                  widget.onSelected(i);
                },
                child: widget.itemBuilder(context, i, i == marked),
              ),
            ),
          ),
      ],
    );

    return SizedBox(
      height: widget.height,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final step = width / widget.count;
          Widget place(double out, Widget child, {double stretch = 0}) =>
              PositionedDirectional(
                start: _at.value * step + widget.inset - out - stretch,
                top: widget.inset - out + stretch * .25,
                width: step - 2 * widget.inset + 2 * out + 2 * stretch,
                height:
                    widget.height - 2 * widget.inset + 2 * out - stretch * .5,
                child: child,
              );
          return GestureDetector(
            onHorizontalDragStart: (details) {
              _isGliding = false;
              _liftTo(1);
              _dragTo(details.localPosition.dx, width);
            },
            onHorizontalDragUpdate: (details) =>
                _dragTo(details.localPosition.dx, width),
            onHorizontalDragEnd: (_) => _drop(),
            onHorizontalDragCancel: _drop,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: widget.surface(
                    context,
                    Stack(
                      children: [
                        AnimatedBuilder(
                          animation: Listenable.merge([_at, _lifted]),
                          builder: (context, mark) => Stack(
                            children: [
                              place(
                                0,
                                Opacity(
                                  opacity: (1 - _lifted.value).clamp(0.0, 1.0),
                                  child: mark,
                                ),
                              ),
                            ],
                          ),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color:
                                  widget.markColor ??
                                  colors.textBase.withValues(alpha: .075),
                              borderRadius: BorderRadius.circular(100),
                              boxShadow: widget.markShadow
                                  ? const [
                                      BoxShadow(
                                        color: Color(0x1F000000),
                                        blurRadius: 8,
                                        offset: Offset(0, 2),
                                      ),
                                    ]
                                  : null,
                            ),
                          ),
                        ),
                        Positioned.fill(child: items),
                      ],
                    ),
                  ),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: AnimatedBuilder(
                      animation: Listenable.merge([_at, _lifted]),
                      builder: (context, _) {
                        final lift = _lifted.value;
                        if (lift < .02) return const SizedBox.shrink();
                        final speed = _at.isAnimating ? _at.velocity.abs() : 0;
                        return Stack(
                          clipBehavior: Clip.none,
                          children: [
                            place(
                              widget.swell * lift,
                              _Drop(lift: lift),
                              stretch: math.min(7, speed * .7) * lift,
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// A few words of which one is chosen.
class SegmentedComponent<T> extends StatelessWidget {
  const SegmentedComponent({
    super.key,
    required this.segments,
    required this.selected,
    required this.onChanged,
  });

  final List<(T, String)> segments;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final index = segments.indexWhere((segment) => segment.$1 == selected);
    return LiquidSelector(
      height: 38,
      inset: 3,
      swell: 5,
      count: segments.length,
      selected: index < 0 ? 0 : index,
      onSelected: (i) => onChanged(segments[i].$1),
      markColor: isDark ? const Color(0xFF636366) : Colors.white,
      markShadow: true,
      surface: (context, items) => DecoratedBox(
        decoration: BoxDecoration(
          color: colors.textBase.withValues(alpha: isDark ? .16 : .075),
          borderRadius: BorderRadius.circular(100),
        ),
        child: items,
      ),
      itemBuilder: (context, i, isSelected) => Center(
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.25,
          child: Text(
            segments[i].$2,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyles.mini.copyWith(
              color: isDark || !isSelected ? colors.textBase : Colors.black,
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

/// On or off. The knob turns into a drop of glass while it is touched.
class GlassSwitch extends StatefulWidget {
  const GlassSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.activeColor,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final Color? activeColor;

  static const size = Size(63, 28);

  @override
  State<GlassSwitch> createState() => _GlassSwitchState();
}

class _GlassSwitchState extends State<GlassSwitch>
    with TickerProviderStateMixin {
  late final _at = AnimationController.unbounded(
    vsync: this,
    value: widget.value ? 1 : 0,
  );
  late final _lifted = AnimationController.unbounded(vsync: this);

  static const _knob = Size(38, 24);
  static const _way = 63.0 - 38 - 4;

  bool _isDragging = false;

  @override
  void didUpdateWidget(GlassSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value && !_isDragging) _settle(widget.value);
  }

  @override
  void dispose() {
    _at.dispose();
    _lifted.dispose();
    super.dispose();
  }

  void _run(
    AnimationController controller,
    SpringDescription spring,
    double target,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) {
      controller.value = target;
      return;
    }
    if (Theme.of(context).platform == TargetPlatform.android) {
      if (controller == _lifted) {
        controller.value = 0;
      } else {
        controller.animateTo(
          target,
          duration: const Duration(milliseconds: 130),
          curve: Curves.easeOutCubic,
        );
      }
      return;
    }
    controller.animateWith(
      SpringSimulation(
        spring,
        controller.value,
        target,
        controller.isAnimating ? controller.velocity : 0,
        tolerance: _tolerance,
        snapToEnd: true,
      ),
    );
  }

  void _settle(bool value) {
    _run(_at, _glide, value ? 1 : 0);
    _run(_lifted, _lift, 0);
  }

  void _press() {
    if (widget.onChanged != null) _run(_lifted, _lift, 1);
  }

  void _change(bool value) {
    if (value != widget.value) {
      HapticFeedback.lightImpact();
      _run(_at, _glide, value ? 1 : 0);
      widget.onChanged?.call(value);
    } else {
      _run(_at, _glide, value ? 1 : 0);
    }
    _run(_lifted, _lift, 0);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isEnabled = widget.onChanged != null;
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final off = isDark ? const Color(0xFF39393D) : const Color(0xFFDCDCE1);
    return Semantics(
      toggled: widget.value,
      enabled: isEnabled,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _press(),
        onTapCancel: () {
          if (!_isDragging) _run(_lifted, _lift, 0);
        },
        onTap: isEnabled ? () => _change(!widget.value) : null,
        onHorizontalDragStart: isEnabled
            ? (_) {
                _isDragging = true;
                _press();
              }
            : null,
        onHorizontalDragUpdate: isEnabled
            ? (details) => _at.value =
                  (_at.value + (isRtl ? -1 : 1) * details.delta.dx / _way)
                      .clamp(0.0, 1.0)
            : null,
        onHorizontalDragEnd: isEnabled
            ? (_) {
                _isDragging = false;
                _change(_at.value >= .5);
              }
            : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: AnimatedBuilder(
            animation: Listenable.merge([_at, _lifted]),
            builder: (context, _) {
              final lift = _lifted.value;
              final flat = (1 - lift).clamp(0.0, 1.0);
              final out = 7.0 * lift;
              final on = _at.value.clamp(0.0, 1.0);
              return SizedBox.fromSize(
                size: GlassSwitch.size,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Color.lerp(
                            off,
                            widget.activeColor ?? colors.primary,
                            on,
                          )!.withValues(alpha: isEnabled ? 1 : .6),
                          borderRadius: BorderRadius.circular(100),
                        ),
                      ),
                    ),
                    if (lift >= .02)
                      PositionedDirectional(
                        start: 2 + _way * _at.value - out,
                        top: 2 - out * .8,
                        width: _knob.width + 2 * out,
                        height: _knob.height + 1.6 * out,
                        child: _Drop(lift: lift),
                      ),
                    if (flat > 0)
                      PositionedDirectional(
                        start: 2 + _way * _at.value - out,
                        top: 2 - out * .8,
                        width: _knob.width + 2 * out,
                        height: _knob.height + 1.6 * out,
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: flat),
                              borderRadius: BorderRadius.circular(100),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(
                                    alpha: .16 * flat,
                                  ),
                                  blurRadius: 5,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
