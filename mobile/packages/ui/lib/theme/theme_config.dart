enum VaultApp { auth, database, photos }

class AppThemeConfig {
  static VaultApp? _currentApp;

  static void initialize(VaultApp app) {
    _currentApp = app;
  }

  static VaultApp get currentApp => _currentApp ?? VaultApp.auth;
}
