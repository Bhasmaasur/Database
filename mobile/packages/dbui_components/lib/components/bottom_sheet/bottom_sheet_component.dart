import 'dart:async';
import 'dart:math' as math;

import 'package:dbui_components/components/buttons/icon_button_component.dart';
import 'package:dbui_components/components/glass_component.dart';
import 'package:dbui_components/components/liquid_glass.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:dbui_components/theme/radii.dart';
import 'package:dbui_components/theme/spacing.dart';
import 'package:dbui_components/theme/text_styles.dart';
import 'package:dbui_components/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

class _BottomSheetHeaderComponent extends StatelessWidget {
  const _BottomSheetHeaderComponent({
    this.title,
    this.illustration,
    this.onClose,
    this.closeResult,
    this.showCloseButton = true,
    this.closeTooltip = 'Close',
    this.textAlign,
    this.isCentered = false,
  });

  final String? title;
  final Widget? illustration;

  final FutureOr<void> Function()? onClose;
  final Object? closeResult;
  final bool showCloseButton;
  final String closeTooltip;
  final TextAlign? textAlign;
  final bool isCentered;

  @override
  Widget build(BuildContext context) {
    if (isCentered || illustration != null) {
      return _CenteredHeader(
        title: title,
        illustration: illustration,
        onClose: onClose,
        closeResult: closeResult,
        showCloseButton: showCloseButton,
        closeTooltip: closeTooltip,
      );
    }

    if (title == null) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          if (showCloseButton)
            _BottomSheetCloseButton(
              onClose: onClose,
              closeResult: closeResult,
              tooltip: closeTooltip,
            ),
        ],
      );
    }

    final colors = context.componentColors;

    return SizedBox(
      height: _headerHeight,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Text(
              title!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: textAlign,
              style: TextStyles.h2.copyWith(color: colors.textBase),
            ),
          ),
          if (showCloseButton) const SizedBox(width: Spacing.md),
          if (showCloseButton)
            _BottomSheetCloseButton(
              onClose: onClose,
              closeResult: closeResult,
              tooltip: closeTooltip,
            ),
        ],
      ),
    );
  }
}

class BottomSheetComponent extends StatelessWidget {
  const BottomSheetComponent({
    super.key,
    this.title,
    this.header,
    this.message,
    this.illustration,
    this.content,
    this.actions = const [],
    this.onClose,
    this.closeResult,
    this.showCloseButton = true,
    this.closeTooltip = 'Close',
    this.textAlign,
    this.crossAxisAlignment = CrossAxisAlignment.start,
    this.padding = const EdgeInsets.fromLTRB(20, 24, 20, 20),
    this.contentSpacing = Spacing.lg,
    this.actionsTopSpacing,
    this.backgroundColor,
    this.borderSide,
    this.isKeyboardAware = false,
    this.isScrollable = false,
    this.shrinkWrap = false,
    this.initialChildSize = 0.5,
    this.snap = false,
    this.snapSizes,
  });

  final String? title;
  final Widget? header;
  final String? message;
  final Widget? illustration;
  final Widget? content;
  final List<Widget> actions;

  // Called only by the close button, not other dismissal paths.
  final FutureOr<void> Function()? onClose;
  final Object? closeResult;
  final bool showCloseButton;
  final String closeTooltip;
  final TextAlign? textAlign;
  final CrossAxisAlignment crossAxisAlignment;
  final EdgeInsets padding;
  final double contentSpacing;
  final double? actionsTopSpacing;
  final Color? backgroundColor;

  final BorderSide? borderSide;

  final bool isKeyboardAware;
  final bool isScrollable;
  final bool shrinkWrap;

  final double initialChildSize;

  final bool snap;

  final List<double>? snapSizes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (theme.brightness == Brightness.light) return _build(context);
    // On black, what lies above something else is lighter.
    return Theme(
      data: theme.copyWith(
        extensions: [
          ...theme.extensions.values,
          ComponentColorTokens(context.componentColors.raised),
        ],
      ),
      child: Builder(builder: _build),
    );
  }

  Widget _build(BuildContext context) {
    final colors = context.componentColors;
    final isDesktop = _isDesktopPlatform(Theme.of(context).platform);
    final bottomInset = isKeyboardAware
        ? MediaQuery.viewInsetsOf(context).bottom
        : 0.0;

    final usesCenteredLayout =
        illustration != null || (message != null && content == null);

    final effectiveHeader =
        header ??
        ((title != null || showCloseButton || usesCenteredLayout)
            ? _BottomSheetHeaderComponent(
                title: title,
                illustration: illustration,
                onClose: onClose,
                closeResult: closeResult,
                showCloseButton: showCloseButton,
                closeTooltip: closeTooltip,
                textAlign: textAlign,
                isCentered: usesCenteredLayout,
              )
            : null);

    final effectiveContent =
        content ??
        (message == null
            ? null
            : Text(
                message!,
                textAlign: usesCenteredLayout ? TextAlign.center : textAlign,
                style: TextStyles.body.copyWith(color: colors.textLight),
              ));

    final effectiveCrossAxisAlignment = usesCenteredLayout
        ? CrossAxisAlignment.stretch
        : crossAxisAlignment;

    final effectiveContentSpacing = usesCenteredLayout
        ? Spacing.lg
        : contentSpacing;

    final effectiveActionsTopSpacing =
        actionsTopSpacing ?? (usesCenteredLayout ? Spacing.xxl : Spacing.lg);

    final children = <Widget>[
      ?effectiveHeader,
      if (effectiveContent != null) ...[
        if (effectiveHeader != null) SizedBox(height: effectiveContentSpacing),
        effectiveContent,
      ],
      if (actions.isNotEmpty) ...[
        SizedBox(height: effectiveActionsTopSpacing),
        _BottomSheetActions(actions: actions),
      ],
    ];

    final contentColumn = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: effectiveCrossAxisAlignment,
      children: children,
    );

    late final Widget sheetBody;
    if (isScrollable && (isDesktop || shrinkWrap)) {
      sheetBody = SingleChildScrollView(padding: padding, child: contentColumn);
    } else if (isScrollable) {
      sheetBody = DraggableScrollableSheet(
        expand: false,
        initialChildSize: initialChildSize,
        snap: snap,
        snapSizes: snapSizes,
        builder: (context, scrollController) {
          return ListView(
            controller: scrollController,
            padding: padding,
            shrinkWrap: true,
            children: children,
          );
        },
      );
    } else {
      sheetBody = Padding(padding: padding, child: contentColumn);
    }

    final borderRadius = BorderRadius.circular(Radii.bottomSheet);
    final outlinedBody = borderSide == null
        ? sheetBody
        : DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              border: Border.fromBorderSide(borderSide!),
              borderRadius: borderRadius,
            ),
            child: sheetBody,
          );

    // It floats a little inside of the screen.
    // The keyboard already supplies animated insets. Following them directly
    // avoids restarting a second padding animation on every frame.
    final outerPadding = isDesktop
        ? EdgeInsets.zero
        : EdgeInsets.fromLTRB(
            _outerMargin,
            0,
            _outerMargin,
            _outerMargin +
                math.max(
                  bottomInset,
                  MediaQuery.viewPaddingOf(context).bottom * .6,
                ),
          );
    final sheet = RepaintBoundary(
      child: GlassSurface(
        kind: GlassKind.sheet,
        borderRadius: borderRadius,
        tint: backgroundColor,
        child: Stack(
          children: [
            outlinedBody,
            if (!isDesktop)
              PositionedDirectional(
                top: 7,
                start: 0,
                end: 0,
                child: Center(
                  child: Container(
                    width: 36,
                    height: 5,
                    decoration: BoxDecoration(
                      color: colors.textLightest,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    return Padding(padding: outerPadding, child: sheet);
  }
}

Future<T?> showBottomSheetComponent<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isDismissible = true,
  bool enableDrag = true,
  bool useRootNavigator = false,
  Color? barrierColor,
}) {
  final colors = context.componentColors;
  final effectiveBarrierColor =
      barrierColor ??
      colors.specialScrim.withValues(
        alpha: Theme.of(context).brightness == Brightness.dark ? .46 : .22,
      );

  if (_isDesktopPlatform(Theme.of(context).platform)) {
    return _showDesktopDialog<T>(
      context: context,
      builder: builder,
      isDismissible: isDismissible,
      useRootNavigator: useRootNavigator,
      barrierColor: effectiveBarrierColor,
    );
  }

  return _showMobileBottomSheet<T>(
    context: context,
    builder: builder,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    useRootNavigator: useRootNavigator,
    barrierColor: effectiveBarrierColor,
  );
}

Future<T?> _showDesktopDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  required bool isDismissible,
  required bool useRootNavigator,
  required Color barrierColor,
}) {
  return showDialog<T>(
    context: context,
    useRootNavigator: useRootNavigator,
    barrierDismissible: isDismissible,
    barrierColor: barrierColor,
    builder: (dialogContext) {
      return Dialog(
        elevation: 0,
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(Spacing.xl),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: _desktopDialogMaxWidth,
            maxHeight: MediaQuery.sizeOf(dialogContext).height * 0.8,
          ),
          child: PopScope(canPop: isDismissible, child: builder(dialogContext)),
        ),
      );
    },
  );
}

Future<T?> _showMobileBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  required bool isDismissible,
  required bool enableDrag,
  required bool useRootNavigator,
  required Color barrierColor,
}) {
  return showModalBottomSheet<T>(
    context: context,
    useRootNavigator: useRootNavigator,
    isScrollControlled: true,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    elevation: 0,
    sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
        ? AnimationStyle.noAnimation
        : const AnimationStyle(
            duration: Duration(milliseconds: 165),
            reverseDuration: Duration(milliseconds: 125),
          ),
    backgroundColor: Colors.transparent,
    barrierColor: barrierColor,
    useSafeArea: true,
    builder: (context) {
      return PopScope(canPop: isDismissible, child: builder(context));
    },
  );
}

class _CenteredHeader extends StatelessWidget {
  const _CenteredHeader({
    required this.title,
    required this.illustration,
    required this.onClose,
    required this.closeResult,
    required this.showCloseButton,
    required this.closeTooltip,
  });

  final String? title;
  final Widget? illustration;
  final FutureOr<void> Function()? onClose;
  final Object? closeResult;
  final bool showCloseButton;
  final String closeTooltip;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            if (showCloseButton)
              _BottomSheetCloseButton(
                onClose: onClose,
                closeResult: closeResult,
                tooltip: closeTooltip,
              ),
          ],
        ),
        if (showCloseButton && (illustration != null || title != null))
          const SizedBox(height: Spacing.xs),
        if (illustration != null)
          _BottomSheetIllustration(child: illustration!),
        if (title != null) ...[
          SizedBox(height: illustration == null ? 0 : Spacing.lg),
          Text(
            title!,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyles.h2.copyWith(color: colors.textBase),
          ),
        ],
      ],
    );
  }
}

class _BottomSheetIllustration extends StatelessWidget {
  const _BottomSheetIllustration({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.only(bottom: _illustrationSlotBottomInset),
        child: FittedBox(
          alignment: Alignment.bottomCenter,
          fit: BoxFit.scaleDown,
          child: child,
        ),
      ),
    );
  }
}

class _BottomSheetCloseButton extends StatelessWidget {
  const _BottomSheetCloseButton({
    required this.onClose,
    required this.closeResult,
    required this.tooltip,
  });

  final FutureOr<void> Function()? onClose;
  final Object? closeResult;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return IconButtonComponent(
      tooltip: tooltip,
      variant: IconButtonComponentVariant.circular,
      size: 34,
      shouldSurfaceExecutionStates: false,
      icon: const HugeIcon(
        icon: HugeIcons.strokeRoundedCancel01,
        size: 18,
        strokeWidth: 2.2,
      ),
      onTap: () => _handleClose(context),
    );
  }

  Future<void> _handleClose(BuildContext context) async {
    await Future.sync(onClose ?? () {});
    if (!context.mounted) {
      return;
    }

    final route = ModalRoute.of(context);
    if (route == null || route.isCurrent) {
      Navigator.of(context).pop(closeResult);
    }
  }
}

class _BottomSheetActions extends StatelessWidget {
  const _BottomSheetActions({required this.actions});

  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var index = 0; index < actions.length; index++) ...[
          actions[index],
          if (index != actions.length - 1) const SizedBox(height: Spacing.md),
        ],
      ],
    );
  }
}

const double _headerHeight = 38;
const double _outerMargin = 8;
const double _illustrationSlotBottomInset = 11;
const double _desktopDialogMaxWidth = 440;

bool _isDesktopPlatform(TargetPlatform platform) => switch (platform) {
  TargetPlatform.linux ||
  TargetPlatform.macOS ||
  TargetPlatform.windows => true,
  _ => false,
};
