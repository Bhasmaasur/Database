import "dart:io" show Platform;

import "package:database/utils/bottom_sheet_illustration.dart";
import "package:dbui_components/dbui_components.dart";
import "package:dbui_components/hugeicons.dart";
import "package:material_ui/material_ui.dart";
import "package:vault_lock_screen/local_authentication_service.dart";
import "package:vault_lock_screen/lock_screen_settings.dart";
import "package:vault_lock_screen/ui/lock_screen_options.dart";
import "package:vault_strings/vault_strings.dart";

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
              title: l10n.allowScreenshots,
              subtitle: Platform.isAndroid
                  ? "Only on the signed-out welcome screen. Private screens always stay protected."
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
      icon: HugeIcons.strokeRoundedSquareLock02,
      tint: context.componentColors.green,
      showOnlyLoadingState: true,
      onTap: () => _onAppLockTapped(context),
    );
  }

  Future<void> _onAppLockTapped(BuildContext context) async {
    final l10n = context.strings;
    final isDeviceSupported = await LockScreenSettings.instance
        .isDeviceSupported();
    if (!context.mounted) {
      return;
    }
    if (isDeviceSupported) {
      final hasAuthenticated = await LocalAuthenticationService.instance
          .requestLocalAuthentication(
            context,
            l10n.authToChangeLockscreenSetting,
          );
      if (!context.mounted || !hasAuthenticated) {
        return;
      }
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (BuildContext context) {
            return const LockScreenOptions();
          },
        ),
      );
      // "Hide content" may have been changed there.
      if (mounted) setState(() {});
    } else {
      await showBottomSheetComponent<void>(
        context: context,
        builder: (sheetContext) => BottomSheetComponent(
          title: l10n.noSystemLockFound,
          message: l10n.toEnableAppLockPleaseSetupDevicePasscodeOrScreen,
          illustration: DatabaseBottomSheetIllustration.notice(),
          actions: [
            ButtonComponent(
              label: l10n.ok,
              onTap: () => Navigator.of(sheetContext).pop(),
            ),
          ],
        ),
      );
    }
  }
}
