import 'package:material_ui/material_ui.dart';

enum ComponentApp { photos, auth, database }

class ColorTokens {
  const ColorTokens({
    required this.primaryLight,
    required this.primaryLightHover,
    required this.primaryLightPressed,
    required this.primaryStroke,
    required this.primary,
    required this.primaryDark,
    required this.primaryDarker,
    required this.greenLight,
    required this.greenLightHover,
    required this.greenLightPressed,
    required this.greenStroke,
    required this.green,
    required this.greenDark,
    required this.greenDarker,
    required this.blueLight,
    required this.blueLightHover,
    required this.blueLightPressed,
    required this.blueStroke,
    required this.blue,
    required this.blueDark,
    required this.blueDarker,
    required this.purpleLight,
    required this.purpleLightHover,
    required this.purpleLightPressed,
    required this.purpleStroke,
    required this.purple,
    required this.purpleDark,
    required this.purpleDarker,
    required this.warningLight,
    required this.warning,
    required this.warningDark,
    required this.warningDarker,
    required this.cautionLight,
    required this.caution,
    required this.textLight,
    required this.textBase,
    required this.textDark,
    required this.textDarker,
    required this.textLighter,
    required this.textLightest,
    required this.textReverse,
    required this.iconColor,
    required this.backgroundBase,
    required this.fillLight,
    required this.fillBase,
    required this.fillDark,
    required this.fillDarker,
    required this.fillDarkest,
    required this.strokeDark,
    required this.strokeFaint,
    required this.accentOrangeLight,
    required this.accentPinkLight,
    required this.accentTealLight,
    required this.accentOrange,
    required this.accentPink,
    required this.accentTeal,
    required this.specialContentReverse,
    required this.specialScrim,
    required this.specialWhite,
    required this.specialWhiteOverlay,
    this.onPrimary = const Color.fromRGBO(255, 255, 255, 1),
  });

  final Color primaryLight;
  final Color primaryLightHover;
  final Color primaryLightPressed;
  final Color primaryStroke;
  final Color primary;
  final Color primaryDark;
  final Color primaryDarker;
  final Color greenLight;
  final Color greenLightHover;
  final Color greenLightPressed;
  final Color greenStroke;
  final Color green;
  final Color greenDark;
  final Color greenDarker;
  final Color blueLight;
  final Color blueLightHover;
  final Color blueLightPressed;
  final Color blueStroke;
  final Color blue;
  final Color blueDark;
  final Color blueDarker;
  final Color purpleLight;
  final Color purpleLightHover;
  final Color purpleLightPressed;
  final Color purpleStroke;
  final Color purple;
  final Color purpleDark;
  final Color purpleDarker;
  final Color warningLight;
  final Color warning;
  final Color warningDark;
  final Color warningDarker;
  final Color cautionLight;
  final Color caution;
  final Color textLight;
  final Color textBase;
  final Color textDark;
  final Color textDarker;
  final Color textLighter;
  final Color textLightest;
  final Color textReverse;
  final Color iconColor;
  final Color backgroundBase;
  final Color fillLight;
  final Color fillBase;
  final Color fillDark;
  final Color fillDarker;
  final Color fillDarkest;
  final Color strokeDark;
  final Color strokeFaint;
  final Color accentOrangeLight;
  final Color accentPinkLight;
  final Color accentTealLight;
  final Color accentOrange;
  final Color accentPink;
  final Color accentTeal;
  final Color specialContentReverse;
  final Color specialScrim;
  final Color specialWhite;
  final Color specialWhiteOverlay;

  /// For text and icons on [primary].
  final Color onPrimary;

  static const light = colorTokensLight;
  static const dark = colorTokensDark;

  factory ColorTokens.forApp(
    ComponentApp app, {
    Brightness brightness = Brightness.light,
  }) {
    final base = brightness == Brightness.dark
        ? colorTokensDark
        : colorTokensLight;
    return base.withPrimary(_primaryTokensForApp(app, brightness));
  }

  ColorTokens withPrimary(PrimaryColorTokens primaryTokens) {
    return copyWith(
      primaryLight: primaryTokens.primaryLight,
      primaryLightHover: primaryTokens.primaryLightHover,
      primaryLightPressed: primaryTokens.primaryLightPressed,
      primaryStroke: primaryTokens.primaryStroke,
      primary: primaryTokens.primary,
      primaryDark: primaryTokens.primaryDark,
      primaryDarker: primaryTokens.primaryDarker,
    );
  }

  /// For what lies above the page in a dark theme.
  ColorTokens get raised {
    Color lighter(Color color, double by) =>
        Color.lerp(color, const Color(0xFFFFFFFF), by)!;
    return copyWith(
      backgroundBase: fillLight,
      fillLight: lighter(fillLight, .075),
      fillDark: lighter(fillLight, .12),
      fillDarker: lighter(fillLight, .17),
      fillDarkest: lighter(fillLight, .24),
      strokeFaint: lighter(fillLight, .15),
    );
  }

  ColorTokens copyWith({
    Color? primaryLight,
    Color? primaryLightHover,
    Color? primaryLightPressed,
    Color? primaryStroke,
    Color? primary,
    Color? primaryDark,
    Color? primaryDarker,
    Color? greenLight,
    Color? greenLightHover,
    Color? greenLightPressed,
    Color? greenStroke,
    Color? green,
    Color? greenDark,
    Color? greenDarker,
    Color? blueLight,
    Color? blueLightHover,
    Color? blueLightPressed,
    Color? blueStroke,
    Color? blue,
    Color? blueDark,
    Color? blueDarker,
    Color? purpleLight,
    Color? purpleLightHover,
    Color? purpleLightPressed,
    Color? purpleStroke,
    Color? purple,
    Color? purpleDark,
    Color? purpleDarker,
    Color? warningLight,
    Color? warning,
    Color? warningDark,
    Color? warningDarker,
    Color? cautionLight,
    Color? caution,
    Color? textLight,
    Color? textBase,
    Color? textDark,
    Color? textDarker,
    Color? textLighter,
    Color? textLightest,
    Color? textReverse,
    Color? iconColor,
    Color? backgroundBase,
    Color? fillLight,
    Color? fillBase,
    Color? fillDark,
    Color? fillDarker,
    Color? fillDarkest,
    Color? strokeDark,
    Color? strokeFaint,
    Color? accentOrangeLight,
    Color? accentPinkLight,
    Color? accentTealLight,
    Color? accentOrange,
    Color? accentPink,
    Color? accentTeal,
    Color? specialContentReverse,
    Color? specialScrim,
    Color? specialWhite,
    Color? specialWhiteOverlay,
    Color? onPrimary,
  }) {
    return ColorTokens(
      primaryLight: primaryLight ?? this.primaryLight,
      primaryLightHover: primaryLightHover ?? this.primaryLightHover,
      primaryLightPressed: primaryLightPressed ?? this.primaryLightPressed,
      primaryStroke: primaryStroke ?? this.primaryStroke,
      primary: primary ?? this.primary,
      primaryDark: primaryDark ?? this.primaryDark,
      primaryDarker: primaryDarker ?? this.primaryDarker,
      greenLight: greenLight ?? this.greenLight,
      greenLightHover: greenLightHover ?? this.greenLightHover,
      greenLightPressed: greenLightPressed ?? this.greenLightPressed,
      greenStroke: greenStroke ?? this.greenStroke,
      green: green ?? this.green,
      greenDark: greenDark ?? this.greenDark,
      greenDarker: greenDarker ?? this.greenDarker,
      blueLight: blueLight ?? this.blueLight,
      blueLightHover: blueLightHover ?? this.blueLightHover,
      blueLightPressed: blueLightPressed ?? this.blueLightPressed,
      blueStroke: blueStroke ?? this.blueStroke,
      blue: blue ?? this.blue,
      blueDark: blueDark ?? this.blueDark,
      blueDarker: blueDarker ?? this.blueDarker,
      purpleLight: purpleLight ?? this.purpleLight,
      purpleLightHover: purpleLightHover ?? this.purpleLightHover,
      purpleLightPressed: purpleLightPressed ?? this.purpleLightPressed,
      purpleStroke: purpleStroke ?? this.purpleStroke,
      purple: purple ?? this.purple,
      purpleDark: purpleDark ?? this.purpleDark,
      purpleDarker: purpleDarker ?? this.purpleDarker,
      warningLight: warningLight ?? this.warningLight,
      warning: warning ?? this.warning,
      warningDark: warningDark ?? this.warningDark,
      warningDarker: warningDarker ?? this.warningDarker,
      cautionLight: cautionLight ?? this.cautionLight,
      caution: caution ?? this.caution,
      textLight: textLight ?? this.textLight,
      textBase: textBase ?? this.textBase,
      textDark: textDark ?? this.textDark,
      textDarker: textDarker ?? this.textDarker,
      textLighter: textLighter ?? this.textLighter,
      textLightest: textLightest ?? this.textLightest,
      textReverse: textReverse ?? this.textReverse,
      iconColor: iconColor ?? this.iconColor,
      backgroundBase: backgroundBase ?? this.backgroundBase,
      fillLight: fillLight ?? this.fillLight,
      fillBase: fillBase ?? this.fillBase,
      fillDark: fillDark ?? this.fillDark,
      fillDarker: fillDarker ?? this.fillDarker,
      fillDarkest: fillDarkest ?? this.fillDarkest,
      strokeDark: strokeDark ?? this.strokeDark,
      strokeFaint: strokeFaint ?? this.strokeFaint,
      accentOrangeLight: accentOrangeLight ?? this.accentOrangeLight,
      accentPinkLight: accentPinkLight ?? this.accentPinkLight,
      accentTealLight: accentTealLight ?? this.accentTealLight,
      accentOrange: accentOrange ?? this.accentOrange,
      accentPink: accentPink ?? this.accentPink,
      accentTeal: accentTeal ?? this.accentTeal,
      specialContentReverse:
          specialContentReverse ?? this.specialContentReverse,
      specialScrim: specialScrim ?? this.specialScrim,
      specialWhite: specialWhite ?? this.specialWhite,
      specialWhiteOverlay: specialWhiteOverlay ?? this.specialWhiteOverlay,
      onPrimary: onPrimary ?? this.onPrimary,
    );
  }
}

class PrimaryColorTokens {
  const PrimaryColorTokens({
    required this.primaryLight,
    required this.primaryLightHover,
    required this.primaryLightPressed,
    required this.primaryStroke,
    required this.primary,
    required this.primaryDark,
    required this.primaryDarker,
  });

  final Color primaryLight;
  final Color primaryLightHover;
  final Color primaryLightPressed;
  final Color primaryStroke;
  final Color primary;
  final Color primaryDark;
  final Color primaryDarker;
}

PrimaryColorTokens _primaryTokensForApp(
  ComponentApp app,
  Brightness brightness,
) {
  final dark = brightness == Brightness.dark;
  return switch (app) {
    ComponentApp.photos =>
      dark ? greenPrimaryTokensDark : greenPrimaryTokensLight,
    ComponentApp.auth =>
      dark ? purplePrimaryTokensDark : purplePrimaryTokensLight,
    ComponentApp.database =>
      dark ? bluePrimaryTokensDark : bluePrimaryTokensLight,
  };
}

const ColorTokens colorTokensLight = ColorTokens(
  primaryLight: greenLightLight,
  primaryLightHover: greenLightHoverLight,
  primaryLightPressed: greenLightPressedLight,
  primaryStroke: greenStrokeLight,
  primary: greenDefaultLight,
  primaryDark: greenDarkLight,
  primaryDarker: greenDarkerLight,
  greenLight: greenLightLight,
  greenLightHover: greenLightHoverLight,
  greenLightPressed: greenLightPressedLight,
  greenStroke: greenStrokeLight,
  green: greenDefaultLight,
  greenDark: greenDarkLight,
  greenDarker: greenDarkerLight,
  blueLight: blueLightLight,
  blueLightHover: blueLightHoverLight,
  blueLightPressed: blueLightPressedLight,
  blueStroke: blueStrokeLight,
  blue: blueDefaultLight,
  blueDark: blueDarkLight,
  blueDarker: blueDarkerLight,
  purpleLight: purpleLightLight,
  purpleLightHover: purpleLightHoverLight,
  purpleLightPressed: purpleLightPressedLight,
  purpleStroke: purpleStrokeLight,
  purple: purpleDefaultLight,
  purpleDark: purpleDarkLight,
  purpleDarker: purpleDarkerLight,
  warningLight: warningLightLight,
  warning: warningDefaultLight,
  warningDark: warningDarkLight,
  warningDarker: warningDarkerLight,
  cautionLight: cautionLightLight,
  caution: cautionDefaultLight,
  textLight: textLightLight,
  textBase: textBaseLight,
  textDark: textDarkLight,
  textDarker: textDarkerLight,
  textLighter: textLighterLight,
  textLightest: textLightestLight,
  textReverse: textReverseLight,
  iconColor: iconColorLight,
  backgroundBase: backgroundBaseLight,
  fillLight: fillLightLight,
  fillBase: fillBaseLight,
  fillDark: fillDarkLight,
  fillDarker: fillDarkerLight,
  fillDarkest: fillDarkestLight,
  strokeDark: strokeDarkLight,
  strokeFaint: strokeFaintLight,
  accentOrangeLight: accentOrangeLightLight,
  accentPinkLight: accentPinkLightLight,
  accentTealLight: accentTealLightLight,
  accentOrange: accentOrangeDefaultLight,
  accentPink: accentPinkDefaultLight,
  accentTeal: accentTealDefaultLight,
  specialContentReverse: specialContentReverseLight,
  specialScrim: specialScrimLight,
  specialWhite: specialWhiteLight,
  specialWhiteOverlay: specialWhiteOverlayLight,
);

const ColorTokens colorTokensDark = ColorTokens(
  primaryLight: greenLightDark,
  primaryLightHover: greenLightHoverDark,
  primaryLightPressed: greenLightPressedDark,
  primaryStroke: greenStrokeDark,
  primary: greenDefaultDark,
  primaryDark: greenDarkDark,
  primaryDarker: greenDarkerDark,
  greenLight: greenLightDark,
  greenLightHover: greenLightHoverDark,
  greenLightPressed: greenLightPressedDark,
  greenStroke: greenStrokeDark,
  green: greenDefaultDark,
  greenDark: greenDarkDark,
  greenDarker: greenDarkerDark,
  blueLight: blueLightDark,
  blueLightHover: blueLightHoverDark,
  blueLightPressed: blueLightPressedDark,
  blueStroke: blueStrokeDark,
  blue: blueDefaultDark,
  blueDark: blueDarkDark,
  blueDarker: blueDarkerDark,
  purpleLight: purpleLightDark,
  purpleLightHover: purpleLightHoverDark,
  purpleLightPressed: purpleLightPressedDark,
  purpleStroke: purpleStrokeDark,
  purple: purpleDefaultDark,
  purpleDark: purpleDarkDark,
  purpleDarker: purpleDarkerDark,
  warningLight: warningLightDark,
  warning: warningDefaultDark,
  warningDark: warningDarkDark,
  warningDarker: warningDarkerDark,
  cautionLight: cautionLightDark,
  caution: cautionDefaultDark,
  textLight: textLightDark,
  textBase: textBaseDark,
  textDark: textDarkDark,
  textDarker: textDarkerDark,
  textLighter: textLighterDark,
  textLightest: textLightestDark,
  textReverse: textReverseDark,
  iconColor: iconColorDark,
  backgroundBase: backgroundBaseDark,
  fillLight: fillLightDark,
  fillBase: fillBaseDark,
  fillDark: fillDarkDark,
  fillDarker: fillDarkerDark,
  fillDarkest: fillDarkestDark,
  strokeDark: strokeDarkDark,
  strokeFaint: strokeFaintDark,
  accentOrangeLight: accentOrangeLightDark,
  accentPinkLight: accentPinkLightDark,
  accentTealLight: accentTealLightDark,
  accentOrange: accentOrangeDefaultDark,
  accentPink: accentPinkDefaultDark,
  accentTeal: accentTealDefaultDark,
  specialContentReverse: specialContentReverseDark,
  specialScrim: specialScrimDark,
  specialWhite: specialWhiteDark,
  specialWhiteOverlay: specialWhiteOverlayDark,
);

const PrimaryColorTokens greenPrimaryTokensLight = PrimaryColorTokens(
  primaryLight: greenLightLight,
  primaryLightHover: greenLightHoverLight,
  primaryLightPressed: greenLightPressedLight,
  primaryStroke: greenStrokeLight,
  primary: greenDefaultLight,
  primaryDark: greenDarkLight,
  primaryDarker: greenDarkerLight,
);

const PrimaryColorTokens greenPrimaryTokensDark = PrimaryColorTokens(
  primaryLight: greenLightDark,
  primaryLightHover: greenLightHoverDark,
  primaryLightPressed: greenLightPressedDark,
  primaryStroke: greenStrokeDark,
  primary: greenDefaultDark,
  primaryDark: greenDarkDark,
  primaryDarker: greenDarkerDark,
);

const PrimaryColorTokens purplePrimaryTokensLight = PrimaryColorTokens(
  primaryLight: purpleLightLight,
  primaryLightHover: purpleLightHoverLight,
  primaryLightPressed: purpleLightPressedLight,
  primaryStroke: purpleStrokeLight,
  primary: purpleDefaultLight,
  primaryDark: purpleDarkLight,
  primaryDarker: purpleDarkerLight,
);

const PrimaryColorTokens purplePrimaryTokensDark = PrimaryColorTokens(
  primaryLight: purpleLightDark,
  primaryLightHover: purpleLightHoverDark,
  primaryLightPressed: purpleLightPressedDark,
  primaryStroke: purpleStrokeDark,
  primary: purpleDefaultDark,
  primaryDark: purpleDarkDark,
  primaryDarker: purpleDarkerDark,
);

const PrimaryColorTokens bluePrimaryTokensLight = PrimaryColorTokens(
  primaryLight: blueLightLight,
  primaryLightHover: blueLightHoverLight,
  primaryLightPressed: blueLightPressedLight,
  primaryStroke: blueStrokeLight,
  primary: blueDefaultLight,
  primaryDark: blueDarkLight,
  primaryDarker: blueDarkerLight,
);

const PrimaryColorTokens bluePrimaryTokensDark = PrimaryColorTokens(
  primaryLight: blueLightDark,
  primaryLightHover: blueLightHoverDark,
  primaryLightPressed: blueLightPressedDark,
  primaryStroke: blueStrokeDark,
  primary: blueDefaultDark,
  primaryDark: blueDarkDark,
  primaryDarker: blueDarkerDark,
);

const Color greenLightLight = Color.fromRGBO(221, 238, 223, 1);
const Color greenLightDark = Color.fromRGBO(41, 41, 41, 1);

const Color greenLightHoverLight = Color.fromRGBO(205, 229, 208, 1);
const Color greenLightHoverDark = Color.fromRGBO(31, 48, 35, 1);

const Color greenLightPressedLight = Color.fromRGBO(184, 213, 187, 1);
const Color greenLightPressedDark = Color.fromRGBO(44, 66, 50, 1);

const Color greenStrokeLight = Color.fromRGBO(186, 236, 194, 1);
const Color greenStrokeDark = Color.fromRGBO(28, 65, 34, 1);

const Color greenDefaultLight = Color.fromRGBO(48, 180, 85, 1);
const Color greenDefaultDark = Color.fromRGBO(48, 209, 88, 1);

const Color greenDarkLight = Color.fromRGBO(40, 152, 72, 1);
const Color greenDarkDark = Color.fromRGBO(42, 184, 78, 1);

const Color greenDarkerLight = Color.fromRGBO(5, 124, 24, 1);
const Color greenDarkerDark = Color.fromRGBO(5, 124, 24, 1);

const Color purpleLightLight = Color.fromRGBO(244, 231, 252, 1);
const Color purpleLightDark = Color.fromRGBO(39, 28, 50, 1);

const Color purpleLightHoverLight = Color.fromRGBO(232, 210, 250, 1);
const Color purpleLightHoverDark = Color.fromRGBO(47, 31, 63, 1);

const Color purpleLightPressedLight = Color.fromRGBO(217, 188, 241, 1);
const Color purpleLightPressedDark = Color.fromRGBO(37, 23, 52, 1);

const Color purpleStrokeLight = Color.fromRGBO(216, 181, 244, 1);
const Color purpleStrokeDark = Color.fromRGBO(61, 27, 92, 1);

const Color purpleDefaultLight = Color.fromRGBO(168, 80, 220, 1);
const Color purpleDefaultDark = Color.fromRGBO(191, 90, 242, 1);

const Color purpleDarkLight = Color.fromRGBO(122, 12, 174, 1);
const Color purpleDarkDark = Color.fromRGBO(122, 12, 174, 1);

const Color purpleDarkerLight = Color.fromRGBO(93, 8, 132, 1);
const Color purpleDarkerDark = Color.fromRGBO(93, 8, 132, 1);

const Color blueLightLight = Color.fromRGBO(230, 241, 255, 1);
const Color blueLightDark = Color.fromRGBO(23, 42, 67, 1);

const Color blueLightHoverLight = Color.fromRGBO(214, 232, 255, 1);
const Color blueLightHoverDark = Color.fromRGBO(27, 50, 80, 1);

const Color blueLightPressedLight = Color.fromRGBO(194, 220, 255, 1);
const Color blueLightPressedDark = Color.fromRGBO(32, 60, 96, 1);

const Color blueStrokeLight = Color.fromRGBO(10, 122, 255, 1);
const Color blueStrokeDark = Color.fromRGBO(10, 132, 255, 1);

const Color blueDefaultLight = Color.fromRGBO(10, 122, 255, 1);
const Color blueDefaultDark = Color.fromRGBO(10, 132, 255, 1);

const Color blueDarkLight = Color.fromRGBO(8, 105, 219, 1);
const Color blueDarkDark = Color.fromRGBO(59, 155, 255, 1);

const Color blueDarkerLight = Color.fromRGBO(7, 87, 181, 1);
const Color blueDarkerDark = Color.fromRGBO(99, 176, 255, 1);

const Color warningLightLight = Color.fromRGBO(255, 235, 234, 1);
const Color warningLightDark = Color.fromRGBO(58, 29, 28, 1);

const Color warningDefaultLight = Color.fromRGBO(245, 57, 47, 1);
const Color warningDefaultDark = Color.fromRGBO(255, 69, 58, 1);

const Color warningDarkLight = Color.fromRGBO(219, 48, 39, 1);
const Color warningDarkDark = Color.fromRGBO(229, 62, 52, 1);

const Color warningDarkerLight = Color.fromRGBO(190, 40, 32, 1);
const Color warningDarkerDark = Color.fromRGBO(201, 54, 45, 1);

const Color cautionLightLight = Color.fromRGBO(255, 243, 226, 1);
const Color cautionLightDark = Color.fromRGBO(56, 41, 26, 1);

const Color cautionDefaultLight = Color.fromRGBO(245, 143, 10, 1);
const Color cautionDefaultDark = Color.fromRGBO(255, 159, 10, 1);

const Color textLightLight = Color.fromRGBO(108, 108, 114, 1);
const Color textLightDark = Color.fromRGBO(156, 156, 163, 1);

const Color textBaseLight = Color.fromRGBO(0, 0, 0, 1);
const Color textBaseDark = Color.fromRGBO(255, 255, 255, 1);

const Color textDarkLight = Color.fromRGBO(28, 28, 30, 1);
const Color textDarkDark = Color.fromRGBO(235, 235, 240, 1);

const Color textDarkerLight = Color.fromRGBO(44, 44, 46, 1);
const Color textDarkerDark = Color.fromRGBO(214, 214, 219, 1);

const Color textLighterLight = Color.fromRGBO(142, 142, 148, 1);
const Color textLighterDark = Color.fromRGBO(134, 134, 140, 1);

const Color textLightestLight = Color.fromRGBO(194, 194, 200, 1);
const Color textLightestDark = Color.fromRGBO(84, 84, 89, 1);

const Color textReverseLight = Color.fromRGBO(255, 255, 255, 1);
const Color textReverseDark = Color.fromRGBO(0, 0, 0, 1);

const Color iconColorLight = Color.fromRGBO(0, 0, 0, 0.85);
const Color iconColorDark = Color.fromRGBO(255, 255, 255, 1);

const Color backgroundBaseLight = Color.fromRGBO(242, 242, 246, 1);
const Color backgroundBaseDark = Color.fromRGBO(0, 0, 0, 1);

const Color fillLightLight = Color.fromRGBO(255, 255, 255, 1);
const Color fillLightDark = Color.fromRGBO(28, 28, 30, 1);

const Color fillBaseLight = Color.fromRGBO(0, 0, 0, 1);
const Color fillBaseDark = Color.fromRGBO(255, 255, 255, 1);

const Color fillDarkLight = Color.fromRGBO(232, 232, 237, 1);
const Color fillDarkDark = Color.fromRGBO(42, 42, 45, 1);

const Color fillDarkerLight = Color.fromRGBO(222, 222, 228, 1);
const Color fillDarkerDark = Color.fromRGBO(55, 55, 58, 1);

const Color fillDarkestLight = Color.fromRGBO(208, 208, 214, 1);
const Color fillDarkestDark = Color.fromRGBO(72, 72, 76, 1);

const Color strokeDarkLight = Color.fromRGBO(214, 214, 219, 1);
const Color strokeDarkDark = Color.fromRGBO(72, 72, 76, 1);

const Color strokeFaintLight = Color.fromRGBO(230, 230, 234, 1);
const Color strokeFaintDark = Color.fromRGBO(48, 48, 51, 1);

const Color accentOrangeLightLight = Color.fromRGBO(255, 240, 234, 1);
const Color accentOrangeLightDark = Color.fromRGBO(53, 34, 27, 1);

const Color accentPinkLightLight = Color.fromRGBO(252, 235, 246, 1);
const Color accentPinkLightDark = Color.fromRGBO(54, 32, 47, 1);

const Color accentTealLightLight = Color.fromRGBO(228, 245, 247, 1);
const Color accentTealLightDark = Color.fromRGBO(27, 48, 51, 1);

const Color accentOrangeDefaultLight = Color.fromRGBO(255, 107, 44, 1);
const Color accentOrangeDefaultDark = Color.fromRGBO(255, 122, 64, 1);

const Color accentPinkDefaultLight = Color.fromRGBO(240, 55, 140, 1);
const Color accentPinkDefaultDark = Color.fromRGBO(255, 79, 154, 1);

const Color accentTealDefaultLight = Color.fromRGBO(24, 165, 184, 1);
const Color accentTealDefaultDark = Color.fromRGBO(64, 200, 224, 1);

const Color specialContentReverseLight = Color.fromRGBO(255, 255, 255, 1);
const Color specialContentReverseDark = Color.fromRGBO(0, 0, 0, 1);

const Color specialScrimLight = Color.fromRGBO(0, 0, 0, 0.4);
const Color specialScrimDark = Color.fromRGBO(0, 0, 0, 0.4);

const Color specialWhiteLight = Color.fromRGBO(255, 255, 255, 1);
const Color specialWhiteDark = Color.fromRGBO(255, 255, 255, 1);

const Color specialWhiteOverlayLight = Color.fromRGBO(255, 255, 255, 0.14);
const Color specialWhiteOverlayDark = Color.fromRGBO(255, 255, 255, 0.14);

const Color avatarCyan = Color.fromRGBO(0, 184, 212, 1);

const List<Color> avatarLight = [
  Color.fromRGBO(118, 84, 154, 1),
  Color.fromRGBO(223, 120, 97, 1),
  Color.fromRGBO(148, 180, 159, 1),
  Color.fromRGBO(135, 162, 251, 1),
  Color.fromRGBO(198, 137, 198, 1),
  Color.fromRGBO(198, 137, 198, 1),
  Color.fromRGBO(50, 82, 136, 1),
  Color.fromRGBO(133, 180, 224, 1),
  Color.fromRGBO(193, 163, 163, 1),
  Color.fromRGBO(193, 163, 163, 1),
  Color.fromRGBO(66, 97, 101, 1),
  Color.fromRGBO(66, 97, 101, 1),
  Color.fromRGBO(66, 97, 101, 1),
  Color.fromRGBO(221, 157, 226, 1),
  Color.fromRGBO(130, 171, 139, 1),
  Color.fromRGBO(155, 187, 232, 1),
  Color.fromRGBO(143, 190, 190, 1),
  Color.fromRGBO(138, 195, 161, 1),
  Color.fromRGBO(168, 176, 242, 1),
  Color.fromRGBO(176, 198, 149, 1),
  Color.fromRGBO(233, 154, 173, 1),
  Color.fromRGBO(209, 132, 132, 1),
  Color.fromRGBO(120, 181, 167, 1),
];

const List<Color> avatarDark = [
  Color.fromRGBO(118, 84, 154, 1),
  Color.fromRGBO(223, 120, 97, 1),
  Color.fromRGBO(148, 180, 159, 1),
  Color.fromRGBO(135, 162, 251, 1),
  Color.fromRGBO(198, 137, 198, 1),
  Color.fromRGBO(147, 125, 194, 1),
  Color.fromRGBO(50, 82, 136, 1),
  Color.fromRGBO(133, 180, 224, 1),
  Color.fromRGBO(193, 163, 163, 1),
  Color.fromRGBO(225, 160, 89, 1),
  Color.fromRGBO(66, 97, 101, 1),
  Color.fromRGBO(107, 119, 178, 1),
  Color.fromRGBO(149, 127, 239, 1),
  Color.fromRGBO(221, 157, 226, 1),
  Color.fromRGBO(130, 171, 139, 1),
  Color.fromRGBO(155, 187, 232, 1),
  Color.fromRGBO(143, 190, 190, 1),
  Color.fromRGBO(138, 195, 161, 1),
  Color.fromRGBO(168, 176, 242, 1),
  Color.fromRGBO(176, 198, 149, 1),
  Color.fromRGBO(233, 154, 173, 1),
  Color.fromRGBO(209, 132, 132, 1),
  Color.fromRGBO(120, 181, 167, 1),
];
