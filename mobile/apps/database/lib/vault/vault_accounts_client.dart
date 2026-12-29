import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:vault_base/models/accounts.dart';
import 'package:vault_base/models/user_facing_error.dart';
import 'package:vault_crypto_api/vault_crypto_api.dart';
import 'package:vault_frb/accounts.dart';
import 'package:database/services/configuration.dart';
import 'package:database/src/rust/third_party/vault_frb_lib/accounts.dart' as rust;
import 'package:database/vault/remote_store.dart';
import 'package:database/vault/vault.dart';
import 'package:database/vault/vault_http_adapter.dart';

/// Some changes only exist on this phone, so signing out now would lose them.
class PendingChangesException implements UserFacingError {
  final int count;

  const PendingChangesException(this.count);

  @override
  String get message =>
      '$count changes are not backed up yet. Connect to the internet and try '
      'again.';
}

/// Stands in for the original account server. The key handling is the original code; only where the
/// password-protected keys are stored differs: in the user's own cloud.
class VaultAccountsClient implements AccountsClient {
  final AccountsClient _crypto = rust.createAccountsClient(
    config: const AccountsClientConfig(
      origin: vaultEndpoint,
      clientPackage: 'app.database.vault',
    ),
  );

  VaultAccountsClient({required AccountsClientConfig config});

  Vault get _vault => Vault.instance;

  /// The original code expects the server to answer with a new session token in base64. Nothing
  /// checks this one.
  static String _newToken() =>
      base64Url.encode(List.generate(32, (_) => Random.secure().nextInt(256)));

  static AuthResponse _withToken(AuthResponse response) => AuthResponse(
    id: response.id,
    keyAttributes: response.keyAttributes,
    token: _newToken(),
  );

  SignupKeys? _signupKeys;

  @override
  Future<SignupKeys> generateSignupKeys({
    required String password,
    required String srpUserId,
  }) async => _signupKeys = await _crypto.generateSignupKeys(
    password: password,
    srpUserId: srpUserId,
  );

  @override
  Future<KeyAttributes> completeSignup({
    required String email,
    required String token,
    required KeyAttributes keyAttributes,
    required SrpSetup srp,
  }) async {
    final masterKey = _signupKeys!.masterKey;
    _signupKeys = null;
    final userID = await _vault.create(
      keyAttributes.toMap(),
      CryptoUtil.base642bin(masterKey),
    );
    await Configuration.instance.setUserID(userID);
    return keyAttributes;
  }

  @override
  Future<UnlockedAccount> unlockWithPassword({
    required AuthResponse response,
    required String password,
    String? srpEmail,
  }) async {
    final account = await _crypto.unlockWithPassword(
      response: _withToken(response),
      password: password,
    );
    await _vault.restore(CryptoUtil.base642bin(account.masterKey));
    return account;
  }

  @override
  Future<RecoveredAccount> recoverAccount({
    required AuthResponse response,
    required String recoveryKey,
  }) async {
    final account = await _crypto.recoverAccount(
      response: _withToken(response),
      recoveryKey: recoveryKey,
    );
    await _vault.restore(CryptoUtil.base642bin(account.masterKey));
    return account;
  }

  @override
  Future<KeyAttributes> changePassword({
    required String token,
    required String password,
    required List<int> masterKey,
    required KeyAttributes keyAttributes,
    required bool logOutOtherDevices,
  }) async {
    final updated = await rust.changePasswordLocally(
      password: password,
      masterKey: Uint8List.fromList(masterKey),
      keyAttributes: keyAttributes,
    );
    await _vault.changeKeys(updated.toMap());
    return updated;
  }

  @override
  Future<void> logout({required String token}) async {
    final pending = await _vault.flush();
    if (pending > 0 && _vault.status.value.state != BackupState.signedOut) {
      throw PendingChangesException(pending);
    }
    await _vault.disconnect();
  }

  @override
  Future<String> accountDetailsJson({required String token}) async {
    final usage = await _vault.server.usage();
    StoreAccount? account;
    try {
      account = await _vault.account();
    } on StoreException {
      // Offline: the rest is still right.
    }
    final used = account?.usedBytes ?? usage.bytes;
    return jsonEncode({
      'email': _vault.connection?.label ?? '',
      'usage': used,
      'fileCount': usage.items,
      'subscription': {
        'productID': 'vault',
        'storage': account?.totalBytes ?? unlimitedStorage,
        'originalTransactionID': '',
        'paymentProvider': '',
        'expiryTime': DateTime.utc(2200).microsecondsSinceEpoch,
        'price': '',
        'period': '',
      },
    });
  }

  static const unlimitedStorage = 1 << 50;

  @override
  void dispose() => _crypto.dispose();

  @override
  bool get isDisposed => _crypto.isDisposed;

  /// Everything else (email codes, passkeys, two-factor and so on) needs the original server, and
  /// no screen in this app leads there.
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('${invocation.memberName} needs a server');
}
