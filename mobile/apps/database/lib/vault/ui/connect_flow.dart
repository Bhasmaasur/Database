import 'package:vault_accounts/pages/password_entry_page.dart';
import 'package:vault_accounts/pages/password_reentry_page.dart';
import 'package:vault_accounts/pages/recovery_key_page.dart';
import 'package:vault_accounts/services/user_service.dart';
import 'package:vault_base/models/key_attributes.dart';
import 'package:dbui_components/dbui_components.dart';
import 'package:vault_crypto_api/vault_crypto_api.dart';
import 'package:vault_strings/vault_strings.dart';
import 'package:database/services/configuration.dart';
import 'package:database/src/rust/api/telegram_api.dart';
import 'package:database/ui/components/database_progress_dialog.dart';
import 'package:database/ui/pages/home_page.dart';
import 'package:database/utils/bottom_sheet_illustration.dart';
import 'package:database/utils/error_sheet.dart';
import 'package:database/vault/remote_store.dart';
import 'package:database/vault/stores/drive_store.dart';
import 'package:database/vault/stores/folder_store.dart';
import 'package:database/vault/stores/local_store.dart';
import 'package:database/vault/ui/drive_setup_page.dart';
import 'package:database/vault/vault.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';

/// What happens around signing in to a cloud account: errors in plain words, and going on to the
/// right password page.
abstract final class ConnectFlow {
  static final _logger = Logger('ConnectFlow');

  /// Uses the account that the user just signed in to.
  static Future<void> finish(
    BuildContext context,
    VaultConnection connection,
    RemoteStore store,
  ) => Vault.instance.isUnlocked && Vault.instance.isPhoneOnly
      ? _addBackup(context, connection, store)
      : _checkAndContinue(
          context,
          () => Vault.instance.connect(connection, store),
        );

  /// Starts using the app without any account.
  static Future<void> usePhoneOnly(BuildContext context) async {
    final l10n = context.strings;
    final confirmed = await showBottomSheetComponent<bool>(
      context: context,
      builder: (sheetContext) => BottomSheetComponent(
        title: l10n.phoneOnlyTitle,
        message: l10n.phoneOnlyMessage,
        illustration: DatabaseBottomSheetIllustration.notice(),
        actions: [
          ButtonComponent(
            label: l10n.phoneOnlyContinue,
            onTap: () => Navigator.of(sheetContext).pop(true),
            shouldSurfaceExecutionStates: false,
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final dialog = await showDatabaseProgressDialog(context, l10n.pleaseWait);
    try {
      await Vault.instance.connect(
        VaultConnection(
          kind: StoreKind.local,
          accountID: LocalStore.accountID,
          label: l10n.thisPhone,
          credentials: const {},
        ),
        LocalStore(),
      );
      final accounts = UserService.instance;
      await accounts.setEmail(l10n.thisPhone);
      // Nobody has to know it: the phone keeps the keys. Adding a backup sets a real one.
      final password = CryptoUtil.bin2base64(CryptoUtil.generateKey());
      await accounts.setAttributes(await accounts.generateKey(password));
      await dialog.hide();
    } catch (e, s) {
      _logger.severe('Could not set up the vault', e, s);
      await dialog.hide();
      if (context.mounted) await showError(context, e);
      return;
    }
    if (!context.mounted) return;
    await Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const HomePage()),
      (_) => false,
    );
  }

  /// Gives a vault that is only on this phone a password and a backup.
  static Future<void> _addBackup(
    BuildContext context,
    VaultConnection connection,
    RemoteStore store,
  ) async {
    final vault = Vault.instance;
    final dialog = await showDatabaseProgressDialog(
      context,
      context.strings.lookingForBackup,
    );
    try {
      await vault.prepareBackup(connection, store);
      await dialog.hide();
    } catch (e, s) {
      _logger.warning('Could not use the cloud account', e, s);
      await dialog.hide();
      if (context.mounted) await showError(context, e);
      return;
    }
    if (!context.mounted) return vault.cancelBackup();
    final config = Configuration.instance;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PasswordEntryPage(
          config,
          PasswordEntryMode.set,
          const HomePage(),
          onFirstPassword: (context) async {
            await UserService.instance.setEmail(connection.label);
            if (!context.mounted) return;
            await Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (pageContext) => RecoveryKeyPage(
                  config,
                  CryptoUtil.bin2hex(config.getRecoveryKey()),
                  pageContext.strings.continueLabel,
                  showAppBar: false,
                  isDismissible: false,
                  onDone: () => Navigator.of(pageContext).pushAndRemoveUntil(
                    MaterialPageRoute<void>(builder: (_) => const HomePage()),
                    (_) => false,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
    // Only has an effect if the user went back before setting the password.
    await vault.cancelBackup();
  }

  /// Goes on where the user left off after connecting.
  static Future<void> resume(BuildContext context) =>
      _checkAndContinue(context, Vault.instance.checkForVault);

  static Future<void> _checkAndContinue(
    BuildContext context,
    Future<bool> Function() check,
  ) async {
    final wasUnlocked = Vault.instance.isUnlocked;
    final dialog = await showDatabaseProgressDialog(
      context,
      context.strings.lookingForBackup,
    );
    final bool exists;
    try {
      exists = await check();
      await dialog.hide();
    } catch (e, s) {
      _logger.warning('Could not use the cloud account', e, s);
      await dialog.hide();
      if (context.mounted) await showError(context, e);
      return;
    }
    if (!context.mounted) return;
    if (wasUnlocked) {
      Navigator.of(context).popUntil((route) => route.isFirst);
      return;
    }

    final config = Configuration.instance;
    final vault = Vault.instance;
    config.resetVolatilePassword();
    await UserService.instance.setEmail(vault.connection!.label);
    if (exists) {
      await config.setUserID(vault.userID);
      await config.setKeyAttributes(
        KeyAttributes.fromMap(vault.keyAttributes!),
      );
    }
    if (!context.mounted) return;
    await Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(
        builder: (_) => exists
            ? PasswordReentryPage(config, const HomePage())
            : PasswordEntryPage(
                config,
                PasswordEntryMode.set,
                const HomePage(),
              ),
      ),
      (route) => route.isFirst,
    );
  }

  /// Asks Google for access, then goes on like [finish].
  static Future<void> connectDrive(BuildContext context) async {
    const authorizer = DriveAuthorizer();
    DriveStore? store;
    try {
      final token = await authorizer.authorize(isInteractive: true);
      store = DriveStore(token: token);
      final account = await store.account();
      if (!context.mounted) return;
      await finish(context, DriveStore.connectionFor(account), store);
    } on TransferCancelled {
      return;
    } on DriveNotConfiguredException catch (e) {
      _logger.warning('$e');
      if (!context.mounted) return;
      final page = MaterialPageRoute<void>(
        builder: (_) => DriveSetupPage(refusal: e.details ?? ''),
      );
      // Instead of the page with the button that was just pressed, if that is where it was.
      final isOnSetupPage =
          context.findAncestorWidgetOfExactType<DriveSetupPage>() != null ||
          context.widget is DriveSetupPage;
      await (isOnSetupPage
          ? Navigator.of(context).pushReplacement(page)
          : Navigator.of(context).push(page));
    } catch (e, s) {
      _logger.warning('Could not connect Google Drive', e, s);
      store?.dispose();
      if (context.mounted) await showError(context, e);
    }
  }

  /// Lets the user pick a folder of the Google Drive app, then goes on like [finish].
  static Future<void> connectFolder(BuildContext context) async {
    try {
      if (!await FolderStore.hasDriveApp()) {
        throw const DriveAppMissingException();
      }
      final picked = await FolderStore.pick();
      if (picked == null || !context.mounted) return;
      final dialog = await showDatabaseProgressDialog(
        context,
        context.strings.lookingForBackup,
      );
      try {
        await picked.store.test();
      } finally {
        await dialog.hide();
      }
      if (!context.mounted) return;
      await finish(context, picked.connection, picked.store);
    } catch (e, s) {
      _logger.warning('Could not use the Drive folder', e, s);
      if (context.mounted) await showError(context, e);
    }
  }

  static Future<void> showError(BuildContext context, Object error) async {
    final message = describe(context, error);
    if (message == null) return showDatabaseErrorSheet(context, error);
    return showBottomSheetComponent<void>(
      context: context,
      builder: (sheetContext) => BottomSheetComponent(
        title: sheetContext.strings.oops,
        message: message,
        illustration: DatabaseBottomSheetIllustration.notice(),
        actions: [
          ButtonComponent(
            label: sheetContext.strings.ok,
            onTap: () => Navigator.of(sheetContext).pop(),
            shouldSurfaceExecutionStates: false,
          ),
        ],
      ),
    );
  }

  static String? describe(BuildContext context, Object error) {
    final l10n = context.strings;
    return switch (error) {
      TelegramError_ApiCredentialsInvalid() => l10n.telegramErrorCredentials,
      TelegramError_PhoneNumberInvalid() => l10n.telegramErrorPhone,
      TelegramError_PhoneNumberBanned() => l10n.telegramErrorBanned,
      TelegramError_NotRegistered() => l10n.telegramErrorNotRegistered,
      TelegramError_CodeInvalid() => l10n.sorryTheCodeYouveEnteredIsIncorrect,
      TelegramError_CodeExpired() => l10n.telegramErrorCodeExpired,
      TelegramError_PasswordInvalid() => l10n.telegramErrorPassword,
      TelegramError_LoginEmailSetupRequired() => l10n.telegramErrorEmailSetup,
      TelegramError_FloodWait(:final seconds) => l10n.telegramErrorWait(
        time: _duration(seconds),
      ),
      TelegramError_Network() => l10n.telegramErrorNetwork,
      NotADriveFolderException() => l10n.driveErrorNotDrive,
      ReadOnlyFolderException() => l10n.driveErrorReadOnly,
      SignInBackupException() => l10n.driveErrorSignInBackup,
      DriveAppMissingException() => l10n.driveErrorAppMissing,
      FolderTestException() => l10n.driveErrorTest,
      WrongAccountException() => l10n.wrongAccount,
      AccountInUseException() => l10n.accountInUse,
      VaultKeysMissingException() => l10n.vaultKeysMissing,
      VaultExistsException() => l10n.vaultExists,
      StoreUnreachable() => l10n.networkConnectionRefusedErr,
      StoreException(:final message) => message,
      _ => null,
    };
  }

  static String _duration(int seconds) {
    if (seconds < 60) return '$seconds s';
    if (seconds < 3600) return '${(seconds / 60).ceil()} min';
    return '${(seconds / 3600).ceil()} h';
  }
}
