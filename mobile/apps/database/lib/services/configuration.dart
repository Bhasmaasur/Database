import 'dart:io' show Platform;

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
import 'package:database/vault/vault_accounts_client.dart';
import 'package:flutter/services.dart' show MethodChannel;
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
  bool get remoteLogoutUnconfirmed => Vault.instance.remoteLogoutUnconfirmed;

  @override
  Future<void> logout({bool autoLogout = false}) async {
    final vault = Vault.instance;
    if (autoLogout ||
        vault.isPhoneOnly ||
        (vault.connection != null && !vault.isUnlocked)) {
      throw StateError('Back up and unlock this vault before signing out.');
    }
    final pages = PageStore.instance;
    if (pages.pendingDraftCount > 0) await pages.uploadAll();
    final pending = await vault.flush() + pages.pendingDraftCount;
    if (pending > 0) throw PendingChangesException(pending);
    await _finishLogout();
  }

  /// Only called from the separately confirmed Delete Everything action.
  Future<void> deleteAccountAndLogout() async {
    await Vault.instance.deleteEverything();
    await _finishLogout(afterDeletion: true);
  }

  Future<void> _finishLogout({bool afterDeletion = false}) async {
    if (Platform.isAndroid) {
      try {
        await const MethodChannel('app.database.vault/file_opener')
            .invokeMethod<void>('clearWebSession')
            .timeout(const Duration(seconds: 4));
      } catch (_) {
        // Clear again before the next navigation if the WebView was unavailable.
        _logger.warning('Browser cleanup deferred');
      }
    }
    await Vault.instance.disconnect(
      afterDeletion: afterDeletion,
      hasDrafts: PageStore.instance.hasLocalDrafts,
    );
    CollectionService.instance.clearCache();
    FavoritesService.instance.clearCache();
    final cover = LockScreenSettings.instance;
    final hideWelcome = cover.getShouldHideAppContent();
    await super.logout();
    if (Platform.isAndroid && !hideWelcome) {
      await cover.setHideAppContent(false);
    }
    clearAuthenticatedSession();
    try {
      DocumentMemory.instance.clear();
      PreviewService.instance.clear();
      PagePictures.clear();
      await PageStore.instance.clear(afterDeletion: afterDeletion);
      await deleteLeftoverCopies(olderThan: Duration.zero);
    } catch (e, s) {
      _logger.warning('Failed to clear copies of files on logout', e, s);
    }
    await LockScreenSettings.instance.clearAfterLogout();
  }
}
