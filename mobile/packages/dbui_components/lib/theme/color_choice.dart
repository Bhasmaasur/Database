import 'dart:math';

import 'package:dbui_components/theme/colors.dart';
import 'package:material_ui/material_ui.dart';

/// The colours that somebody picked. Those that are null stay as they were designed.
///
/// All other shades are worked out from them, so that every page fits together and can be read.
@immutable
class ColorChoice {
  const ColorChoice({this.app, this.text, this.background});

  /// Of buttons, icons and whatever is selected.
  final Color? app;
  final Color? text;
  final Color? background;

  bool get isEmpty => app == null && text == null && background == null;

  /// How much text should stand out from what is behind it, as a contrast ratio, and how much the
  /// app colour should. On a background of medium brightness nothing does as well as that, and then
  /// black or white is used.
  static const readableText = 4.5;
  static const visibleApp = 1.75;

  /// From this contrast on, white is used on a background rather than black.
  static const _whiteFrom = 3.0;

  /// The colours of [app] with these in them. A dark background makes all of the app a dark one, and
  /// the other way round, whatever [brightness] is.
  (ColorTokens, Brightness) applyTo(ComponentApp app, Brightness brightness) {
    final picked = background;
    final look = picked == null
        ? brightness
        : contrast(_white, picked) >= _whiteFrom
        ? Brightness.dark
        : Brightness.light;
    var colors = ColorTokens.forApp(app, brightness: look);
    if (isEmpty) return (colors, look);
    if (picked != null) colors = _onBackground(colors, picked, look);
    colors = _withText(colors, look);
    return (_withApp(colors, look), look);
  }

  static ColorTokens _onBackground(
    ColorTokens colors,
    Color background,
    Brightness look,
  ) {
    final base = background.withValues(alpha: 1);
    Color darker(double by) => _mix(base, _black, by);
    Color lighter(double by) => _mix(base, _white, by);
    if (look == Brightness.dark) {
      final light = base.computeLuminance();
      // Cards are a little lighter, as long as white can still be read on them.
      final Color Function(double) raised = light < .06 ? lighter : darker;
      final card = raised(light < .02 ? .1 : .14);
      return colors.copyWith(
        backgroundBase: base,
        fillLight: card,
        fillDark: raised(.18),
        fillDarker: raised(.24),
        fillDarkest: raised(.3),
        strokeDark: lighter(.28),
        strokeFaint: _mix(card, _white, .09),
      );
    }
    return colors.copyWith(
      backgroundBase: base,
      // Cards are lighter than the page, unless nothing is.
      fillLight: base.computeLuminance() > .93 ? darker(.045) : lighter(.66),
      fillDark: darker(.055),
      fillDarker: darker(.095),
      fillDarkest: darker(.15),
      strokeDark: darker(.11),
      strokeFaint: darker(.07),
    );
  }

  ColorTokens _withText(ColorTokens colors, Brightness look) {
    if (text == null && background == null) return colors;
    final behind = [colors.backgroundBase, colors.fillLight];
    final base = standingOut(
      text ?? colors.textBase,
      behind: behind,
      by: readableText,
    );
    Color weaker(double by) => _mix(base, colors.fillLight, by);
    return colors.copyWith(
      textBase: base,
      textDark: weaker(.1),
      textDarker: weaker(.15),
      textLight: standingOut(weaker(.38), behind: behind, by: 3),
      textLighter: weaker(.55),
      textLightest: weaker(.84),
      iconColor: look == Brightness.dark ? base : base.withValues(alpha: .85),
    );
  }

  ColorTokens _withApp(ColorTokens colors, Brightness look) {
    if (app == null && background == null) return colors;
    final card = colors.fillLight;
    final behind = [colors.backgroundBase, card];
    final primary = standingOut(
      (app ?? colors.primary).withValues(alpha: 1),
      behind: behind,
      by: visibleApp,
    );
    final isDark = look == Brightness.dark;
    Color tint(Color color, double by) => _mix(card, color, by);
    Color warningOf(Color color) =>
        standingOut(color, behind: behind, by: visibleApp);
    final withApp = colors.copyWith(
      primary: primary,
      primaryStroke: primary,
      primaryDark: _pressed(primary, .14),
      primaryDarker: _pressed(primary, .3),
      primaryLight: tint(primary, isDark ? .16 : .1),
      primaryLightHover: tint(primary, isDark ? .2 : .16),
      primaryLightPressed: tint(primary, isDark ? .28 : .25),
      onPrimary: contrast(_white, primary) >= 2.1 ? _white : _ink,
    );
    if (background == null) return withApp;
    return withApp.copyWith(
      warning: warningOf(colors.warning),
      warningLight: tint(colors.warning, .1),
      cautionLight: tint(colors.caution, .1),
      accentOrangeLight: tint(colors.accentOrange, .1),
      accentPinkLight: tint(colors.accentPink, .1),
      accentTealLight: tint(colors.accentTeal, .1),
    );
  }

  /// Darker, but black gets lighter.
  static Color _pressed(Color color, double by) =>
      _mix(color, color.computeLuminance() < .03 ? _white : _black, by);

  static const _white = Color(0xFFFFFFFF);
  static const _black = Color(0xFF000000);
  static const _ink = Color(0xFF161616);

  static Color _mix(Color from, Color to, double by) =>
      Color.lerp(from, to, by)!;

  /// From 1 for the same brightness to 21 for black and white.
  static double contrast(Color a, Color b) {
    final x = a.computeLuminance(), y = b.computeLuminance();
    return (max(x, y) + .05) / (min(x, y) + .05);
  }

  /// [color], or the nearest lighter or darker one that has a contrast of [by] to all of [behind].
  static Color standingOut(
    Color color, {
    required List<Color> behind,
    required double by,
  }) {
    bool isFine(Color color) =>
        behind.every((each) => contrast(color, each) >= by);
    if (isFine(color)) return color;
    final hsl = HSLColor.fromColor(color);
    for (var step = .01; step <= 1; step += .01) {
      for (final lightness in [hsl.lightness - step, hsl.lightness + step]) {
        if (lightness < 0 || lightness > 1) continue;
        final other = hsl.withLightness(lightness).toColor();
        if (isFine(other)) return other;
      }
    }
    double least(Color color) =>
        behind.map((each) => contrast(color, each)).reduce(min);
    return least(_white) > least(_black) ? _white : _black;
  }

  @override
  bool operator ==(Object other) =>
      other is ColorChoice &&
      other.app == app &&
      other.text == text &&
      other.background == background;

  @override
  int get hashCode => Object.hash(app, text, background);
}
