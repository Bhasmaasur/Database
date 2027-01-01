import 'package:dbui_components/components/glass_component.dart';
import 'package:dbui_components/components/liquid_selector.dart';
import 'package:dbui_components/components/page_light.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:dbui_components/theme/text_styles.dart';
import 'package:dbui_components/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

class FloatingBarItem {
  const FloatingBarItem({required this.icon, required this.label});

  final List<List<dynamic>> icon;

  /// Read out, and shown when it is held.
  final String label;
}

/// The main pages of the app, on glass at the bottom, with one button beside them.
class FloatingBarComponent extends StatelessWidget {
  const FloatingBarComponent({
    super.key,
    required this.items,
    required this.selected,
    required this.onSelected,
    this.action,
  });

  final List<FloatingBarItem> items;
  final int selected;
  final ValueChanged<int> onSelected;
  final Widget? action;

  static const height = 62.0;
  static const margin = 14.0;

  /// How much of the bottom of a page is under the bar.
  static double spaceFor(BuildContext context) =>
      height + 2 * margin + MediaQuery.viewPaddingOf(context).bottom;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      const Positioned.fill(child: ScrollEdge(isTop: false, strength: .6)),
      Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          margin + _fade,
          20,
          margin + MediaQuery.viewPaddingOf(context).bottom,
        ),
        child: Row(
          children: [
            Expanded(
              child: LiquidSelector(
                height: height,
                count: items.length,
                selected: selected,
                onSelected: onSelected,
                surface: (context, items) =>
                    GlassSurface(stationary: true, child: items),
                itemBuilder: (context, i, isSelected) =>
                    _FloatingBarIcon(item: items[i], isSelected: isSelected),
              ),
            ),
            if (action case final action?) ...[
              const SizedBox(width: 12),
              action,
            ],
          ],
        ),
      ),
    ],
  );

  /// How far above the bar the page starts to fade.
  static const _fade = 18.0;
}

/// A symbol alone. Its name comes when it is held.
class _FloatingBarIcon extends StatelessWidget {
  const _FloatingBarIcon({required this.item, required this.isSelected});

  final FloatingBarItem item;
  final bool isSelected;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return Tooltip(
      message: item.label,
      excludeFromSemantics: true,
      verticalOffset: 44,
      child: Semantics(
        label: item.label,
        child: Center(
          child: HugeIcon(
            icon: item.icon,
            color: isSelected ? colors.primary : colors.textBase,
            size: 27,
            strokeWidth: isSelected ? 2.2 : 1.8,
          ),
        ),
      ),
    );
  }
}

/// A symbol with its name under it.
class FloatingBarLabel extends StatelessWidget {
  const FloatingBarLabel({
    super.key,
    required this.item,
    this.isSelected = false,
    this.color,
  });

  final FloatingBarItem item;
  final bool isSelected;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final color = this.color ?? (isSelected ? colors.primary : colors.textBase);
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.15,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          HugeIcon(
            icon: item.icon,
            color: color,
            size: 24,
            strokeWidth: isSelected ? 2.1 : 1.8,
          ),
          const SizedBox(height: 3),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: Text(
              item.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyles.tiny.copyWith(
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
