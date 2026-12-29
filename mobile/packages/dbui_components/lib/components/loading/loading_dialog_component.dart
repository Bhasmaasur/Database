import 'dart:async';

import 'package:dbui_components/components/glass_component.dart';
import 'package:dbui_components/components/liquid_glass.dart';
import 'package:dbui_components/components/loading/loading_component.dart';
import 'package:dbui_components/theme/motion.dart';
import 'package:dbui_components/theme/spacing.dart';
import 'package:dbui_components/theme/text_styles.dart';
import 'package:dbui_components/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

LoadingComponentHandle showLoadingComponent(
  BuildContext context,
  String message, {
  bool isDismissible = false,
}) {
  final navigator = Navigator.of(context, rootNavigator: true);
  final themes = InheritedTheme.capture(from: context, to: navigator.context);
  final updates = ValueNotifier(message);
  final route = RawDialogRoute<void>(
    barrierDismissible: isDismissible,
    barrierColor: context.componentColors.specialScrim,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    transitionDuration: Motion.standard,
    transitionBuilder: _loadingTransition,
    traversalEdgeBehavior: TraversalEdgeBehavior.closedLoop,
    pageBuilder: (_, _, _) => themes.wrap(
      PopScope(
        canPop: isDismissible,
        child: SafeArea(child: _LoadingDialog(message: updates)),
      ),
    ),
  );
  unawaited(route.completed.then((_) => updates.dispose()));
  unawaited(navigator.push(route));
  return LoadingComponentHandle._(route, updates);
}

class LoadingComponentHandle {
  LoadingComponentHandle._(this._route, this._message);

  final RawDialogRoute<void> _route;
  final ValueNotifier<String> _message;

  bool isShowing() => _route.isActive;

  void update({String? message}) {
    if (!_route.isActive) return;
    if (message != null) _message.value = message;
  }

  Future<void> hide() {
    final navigator = _route.navigator;
    if (navigator != null && _route.isActive) {
      if (_route.isCurrent) {
        navigator.pop();
      } else {
        navigator.removeRoute(_route);
      }
    }
    return _route.completed;
  }
}

class _LoadingDialog extends StatelessWidget {
  const _LoadingDialog({required this.message});

  final ValueNotifier<String> message;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: Spacing.xl),
      child: Center(
        heightFactor: 1,
        child: GlassSurface(
          kind: GlassKind.panel,
          borderRadius: BorderRadius.circular(28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 156, maxWidth: 260),
            child: IntrinsicWidth(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 26, 24, 22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const LoadingComponent(size: LoadingComponentSize.large),
                    const SizedBox(height: Spacing.lg),
                    ValueListenableBuilder<String>(
                      valueListenable: message,
                      builder: (_, message, _) => Text(
                        message,
                        textAlign: TextAlign.center,
                        style: TextStyles.body.copyWith(color: colors.textBase),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Widget _loadingTransition(
  BuildContext context,
  Animation<double> animation,
  Animation<double> secondaryAnimation,
  Widget child,
) {
  // Glass has to see the page behind it, so it grows instead of fading in.
  return ScaleTransition(
    scale: animation.drive(
      Tween<double>(
        begin: .05,
        end: 1,
      ).chain(CurveTween(curve: Curves.easeOutBack)),
    ),
    child: child,
  );
}
