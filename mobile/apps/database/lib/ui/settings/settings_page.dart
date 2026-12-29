import "dart:io";

import "package:vault_accounts/services/user_service.dart";
import "package:dbui_components/dbui_components.dart";
import "package:dbui_components/hugeicons.dart";
import "package:vault_strings/vault_strings.dart";
import "package:flutter/foundation.dart";
import "package:database/service_locator.dart";
import 'package:database/services/configuration.dart';
import "package:database/ui/settings/pages/account_settings_page.dart";
import "package:database/ui/settings/pages/general_settings_page.dart";
import "package:database/ui/settings/pages/security_settings_page.dart";
import "package:database/ui/settings/pages/theme_settings_page.dart";
import "package:database/utils/bottom_sheet_illustration.dart";
import 'package:database/vault/vault.dart';
import "package:material_ui/material_ui.dart";

class SettingsWidget extends StatelessWidget {
  final bool hasLoggedIn;

  const SettingsWidget({required this.hasLoggedIn, super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.strings;
    final colors = context.componentColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MenuGroupComponent(
          items: [
            if (hasLoggedIn) ...[
              SettingsItem(
                icon: HugeIcons.strokeRoundedUser,
                tint: colors.primary,
                title: l10n.account,
                onTap: () => _navigateTo(context, const AccountSettingsPage()),
              ),
              SettingsItem(
                icon: HugeIcons.strokeRoundedSecurityCheck,
                tint: colors.green,
                title: l10n.security,
                onTap: () => _navigateTo(context, const SecuritySettingsPage()),
              ),
              if (Platform.isAndroid || kDebugMode)
                SettingsItem(
                  icon: HugeIcons.strokeRoundedPaintBoard,
                  tint: colors.purple,
                  title: l10n.appearance,
                  onTap: () => _navigateTo(context, const ThemeSettingsPage()),
                ),
            ],
            SettingsItem(
              icon: HugeIcons.strokeRoundedSettings01,
              tint: const Color(0xFF8E8E93),
              title: l10n.general,
              onTap: () => _navigateTo(context, const GeneralSettingsPage()),
            ),
          ],
        ),
        // Without a backup there is nothing to come back to, only "Delete everything".
        if (hasLoggedIn && !Vault.instance.isPhoneOnly) ...[
          const SizedBox(height: Spacing.xl),
          MenuGroupComponent(
            items: [
              SettingsItem(
                icon: HugeIcons.strokeRoundedLogout05,
                tint: colors.warning,
                title: l10n.logout,
                isDestructive: true,
                showChevron: false,
                onTap: () => _onLogoutTapped(context),
              ),
            ],
          ),
        ],
        const _VersionFooter(),
      ],
    );
  }

  void _navigateTo(BuildContext context, Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (context) => page));
  }

  Future<void> _onLogoutTapped(BuildContext context) async {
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
            onTap: () {
              Navigator.of(sheetContext).pop(true);
            },
          ),
        ],
      ),
    );
    if (shouldLogout == true && context.mounted) {
      await UserService.instance.logout(context);
    }
  }
}

class _VersionFooter extends StatelessWidget {
  const _VersionFooter();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Spacing.xxl),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Developed by Bhasmaasur',
          textAlign: TextAlign.center,
          style: TextStyles.mini.copyWith(
            color: context.componentColors.textLight,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          context.strings.version(
            version: ServiceLocator.instance.packageInfo.version,
          ),
          textAlign: TextAlign.center,
          style: TextStyles.mini.copyWith(
            color: context.componentColors.textLighter,
          ),
        ),
      ],
    ),
  );
}
