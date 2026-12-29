import "package:dbui_components/dbui_components.dart";
import "package:vault_strings/vault_strings.dart";
import "package:database/services/app_colors.dart";
import "package:database/ui/settings/components/choice_mark.dart";
import "package:material_ui/material_ui.dart";

/// Light or dark, each shown as a small phone with the colours that the user picked for it. Or as
/// the phone is.
class ThemeCard extends StatelessWidget {
  const ThemeCard({
    super.key,
    required this.shown,
    required this.isAutomatic,
    required this.onPicked,
    required this.onAutomatic,
  });

  /// The theme that the app has now.
  final Brightness shown;
  final bool isAutomatic;
  final ValueChanged<Brightness> onPicked;
  final ValueChanged<bool> onAutomatic;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final l10n = context.strings;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.fillLight,
        borderRadius: BorderRadius.circular(Radii.button),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 22, 16, 18),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (final (theme, label) in [
                  (Brightness.light, l10n.lightTheme),
                  (Brightness.dark, l10n.darkTheme),
                ])
                  _Phone(
                    theme: theme,
                    label: label,
                    isSelected: theme == shown,
                    onTap: () => onPicked(theme),
                  ),
              ],
            ),
          ),
          const DividerComponent(
            thickness: .8,
            padding: EdgeInsetsDirectional.only(start: Spacing.lg),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Spacing.lg, 4, Spacing.lg, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.automaticTheme,
                    style: TextStyles.body.copyWith(color: colors.textBase),
                  ),
                ),
                Semantics(
                  label: l10n.automaticTheme,
                  child: GlassSwitch(
                    value: isAutomatic,
                    onChanged: onAutomatic,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Phone extends StatelessWidget {
  const _Phone({
    required this.theme,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final Brightness theme;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (colors, look) = AppColors.instance
        .choiceFor(theme)
        .applyTo(ComponentApp.database, theme);
    return Semantics(
      button: true,
      selected: isSelected,
      child: LiquidPress(
        onTap: onTap,
        radius: 24,
        growth: 3,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CustomPaint(
              size: const Size(106, 214),
              painter: _PhonePainter(colors, look),
            ),
            const SizedBox(height: 12),
            Text(
              label,
              style: TextStyles.mini.copyWith(
                color: context.componentColors.textBase,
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

class _PhonePainter extends CustomPainter {
  const _PhonePainter(this.colors, this.look);

  final ColorTokens colors;
  final Brightness look;

  @override
  void paint(Canvas canvas, Size size) {
    final isDark = look == Brightness.dark;
    final outside = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(24),
    );
    canvas
      ..drawRRect(
        outside.shift(const Offset(0, 5)),
        Paint()
          ..color = Colors.black.withValues(alpha: .13)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
      )
      ..drawRRect(outside, Paint()..color = const Color(0xFF1B1B1E))
      ..drawRRect(
        outside.deflate(.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..color = Colors.white.withValues(alpha: .28),
      );
    final screen = outside.deflate(3.5);
    canvas
      ..save()
      ..clipRRect(screen)
      ..translate(screen.left, screen.top)
      ..drawRect(
        Offset.zero & screen.outerRect.size,
        Paint()..color = colors.backgroundBase,
      );
    final width = screen.width;
    final height = screen.height;

    final glow = Offset(width * .1, -6) & const Size(0, 0);
    canvas.drawCircle(
      glow.topLeft,
      width * .9,
      Paint()
        ..shader =
            RadialGradient(
              colors: [
                colors.primary.withValues(alpha: isDark ? .32 : .20),
                colors.primary.withValues(alpha: 0),
              ],
            ).createShader(
              Rect.fromCircle(center: glow.topLeft, radius: width * .9),
            ),
    );

    void bar(double x, double y, double w, double h, Color color) =>
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y, w, h),
            Radius.circular(h / 2),
          ),
          Paint()..color = color,
        );
    void card(double x, double y, double w, double h) => canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, w, h),
        const Radius.circular(8),
      ),
      Paint()..color = colors.fillLight,
    );

    final title = TextPainter(
      text: TextSpan(
        text: 'Database',
        style: TextStyles.display1.copyWith(
          color: colors.textBase,
          fontSize: 14,
          letterSpacing: -.3,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    title.paint(canvas, const Offset(8, 18));
    title.dispose();

    // Two folders
    final half = (width - 16 - 5) / 2;
    for (final x in [8.0, 8 + half + 5]) {
      card(x, 42, half, 38);
      canvas.drawPath(
        Path()
          ..addRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(x + 6, 49, 9, 5),
              const Radius.circular(1.6),
            ),
          )
          ..addRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(x + 6, 51, 17, 11),
              const Radius.circular(2.4),
            ),
          ),
        Paint()..color = colors.primary,
      );
      bar(x + 6, 68, half * .5, 3.4, colors.textBase);
    }

    // Files
    card(8, 86, width - 16, height);
    const pictures = [
      Color(0xFF34C759),
      Color(0xFFFF9F0A),
      Color(0xFF5AC8FA),
      Color(0xFFFF5E7A),
      Color(0xFFAF7BFF),
    ];
    for (final (i, picture) in pictures.indexed) {
      final y = 93.0 + i * 24;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(14, y, 15, 15),
          const Radius.circular(4),
        ),
        Paint()..color = picture,
      );
      bar(35, y + 2.6, [40.0, 34.0, 44.0, 30.0, 38.0][i], 3.6, colors.textBase);
      bar(35, y + 9.4, 24, 2.8, colors.textLighter);
    }

    // The bar, on glass
    final glass = RRect.fromRectAndRadius(
      Rect.fromLTWH(7, height - 27, width - 14 - 25, 20),
      const Radius.circular(10),
    );
    canvas
      ..drawRRect(
        glass.shift(const Offset(0, 2)),
        Paint()
          ..color = Colors.black.withValues(alpha: .16)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      )
      ..drawRRect(
        glass,
        Paint()..color = colors.fillLight.withValues(alpha: .82),
      )
      ..drawRRect(
        glass.deflate(.3),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .7
          ..color = Colors.white.withValues(alpha: isDark ? .3 : .95),
      );
    for (var i = 0; i < 3; i++) {
      canvas.drawCircle(
        Offset(glass.left + glass.width * (i + .5) / 3, glass.center.dy),
        2.8,
        Paint()..color = i == 0 ? colors.primary : colors.textLight,
      );
    }
    final plus = Offset(width - 17, height - 17);
    canvas.drawCircle(plus, 10, Paint()..color = colors.primary);
    final line = Paint()
      ..color = colors.onPrimary
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawLine(plus.translate(-3.4, 0), plus.translate(3.4, 0), line)
      ..drawLine(plus.translate(0, -3.4), plus.translate(0, 3.4), line)
      ..restore();
  }

  @override
  bool shouldRepaint(_PhonePainter oldDelegate) =>
      oldDelegate.colors != colors || oldDelegate.look != look;
}
