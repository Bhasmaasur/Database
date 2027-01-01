import "package:database/services/app_colors.dart";
import "package:database/ui/settings/components/choice_mark.dart";
import "package:dbui_components/dbui_components.dart";
import "package:material_ui/material_ui.dart";
import "package:vault_strings/vault_strings.dart";

/// How much can be seen through the glass, with a real piece of each to look at.
class GlassCard extends StatelessWidget {
  const GlassCard({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final l10n = context.strings;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
      decoration: BoxDecoration(
        color: colors.fillLight,
        borderRadius: BorderRadius.circular(Radii.button),
      ),
      child: Row(
        spacing: 14,
        children: [
          for (final (clarity, label) in [
            (GlassClarity.clear, l10n.glassClear),
            (GlassClarity.tinted, l10n.glassTinted),
          ])
            Expanded(
              child: _Sample(
                clarity: clarity,
                label: label,
                isSelected: AppColors.instance.glass == clarity,
                onTap: () => AppColors.instance.pickGlass(clarity),
              ),
            ),
        ],
      ),
    );
  }
}

class _Sample extends StatelessWidget {
  const _Sample({
    required this.clarity,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final GlassClarity clarity;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return Semantics(
      button: true,
      selected: isSelected,
      child: LiquidPress(
        onTap: onTap,
        radius: 18,
        growth: 3,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 92,
              width: double.infinity,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: CustomPaint(
                  painter: _Scene(colors.primary),
                  child: Center(
                    child: GlassSurface(
                      stationary: true,
                      look: GlassLook.of(
                        context,
                        GlassKind.control,
                        clarity: clarity,
                      ),
                      child: SizedBox(
                        width: 104,
                        height: 44,
                        child: Center(
                          child: ExcludeSemantics(
                            child: Text(
                              "Aa",
                              style: TextStyles.large.copyWith(
                                color: colors.textBase,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              label,
              style: TextStyles.mini.copyWith(
                color: colors.textBase,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 8),
            ChoiceMark(isSelected: isSelected),
          ],
        ),
      ),
    );
  }
}

/// Something colourful to look at through the glass.
class _Scene extends CustomPainter {
  const _Scene(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final box = Offset.zero & size;
    final hsl = HSLColor.fromColor(color);
    Color turned(double by, double lightness) => hsl
        .withHue((hsl.hue + by) % 360)
        .withSaturation(.85)
        .withLightness(lightness)
        .toColor();
    canvas.drawRect(
      box,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [turned(-24, .70), turned(28, .56)],
        ).createShader(box),
    );
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9;
    canvas
      ..drawCircle(
        Offset(size.width * .30, size.height * .50),
        24,
        ring..color = turned(150, .62),
      )
      ..drawCircle(
        Offset(size.width * .72, size.height * .46),
        19,
        ring..color = Colors.white.withValues(alpha: .92),
      )
      ..drawCircle(
        Offset(size.width * .53, size.height * .98),
        21,
        ring..color = turned(80, .60),
      );
  }

  @override
  bool shouldRepaint(_Scene oldDelegate) => oldDelegate.color != color;
}
