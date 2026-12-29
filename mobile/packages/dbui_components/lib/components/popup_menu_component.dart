import 'dart:async';

import 'package:dbui_components/components/glass_component.dart';
import 'package:dbui_components/components/liquid_glass.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:dbui_components/theme/icon_sizes.dart';
import 'package:dbui_components/theme/spacing.dart';
import 'package:dbui_components/theme/text_styles.dart';
import 'package:dbui_components/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

class VaultPopupMenuOption<T> {
  const VaultPopupMenuOption({
    required this.value,
    required this.label,
    this.secondaryLabel,
    this.secondaryTrailingWidget,
    this.labelColor,
    this.leadingWidget,
    this.isActive = false,
    this.trailingWidget,
    this.activeTrailingWidget,
    this.enabled = true,
  });

  final T value;
  final String label;
  final String? secondaryLabel;
  final Widget? secondaryTrailingWidget;
  final Color? labelColor;
  final Widget? leadingWidget;
  final bool isActive;
  final Widget? trailingWidget;
  final Widget? activeTrailingWidget;
  final bool enabled;
}

class VaultPopupMenuButton<T> extends StatelessWidget {
  const VaultPopupMenuButton({
    required this.optionsBuilder,
    required this.onSelected,
    this.child,
    this.menuWidth = 240.0,
    this.itemHeight = 48.0,
    this.borderRadius = 26.0,
    this.itemHorizontalPadding = Spacing.lg,
    this.enabled = true,
    super.key,
  });

  final FutureOr<List<VaultPopupMenuOption<T>>> Function() optionsBuilder;
  final FutureOr<void> Function(T value) onSelected;
  final Widget? child;
  final double menuWidth;
  final double itemHeight;
  final double borderRadius;
  final double itemHorizontalPadding;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final child = this.child;
    final onTap = enabled ? () => _showMenu(context) : null;
    if (child == null) {
      return RoundButtonComponent(
        tooltip: MaterialLocalizations.of(context).moreButtonTooltip,
        icon: const HugeIcon(
          icon: HugeIcons.strokeRoundedMoreHorizontal,
          strokeWidth: 2.2,
        ),
        onTap: onTap,
      );
    }

    final button = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: child,
    );
    return Semantics(button: true, enabled: enabled, child: button);
  }

  Future<void> _showMenu(BuildContext context) async {
    final options = await optionsBuilder();
    if (!context.mounted || options.isEmpty) {
      return;
    }

    final selected = await showVaultPopupMenu<T>(
      context: context,
      options: options,
      menuWidth: menuWidth,
      itemHeight: itemHeight,
      borderRadius: borderRadius,
      itemHorizontalPadding: itemHorizontalPadding,
    );
    if (!context.mounted || selected == null) return;
    await onSelected(selected);
  }
}

/// A menu on glass that comes out of what was tapped, below it or above it, wherever there is room.
Future<T?> showVaultPopupMenu<T>({
  required BuildContext context,
  required List<VaultPopupMenuOption<T>> options,
  double menuWidth = 240.0,
  double itemHeight = 48.0,
  double borderRadius = 26.0,
  double itemHorizontalPadding = Spacing.lg,
}) {
  final button = context.findRenderObject()! as RenderBox;
  final navigator = Navigator.of(context);
  final overlay = navigator.overlay!.context.findRenderObject()! as RenderBox;
  final anchor = Rect.fromPoints(
    button.localToGlobal(Offset.zero, ancestor: overlay),
    button.localToGlobal(
      button.size.bottomRight(Offset.zero),
      ancestor: overlay,
    ),
  );
  return navigator.push(
    _GlassMenuRoute<T>(
      anchor: anchor,
      options: options,
      width: menuWidth,
      itemHeight: itemHeight,
      radius: borderRadius,
      itemPadding: itemHorizontalPadding,
      themes: InheritedTheme.capture(from: context, to: navigator.context),
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    ),
  );
}

class _GlassMenuRoute<T> extends PopupRoute<T> {
  _GlassMenuRoute({
    required this.anchor,
    required this.options,
    required this.width,
    required this.itemHeight,
    required this.radius,
    required this.itemPadding,
    required this.themes,
    required this.barrierLabel,
  });

  final Rect anchor;
  final List<VaultPopupMenuOption<T>> options;
  final double width;
  final double itemHeight;
  final double radius;
  final double itemPadding;
  final CapturedThemes themes;

  @override
  final String barrierLabel;

  @override
  Color? get barrierColor => null;

  @override
  bool get barrierDismissible => true;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 420);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 190);

  static const _edge = 6.0;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => themes.wrap(
    Builder(
      builder: (context) {
        final screen = MediaQuery.sizeOf(context);
        final safe = MediaQuery.viewPaddingOf(context);
        final height = options.length * itemHeight + 2 * _edge;
        final below = screen.height - safe.bottom - 12 - anchor.bottom - 8;
        final above = anchor.top - 8 - safe.top - 12;
        final isBelow = height <= below || below >= above;
        final shown = height.clamp(0.0, isBelow ? below : above).toDouble();
        final left = (anchor.center.dx - width / 2)
            .clamp(12.0, (screen.width - width - 12).clamp(12.0, 9999.0))
            .toDouble();
        final top = isBelow ? anchor.bottom + 8 : anchor.top - 8 - shown;
        return Stack(
          children: [
            Positioned(
              left: left,
              top: top,
              width: width,
              height: shown,
              child: _GlassMenu(
                animation: animation,
                // It comes out of the middle of the button.
                origin: Alignment(
                  ((anchor.center.dx - left) / width * 2 - 1).clamp(-1.0, 1.0),
                  isBelow ? -1 : 1,
                ),
                radius: radius,
                child: Semantics(
                  scopesRoute: true,
                  namesRoute: true,
                  explicitChildNodes: true,
                  label: MaterialLocalizations.of(context).popupMenuLabel,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(vertical: _edge),
                    child: Column(
                      children: [
                        for (final (i, option) in options.indexed)
                          _GlassMenuItem(
                            key: ValueKey('vault-popup-menu-item-$i'),
                            height: itemHeight,
                            padding: itemPadding,
                            onTap: option.enabled
                                ? () => Navigator.pop(context, option.value)
                                : null,
                            child: _VaultPopupMenuRow(option: option),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}

class _GlassMenu extends StatelessWidget {
  const _GlassMenu({
    required this.animation,
    required this.origin,
    required this.radius,
    required this.child,
  });

  final Animation<double> animation;
  final Alignment origin;
  final double radius;
  final Widget child;

  static const _grow = Cubic(.2, 1.28, .36, 1);

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: animation,
    builder: (context, child) {
      final isLeaving = animation.status == AnimationStatus.reverse;
      final t = animation.value;
      final grown = isLeaving
          ? Curves.easeInOutCubic.transform(t)
          : _grow.transform(t);
      final seen = isLeaving ? t : const Interval(.12, .55).transform(t);
      return Transform.scale(
        alignment: origin,
        scale: .12 + .88 * grown,
        child: GlassSurface(
          kind: GlassKind.panel,
          borderRadius: BorderRadius.circular(radius),
          // Glass cannot fade, as it needs to see the page. What is on it can.
          child: Opacity(opacity: seen.clamp(0.0, 1.0), child: child),
        ),
      );
    },
    child: Material(type: MaterialType.transparency, child: child),
  );
}

class _GlassMenuItem extends StatefulWidget {
  const _GlassMenuItem({
    super.key,
    required this.height,
    required this.padding,
    required this.onTap,
    required this.child,
  });

  final double height;
  final double padding;
  final VoidCallback? onTap;
  final Widget child;

  @override
  State<_GlassMenuItem> createState() => _GlassMenuItemState();
}

class _GlassMenuItemState extends State<_GlassMenuItem> {
  bool _isPressed = false;

  void _press(bool value) {
    if (widget.onTap != null) setState(() => _isPressed = value);
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: widget.onTap != null,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      onTapDown: (_) => _press(true),
      onTapUp: (_) => _press(false),
      onTapCancel: () => _press(false),
      child: Container(
        height: widget.height,
        margin: const EdgeInsets.symmetric(horizontal: 6),
        padding: EdgeInsets.symmetric(horizontal: widget.padding - 4),
        decoration: BoxDecoration(
          color: context.componentColors.textBase.withValues(
            alpha: _isPressed ? .09 : 0,
          ),
          borderRadius: BorderRadius.circular(20),
        ),
        child: widget.child,
      ),
    ),
  );
}

class _VaultPopupMenuRow<T> extends StatelessWidget {
  const _VaultPopupMenuRow({required this.option});

  final VaultPopupMenuOption<T> option;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final mutedStyle = TextStyles.mini.copyWith(color: colors.textLight);
    final titleStyle = TextStyles.body.copyWith(
      color: option.labelColor ?? colors.textBase,
    );
    final title = option.secondaryLabel == null
        ? Text(
            option.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: titleStyle,
          )
        : Row(
            children: [
              Flexible(
                child: Text(
                  option.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: titleStyle,
                ),
              ),
              const SizedBox(width: 6),
              Text('•', style: mutedStyle),
              const SizedBox(width: 6),
              Flexible(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        option.secondaryLabel!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: mutedStyle,
                      ),
                    ),
                    if (option.secondaryTrailingWidget != null) ...[
                      const SizedBox(width: Spacing.xs),
                      option.secondaryTrailingWidget!,
                    ],
                  ],
                ),
              ),
            ],
          );

    return Opacity(
      opacity: option.enabled ? 1 : 0.5,
      child: IconTheme.merge(
        data: IconThemeData(color: option.labelColor ?? colors.textBase),
        child: Row(
          children: [
            if (option.leadingWidget != null) ...[
              SizedBox.square(
                dimension: 24,
                child: Center(
                  child: IconTheme.merge(
                    data: const IconThemeData(size: IconSizes.small),
                    child: option.leadingWidget!,
                  ),
                ),
              ),
              const SizedBox(width: Spacing.md),
            ],
            Expanded(child: title),
            if (option.trailingWidget != null)
              option.trailingWidget!
            else if (option.activeTrailingWidget != null)
              option.isActive
                  ? option.activeTrailingWidget!
                  : const SizedBox(width: Spacing.md),
          ],
        ),
      ),
    );
  }
}
