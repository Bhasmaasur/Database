import 'package:material_ui/material_ui.dart';

/// Display only. Reverse paper brightness while retaining the differences
/// between RGB channels so coloured marks keep their hue.
abstract final class DocumentPaper {
  static const night = Color(0xff191919);
  static const filter = ColorFilter.matrix([
    .27,
    -.545,
    -.545,
    0,
    234,
    -.545,
    .27,
    -.545,
    0,
    234,
    -.545,
    -.545,
    .27,
    0,
    234,
    0,
    0,
    0,
    1,
    0,
  ]);

  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static Color background(BuildContext context) =>
      isDark(context) ? night : Colors.white;

  static Widget display(BuildContext context, Widget child) => isDark(context)
      ? ColorFiltered(colorFilter: filter, child: child)
      : child;
}
