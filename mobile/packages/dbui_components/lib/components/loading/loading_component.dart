import 'dart:ui' show SemanticsRole;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:dbui_components/theme/theme.dart';

enum LoadingComponentSize {
  small(16),
  medium(24),
  large(36);

  const LoadingComponentSize(this.diameter);

  final double diameter;
}

/// Turns while something is on its way.
class LoadingComponent extends StatelessWidget {
  const LoadingComponent({
    super.key,
    this.size = LoadingComponentSize.medium,
    this.color,
    this.semanticsLabel,
  });

  final LoadingComponentSize size;
  final Color? color;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) => Semantics(
    label: semanticsLabel,
    role: SemanticsRole.loadingSpinner,
    child: RepaintBoundary(
      child: CupertinoActivityIndicator(
        radius: size.diameter / 2,
        color: color ?? context.componentColors.textLight,
      ),
    ),
  );
}
