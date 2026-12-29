import "dart:async";
import "dart:io";

import "package:dbui_components/dbui_components.dart";
import 'package:dbui_components/hugeicons.dart';
import "package:vault_lock_screen/local_authentication_service.dart";
import "package:vault_lock_screen/lock_screen_settings.dart";
import "package:vault_lock_screen/ui/lock_screen_auto_lock.dart";
import "package:vault_lock_screen/ui/lock_screen_password.dart";
import "package:vault_lock_screen/ui/lock_screen_pin.dart";
import "package:vault_pure_utils/vault_pure_utils.dart";
import "package:vault_strings/vault_strings.dart";
import "package:material_ui/material_ui.dart";

class LockScreenOptions extends StatefulWidget {
  const LockScreenOptions({super.key});

  @override
  State<LockScreenOptions> createState() => _LockScreenOptionsState();
}

class _LockScreenOptionsState extends State<LockScreenOptions> {
  final LockScreenSettings _lockScreenSettings = LockScreenSettings.instance;
  late bool _showMethods = _lockScreenSettings.getIsAppLockSet();

  void _refreshSettings() {
    if (mounted) setState(() {});
  }

  Future<void> _deviceLock() async {
    if (await LocalAuthenticationService.instance
        .isLocalAuthSupportedOnDevice()) {
      await _lockScreenSettings.useDeviceLock();
    } else {
      if (mounted) {
        await showBottomSheetComponent(
          context: context,
          builder: (_) => BottomSheetComponent(
            title: context.strings.noSystemLockFound,
            message: context.strings.deviceLockEnablePreSteps,
          ),
        );
      }
    }
    _refreshSettings();
  }

  Future<void> _chooseSecret(Widget screen) async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<bool>(builder: (_) => screen));
    _refreshSettings();
  }

  Future<void> _onToggleSwitch() async {
    if (_showMethods) {
      await _lockScreenSettings.removeLock();
    } else if (await LocalAuthenticationService.instance
        .isLocalAuthSupportedOnDevice()) {
      await _lockScreenSettings.useDeviceLock();
    }
    _showMethods = !_showMethods;
    _refreshSettings();
  }

  Future<void> _onAutoLock() async {
    await routeToPage(context, const LockScreenAutoLock());
    _refreshSettings();
  }

  Future<void> _onHideContent() async {
    await _lockScreenSettings.setHideAppContent(
      !_lockScreenSettings.getShouldHideAppContent(),
    );
    _refreshSettings();
  }

  String _formatTime(Duration duration) {
    if (duration.inHours != 0) {
      return "in ${duration.inHours} hour${duration.inHours > 1 ? 's' : ''}";
    } else if (duration.inMinutes != 0) {
      return "in ${duration.inMinutes} minute${duration.inMinutes > 1 ? 's' : ''}";
    } else if (duration.inSeconds != 0) {
      return "in ${duration.inSeconds} second${duration.inSeconds > 1 ? 's' : ''}";
    } else {
      return context.strings.immediately;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final descriptionStyle = TextStyles.mini.copyWith(color: colors.textLight);
    return Scaffold(
      backgroundColor: colors.backgroundBase,
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 700),
          child: AppBarComponent(
            title: context.strings.appLock,
            slivers: <Widget>[
              SliverList(
                delegate: SliverChildBuilderDelegate((context, index) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Padding(
                      padding: const EdgeInsets.only(top: 8, bottom: 20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              MenuComponent(
                                title: context.strings.appLock,
                                trailing: ToggleSwitchComponent.async(
                                  value: () => _showMethods,
                                  onChanged: () => _onToggleSwitch(),
                                ),
                              ),
                              AnimatedSwitcher(
                                duration: const Duration(milliseconds: 210),
                                switchInCurve: Curves.easeOut,
                                switchOutCurve: Curves.easeIn,
                                child: !_showMethods
                                    ? Padding(
                                        padding: const EdgeInsets.only(
                                          top: 10,
                                          left: 16,
                                          right: 12,
                                        ),
                                        child: Text(
                                          context.strings.appLockDescription,
                                          style: descriptionStyle,
                                          textAlign: TextAlign.left,
                                        ),
                                      )
                                    : const SizedBox(),
                              ),
                              const Padding(padding: EdgeInsets.only(top: 24)),
                            ],
                          ),
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 210),
                            switchInCurve: Curves.easeOut,
                            switchOutCurve: Curves.easeIn,
                            child: _showMethods
                                ? Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      MenuGroupComponent(
                                        dividerPadding:
                                            const EdgeInsetsDirectional.only(
                                              start: 16,
                                            ),
                                        items: [
                                          MenuComponent(
                                            title: context.strings.deviceLock,
                                            trailing:
                                                _lockScreenSettings
                                                        .lockMethod ==
                                                    LockMethod.device
                                                ? HugeIcon(
                                                    icon: HugeIcons
                                                        .strokeRoundedTick02,
                                                    color: colors.primary,
                                                    size: 22,
                                                    strokeWidth: 2.4,
                                                  )
                                                : null,
                                            onTap: () => _deviceLock(),
                                          ),
                                          MenuComponent(
                                            title: context.strings.pinLock,
                                            trailing:
                                                _lockScreenSettings
                                                        .lockMethod ==
                                                    LockMethod.pin
                                                ? HugeIcon(
                                                    icon: HugeIcons
                                                        .strokeRoundedTick02,
                                                    color: colors.primary,
                                                    size: 22,
                                                    strokeWidth: 2.4,
                                                  )
                                                : null,
                                            onTap: () => _chooseSecret(
                                              const LockScreenPin(),
                                            ),
                                          ),
                                          MenuComponent(
                                            title: context.strings.password,
                                            trailing:
                                                _lockScreenSettings
                                                        .lockMethod ==
                                                    LockMethod.password
                                                ? HugeIcon(
                                                    icon: HugeIcons
                                                        .strokeRoundedTick02,
                                                    color: colors.primary,
                                                    size: 22,
                                                    strokeWidth: 2.4,
                                                  )
                                                : null,
                                            onTap: () => _chooseSecret(
                                              const LockScreenPassword(),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 24),
                                      PlatformDetector.isMobile()
                                          ? MenuComponent(
                                              title: context.strings.autoLock,
                                              subtitle: _formatTime(
                                                Duration(
                                                  milliseconds:
                                                      _lockScreenSettings
                                                          .getAutoLockTime(),
                                                ),
                                              ),
                                              trailing: HugeIcon(
                                                icon: HugeIcons
                                                    .strokeRoundedArrowRight01,
                                                color: context
                                                    .componentColors
                                                    .textLighter
                                                    .withValues(alpha: .8),
                                                size: IconSizes.small,
                                                strokeWidth: 2,
                                              ),
                                              onTap: () => _onAutoLock(),
                                            )
                                          : const SizedBox.shrink(),
                                      PlatformDetector.isMobile()
                                          ? Padding(
                                              padding: const EdgeInsets.only(
                                                top: 10,
                                                left: 16,
                                                right: 12,
                                              ),
                                              child: Text(
                                                context
                                                    .strings
                                                    .autoLockFeatureDescription,
                                                style: descriptionStyle,
                                                textAlign: TextAlign.left,
                                              ),
                                            )
                                          : const SizedBox.shrink(),
                                    ],
                                  )
                                : const SizedBox.shrink(),
                          ),
                          PlatformDetector.isMobile()
                              ? Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    SizedBox(height: _showMethods ? 24 : 8),
                                    MenuComponent(
                                      title: context.strings.hideContent,
                                      trailing: ToggleSwitchComponent.async(
                                        value: _lockScreenSettings
                                            .getShouldHideAppContent,
                                        onChanged: () => _onHideContent(),
                                      ),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.only(
                                        top: 10,
                                        left: 16,
                                        right: 12,
                                      ),
                                      child: Text(
                                        Platform.isAndroid
                                            ? context
                                                  .strings
                                                  .hideContentDescriptionAndroid
                                            : context
                                                  .strings
                                                  .hideContentDescriptioniOS,
                                        style: descriptionStyle,
                                        textAlign: TextAlign.left,
                                      ),
                                    ),
                                  ],
                                )
                              : const SizedBox.shrink(),
                        ],
                      ),
                    ),
                  );
                }, childCount: 1),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
