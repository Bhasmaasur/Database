import "dart:async";

import "package:database/services/configuration.dart";
import "package:database/ui/components/database_progress_dialog.dart";
import "package:database/ui/components/delayed_button.dart";
import "package:database/ui/components/recovery_key_sheet.dart";
import "package:database/ui/pages/home_page.dart";
import "package:database/utils/bottom_sheet_illustration.dart";
import "package:database/vault/ui/backup_page.dart";
import "package:database/vault/ui/connect_flow.dart";
import "package:database/vault/vault.dart";
import "package:dbui_components/dbui_components.dart";
import "package:dbui_components/hugeicons.dart";
import "package:material_ui/material_ui.dart";
import "package:vault_accounts/pages/password_entry_page.dart";
import "package:vault_crypto_api/vault_crypto_api.dart";
import "package:vault_lock_screen/local_authentication_service.dart";
import "package:vault_strings/extensions.dart";
import "package:vault_strings/vault_strings.dart";
import "package:vault_ui/utils/dialog_util.dart";
import "package:vault_utils/email_util.dart";

class AccountSettingsPage extends StatelessWidget {
  const AccountSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.strings;
    final colors = context.componentColors;

    return SettingsPageScaffold(
      title: l10n.account,
      children: [
        MenuGroupComponent(
          items: [
            SettingsItem(
              title: l10n.backup,
              subtitle: storeName(context),
              icon: HugeIcons.strokeRoundedCloudUpload,
              tint: colors.primary,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const BackupPage()),
              ),
            ),
            // Made up by the app and never needed until there is a backup.
            if (!Vault.instance.isPhoneOnly) ...[
              SettingsItem(
                title: l10n.recoveryKey,
                icon: HugeIcons.strokeRoundedKey01,
                tint: colors.caution,
                showOnlyLoadingState: true,
                onTap: () => _onRecoveryKeyTapped(context),
              ),
              SettingsItem(
                title: l10n.changePassword,
                icon: HugeIcons.strokeRoundedLockPassword,
                tint: colors.green,
                showOnlyLoadingState: true,
                onTap: () => _onChangePasswordTapped(context),
              ),
            ],
          ],
        ),
        const SizedBox(height: Spacing.xl),
        MenuGroupComponent(
          items: [
            SettingsItem(
              title: l10n.deleteEverything,
              icon: HugeIcons.strokeRoundedDelete02,
              tint: colors.warning,
              isDestructive: true,
              showChevron: false,
              onTap: () => _onDeleteEverythingTapped(context),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _onRecoveryKeyTapped(BuildContext context) async {
    final l10n = context.strings;
    final hasAuthenticated = await LocalAuthenticationService.instance
        .requestLocalAuthentication(
          context,
          l10n.authToViewYourRecoveryKey,
          useDebugAuthCache: false,
        );
    if (!context.mounted || !hasAuthenticated) {
      return;
    }
    String recoveryKey;
    try {
      recoveryKey = CryptoUtil.bin2hex(Configuration.instance.getRecoveryKey());
    } catch (e) {
      await showErrorBottomSheetComponent<void>(
        context: context,
        message: parseErrorForUI(
          context,
          context.strings.itLooksLikeSomethingWentWrongPleaseRetryAfterSome,
          error: e,
          surfaceError: false,
        ),
        title: context.strings.error,
        actionLabel: context.strings.exportLogs,
        onActionTap: () async {
          await sendLogs(context);
        },
      );
      return;
    }
    if (!context.mounted) {
      return;
    }
    await showRecoveryKeySheet(context, recoveryKey: recoveryKey);
  }

  Future<void> _onChangePasswordTapped(BuildContext context) async {
    final l10n = context.strings;
    final hasAuthenticated = await LocalAuthenticationService.instance
        .requestLocalAuthentication(
          context,
          l10n.authToChangeYourPassword,
          useDebugAuthCache: false,
        );
    if (!context.mounted || !hasAuthenticated) {
      return;
    }
    // ignore: unawaited_futures
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (BuildContext context) {
          return PasswordEntryPage(
            Configuration.instance,
            PasswordEntryMode.update,
            const HomePage(),
          );
        },
      ),
    );
  }

  Future<void> _onDeleteEverythingTapped(BuildContext context) async {
    final l10n = context.strings;
    final hasAuthenticated = await LocalAuthenticationService.instance
        .requestLocalAuthentication(
          context,
          l10n.authToInitiateAccountDeletion,
          useDebugAuthCache: false,
        );
    if (!context.mounted || !hasAuthenticated) {
      return;
    }
    final warning = Vault.instance.isPhoneOnly
        ? l10n.phoneOnlyDelete
        : l10n.deleteEverythingWarning(cloud: storeName(context));
    final confirmed = await showBottomSheetComponent<bool>(
      context: context,
      builder: (sheetContext) => BottomSheetComponent(
        title: l10n.deleteEverything,
        message: warning,
        illustration: DatabaseBottomSheetIllustration.danger(),
        actions: [
          DelayedButton(
            label: l10n.deleteEverything,
            onConfirmed: () => Navigator.of(sheetContext).pop(true),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) {
      return;
    }
    final dialog = await showDatabaseProgressDialog(
      context,
      l10n.deletingEverything,
    );
    try {
      await Configuration.instance.deleteAccountAndLogout();
      await dialog.hide();
      if (context.mounted) {
        unawaited(
          Navigator.of(context).pushNamedAndRemoveUntil("/", (_) => false),
        );
      }
    } catch (e) {
      await dialog.hide();
      if (context.mounted) await ConnectFlow.showError(context, e);
    }
  }
}
