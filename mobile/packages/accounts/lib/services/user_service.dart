import 'dart:async';
import 'dart:convert';

import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import 'package:vault_accounts/models/errors.dart';
import 'package:vault_accounts/models/user_details.dart';
import 'package:vault_base/models/accounts.dart';
import 'package:vault_base/models/key_attributes.dart';
import 'package:vault_configuration/base_configuration.dart';
import 'package:vault_events/event_bus.dart';
import 'package:vault_events/models/signed_in_event.dart';
import 'package:vault_ui/pages/base_home_page.dart';
import 'package:vault_ui/utils/dialog_util.dart';
import 'package:vault_ui/utils/toast_util.dart';

/// Sets up, unlocks and leaves the account. The keys never leave the phone
/// unencrypted; [AccountsClient] decides where the encrypted ones are kept.
class UserService {
  static const keyUserDetails = 'user_details';

  final _logger = Logger((UserService).toString());
  late SharedPreferences _preferences;
  late ValueNotifier<String?> emailValueNotifier;
  late BaseConfiguration _config;
  late CreateAccountsClient _createAccountsClient;
  AccountsClient? _accountsClient;

  UserService._privateConstructor();

  static final UserService instance = UserService._privateConstructor();

  Future<void> init(
    BaseConfiguration config,
    BaseHomePage homePage, {
    required CreateAccountsClient createAccountsClient,
  }) async {
    _config = config;
    _createAccountsClient = createAccountsClient;
    _accountsClient = null;
    emailValueNotifier = ValueNotifier<String?>(config.getEmail());
    _preferences = await SharedPreferences.getInstance();
    final cached = _preferences.getString(keyUserDetails);
    if (cached != null) {
      try {
        final details = UserDetails.fromJson(cached);
        if (details.email.isNotEmpty) {
          if (config.getEmail() == null && config.isLoggedIn()) {
            await setEmail(details.email);
          }
          await _cacheDetails(details);
        }
      } on FormatException {
        // A malformed usage cache must not prevent vault access.
        await _preferences.remove(keyUserDetails);
      } on TypeError {
        await _preferences.remove(keyUserDetails);
      }
    }
  }

  AccountsClient get _client => _accountsClient ??= _createAccountsClient(
    config: AccountsClientConfig(
      origin: _config.getHttpEndpoint(),
      clientPackage: _config.appIdentity.clientPackageName,
    ),
  );

  Future<UserDetails> getUserDetails() async {
    final String json;
    try {
      json = await _client.accountDetailsJson(token: _config.getToken()!);
    } on AccountsError_SessionInvalid {
      throw UnauthorizedError();
    }
    final userDetails = UserDetails.fromJson(json);
    await _cacheDetails(userDetails);
    if (userDetails.email != _config.getEmail()) {
      await setEmail(userDetails.email);
    }
    return userDetails;
  }

  Future<void> _cacheDetails(UserDetails details) async {
    await _preferences.setString(
      keyUserDetails,
      jsonEncode({...details.toMap(), 'email': ''}),
    );
  }

  UserDetails? getCachedUserDetails() {
    final json = _preferences.getString(keyUserDetails);
    if (json == null) return null;
    final map = jsonDecode(json) as Map<String, dynamic>;
    return UserDetails.fromMap({...map, 'email': _config.getEmail() ?? ''});
  }

  Future<void> logout(BuildContext context) async {
    try {
      final token = _config.getToken();
      if (token != null) {
        await _client.logout(token: token);
        if (_config.getToken() != token) return;
      }
      _accountsClient = null;
      await _config.logout();
      emailValueNotifier.value = null;
      if (!context.mounted) return;
      if (_config.remoteLogoutUnconfirmed) {
        showToast(
          context,
          'Signed out here. Check active sessions in your cloud account.',
        );
      }
      unawaited(
        Navigator.of(context).pushNamedAndRemoveUntil('/', (route) => false),
      );
    } catch (e) {
      _logger.severe(e);
      // Let the logout dialog close before showing the error.
      Future.delayed(const Duration(milliseconds: 150), () {
        if (context.mounted) {
          unawaited(showGenericErrorDialog(context: context, error: e));
        }
      });
    }
  }

  Future<void> setEmail(String email) async {
    await _config.setEmail(email);
    emailValueNotifier.value = email;
  }

  Future<SignupKeys> generateKey(String password) => _client.generateSignupKeys(
    password: password,
    srpUserId: const Uuid().v4(),
  );

  Future<void> setAttributes(SignupKeys result) async {
    final keyAttributes = await _client.completeSignup(
      email: _config.getEmail()!,
      token: '',
      keyAttributes: result.keyAttributes,
      srp: result.srp,
    );
    await _config.setKeyAttributes(
      KeyAttributes.fromMap(keyAttributes.toMap()),
    );
    // There is no server to check it, but a token marks the account as set up.
    await _unlock(result.masterKey, result.secretKey, const Uuid().v4());
  }

  AuthResponse _response(KeyAttributes attributes) => AuthResponse(
    id: _config.getUserID()!,
    keyAttributes: accountsKeyAttributes(attributes.toMap()),
    token: _config.getToken(),
  );

  Future<void> unlockAccount(String password, KeyAttributes attributes) async {
    final result = await _client.unlockWithPassword(
      response: _response(attributes),
      password: password,
    );
    await _unlock(result.masterKey, result.secretKey, result.token);
  }

  Future<void> recoverAccount(String recoveryKey) async {
    final result = await _client.recoverAccount(
      response: _response(_config.getKeyAttributes()!),
      recoveryKey: recoveryKey,
    );
    await _unlock(result.masterKey, result.secretKey, result.token);
  }

  Future<void> _unlock(String masterKey, String secretKey, String token) async {
    await _config.setKey(masterKey);
    await _config.setSecretKey(secretKey);
    await _config.setToken(token);
    Bus.instance.fire(SignedInEvent());
  }

  Future<void> changePassword(String password) async {
    final attributes = await _client.changePassword(
      token: _config.getToken()!,
      password: password,
      masterKey: _config.getKey()!,
      keyAttributes: accountsKeyAttributes(_config.getKeyAttributes()!.toMap()),
      logOutOtherDevices: false,
    );
    await _config.setKeyAttributes(KeyAttributes.fromMap(attributes.toMap()));
  }
}
