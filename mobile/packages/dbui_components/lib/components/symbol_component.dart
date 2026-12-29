import 'package:dbui_components/hugeicons.dart';
import 'package:dbui_components/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// One simple sign in a soft circle, for messages and empty pages.
class SymbolComponent extends StatelessWidget {
  const SymbolComponent({
    super.key,
    required this.icon,
    this.color,
    this.size = 76,
  });

  final List<List<dynamic>> icon;

  /// The app colour if it is null.
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = this.color ?? context.componentColors.primary;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color.withValues(alpha: .13),
        ),
        child: HugeIcon(
          icon: icon,
          color: color,
          size: size * .46,
          strokeWidth: 1.8,
        ),
      ),
    );
  }
}

/// A white sign on a small coloured tile, for the rows of a list.
class SymbolTile extends StatelessWidget {
  const SymbolTile({
    super.key,
    required this.icon,
    required this.color,
    this.size = 30,
  });

  final List<List<dynamic>> icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(size * .27),
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color.lerp(color, Colors.white, .14)!, color],
      ),
    ),
    child: HugeIcon(
      icon: icon,
      color: color.computeLuminance() > .6
          ? const Color(0xFF161616)
          : Colors.white,
      size: size * .62,
      strokeWidth: 1.9,
    ),
  );
}
