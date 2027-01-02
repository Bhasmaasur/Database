import "dart:io";

import "package:database/services/configuration.dart";
import "package:database/ui/settings/pages/account_settings_page.dart";
import "package:database/ui/settings/pages/general_settings_page.dart";
import "package:database/ui/settings/pages/security_settings_page.dart";
import "package:database/ui/settings/pages/theme_settings_page.dart";
import "package:database/utils/bottom_sheet_illustration.dart";
import "package:database/vault/ui/backup_page.dart";
import 'package:database/vault/vault.dart';
import "package:dbui_components/dbui_components.dart";
import "package:dbui_components/hugeicons.dart";
import "package:flutter/foundation.dart";
import "package:material_ui/material_ui.dart";
import "package:vault_accounts/services/user_service.dart";
import "package:vault_strings/vault_strings.dart";
import "package:vault_ui/models/settings_search_item.dart";

class SettingsSearchRegistry {
  static List<SettingsSearchItem> getSearchableItems(BuildContext context) {
    final l10n = context.strings;
    final colors = context.componentColors;
    const gray = Color(0xFF8E8E93);
    final hasLoggedIn = Configuration.instance.hasConfiguredAccount();
    final isPhoneOnly = Vault.instance.isPhoneOnly;

    return [
      if (hasLoggedIn) ...[
        SettingsSearchItem(
          title: l10n.account,
          sectionPath: l10n.account,
          icon: HugeIcons.strokeRoundedUser,
          tint: colors.primary,
          routeBuilder: (_) => const AccountSettingsPage(),
        ),
        SettingsSearchItem(
          title: l10n.backup,
          sectionPath: l10n.backup,
          icon: HugeIcons.strokeRoundedCloudUpload,
          tint: colors.primary,
          routeBuilder: (_) => const BackupPage(),
          keywords: ["telegram", "drive", "cloud", "sync"],
        ),
        if (!isPhoneOnly) ...[
          SettingsSearchItem(
            title: l10n.recoveryKey,
            sectionPath: l10n.account,
            icon: HugeIcons.strokeRoundedKey01,
            tint: colors.caution,
            routeBuilder: (_) => const AccountSettingsPage(),
          ),
          SettingsSearchItem(
            title: l10n.changePassword,
            sectionPath: l10n.account,
            icon: HugeIcons.strokeRoundedLockPassword,
            tint: colors.green,
            routeBuilder: (_) => const AccountSettingsPage(),
          ),
        ],
        SettingsSearchItem(
          title: l10n.deleteEverything,
          sectionPath: l10n.account,
          icon: HugeIcons.strokeRoundedDelete02,
          tint: colors.warning,
          routeBuilder: (_) => const AccountSettingsPage(),
        ),
        SettingsSearchItem(
          title: l10n.security,
          sectionPath: l10n.security,
          icon: HugeIcons.strokeRoundedSecurityCheck,
          tint: colors.green,
          routeBuilder: (_) => const SecuritySettingsPage(),
        ),
        SettingsSearchItem(
          title: l10n.appLock,
          sectionPath: l10n.security,
          icon: HugeIcons.strokeRoundedSquareLock02,
          tint: colors.green,
          routeBuilder: (_) => const SecuritySettingsPage(),
        ),
        SettingsSearchItem(
          title: 'Archive lock',
          sectionPath: l10n.security,
          icon: HugeIcons.strokeRoundedArchive01,
          tint: colors.green,
          routeBuilder: (_) => const SecuritySettingsPage(),
        ),
        SettingsSearchItem(
          title: l10n.allowScreenshots,
          sectionPath: l10n.security,
          icon: HugeIcons.strokeRoundedSmartPhone01,
          tint: colors.primary,
          routeBuilder: (_) => const SecuritySettingsPage(),
        ),
        if (Platform.isAndroid || kDebugMode)
          SettingsSearchItem(
            title: l10n.appearance,
            sectionPath: l10n.appearance,
            icon: HugeIcons.strokeRoundedPaintBoard,
            tint: colors.purple,
            routeBuilder: (_) => const ThemeSettingsPage(),
          ),
        if (Platform.isAndroid || kDebugMode)
          for (final title in [
            l10n.theme,
            l10n.appColor,
            l10n.textColor,
            l10n.appBackground,
          ])
            SettingsSearchItem(
              title: title,
              sectionPath: l10n.appearance,
              icon: HugeIcons.strokeRoundedPaintBoard,
              tint: colors.purple,
              routeBuilder: (_) => const ThemeSettingsPage(),
            ),
      ],
      SettingsSearchItem(
        title: l10n.general,
        sectionPath: l10n.general,
        icon: HugeIcons.strokeRoundedSettings01,
        tint: gray,
        routeBuilder: (_) => const GeneralSettingsPage(),
      ),
      if (Platform.isAndroid)
        SettingsSearchItem(
          title: 'Check for updates',
          sectionPath: l10n.general,
          icon: HugeIcons.strokeRoundedRefresh,
          tint: colors.primary,
          routeBuilder: (_) => const GeneralSettingsPage(),
        ),
      SettingsSearchItem(
        title: l10n.selectLanguage,
        sectionPath: l10n.general,
        icon: HugeIcons.strokeRoundedLanguageSkill,
        tint: colors.primary,
        routeBuilder: (_) => const GeneralSettingsPage(),
      ),
      if (hasLoggedIn && !isPhoneOnly)
        SettingsSearchItem(
          title: l10n.logout,
          sectionPath: l10n.logout,
          icon: HugeIcons.strokeRoundedLogout05,
          tint: colors.warning,
          onTap: _confirmLogout,
        ),
    ];
  }

  static List<SettingsSearchSuggestion> getSuggestions(
    BuildContext context,
    List<SettingsSearchItem> items,
  ) {
    final l10n = context.strings;
    final titles = Configuration.instance.hasConfiguredAccount()
        ? {l10n.appLock, l10n.appearance, l10n.selectLanguage, l10n.backup}
        : {l10n.selectLanguage};
    return [
      for (final item in items)
        if (titles.contains(item.title))
          SettingsSearchSuggestion(
            title: item.title,
            routeBuilder: item.routeBuilder,
            onTap: item.onTap,
          ),
    ];
  }

  static Future<void> _confirmLogout(BuildContext context) async {
    // Looked up here, as this page may be gone while the sheet still closes.
    final l10n = context.strings;
    final warning = Configuration.instance.logoutWarning(context);
    final shouldLogout = await showBottomSheetComponent<bool>(
      context: context,
      builder: (sheetContext) => BottomSheetComponent(
        title: l10n.warning,
        message: warning,
        illustration: DatabaseBottomSheetIllustration.notice(),
        actions: [
          ButtonComponent(
            label: l10n.yesLogout,
            variant: ButtonComponentVariant.critical,
            shouldSurfaceExecutionStates: false,
            onTap: () => Navigator.of(sheetContext).pop(true),
          ),
        ],
      ),
    );
    if (shouldLogout == true && context.mounted) {
      await UserService.instance.logout(context);
    }
  }
}
