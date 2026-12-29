import 'package:dbui_components/theme/motion.dart';
import 'package:dbui_components/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

class CheckboxComponent extends StatelessWidget {
  const CheckboxComponent({
    super.key,
    required this.selected,
    required this.onChanged,
    this.selectedColor,
  });

  final bool selected;
  final ValueChanged<bool>? onChanged;

  final Color? selectedColor;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final enabled = onChanged != null;
    final fill = selected
        ? (enabled ? (selectedColor ?? colors.primary) : colors.fillDarkest)
        : Colors.transparent;
    final stroke = enabled ? colors.textLight : colors.strokeFaint;

    return Semantics(
      checked: selected,
      enabled: enabled,
      child: InkWell(
        onTap: enabled ? () => onChanged!(!selected) : null,
        borderRadius: BorderRadius.circular(4),
        child: AnimatedContainer(
          duration: Motion.quick,
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            color: fill,
            shape: BoxShape.circle,
            border: Border.all(color: selected ? fill : stroke),
          ),
          child: selected
              ? Icon(Icons.check_rounded, size: 16, color: colors.onPrimary)
              : null,
        ),
      ),
    );
  }
}
