import 'package:vault_ui/theme/colors.dart';
import 'package:vault_ui/theme/effects.dart';
import "package:vault_ui/theme/vault_theme_data.dart";
import 'package:vault_ui/theme/text_style.dart';
import "package:vault_ui/theme/theme_config.dart";
import 'package:material_ui/material_ui.dart';

class VaultTheme {
  final VaultTextTheme textTheme;
  final VaultColorScheme colorScheme;
  final List<BoxShadow> shadowFloat;
  final List<BoxShadow> shadowMenu;
  final List<BoxShadow> shadowButton;

  const VaultTheme(
    this.textTheme,
    this.colorScheme, {
    required this.shadowFloat,
    required this.shadowMenu,
    required this.shadowButton,
  });

  bool isDark(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark;
  }
}

VaultTheme lightTheme = VaultTheme(
  lightTextTheme,
  lightScheme,
  shadowFloat: shadowFloatLight,
  shadowMenu: shadowMenuLight,
  shadowButton: shadowButtonLight,
);

VaultTheme darkTheme = VaultTheme(
  darkTextTheme,
  darkScheme,
  shadowFloat: shadowFloatDark,
  shadowMenu: shadowMenuDark,
  shadowButton: shadowButtonDark,
);

VaultColorScheme getVaultColorScheme(
  BuildContext context, {
  bool inverse = false,
}) {
  final colorScheme = Theme.of(context).extension<VaultColorScheme>();
  if (colorScheme != null) {
    return colorScheme;
  }

  final brightness = Theme.of(context).brightness;

  return VaultColorScheme.fromApp(
    AppThemeConfig.currentApp,
    brightness: brightness,
  );
}

final _textThemes = Expando<VaultTextTheme>();

VaultTextTheme getVaultTextTheme(BuildContext context, {bool inverse = false}) {
  final scheme = Theme.of(context).extension<VaultColorScheme>();
  if (scheme != null && !inverse) {
    return _textThemes[scheme] ??= buildVaultTextTheme(
      scheme.textBase,
      scheme.textMuted,
      scheme.textFaint,
    );
  }
  return inverse
      ? Theme.of(context).colorScheme.inverseVaultTheme.textTheme
      : Theme.of(context).colorScheme.vaultTheme.textTheme;
}

List<BoxShadow> getVaultShadowFloat(BuildContext context) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return isDark ? shadowFloatDark : shadowFloatLight;
}

List<BoxShadow> getVaultShadowMenu(BuildContext context) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return isDark ? shadowMenuDark : shadowMenuLight;
}

List<BoxShadow> getVaultShadowButton(BuildContext context) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return isDark ? shadowButtonDark : shadowButtonLight;
}
