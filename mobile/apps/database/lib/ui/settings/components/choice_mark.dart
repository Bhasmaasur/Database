import "package:dbui_components/dbui_components.dart";
import "package:material_ui/material_ui.dart";

/// Under a picture of something that can be chosen.
class ChoiceMark extends StatelessWidget {
  const ChoiceMark({super.key, required this.isSelected});

  final bool isSelected;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: 23,
      height: 23,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: isSelected
            ? colors.primary
            : colors.primary.withValues(alpha: 0),
        border: Border.all(
          color: isSelected ? colors.primary : colors.textLightest,
          width: 1.6,
        ),
      ),
      child: isSelected
          ? Icon(Icons.check_rounded, size: 15, color: colors.onPrimary)
          : null,
    );
  }
}
