import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// For the phone's own clock and buttons above and below a page of the colour [ground], which the
/// page continues behind.
SystemUiOverlayStyle systemBarsOn(
  BuildContext context,
  Color ground, {
  bool? isDark,
}) {
  final icons =
      isDark ?? ThemeData.estimateBrightnessForColor(ground) == Brightness.dark
      ? Brightness.light
      : Brightness.dark;
  // Before Android 10, pages end above the buttons.
  final isBehindButtons = MediaQuery.viewPaddingOf(context).bottom > 0;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: icons,
    systemStatusBarContrastEnforced: false,
    systemNavigationBarColor: isBehindButtons ? Colors.transparent : ground,
    systemNavigationBarDividerColor: Colors.transparent,
    systemNavigationBarIconBrightness: icons,
    systemNavigationBarContrastEnforced: false,
  );
}

/// For pages that are dark whatever the theme is.
class DarkPage extends StatelessWidget {
  const DarkPage({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      AnnotatedRegion(value: systemBarsOn(context, Colors.black), child: child);
}
