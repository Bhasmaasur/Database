import 'dart:async';
import 'dart:io' as io;
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vault_base/models/database.dart';
import 'package:vault_base/models/key_attributes.dart';
import 'package:vault_configuration/app_identity.dart';
import 'package:vault_configuration/constants.dart';
import 'package:vault_crypto_api/vault_crypto_api.dart';
import 'package:vault_events/event_bus.dart';
import 'package:vault_events/models/endpoint_updated_event.dart';
import 'package:vault_events/models/signed_out_event.dart';
import 'package:vault_logging/logging.dart';
import 'package:vault_secure_storage/secure_storage.dart';

export 'package:vault_configuration/app_identity.dart';

abstract class BaseConfiguration {
  static const endpoint = String.fromEnvironment(
    "endpoint",
    defaultValue: kDefaultProductionEndpoint,
  );
  static const emailKey = "email";
  static const keyAttributesKey = "key_attributes";
  static const keyKey = "key";
  static const secretKeyKey = "secret_key";
  static const tokenKey = "token";
  static const hasSecureTokenKey = "has_secure_token";
  static const encryptedTokenKey = "encrypted_token";
  static const pqEncryptedTokenKey = "pq_encrypted_token";
  static const userIDKey = "user_id";
  static const endPointKey = "endpoint";
  static const lastTempFolderClearTimeKey = "last_temp_folder_clear_time";
  static const accountSecureStorageKeys = [
    keyKey,
    secretKeyKey,
    tokenKey,
    emailKey,
  ];

  final kTempFolderDeletionTimeBuffer = const Duration(days: 1).inMicroseconds;

  static final _logger = Logger("Configuration");

  String? _accountLabel;
  String? _cachedToken;
  bool _isTokenUnavailable = false;
  late SharedPreferences _preferences;
  String? _key;
  String? _secretKey;
  late DeviceStorage _secureStorage;
  late String _cacheDirectory;
  late String _tempDocumentsDirPath;
  late List<VaultBaseDatabase> _databases;

  String? _volatilePassword;

  VaultAppIdentity get appIdentity;

  List<String> get secureStorageKeys;

  String recoveryKeyToMnemonic(String recoveryKeyHex);

  String verificationId(String publicKey, {String? pqPublicKey});

  FutureOr<String> ownVerificationId();

  Future<void> init(List<VaultBaseDatabase> dbs) async {
    _databases = dbs;
    _tempDocumentsDirPath =
        "${p.join((await getApplicationCacheDirectory()).path, "temp")}${p.separator}";
    _preferences = await SharedPreferences.getInstance();
    _secureStorage = DeviceStorage(
      const FlutterSecureStorage(
        iOptions: IOSOptions(
          accessibility: KeychainAccessibility.first_unlock_this_device,
        ),
      ),
    );
    await _setupFolders();
    await _setupKeys();
    _accountLabel = await _secureStorage.read(key: emailKey);
    final legacyLabel = _preferences.getString(emailKey);
    if (legacyLabel != null) await setEmail(_accountLabel ?? legacyLabel);
  }

  bool get remoteLogoutUnconfirmed => false;

  Future<void> logout({bool autoLogout = false}) async {
    resetVolatilePassword();
    await _clearTempFolderOnLogout();
    _accountLabel = null;
    _cachedToken = null;
    _isTokenUnavailable = false;
    final savedEndpoint = _preferences.getString(endPointKey);
    await _preferences.clear();
    if (savedEndpoint != null) {
      await _preferences.setString(endPointKey, savedEndpoint);
    }
    await resetSecureStorage();
    for (final db in _databases) {
      await db.clearTable();
    }
    _key = null;
    _secretKey = null;
    Bus.instance.fire(SignedOutEvent());
  }

  Future<void> _clearTempFolderOnLogout() async {
    final tempDirectory = io.Directory(_tempDocumentsDirPath);
    try {
      if (await tempDirectory.exists()) {
        await tempDirectory.delete(recursive: true);
      }
      await tempDirectory.create(recursive: true);
      _logger.info("Cleared temp folder on logout");
    } catch (e, s) {
      _logger.warning("Failed to clear temp folder on logout", e, s);
    }
  }

  Future<void> resetSecureStorage() async {
    assert(
      secureStorageKeys.isNotEmpty,
      'secureStorageKeys must not be empty. Apps must explicitly define which keys to clear.',
    );
    for (final key in secureStorageKeys.toSet()) {
      await _secureStorage.delete(key: key);
    }
  }

  String getHttpEndpoint() {
    return kDefaultProductionEndpoint;
  }

  bool isVaultProduction() {
    return false;
  }

  Future<void> setHttpEndpoint(String endpoint) async {
    await _preferences.setString(endPointKey, endpoint);
    Bus.instance.fire(EndpointUpdatedEvent());
  }

  String? getToken() {
    return _cachedToken;
  }

  bool get hasAccountOnDevice =>
      isLoggedIn() || _preferences.containsKey(hasSecureTokenKey);

  bool isLoggedIn() {
    return getToken() != null || _isTokenUnavailable;
  }

  Future<void> setToken(String token) async {
    await _storeTokenSecurely(token);
    if (!await _preferences.remove(tokenKey)) {
      throw StateError("Legacy token cleanup failed");
    }
    _cachedToken = token;
    _isTokenUnavailable = false;
  }

  Future<void> _storeTokenSecurely(String token) async {
    await _secureStorage.write(key: tokenKey, value: token);
    if (await _secureStorage.read(key: tokenKey) != token) {
      throw StateError("Token was not saved to secure storage");
    }
    if (!await _preferences.setBool(hasSecureTokenKey, true)) {
      throw StateError("Token marker write failed");
    }
  }

  Future<void> setEncryptedToken(
    String? encryptedToken,
    String? pqEncryptedToken,
  ) async {
    for (final (key, token) in [
      (encryptedTokenKey, encryptedToken),
      (pqEncryptedTokenKey, pqEncryptedToken),
    ]) {
      if (token == null) {
        await _preferences.remove(key);
      } else {
        await _preferences.setString(key, token);
      }
    }
  }

  String? getEncryptedToken() {
    return _preferences.getString(encryptedTokenKey);
  }

  String? getPqEncryptedToken() {
    return _preferences.getString(pqEncryptedTokenKey);
  }

  bool hasEncryptedToken() {
    return getEncryptedToken() != null || getPqEncryptedToken() != null;
  }

  String? getEmail() {
    return _accountLabel;
  }

  Future<void> setEmail(String email) async {
    await _secureStorage.write(key: emailKey, value: email);
    if (await _secureStorage.read(key: emailKey) != email) {
      throw StateError('Could not save account label');
    }
    _accountLabel = email;
    if (_preferences.containsKey(emailKey) &&
        !await _preferences.remove(emailKey)) {
      throw StateError('Could not clear old account label');
    }
  }

  int? getUserID() {
    return _preferences.getInt(userIDKey);
  }

  Future<void> setUserID(int userID) async {
    await _preferences.setInt(userIDKey, userID);
  }

  Future<void> setKeyAttributes(KeyAttributes attributes) async {
    await _preferences.setString(keyAttributesKey, attributes.toJson());
  }

  KeyAttributes? getKeyAttributes() {
    final jsonValue = _preferences.getString(keyAttributesKey);
    if (jsonValue == null) {
      return null;
    } else {
      return KeyAttributes.fromJson(jsonValue);
    }
  }

  Future<void> setKey(String key) async {
    _key = key;
    await _secureStorage.write(key: keyKey, value: key);
  }

  Future<void> setSecretKey(String? secretKey) async {
    _secretKey = secretKey;
    await _secureStorage.write(key: secretKeyKey, value: secretKey);
  }

  Uint8List? getKey() {
    return _key == null ? null : CryptoUtil.base642bin(_key!);
  }

  Uint8List? getSecretKey() {
    return _secretKey == null ? null : CryptoUtil.base642bin(_secretKey!);
  }

  Uint8List getRecoveryKey() {
    final keyAttributes = getKeyAttributes()!;
    return CryptoUtil.decryptSync(
      CryptoUtil.base642bin(keyAttributes.recoveryKeyEncryptedWithMasterKey),
      getKey()!,
      CryptoUtil.base642bin(keyAttributes.recoveryKeyDecryptionNonce),
    );
  }

  // This directory is cleared on app start.
  String getTempDirectory() {
    return _tempDocumentsDirPath;
  }

  String getCacheDirectory() {
    return _cacheDirectory;
  }

  bool hasConfiguredAccount() {
    return getToken() != null && _key != null;
  }

  void setVolatilePassword(String volatilePassword) {
    _volatilePassword = volatilePassword;
  }

  void resetVolatilePassword() {
    _volatilePassword = null;
  }

  String? getVolatilePassword() {
    return _volatilePassword;
  }

  Future<void> _setupKeys() async {
    _cachedToken = _key = _secretKey = null;
    _isTokenUnavailable = false;
    final old = _preferences.getString(tokenKey);
    final marked = _preferences.getBool(hasSecureTokenKey) == true;
    if (!marked && old == null) return;
    try {
      final token = marked ? await _secureStorage.read(key: tokenKey) : old;
      if (token == null || token.isEmpty) {
        throw StateError('Session unavailable');
      }
      final key = await _secureStorage.read(key: keyKey);
      if (key == null) throw StateError('Device key unavailable');
      final secret = await _secureStorage.read(key: secretKeyKey);
      if (old != null) await setToken(token);
      _cachedToken = token;
      _key = key;
      _secretKey = secret;
    } catch (_) {
      // A temporarily unavailable device key must never trigger logout.
      _isTokenUnavailable = true;
      rethrow;
    }
  }

  Future<void> _setupFolders() async {
    final tempDirectory = io.Directory(_tempDocumentsDirPath);
    try {
      final currentTime = DateTime.now().microsecondsSinceEpoch;
      if (tempDirectory.existsSync() &&
          (_preferences.getInt(lastTempFolderClearTimeKey) ?? 0) <
              (currentTime - kTempFolderDeletionTimeBuffer)) {
        await tempDirectory.delete(recursive: true);
        await _preferences.setInt(lastTempFolderClearTimeKey, currentTime);
        _logger.info("Cleared temp folder");
      } else {
        _logger.info("Skipping temp folder clear");
      }
    } catch (e) {
      _logger.warning(e);
    }
    tempDirectory.createSync(recursive: true);

    _cacheDirectory =
        "${p.join(p.dirname(_tempDocumentsDirPath), "cache")}${p.separator}";
    if (!io.Directory(_cacheDirectory).existsSync()) {
      io.Directory(_cacheDirectory).createSync(recursive: true);
    }
  }
}
