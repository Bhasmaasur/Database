import "package:adaptive_theme/adaptive_theme.dart";
import "package:dbui_components/dbui_components.dart";
import "package:vault_strings/vault_strings.dart";
import "package:database/services/app_colors.dart";
import "package:database/ui/settings/components/color_card.dart";
import "package:database/ui/settings/components/glass_card.dart";
import "package:database/ui/settings/components/theme_card.dart";
import "package:material_ui/material_ui.dart";

/// The theme and the colours of the app. The page is its own preview, as it has them as well.
class ThemeSettingsPage extends StatefulWidget {
  const ThemeSettingsPage({super.key});

  @override
  State<ThemeSettingsPage> createState() => _ThemeSettingsPageState();
}

class _ThemeSettingsPageState extends State<ThemeSettingsPage> {
  AdaptiveThemeMode? currentThemeMode;

  @override
  void initState() {
    super.initState();
    AdaptiveTheme.getThemeMode().then((value) {
      currentThemeMode = value ?? AdaptiveThemeMode.system;
      if (mounted) {
        setState(() {});
      }
    });
  }

  /// The theme that is shown now, whose text and background can be changed here.
  Brightness get _theme => switch (AdaptiveTheme.of(context).mode) {
    AdaptiveThemeMode.light => Brightness.light,
    AdaptiveThemeMode.dark => Brightness.dark,
    AdaptiveThemeMode.system => MediaQuery.platformBrightnessOf(context),
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.strings;
    final muted = TextStyles.mini.copyWith(
      color: context.componentColors.textLight,
    );
    return ListenableBuilder(
      listenable: AppColors.instance,
      builder: (context, _) => SettingsPageScaffold(
        title: l10n.appearance,
        children: [
          ThemeCard(
            shown: _theme,
            isAutomatic: currentThemeMode == AdaptiveThemeMode.system,
            onPicked: (theme) => _setTheme(
              theme == Brightness.dark
                  ? AdaptiveThemeMode.dark
                  : AdaptiveThemeMode.light,
            ),
            onAutomatic: (isAutomatic) => _setTheme(
              isAutomatic
                  ? AdaptiveThemeMode.system
                  : _theme == Brightness.dark
                  ? AdaptiveThemeMode.dark
                  : AdaptiveThemeMode.light,
            ),
          ),
          _heading(context, l10n.colorsTitle),
          ColorsCard(theme: _theme),
          Padding(
            padding: const EdgeInsets.fromLTRB(Spacing.lg, 9, Spacing.lg, 0),
            child: Text(l10n.colorsPerTheme, style: muted),
          ),
          if (!AppColors.instance.isEmpty) ...[
            const SizedBox(height: Spacing.md),
            ButtonComponent(
              label: l10n.resetColors,
              variant: ButtonComponentVariant.secondary,
              shouldSurfaceExecutionStates: false,
              onTap: AppColors.instance.reset,
            ),
          ],
          _heading(context, l10n.glass),
          const GlassCard(),
          Padding(
            padding: const EdgeInsets.fromLTRB(Spacing.lg, 9, Spacing.lg, 0),
            child: Text(l10n.glassDetails, style: muted),
          ),
        ],
      ),
    );
  }

  Widget _heading(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 26, 4, 10),
    child: Text(
      text,
      style: TextStyles.h2.copyWith(color: context.componentColors.textBase),
    ),
  );

  Future<void> _setTheme(AdaptiveThemeMode themeMode) async {
    AdaptiveTheme.of(context).setThemeMode(themeMode);
    currentThemeMode = themeMode;
    if (mounted) {
      setState(() {});
    }
  }
}
