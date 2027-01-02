import "dart:io" show Platform;

import "package:dbui_components/dbui_components.dart";
import "package:dbui_components/hugeicons.dart";
import "package:material_ui/material_ui.dart";
import "package:vault_lock_screen/local_authentication_service.dart";
import "package:vault_lock_screen/lock_screen_settings.dart";
import "package:vault_lock_screen/ui/lock_screen_options.dart";
import "package:vault_strings/vault_strings.dart";
import "package:vault_ui/utils/toast_util.dart" show showToast;

class SecuritySettingsPage extends StatefulWidget {
  const SecuritySettingsPage({super.key});

  @override
  State<SecuritySettingsPage> createState() => _SecuritySettingsPageState();
}

class _SecuritySettingsPageState extends State<SecuritySettingsPage> {
  final _settings = LockScreenSettings.instance;

  /// The same setting as "Hide content" of the app lock, the other way round.
  Future<void> _toggleScreenshots() async {
    await _settings.setHideAppContent(!_settings.getShouldHideAppContent());
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.strings;

    return SettingsPageScaffold(
      title: l10n.security,
      children: [
        MenuGroupComponent(
          items: [
            _buildAppLockItem(context),
            SettingsItem(
              title: "Archive lock",
              subtitle: "Ask for your fingerprint or device passcode every time you open Archive.",
              wrapText: true,
              icon: HugeIcons.strokeRoundedArchive01,
              tint: context.componentColors.green,
              trailing: ToggleSwitchComponent.async(
                value: () => _settings.archiveLocked,
                onChanged: _toggleArchive,
              ),
            ),
            SettingsItem(
              title: l10n.allowScreenshots,
              subtitle: Platform.isAndroid
                  ? "Allow recording and screenshots everywhere except recovery phrase screens."
                  : l10n.allowScreenshotsDetails,
              wrapText: true,
              icon: HugeIcons.strokeRoundedSmartPhone01,
              tint: context.componentColors.primary,
              trailing: ToggleSwitchComponent.async(
                value: () => !_settings.getShouldHideAppContent(),
                onChanged: _toggleScreenshots,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildAppLockItem(BuildContext context) {
    final l10n = context.strings;
    return SettingsItem(
      title: l10n.appLock,
      subtitle: "Fingerprint, device passcode, PIN or password",
      wrapText: true,
      icon: HugeIcons.strokeRoundedSquareLock02,
      tint: context.componentColors.green,
      showOnlyLoadingState: true,
      onTap: () => _onAppLockTapped(context),
    );
  }

  Future<void> _toggleArchive() async {
    final enable = !_settings.archiveLocked;
    try {
      final verified = await LocalAuthenticationService.instance
          .requestLocalAuthentication(context, "Change Archive lock", deviceOnly: true);
      if (!mounted || !verified) return;
      await _settings.setArchiveLocked(enable);
    } catch (_) {
      if (mounted) showToast(context, "Could not change Archive lock.");
    }
    if (mounted) setState(() {});
  }

  Future<void> _onAppLockTapped(BuildContext context) async {
    // A device without enrolled credentials can still set a private PIN.
    final requiresAuth = _settings.getIsAppLockSet() ||
        await LocalAuthenticationService.instance.isLocalAuthSupportedOnDevice();
    if (!context.mounted) return;
    if (requiresAuth) {
      final verified = await LocalAuthenticationService.instance
          .requestLocalAuthentication(
            context,
            context.strings.authToChangeLockscreenSetting,
            useDebugAuthCache: false,
          );
      if (!context.mounted || !verified) return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const LockScreenOptions()),
    );
    if (mounted) setState(() {});
  }
}
