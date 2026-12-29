import "package:dbui_components/dbui_components.dart";
import "package:vault_strings/vault_strings.dart";
import "package:material_ui/material_ui.dart";

/// Lets the user mix a colour of their own. The page behind it shows each one that they stop at.
Future<void> showColorPicker(
  BuildContext context, {
  required String title,
  required Color color,
  required ValueChanged<Color> onChanged,
}) => showBottomSheetComponent<void>(
  context: context,
  // So that the page can be seen in its new colours.
  barrierColor: Colors.black.withValues(alpha: .08),
  // The colours are dragged over instead.
  enableDrag: false,
  builder: (context) =>
      _ColorPickerSheet(title: title, color: color, onChanged: onChanged),
);

class _ColorPickerSheet extends StatefulWidget {
  const _ColorPickerSheet({
    required this.title,
    required this.color,
    required this.onChanged,
  });

  final String title;
  final Color color;
  final ValueChanged<Color> onChanged;

  @override
  State<_ColorPickerSheet> createState() => _ColorPickerSheetState();
}

class _ColorPickerSheetState extends State<_ColorPickerSheet> {
  /// Kept like this, as grey and black have no hue to come back to.
  late var _color = HSVColor.fromColor(widget.color);

  void _show(HSVColor color) => setState(() => _color = color);

  void _apply() => widget.onChanged(_color.toColor());

  void _turn(double by) {
    _show(_color.withHue((_color.hue + by).clamp(0, 360)));
    _apply();
  }

  @override
  Widget build(BuildContext context) => BottomSheetComponent(
    title: widget.title,
    content: Column(
      children: [
        _DragArea(
          key: const ValueKey("shades"),
          height: 176,
          onMoved: (at) => _show(
            _color.withSaturation(at.dx).withValue((1 - at.dy).clamp(0, 1)),
          ),
          onStopped: _apply,
          painter: _Shades(_color),
        ),
        const SizedBox(height: Spacing.lg),
        Semantics(
          slider: true,
          label: context.strings.color,
          value: "${_color.hue.round()}°",
          increasedValue: "${(_color.hue + 15).clamp(0, 360).round()}°",
          decreasedValue: "${(_color.hue - 15).clamp(0, 360).round()}°",
          onIncrease: () => _turn(15),
          onDecrease: () => _turn(-15),
          child: _DragArea(
            key: const ValueKey("hues"),
            height: 32,
            onMoved: (at) => _show(_color.withHue(at.dx * 360)),
            onStopped: _apply,
            painter: _Hues(_color.hue),
          ),
        ),
      ],
    ),
    actions: [
      ButtonComponent(
        label: context.strings.done,
        shouldSurfaceExecutionStates: false,
        onTap: () => Navigator.of(context).pop(),
      ),
    ],
  );
}

/// Tells where in it the finger is, from 0 to 1 in both directions.
class _DragArea extends StatelessWidget {
  const _DragArea({
    super.key,
    required this.height,
    required this.onMoved,
    required this.onStopped,
    required this.painter,
  });

  final double height;
  final ValueChanged<Offset> onMoved;
  final VoidCallback onStopped;
  final CustomPainter painter;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    width: double.infinity,
    child: LayoutBuilder(
      builder: (context, constraints) {
        void move(Offset at) => onMoved(
          Offset(
            (at.dx / constraints.maxWidth).clamp(0, 1),
            (at.dy / constraints.maxHeight).clamp(0, 1),
          ),
        );
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanDown: (details) => move(details.localPosition),
          onPanUpdate: (details) => move(details.localPosition),
          onPanEnd: (_) => onStopped(),
          // Also after a tap, which is no drag.
          onPanCancel: onStopped,
          child: CustomPaint(painter: painter),
        );
      },
    ),
  );
}

void _paintHandle(Canvas canvas, Offset at, double radius, Color color) {
  canvas
    ..drawCircle(
      at,
      radius + 1,
      Paint()
        ..color = Colors.black.withValues(alpha: .3)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    )
    ..drawCircle(at, radius, Paint()..color = Colors.white)
    ..drawCircle(at, radius - 3, Paint()..color = color);
}

/// All shades of one hue: paler to the left and darker to the bottom.
class _Shades extends CustomPainter {
  const _Shades(this.color);

  final HSVColor color;

  @override
  void paint(Canvas canvas, Size size) {
    final box = Offset.zero & size;
    final shape = RRect.fromRectAndRadius(box, const Radius.circular(18));
    final pure = HSVColor.fromAHSV(1, color.hue, 1, 1).toColor();
    canvas
      ..drawRRect(
        shape,
        Paint()
          ..shader = LinearGradient(
            colors: [Colors.white, pure],
          ).createShader(box),
      )
      ..drawRRect(
        shape,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x00000000), Color(0xFF000000)],
          ).createShader(box),
      );
    _paintHandle(
      canvas,
      Offset(
        (color.saturation * size.width).clamp(14, size.width - 14),
        ((1 - color.value) * size.height).clamp(14, size.height - 14),
      ),
      13,
      color.toColor(),
    );
  }

  @override
  bool shouldRepaint(_Shades oldDelegate) => oldDelegate.color != color;
}

class _Hues extends CustomPainter {
  const _Hues(this.hue);

  final double hue;

  @override
  void paint(Canvas canvas, Size size) {
    final bar = Rect.fromLTRB(0, 6, size.width, size.height - 6);
    canvas.drawRRect(
      RRect.fromRectAndRadius(bar, const Radius.circular(10)),
      Paint()
        ..shader = LinearGradient(
          colors: [
            for (var hue = 0.0; hue <= 360; hue += 60)
              HSVColor.fromAHSV(1, hue, 1, 1).toColor(),
          ],
        ).createShader(bar),
    );
    _paintHandle(
      canvas,
      Offset(
        (hue / 360 * size.width).clamp(14, size.width - 14),
        size.height / 2,
      ),
      14,
      HSVColor.fromAHSV(1, hue, 1, 1).toColor(),
    );
  }

  @override
  bool shouldRepaint(_Hues oldDelegate) => oldDelegate.hue != hue;
}
