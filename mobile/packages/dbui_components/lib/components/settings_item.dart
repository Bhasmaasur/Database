import 'dart:async';

import 'package:dbui_components/components/menu_component.dart';
import 'package:dbui_components/components/symbol_component.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:dbui_components/theme/colors.dart';
import 'package:dbui_components/theme/icon_sizes.dart';
import 'package:dbui_components/theme/theme.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

class SettingsItem extends StatelessWidget {
  const SettingsItem({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.svgIconPath,
    this.tint,
    this.trailing,
    this.onTap,
    this.onDoubleTap,
    this.showChevron = true,
    this.isDestructive = false,
    this.showOnlyLoadingState = false,
    this.titleMaxLines = 2,
    this.subtitleMaxLines = 1,
    this.wrapText = false,
    this.semanticsIdentifier,
  });

  final String title;
  final String? subtitle;
  final List<List<dynamic>>? icon;
  final String? svgIconPath;

  /// Puts the icon on a tile of this colour.
  final Color? tint;
  final Widget? trailing;
  final FutureOr<void> Function()? onTap;
  final FutureOr<void> Function()? onDoubleTap;
  final bool showChevron;
  final bool isDestructive;
  final bool showOnlyLoadingState;
  final int titleMaxLines;
  final int subtitleMaxLines;

  /// Shows all of the text, however many lines that takes.
  final bool wrapText;
  final String? semanticsIdentifier;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final textColor = isDestructive ? colors.warning : colors.textBase;
    final iconColor = isDestructive ? colors.warning : colors.primary;

    final item = MenuComponent(
      title: title,
      subtitle: subtitle,
      titleColor: textColor,
      iconColor: iconColor,
      leading: _buildLeading(iconColor),
      trailing: trailing ?? (showChevron ? _chevron(colors) : null),
      showOnlyLoadingState: showOnlyLoadingState,
      titleMaxLines: titleMaxLines,
      subtitleMaxLines: subtitleMaxLines,
      wrapText: wrapText,
      onTap: onTap,
      onDoubleTap: onDoubleTap,
    );
    final identifier = semanticsIdentifier;
    return identifier == null
        ? item
        : Semantics(identifier: identifier, child: item);
  }

  Widget? _buildLeading(Color color) {
    if (icon != null && tint != null) {
      return SymbolTile(icon: icon!, color: tint!);
    }
    if (icon != null) {
      return HugeIcon(
        icon: icon!,
        color: color,
        size: IconSizes.medium,
        strokeWidth: 1.7,
      );
    }
    if (svgIconPath != null) {
      return SvgPicture.asset(
        svgIconPath!,
        colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
        width: IconSizes.small,
        height: IconSizes.small,
      );
    }
    return null;
  }

  Widget _chevron(ColorTokens colors) {
    return HugeIcon(
      icon: HugeIcons.strokeRoundedArrowRight01,
      color: colors.textLighter.withValues(alpha: .8),
      size: IconSizes.small,
      strokeWidth: 2,
    );
  }
}
