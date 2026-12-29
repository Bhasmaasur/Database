import 'package:material_ui/material_ui.dart';

/// One family in few sizes. What is large is set in its display cut and tighter.
class TextStyles {
  const TextStyles._();

  static const String fontFamily = 'Inter';
  static const String displayFontFamily = 'InterDisplay';
  static const String fontPackage = 'dbui_components';

  static const display1 = TextStyle(
    fontFamily: displayFontFamily,
    package: fontPackage,
    fontSize: 32,
    height: 38 / 32,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.7,
  );

  static const display2 = TextStyle(
    fontFamily: displayFontFamily,
    package: fontPackage,
    fontSize: 24,
    height: 30 / 24,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.4,
  );

  static const display3 = TextStyle(
    fontFamily: displayFontFamily,
    package: fontPackage,
    fontSize: 20,
    height: 25 / 20,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.2,
  );

  static const h1 = TextStyle(
    fontFamily: displayFontFamily,
    package: fontPackage,
    fontSize: 22,
    height: 28 / 22,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.3,
  );

  static const h1Bold = TextStyle(
    fontFamily: displayFontFamily,
    package: fontPackage,
    fontSize: 22,
    height: 28 / 22,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.3,
  );

  static const h2 = TextStyle(
    fontFamily: displayFontFamily,
    package: fontPackage,
    fontSize: 20,
    height: 25 / 20,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.2,
  );

  static const large = TextStyle(
    fontFamily: fontFamily,
    package: fontPackage,
    fontSize: 16.5,
    height: 22 / 16.5,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.25,
  );

  static const bodyBold = TextStyle(
    fontFamily: fontFamily,
    package: fontPackage,
    fontSize: 16,
    height: 21 / 16,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.2,
  );

  static const body = TextStyle(
    fontFamily: fontFamily,
    package: fontPackage,
    fontSize: 16,
    height: 21 / 16,
    fontWeight: FontWeight.w400,
    letterSpacing: -0.2,
  );

  static const bodyLink = TextStyle(
    fontFamily: fontFamily,
    package: fontPackage,
    fontSize: 16,
    height: 21 / 16,
    fontWeight: FontWeight.w400,
    letterSpacing: -0.2,
    decoration: TextDecoration.underline,
  );

  static const mini = TextStyle(
    fontFamily: fontFamily,
    package: fontPackage,
    fontSize: 13,
    height: 18 / 13,
    fontWeight: FontWeight.w400,
    letterSpacing: -0.05,
  );

  static const miniBold = TextStyle(
    fontFamily: fontFamily,
    package: fontPackage,
    fontSize: 13,
    height: 18 / 13,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.05,
  );

  static const tiny = TextStyle(
    fontFamily: fontFamily,
    package: fontPackage,
    fontSize: 11,
    height: 13 / 11,
    fontWeight: FontWeight.w500,
    letterSpacing: 0,
  );
}
