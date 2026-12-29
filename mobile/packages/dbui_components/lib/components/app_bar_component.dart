import 'dart:math' as math;

import 'package:dbui_components/components/glass_component.dart';
import 'package:dbui_components/components/page_light.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:dbui_components/theme/spacing.dart';
import 'package:dbui_components/theme/text_styles.dart';
import 'package:dbui_components/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// What the bar shows instead of its buttons while something on the page is selected.
class SelectionTitle {
  const SelectionTitle({
    required this.title,
    required this.toggleAllLabel,
    required this.onToggleAll,
    required this.doneTooltip,
    required this.onDone,
  });

  /// Like "2 selected".
  final String title;
  final String toggleAllLabel;
  final VoidCallback onToggleAll;
  final String doneTooltip;
  final VoidCallback onDone;
}

/// A page with its title in large letters. When the page is scrolled, the title gets small and stays
/// at the top. The buttons float there on glass, and the page fades away behind them.
class AppBarComponent extends StatefulWidget {
  const AppBarComponent({
    super.key,
    required this.title,
    required this.slivers,
    this.eyebrow,
    this.subtitle,
    this.onTitleTap,
    this.onTitleDoubleTap,
    this.onTitleLongPress,
    this.backButton,
    this.onBack,
    this.actions = const [],
    this.isMainPage = false,
    this.selection,
    this.controller,
    this.physics,
  });

  final String title;

  /// Where this is, above the title.
  final String? eyebrow;
  final String? subtitle;
  final VoidCallback? onTitleTap;
  final VoidCallback? onTitleDoubleTap;
  final VoidCallback? onTitleLongPress;
  final Widget? backButton;
  final VoidCallback? onBack;
  final List<Widget> actions;

  /// Main pages have nothing to go back to, so their title is beside the [actions].
  final bool isMainPage;

  /// Null if nothing is selected.
  final SelectionTitle? selection;
  final List<Widget> slivers;
  final ScrollController? controller;
  final ScrollPhysics? physics;

  @override
  State<AppBarComponent> createState() => _AppBarComponentState();
}

class _AppBarComponentState extends State<AppBarComponent> {
  /// How far the page is scrolled when only the small title is left.
  double _collapsedAt = 0;

  /// A page that was let go with half of its title does not stay like that.
  bool _settle(ScrollEndNotification notification) {
    final at = notification.metrics;
    if (notification.depth != 0 ||
        at.axis != Axis.vertical ||
        at.pixels <= 0 ||
        at.pixels >= _collapsedAt - .5 ||
        at.maxScrollExtent < _collapsedAt) {
      return false;
    }
    final position = Scrollable.maybeOf(notification.context!)?.position;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || position == null) return;
      // Somebody touches it again.
      if (position.isScrollingNotifier.value || position.pixels != at.pixels) {
        return;
      }
      position.animateTo(
        position.pixels < _collapsedAt / 2 ? 0 : _collapsedAt,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    });
    WidgetsBinding.instance.scheduleFrame();
    return false;
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollEndNotification>(
        onNotification: _settle,
        child: PageGlow(
          // Measure the title on viewport changes. SliverLayoutBuilder also
          // receives a fresh scroll offset on every tick of a fling.
          child: LayoutBuilder(
            builder: (context, constraints) {
              final title = _TitleDelegate.measured(
                widget,
                context,
                width: constraints.maxWidth,
              );
              _collapsedAt = title.maxExtent - title.minExtent;
              return CustomScrollView(
                controller: widget.controller,
                physics: widget.physics,
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                slivers: [
                  SliverPersistentHeader(pinned: true, delegate: title),
                  ...widget.slivers,
                ],
              );
            },
          ),
        ),
      );
}

const _barHeight = 58.0;
const _side = 20.0;

/// How much room a button and what is beside it take.
const _actionWidth = 52.0;

class _TitleDelegate extends SliverPersistentHeaderDelegate {
  _TitleDelegate(
    this.page, {
    required this.top,
    required this.titleTop,
    required this.titleHeight,
    required this.textScaler,
  });

  factory _TitleDelegate.measured(
    AppBarComponent page,
    BuildContext context, {
    required double width,
  }) {
    final scaler = MediaQuery.textScalerOf(context);
    final isBold = MediaQuery.boldTextOf(context);
    final actions = page.isMainPage ? page.actions.length * _actionWidth : 0.0;
    double heightOf(String? text, TextStyle style, int lines) {
      if (text == null || text.isEmpty) return 0;
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: isBold ? style.copyWith(fontWeight: FontWeight.bold) : style,
        ),
        maxLines: lines,
        textDirection: Directionality.of(context),
        textScaler: scaler,
      )..layout(maxWidth: math.max(40, width - 2 * _side - actions));
      final height = painter.height;
      painter.dispose();
      return height;
    }

    return _TitleDelegate(
      page,
      top: MediaQuery.paddingOf(context).top,
      titleTop: page.isMainPage ? 10 : _barHeight + 2,
      titleHeight:
          heightOf(page.eyebrow, TextStyles.mini, 1) +
          heightOf(page.title, TextStyles.display1, 2) +
          (page.subtitle == null
              ? 0
              : heightOf(page.subtitle, TextStyles.mini, 2) + 2),
      textScaler: scaler,
    );
  }

  final AppBarComponent page;
  final double top;
  final double titleTop;
  final double titleHeight;
  final TextScaler textScaler;

  @override
  double get minExtent => top + _barHeight;

  @override
  double get maxExtent =>
      math.max(minExtent, top + titleTop + titleHeight + 16);

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final range = math.max(1.0, maxExtent - minExtent);
    final gone = (shrinkOffset / range).clamp(0.0, 1.0);
    final isScrolled = shrinkOffset > 0 || overlapsContent;
    // The small title comes when the large one is nearly under the bar.
    final small = ((gone - .62) / .38).clamp(0.0, 1.0);
    final large = (1 - (gone - .35) / .5).clamp(0.0, 1.0);
    final faded = isScrolled ? (gone / .8).clamp(0.0, 1.0) : 0.0;
    final selection = page.selection;

    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        if (faded > 0)
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: minExtent + 30,
            child: ScrollEdge(strength: faded),
          ),
        // Beside the buttons it moves behind the clock, below them it ends at the bar.
        Positioned.fill(
          top: page.isMainPage ? 0 : top + _barHeight - 4,
          child: ClipRect(
            child: Stack(
              children: [
                Positioned(
                  left: _side,
                  right:
                      _side +
                      (page.isMainPage
                          ? page.actions.length * _actionWidth
                          : 0),
                  top:
                      titleTop -
                      shrinkOffset +
                      (page.isMainPage ? top : 4 - _barHeight),
                  child: IgnorePointer(
                    ignoring: large < .5,
                    child: Opacity(
                      // Beside the buttons there is room for one of them.
                      opacity: page.isMainPage && selection != null ? 0 : large,
                      child: _largeTitle(context),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: top,
          height: _barHeight,
          child: _bar(context, small),
        ),
      ],
    );
  }

  Widget _largeTitle(BuildContext context) {
    final colors = context.componentColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (page.eyebrow case final eyebrow? when eyebrow.isNotEmpty)
          Text(
            eyebrow,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyles.mini.copyWith(color: colors.textLight),
          ),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: page.onTitleTap,
          onDoubleTap: page.onTitleDoubleTap,
          onLongPress: page.onTitleLongPress,
          child: Semantics(
            header: true,
            child: Text(
              page.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyles.display1.copyWith(color: colors.textBase),
            ),
          ),
        ),
        if (page.subtitle case final subtitle?)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyles.mini.copyWith(color: colors.textLight),
            ),
          ),
      ],
    );
  }

  Widget _bar(BuildContext context, double small) {
    final colors = context.componentColors;
    if (page.selection case final selection?) {
      return SelectionTitleBar(selection);
    }
    final canGoBack =
        !page.isMainPage &&
        (page.onBack != null || (ModalRoute.of(context)?.canPop ?? false));
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
      child: NavigationToolbar(
        centerMiddle: true,
        middleSpacing: Spacing.md,
        leading:
            page.backButton ??
            (canGoBack ? BackButtonComponent(onTap: page.onBack) : null),
        middle: small <= 0
            ? null
            : ExcludeSemantics(
                child: Opacity(
                  opacity: small,
                  child: Text(
                    page.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyles.large.copyWith(color: colors.textBase),
                  ),
                ),
              ),
        trailing: page.actions.isEmpty
            ? null
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (i, action) in page.actions.indexed) ...[
                    if (i > 0) const SizedBox(width: Spacing.sm),
                    action,
                  ],
                ],
              ),
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _TitleDelegate oldDelegate) => true;
}

/// The bar of a page on which something is selected.
class SelectionTitleBar extends StatelessWidget {
  const SelectionTitleBar(this.selection, {super.key});

  final SelectionTitle selection;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: _barHeight,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
      child: NavigationToolbar(
        centerMiddle: true,
        middleSpacing: Spacing.md,
        leading: _Arriving(
          child: GlassTextButton(
            label: selection.toggleAllLabel,
            onTap: selection.onToggleAll,
          ),
        ),
        middle: Text(
          selection.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyles.large.copyWith(
            color: context.componentColors.textBase,
          ),
        ),
        trailing: _Arriving(
          child: RoundButtonComponent(
            tooltip: selection.doneTooltip,
            isFilled: true,
            onTap: selection.onDone,
            icon: const HugeIcon(
              icon: HugeIcons.strokeRoundedTick02,
              strokeWidth: 2.4,
              size: 24,
            ),
          ),
        ),
      ),
    ),
  );
}

/// Pops up like a drop that comes out of the page.
class _Arriving extends StatelessWidget {
  const _Arriving({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder(
    tween: Tween(begin: .6, end: 1.0),
    duration: const Duration(milliseconds: 420),
    curve: Curves.easeOutBack,
    builder: (context, scale, child) =>
        Transform.scale(scale: scale, child: child),
    child: child,
  );
}

/// Goes back to the page before.
class BackButtonComponent extends StatelessWidget {
  const BackButtonComponent({super.key, this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Center(
    widthFactor: 1,
    child: RoundButtonComponent(
      tooltip: MaterialLocalizations.of(context).backButtonTooltip,
      onTap: onTap ?? () => Navigator.maybePop(context),
      icon: const HugeIcon(
        icon: HugeIcons.strokeRoundedArrowLeft01,
        strokeWidth: 2.2,
        size: 24,
      ),
    ),
  );
}

/// The bar of a page that has no large title.
class PlainBarComponent extends StatelessWidget implements PreferredSizeWidget {
  const PlainBarComponent({
    super.key,
    this.title,
    this.onBack,
    this.actions = const [],
    this.backgroundColor,
  });

  final String? title;
  final VoidCallback? onBack;
  final List<Widget> actions;
  final Color? backgroundColor;

  @override
  Size get preferredSize => const Size.fromHeight(_barHeight);

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final canGoBack =
        onBack != null || (ModalRoute.of(context)?.canPop ?? false);
    return ColoredBox(
      color: backgroundColor ?? Colors.transparent,
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: _barHeight,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
            child: NavigationToolbar(
              centerMiddle: true,
              middleSpacing: Spacing.md,
              leading: canGoBack ? BackButtonComponent(onTap: onBack) : null,
              middle: title == null
                  ? null
                  : Text(
                      title!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyles.large.copyWith(color: colors.textBase),
                    ),
              trailing: actions.isEmpty
                  ? null
                  : Row(mainAxisSize: MainAxisSize.min, children: actions),
            ),
          ),
        ),
      ),
    );
  }
}
