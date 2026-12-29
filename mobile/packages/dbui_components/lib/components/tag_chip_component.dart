import 'dart:math' as math;

import 'package:dbui_components/components/chip_surface.dart';
import 'package:dbui_components/theme/spacing.dart';
import 'package:dbui_components/theme/text_styles.dart';
import 'package:dbui_components/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

enum TagChipComponentState { selected, unselected, disabled }

class TagChipComponent extends StatelessWidget {
  const TagChipComponent({
    super.key,
    required this.label,
    this.leading,
    this.trailing,
    this.state = TagChipComponentState.unselected,
    this.onTap,
    this.tooltip,
  }) : assert(leading == null || trailing == null);

  final String label;
  static const _vertical = 9.0;

  final Widget? leading;
  final Widget? trailing;
  final TagChipComponentState state;
  final VoidCallback? onTap;
  final String? tooltip;

  static double preferredHeight(BuildContext context) {
    final textHeight =
        MediaQuery.textScalerOf(context).scale(TextStyles.body.fontSize!) *
        TextStyles.body.height!;
    return math.max(40, textHeight + 2 * _vertical);
  }

  bool get _selected => state == TagChipComponentState.selected;

  bool get _enabled => state != TagChipComponentState.disabled && onTap != null;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final contentColor = switch (state) {
      TagChipComponentState.selected => colors.onPrimary,
      TagChipComponentState.unselected => colors.textBase,
      TagChipComponentState.disabled => colors.textLightest,
    };
    final background = _selected ? colors.primary : colors.fillLight;

    return ChipSurface(
      surfaceKey: const ValueKey('tag-chip-surface'),
      enabled: _enabled,
      selected: _selected,
      semanticLabel: tooltip ?? label,
      minHeight: 40,
      padding: _padding,
      background: background,
      borderRadius: BorderRadius.circular(100),
      onTap: _enabled ? onTap : null,
      tooltip: tooltip,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: _children(contentColor),
      ),
    );
  }

  List<Widget> _children(Color color) {
    final children = <Widget>[];

    if (leading != null) {
      children.add(
        ChipIconSlot(
          color: color,
          size: _iconSlotSize,
          slotSize: _iconSlotSize,
          child: leading!,
        ),
      );
      children.add(const SizedBox(width: Spacing.xs));
    }

    children.add(
      Flexible(
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyles.body.copyWith(color: color),
        ),
      ),
    );

    if (trailing != null) {
      children.add(const SizedBox(width: Spacing.xs));
      children.add(
        ChipIconSlot(
          color: color,
          size: _iconSlotSize,
          slotSize: _iconSlotSize,
          child: trailing!,
        ),
      );
    }

    return children;
  }

  EdgeInsets get _padding {
    if (leading != null) {
      return const EdgeInsets.fromLTRB(
        Spacing.md,
        _vertical,
        Spacing.lg,
        _vertical,
      );
    }

    if (trailing != null) {
      return const EdgeInsets.fromLTRB(
        Spacing.lg,
        _vertical,
        Spacing.md,
        _vertical,
      );
    }

    return const EdgeInsets.symmetric(
      horizontal: Spacing.xl,
      vertical: _vertical,
    );
  }
}

const double _iconSlotSize = 20;
