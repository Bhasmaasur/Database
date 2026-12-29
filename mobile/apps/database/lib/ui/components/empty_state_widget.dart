import "package:dbui_components/dbui_components.dart";
import "package:material_ui/material_ui.dart";

/// Says that there is nothing here, and what to do about it.
class EmptyStateWidget extends StatelessWidget {
  const EmptyStateWidget({
    super.key,
    required this.icon,
    this.color,
    required this.title,
    this.subtitle,
  });

  final List<List<dynamic>> icon;
  final Color? color;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SymbolComponent(icon: icon, color: color ?? colors.textLighter),
              const SizedBox(height: Spacing.lg),
              Text(
                title,
                style: TextStyles.h2.copyWith(color: colors.textBase),
                textAlign: TextAlign.center,
              ),
              if (subtitle case final subtitle? when subtitle.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  subtitle,
                  style: TextStyles.body.copyWith(color: colors.textLight),
                  textAlign: TextAlign.center,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
