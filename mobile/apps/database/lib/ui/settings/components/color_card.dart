import "package:dbui_components/dbui_components.dart";
import "package:dbui_components/hugeicons.dart";
import "package:vault_strings/vault_strings.dart";
import "package:database/services/app_colors.dart";
import "package:database/ui/settings/components/color_picker_sheet.dart";
import "package:material_ui/material_ui.dart";

const _perRow = 6;

const _appColors = [
  Color(0xFF5B5BD6),
  Color(0xFF9A3FE0),
  Color(0xFFE8368F),
  Color(0xFFE5372B),
  Color(0xFFF5740B),
  Color(0xFFE0A100),
  Color(0xFF17A34A),
  Color(0xFF0E9F9A),
  Color(0xFF9A6B4F),
  Color(0xFF4A4F57),
];

const _darkTexts = [
  Color(0xFF12336B),
  Color(0xFF14532D),
  Color(0xFF7A2E12),
  Color(0xFF5A1F78),
];
const _lightTexts = [
  Color(0xFFFFE3B3),
  Color(0xFFB5DBFF),
  Color(0xFFB4EDC8),
  Color(0xFFF7C4E4),
];

const _backgrounds = [
  Color(0xFFFFFFFF),
  Color(0xFFFFF3DB),
  Color(0xFFEDE3D3),
  Color(0xFFDDF3E6),
  Color(0xFFDCECFF),
  Color(0xFFE9E3FF),
  Color(0xFF000000),
  Color(0xFF0F1B2D),
  Color(0xFF10241B),
  Color(0xFF241531),
];

/// The colours of the app, one part at a time. A picked colour changes the whole app at once.
class ColorsCard extends StatefulWidget {
  const ColorsCard({super.key, required this.theme});

  /// Whose colours they are.
  final Brightness theme;

  @override
  State<ColorsCard> createState() => _ColorsCardState();
}

class _ColorsCardState extends State<ColorsCard> {
  var _part = ColorPart.app;

  @override
  Widget build(BuildContext context) {
    final l10n = context.strings;
    final colors = context.componentColors;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.fillLight,
        borderRadius: BorderRadius.circular(Radii.button),
      ),
      child: Column(
        children: [
          SegmentedComponent(
            segments: [
              (ColorPart.app, l10n.colorOfApp),
              (ColorPart.text, l10n.colorOfText),
              (ColorPart.background, l10n.colorOfBackground),
            ],
            selected: _part,
            onChanged: (part) => setState(() => _part = part),
          ),
          const SizedBox(height: 14),
          AnimatedSize(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeInOutCubic,
            alignment: Alignment.topCenter,
            child: _Swatches(
              key: ValueKey(_part),
              part: _part,
              theme: widget.theme,
            ),
          ),
        ],
      ),
    );
  }
}

class _Swatches extends StatelessWidget {
  const _Swatches({super.key, required this.part, required this.theme});

  final ColorPart part;
  final Brightness theme;

  @override
  Widget build(BuildContext context) {
    final l10n = context.strings;
    final colors = context.componentColors;
    final picked = AppColors.instance.pickedFor(part, theme);
    final offered = _offered(context);
    final shown = switch (part) {
      ColorPart.app => colors.primary,
      ColorPart.text => colors.textBase,
      ColorPart.background => colors.backgroundBase,
    };
    void pick(Color? color) => AppColors.instance.pick(part, theme, color);

    final isOwn = picked != null && !offered.contains(picked);
    final swatches = [
      ColorSwatchButton(
        key: ValueKey("${part.name} original"),
        color: _original(),
        label: l10n.originalColor,
        isSelected: picked == null,
        onTap: () => pick(null),
      ),
      for (final color in offered)
        ColorSwatchButton(
          key: ValueKey("${part.name} ${colorCode(color)}"),
          color: color,
          label: colorCode(color),
          isSelected: picked == color,
          onTap: () => pick(color),
        ),
      ColorSwatchButton(
        key: ValueKey("${part.name} own"),
        color: isOwn ? picked : null,
        isOwn: true,
        label: l10n.ownColor,
        isSelected: isOwn,
        onTap: () => showColorPicker(
          context,
          title: switch (part) {
            ColorPart.app => l10n.appColor,
            ColorPart.text => l10n.textColor,
            ColorPart.background => l10n.appBackground,
          },
          color: picked ?? shown,
          onChanged: pick,
        ),
      ),
    ];

    return Column(
      children: [
        for (var row = 0; row < swatches.length; row += _perRow)
          Row(
            children: [
              for (final swatch in swatches.skip(row).take(_perRow))
                Expanded(child: Center(child: swatch)),
            ],
          ),
        if (picked != null && shown != picked)
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 6, 6, 2),
            child: Text(
              l10n.colorMadeReadable,
              textAlign: TextAlign.center,
              style: TextStyles.mini.copyWith(color: colors.textLight),
            ),
          ),
      ],
    );
  }

  List<Color> _offered(BuildContext context) => switch (part) {
    ColorPart.app => _appColors,
    ColorPart.text =>
      Theme.of(context).brightness == Brightness.dark
          ? _lightTexts
          : _darkTexts,
    ColorPart.background => _backgrounds,
  };

  /// What it is when nothing is picked for it.
  Color _original() {
    final choice = AppColors.instance.choiceFor(theme);
    final (colors, _) = ColorChoice(
      app: part == ColorPart.app ? null : choice.app,
      text: part == ColorPart.text ? null : choice.text,
      background: part == ColorPart.background ? null : choice.background,
    ).applyTo(ComponentApp.database, theme);
    return switch (part) {
      ColorPart.app => colors.primary,
      ColorPart.text => colors.textBase,
      ColorPart.background => colors.backgroundBase,
    };
  }
}

/// Like #1071FF.
String colorCode(Color color) =>
    "#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, "0").toUpperCase()}";

/// A drop of [color] on a ring of the same colour when it is chosen. The one for an own colour lies
/// in a ring of all colours.
class ColorSwatchButton extends StatelessWidget {
  const ColorSwatchButton({
    super.key,
    required this.color,
    required this.label,
    required this.isSelected,
    required this.onTap,
    this.isOwn = false,
  });

  /// Null if there is no own colour yet.
  final Color? color;
  final String label;
  final bool isSelected;
  final bool isOwn;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return Semantics(
      button: true,
      selected: isSelected,
      label: label,
      child: LiquidPress(
        onTap: onTap,
        growth: 3,
        child: SizedBox.square(
          dimension: 50,
          child: TweenAnimationBuilder(
            tween: Tween(end: isSelected ? 1.0 : 0.0),
            duration: const Duration(milliseconds: 340),
            curve: isSelected ? Curves.easeOutBack : Curves.easeOutCubic,
            builder: (context, chosen, child) => CustomPaint(
              painter: _DropOfColor(
                color: color,
                chosen: chosen,
                isOwn: isOwn,
                ground: colors.fillLight,
                ink: colors.textBase,
              ),
              child: child,
            ),
            child: color == null
                ? Center(
                    child: HugeIcon(
                      icon: HugeIcons.strokeRoundedPlusSign,
                      size: 17,
                      strokeWidth: 2.2,
                      color: colors.textBase,
                    ),
                  )
                : null,
          ),
        ),
      ),
    );
  }
}

class _DropOfColor extends CustomPainter {
  const _DropOfColor({
    required this.color,
    required this.chosen,
    required this.isOwn,
    required this.ground,
    required this.ink,
  });

  final Color? color;
  final double chosen;
  final bool isOwn;
  final Color ground;
  final Color ink;

  static const _rainbow = [
    Color(0xFFFF453A),
    Color(0xFFFFD60A),
    Color(0xFF32D74B),
    Color(0xFF40C8FF),
    Color(0xFF3A5BFF),
    Color(0xFFDA4BF2),
    Color(0xFFFF453A),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final color = this.color;
    if (isOwn) {
      canvas.drawCircle(
        center,
        17.5 + 2 * chosen,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.6
          ..shader = const SweepGradient(
            colors: _rainbow,
          ).createShader(Rect.fromCircle(center: center, radius: 20)),
      );
      if (color != null) _drop(canvas, center, 12.4 + chosen, color);
      return;
    }
    if (color == null) return;
    if (chosen > 0) {
      // A pale colour is not seen on a pale card.
      final contrast = ColorChoice.contrast(color, ground);
      canvas.drawCircle(
        center,
        16.5 + 4.2 * chosen,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6
          ..color = (contrast < 1.5 ? Color.lerp(color, ink, .42)! : color)
              .withValues(alpha: chosen.clamp(0.0, 1.0)),
      );
    }
    _drop(canvas, center, 18.5 - 2.2 * chosen, color);
  }

  void _drop(Canvas canvas, Offset center, double radius, Color color) {
    final bounds = Rect.fromCircle(center: center, radius: radius);
    canvas
      ..drawCircle(
        center.translate(0, 1.6),
        radius,
        Paint()
          ..color = Color.lerp(color, Colors.black, .4)!.withValues(alpha: .26)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.6),
      )
      ..drawCircle(center, radius, Paint()..color = color)
      ..save()
      ..clipPath(Path()..addOval(bounds));
    // Light from the upper left.
    drawSoftLight(
      canvas,
      const Alignment(-.45, -.62).withinRect(bounds),
      radius * 2.1,
      Colors.white.withValues(alpha: .42),
    );
    canvas
      ..restore()
      ..drawCircle(
        center,
        radius - .5,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = ink.withValues(alpha: .10),
      );
    GlassRimPainter(radius: radius, strength: .7).paint(
      canvas
        ..save()
        ..translate(bounds.left, bounds.top),
      bounds.size,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DropOfColor oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.chosen != chosen ||
      oldDelegate.isOwn != isOwn ||
      oldDelegate.ground != ground ||
      oldDelegate.ink != ink;
}
