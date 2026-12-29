import 'package:dbui_components/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

class DividerComponent extends StatelessWidget {
  const DividerComponent({
    super.key,
    this.color,
    this.padding = EdgeInsets.zero,
    this.thickness = 1,
  });

  final Color? color;
  final EdgeInsetsGeometry padding;
  final double thickness;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return Padding(
      padding: padding,
      child: Container(
        width: double.infinity,
        height: thickness,
        color: color ?? colors.strokeFaint,
      ),
    );
  }
}
