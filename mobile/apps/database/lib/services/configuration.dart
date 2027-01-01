import 'package:database/pages/page_store.dart';
import 'package:database/pages/ui/media_blocks.dart';
import 'package:database/services/authenticated_session.dart';
import 'package:database/services/collections/collections_service.dart';
import 'package:database/services/documents/document.dart';
import 'package:database/services/documents/preview_service.dart';
import 'package:database/services/favorites_service.dart';
import 'package:database/services/files/working_copies.dart';
import 'package:database/src/rust/third_party/vault_frb_lib/lock.dart' as lock;
import 'package:database/src/rust/third_party/vault_frb_lib/recovery.dart'
    as recovery;
import 'package:database/vault/vault.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:logging/logging.dart';
import 'package:vault_accounts/services/user_service.dart';
import 'package:vault_configuration/base_configuration.dart';
import 'package:vault_lock_screen/lock_screen_host.dart';
import 'package:vault_lock_screen/lock_screen_settings.dart';
import 'package:vault_strings/vault_strings.dart';

class Configuration extends BaseConfiguration implements LockScreenHost {
  Configuration._privateConstructor();

  static final Configuration instance = Configuration._privateConstructor();

  @override
  LockScreenData? get lockScreenData {
    if (hasConfiguredAccount()) {
      return LockScreenData(logoutThisDevice: logoutThisDevice);
    }
    return hasAccountOnDevice ? const LockScreenData() : null;
  }

  @override
  late final LockPolicy lockPolicy = lock.lockPolicy(legacyPhotos: false);

  final _logger = Logger('Configuration');

  @override
  VaultAppIdentity get appIdentity => const VaultAppIdentity(
    app: "database",
    clientPackageName: "app.database.vault",
    passkeyRedirectUrl: "",
    referralSourcePrefix: "",
  );

  @override
  List<String> get secureStorageKeys => [
    ...BaseConfiguration.accountSecureStorageKeys,
  ];

  @override
  bool get holdsOnlyCopy => Vault.instance.isPhoneOnly;

  @override
  String logoutWarning(BuildContext context) {
    final vault = Vault.instance;
    if (vault.isPhoneOnly) return context.strings.phoneOnlyDelete;
    final status = vault.status.value;
    // Otherwise what is left is sent first, or logging out fails.
    return status.state == BackupState.signedOut && status.pending > 0
        ? context.strings.logoutLosesChanges(count: status.pending)
        : context.strings.areYouSureYouWantToLogout;
  }

  Future<void> logoutThisDevice(BuildContext context) =>
      UserService.instance.logout(context);

  @override
  String recoveryKeyToMnemonic(String recoveryKeyHex) =>
      recovery.recoveryKeyToMnemonic(recoveryKeyHex: recoveryKeyHex);

  @override
  String verificationId(String publicKey, {String? pqPublicKey}) =>
      recovery.verificationId(publicKey: publicKey, pqPublicKey: pqPublicKey);

  @override
  Future<String> ownVerificationId() async =>
      recovery.ownVerificationId(session: authenticatedSession());

  @override
  String? takeLogoutNotice() =>
      (Vault.instance.takeLogoutWarning() || _browserCleanupFailed)
      ? 'Signed out locally. Session cleanup could not be confirmed. Check your active cloud and website sessions.'
      : null;

  bool _browserCleanupFailed = false;

  @override
  Future<void> logout({bool autoLogout = false}) async {
    CollectionService.instance.clearCache();
    FavoritesService.instance.clearCache();
    await Vault.instance.disconnect();
    await super.logout(autoLogout: autoLogout);
    clearAuthenticatedSession();
    _browserCleanupFailed = false;
    if (defaultTargetPlatform == TargetPlatform.android) {
      try {
        await const MethodChannel(
          'app.database.vault/browser_privacy',
        ).invokeMethod<void>('clear').timeout(const Duration(seconds: 4));
      } catch (_) {
        _browserCleanupFailed = true;
      }
    }
    try {
      DocumentMemory.instance.clear();
      PreviewService.instance.clear();
      PagePictures.clear();
      await PageStore.instance.clear();
      await deleteLeftoverCopies(olderThan: Duration.zero);
    } catch (e, s) {
      _logger.warning('Failed to clear copies of files on logout', e, s);
    }
    await LockScreenSettings.instance.clearAfterLogout();
  }
}
