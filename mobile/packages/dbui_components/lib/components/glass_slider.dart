import 'package:dbui_components/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// A line with a drop on it. The drop is white, and becomes clear glass while it is moved.
class GlassSlider extends StatelessWidget {
  const GlassSlider({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 1,
    this.onChangeEnd,
    this.semanticFormatterCallback,
  });

  final double value;
  final double min;
  final double max;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double>? onChangeEnd;
  final String Function(double value)? semanticFormatterCallback;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return SliderTheme(
      data: SliderThemeData(
        trackHeight: 6,
        activeTrackColor: colors.primary,
        inactiveTrackColor: colors.textBase.withValues(alpha: .1),
        overlayShape: SliderComponentShape.noOverlay,
        thumbShape: const _DropThumb(),
        trackShape: const _RoundTrack(),
      ),
      child: Slider(
        value: value.clamp(min, max),
        min: min,
        max: max,
        semanticFormatterCallback: semanticFormatterCallback,
        onChanged: onChanged,
        onChangeEnd: onChangeEnd,
      ),
    );
  }
}

class _RoundTrack extends RoundedRectSliderTrackShape {
  const _RoundTrack();

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required TextDirection textDirection,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isDiscrete = false,
    bool isEnabled = false,
    double additionalActiveTrackHeight = 0,
  }) => super.paint(
    context,
    offset,
    parentBox: parentBox,
    sliderTheme: sliderTheme,
    enableAnimation: enableAnimation,
    textDirection: textDirection,
    thumbCenter: thumbCenter,
    secondaryOffset: secondaryOffset,
    isDiscrete: isDiscrete,
    isEnabled: isEnabled,
    // Both sides as high as each other
    additionalActiveTrackHeight: 0,
  );
}

class _DropThumb extends SliderComponentShape {
  const _DropThumb();

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => const Size(36, 24);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final held = activationAnimation.value;
    final grown = 1 + .34 * held;
    final drop = RRect.fromRectAndRadius(
      Rect.fromCenter(center: center, width: 36 * grown, height: 23 * grown),
      const Radius.circular(30),
    );
    context.canvas
      ..drawRRect(
        drop.shift(const Offset(0, 2)),
        Paint()
          ..color = Colors.black.withValues(alpha: .2 - .06 * held)
          ..maskFilter = const MaskFilter.blur(BlurStyle.outer, 5),
      )
      ..drawRRect(
        drop,
        Paint()..color = Colors.white.withValues(alpha: 1 - .72 * held),
      )
      // Light along the edge, above more than below
      ..drawRRect(
        drop.deflate(.6),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.white,
              Colors.white.withValues(alpha: .25 + .4 * held),
            ],
          ).createShader(drop.outerRect),
      );
  }
}
