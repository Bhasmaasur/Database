import 'dart:io';

import "package:database/app.dart";
import "package:database/core/locale.dart";
import 'package:database/ui/components/app_update_dialog.dart';
import "package:dbui_components/dbui_components.dart";
import "package:dbui_components/hugeicons.dart";
import "package:material_ui/material_ui.dart";
import "package:vault_strings/vault_strings.dart";
import "package:vault_ui/pages/language_selector_page.dart";

class GeneralSettingsPage extends StatelessWidget {
  const GeneralSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.strings;

    return SettingsPageScaffold(
      title: l10n.general,
      children: [
        MenuGroupComponent(
          items: [
            if (Platform.isAndroid) ...[
              SettingsItem(
                title: 'Check for updates',
                icon: HugeIcons.strokeRoundedRefresh,
                tint: context.componentColors.primary,
                showOnlyLoadingState: true,
                onTap: () => checkForUpdates(context, manual: true),
              ),
              SettingsItem(
                title: 'Automatic update checks',
                subtitle:
                    'Check GitHub hourly while using Database. Downloads need your approval.',
                wrapText: true,
                trailing: ToggleSwitchComponent.async(
                  value: () => appUpdates.automatic,
                  onChanged: appUpdates.toggle,
                ),
              ),
            ],
            SettingsItem(
              title: l10n.selectLanguage,
              icon: HugeIcons.strokeRoundedLanguageSkill,
              tint: context.componentColors.primary,
              onTap: () => _onLanguageTapped(context),
            ),
          ],
        ),
      ],
    );
  }

  void _onLanguageTapped(BuildContext context) {
    final currentLocale = Localizations.localeOf(context);
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) =>
            LanguageSelectorPage(appSupportedLocales, (locale) {
              App.setLocale(context, locale);
              // ignore: unawaited_futures
              setLocale(locale);
            }, currentLocale),
      ),
    );
  }
}
