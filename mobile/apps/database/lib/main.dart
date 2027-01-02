import 'dart:async';
import 'dart:io';

import 'package:adaptive_theme/adaptive_theme.dart';
import 'package:database/app.dart';
import 'package:database/core/locale.dart';
import 'package:database/pages/page_store.dart';
import 'package:database/service_locator.dart';
import 'package:database/services/app_colors.dart';
import 'package:database/services/collections/collections_api_client.dart';
import 'package:database/services/collections/collections_service.dart';
import 'package:database/services/configuration.dart';
import 'package:database/services/db/vault_db.dart';
import 'package:database/services/favorites_service.dart';
import 'package:database/services/files/upload/file_upload_service.dart';
import 'package:database/services/files/working_copies.dart';
import 'package:database/services/trash/trash_service.dart';
import 'package:database/src/rust/api/log.dart';
import 'package:database/src/rust/frb_generated.dart';
import 'package:database/ui/components/app_update_dialog.dart' show updateScreenLocked;
import 'package:database/ui/opening/opening_animation.dart';
import 'package:database/ui/pages/home_page.dart';
import 'package:database/vault/remote_store.dart';
import 'package:database/vault/stores/drive_store.dart';
import 'package:database/vault/stores/folder_store.dart';
import 'package:database/vault/stores/local_store.dart';
import 'package:database/vault/stores/telegram_store.dart';
import 'package:database/vault/vault.dart';
import 'package:database/vault/vault_accounts_client.dart';
import 'package:database/vault/vault_http_adapter.dart';
import 'package:dbui_components/dbui_components.dart' as components;
import 'package:flutter/services.dart';
import "package:material_ui/material_ui.dart";
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
// The pinned plugin's public export is conditional on dart.library.ffi.
// Resolve the Android entry point explicitly for this native application.
// Recheck this path when upgrading sodium_libs.
// ignore: implementation_imports
import 'package:sodium_libs/src/platforms/sodium_android.dart'
    show SodiumAndroid;
import 'package:vault_accounts/services/user_service.dart';
import 'package:vault_base/models/key_attributes.dart';
import 'package:vault_crypto_api/vault_crypto_api.dart';
import 'package:vault_crypto_dart_adapter/vault_crypto_dart_adapter.dart';
import 'package:vault_lock_screen/lock_screen_settings.dart';
import 'package:vault_lock_screen/ui/app_lock.dart';
import 'package:vault_lock_screen/ui/lock_screen.dart';
import 'package:vault_logging/logging.dart';
import 'package:vault_network/network.dart';
import "package:vault_strings/vault_strings.dart";
import "package:vault_ui/theme/theme_config.dart";

final _logger = Logger("main");
@visibleForTesting
bool isRustInitialized = false;
Future<void>? _rustInitFuture;
late final LogSinkGuard _rustLogSinkGuard;

// Register the Android loader directly too. A missing generated entry would
// otherwise fail before vault and app-lock preferences can be initialized.
void registerVaultCrypto({required bool android}) {
  if (android) SodiumAndroid.registerWith();
  registerCryptoApi(const VaultCryptoDartAdapter());
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerVaultCrypto(android: Platform.isAndroid);

  await _runInForeground();
  if (Platform.isAndroid) {
    // Pages go on behind the phone's own buttons.
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge).ignore();
  }
}

Future<void> _runInForeground() async {
  AppThemeConfig.initialize(VaultApp.database);
  components.ComponentTheme.configure(app: components.ComponentApp.database);
  final adaptiveThemeMode = await AdaptiveTheme.getThemeMode();
  final savedThemeMode = _themeMode(adaptiveThemeMode);
  return await _runWithLogs(() async {
    _logger.info("Starting app in foreground");
    // Paint the logo while storage opens. AppLock must only be built after
    // the vault and its privacy preferences are ready.
    final loaded = Completer<Widget>();
    final visible = Completer<void>();
    runApp(
      FutureBuilder<Widget>(
        future: loaded.future,
        builder: (context, snapshot) {
          final child = snapshot.data;
          if (child is _StartupFailure) return child;
          return OpeningAnimation(
            onShown: () => visible.complete(),
            child: child,
          );
        },
      ),
    );
    var stage = 'runtime';
    final Locale? locale;
    try {
      await _ensureRustInitialized();
      await _init((value) => stage = value);
      stage = 'locale';
      locale = await getLocale(noFallback: true);
    } catch (e, s) {
      _logger.severe("Startup failed at $stage", e, s);
      loaded.complete(_StartupFailure(stage));
      return;
    }
    final app = ListenableBuilder(
      listenable: AppColors.instance,
      builder: (context, _) => AppLock(
        onLockStateChanged: (locked) => updateScreenLocked.value = locked,
        builder: (args) =>
            App(locale: locale, savedThemeMode: adaptiveThemeMode),
        lockScreen: LockScreen(Configuration.instance, visible: visible.future),
        locale: locale,
        lightTheme: AppColors.instance.themeFor(Brightness.light),
        darkTheme: AppColors.instance.themeFor(Brightness.dark),
        savedThemeMode: savedThemeMode,
        supportedLocales: appSupportedLocales,
        localizationsDelegates: StringsLocalizations.localizationsDelegates,
        localeListResolutionCallback: localResolutionCallBack,
      ),
    );
    loaded.complete(app);
  });
}

Future<void> _ensureRustInitialized() async {
  if (isRustInitialized) {
    return;
  }
  final inFlightInit = _rustInitFuture;
  if (inFlightInit != null) {
    await inFlightInit;
    return;
  }
  final initFuture = DatabaseRust.init();
  _rustInitFuture = initFuture;
  try {
    await initFuture;
    isRustInitialized = true;
    _attachRustLogStream();
  } finally {
    _rustInitFuture = null;
  }
}

/// Use the module path without exposing internal crate names in diagnostics.
@visibleForTesting
String nativeLogLabel(String target) {
  final separator = target.indexOf('::');
  if (separator < 0 || separator + 2 == target.length) return 'native';
  return target.substring(separator + 2);
}

void _attachRustLogStream() {
  final logger = Logger("rust");
  _rustLogSinkGuard = LogSinkGuard();
  _rustLogSinkGuard.attachLogStream().listen((entry) {
    final message = "[${nativeLogLabel(entry.target)}] ${entry.message}";
    switch (entry.level) {
      case LogLevel.error:
        logger.severe(message);
      case LogLevel.warn:
        logger.warning(message);
      case LogLevel.info:
        logger.info(message);
    }
  });
}

ThemeMode _themeMode(AdaptiveThemeMode? savedThemeMode) {
  if (savedThemeMode == null) return ThemeMode.system;
  if (savedThemeMode.isLight) return ThemeMode.light;
  if (savedThemeMode.isDark) return ThemeMode.dark;
  return ThemeMode.system;
}

Future _runWithLogs(Function() function, {String prefix = ""}) async {
  String? dir;
  try {
    dir = "${(await getApplicationSupportDirectory()).path}/safe-diagnostics";
  } catch (_) {}
  await SuperLogging.main(
    LogConfig(
      body: function,
      logDirPath: dir,
      maxLogFiles: 5,
      enableInDebugMode: true,
      prefix: prefix,
    ),
  );
}

class _StartupFailure extends StatelessWidget {
  final String stage;
  const _StartupFailure(this.stage);

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppColors.instance.themeFor(Brightness.light),
    darkTheme: AppColors.instance.themeFor(Brightness.dark),
    home: Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Database couldn’t start',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 16),
                Text(
                  'Close and reopen Database. Keep the app installed and don’t clear storage. If this happens again, share this code.\n\nDB-START-$stage',
                  textAlign: TextAlign.center,
                ),
                if (Platform.isAndroid) ...[
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: () => SystemNavigator.pop(),
                    child: const Text('Close Database'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

Future<void> _init(void Function(String) stage) async {
  stage('settings');
  final SharedPreferences preferences = await SharedPreferences.getInstance();
  AppColors.instance.init(preferences);
  await components.LiquidGlass.load();
  final PackageInfo packageInfo = await PackageInfo.fromPlatform();

  stage('crypto');
  await CryptoUtil.init();

  // Before the configuration, which may find that it has to log out.
  stage('cache');
  final cache = await getApplicationCacheDirectory();
  final vaultDirectory = Directory("${cache.path}/vault");
  if (await vaultDirectory.exists()) {
    await vaultDirectory.delete(recursive: true);
  }
  await vaultDirectory.create(recursive: true);
  stage('vault');
  await Vault.instance.init(
    createStore: (connection, saveCredentials) async =>
        switch (connection.kind) {
          StoreKind.telegram => await TelegramStore.reopen(
            connection,
            saveCredentials,
          ),
          StoreKind.googleDrive => await DriveStore.reopen(connection),
          StoreKind.driveFolder => FolderStore.reopen(connection),
          StoreKind.local => LocalStore(),
        },
    workDirectory: vaultDirectory,
  );

  stage('db');
  await VaultDB.instance.init();

  stage('account');
  await Configuration.instance.init([VaultDB.instance]);

  stage('services');
  await Network.instance.init(
    Configuration.instance,
    adapter: VaultHttpAdapter(() => Vault.instance.server),
  );
  ServiceLocator.instance.init(
    preferences,
    Network.instance.vaultDio,
    packageInfo,
  );
  await UserService.instance.init(
    Configuration.instance,
    const HomePage(),
    createAccountsClient: VaultAccountsClient.new,
  );
  stage('lock');
  await LockScreenSettings.instance.init(
    Configuration.instance,
    hideAppContentDefault: true,
  );
  stage('collections');
  await CollectionApiClient.instance.init();
  await CollectionService.instance.init(preferences);
  await FavoritesService.instance.init();
  stage('files');
  await deleteLeftoverCopies();
  await TrashService.instance.init(preferences);
  await FileUploader.instance.init(preferences, false);
  stage('pages');
  await PageStore.instance.init();
  Vault.instance
    ..onRemoteChange = _onRemoteChange
    ..onKeysChanged = (attributes) => Configuration.instance.setKeyAttributes(
      KeyAttributes.fromMap(attributes),
    );
  if (Configuration.instance.hasConfiguredAccount()) {
    Vault.instance.pullSoon();
  }
}

/// Shows what another phone changed.
void _onRemoteChange() {
  if (!Configuration.instance.hasConfiguredAccount()) return;
  unawaited(
    CollectionService.instance
        .sync()
        .then((_) => TrashService.instance.syncTrash())
        .catchError((Object e, StackTrace s) {
          _logger.warning("Could not show changes from another phone", e, s);
        }),
  );
}
