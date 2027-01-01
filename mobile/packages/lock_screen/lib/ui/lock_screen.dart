import 'dart:async';
import 'dart:io';

import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:dbui_screen_cover/dbui_screen_cover.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_accounts/vault_accounts.dart';
import 'package:vault_lock_screen/auth_util.dart';
import 'package:vault_lock_screen/lock_screen_host.dart';
import 'package:vault_lock_screen/lock_screen_settings.dart';
import 'package:vault_lock_screen/ui/app_lock.dart';
import 'package:vault_lock_screen/ui/local_authentication_unavailable_dialog.dart';
import 'package:vault_strings/vault_strings.dart';
import 'package:vault_ui/utils/dialog_util.dart';
import 'package:vault_ui/utils/toast_util.dart';

class LockScreen extends StatefulWidget {
  final LockScreenHost config;

  final String Function(BuildContext context)? authReasonBuilder;

  final Future<void> Function(BuildContext context)? onLogout;

  /// Nothing is asked before this, as something else may still cover the screen.
  final Future<void>? visible;

  const LockScreen(
    this.config, {
    this.visible,
    this.authReasonBuilder,
    this.onLogout,
    super.key,
  });

  @override
  State<LockScreen> createState() => _LockScreenState();
}

enum _ResumePrompt { none, pending, suppressed }

class _LockScreenState extends State<LockScreen>
    with WidgetsBindingObserver, PrivateScreen {
  final _logger = Logger("LockScreen");
  final _settings = LockScreenSettings.instance;
  bool _prompting = false;
  _ResumePrompt _resumePrompt = _ResumePrompt.none;
  Timer? _cooldownTimer;
  int remainingTimeInSeconds = 0;
  int _cooldownMs = 0;
  bool get isTimerRunning => remainingTimeInSeconds > 0;

  @override
  void initState() {
    _logger.info("initiatingState");
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((timeStamp) {
      final Map<String, dynamic>? args =
          ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
      final bool isManualPresentation = args?['manual'] as bool? ?? false;
      if (!isManualPresentation) {
        _showLockScreen();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final colorTheme = context.componentColors;
    return Scaffold(
      backgroundColor: colorTheme.backgroundBase,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(54),
        child: SafeArea(
          bottom: false,
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: widget.config.isLoggedIn()
                  ? RoundButtonComponent(
                      tooltip: context.strings.logout,
                      icon: const HugeIcon(
                        icon: HugeIcons.strokeRoundedLogout05,
                        strokeWidth: 2,
                      ),
                      onTap: () => _onLogoutTapped(context),
                    )
                  : null,
            ),
          ),
        ),
      ),
      body: GestureDetector(
        onTap: _showLockScreen,
        child: Center(
          child: Column(
            children: [
              const Spacer(),
              SizedBox.square(
                dimension: 112,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    const SymbolComponent(
                      icon: HugeIcons.strokeRoundedSquareLock02,
                      size: 96,
                    ),
                    if (isTimerRunning)
                      SizedBox.square(
                        dimension: 110,
                        child: TweenAnimationBuilder<double>(
                          tween: Tween<double>(
                            begin: 0,
                            end: _getFractionOfTimeElapsed(),
                          ),
                          duration: const Duration(seconds: 1),
                          builder: (context, value, _) =>
                              CircularProgressIndicator(
                                backgroundColor: colorTheme.strokeFaint,
                                value: value,
                                color: colorTheme.primary,
                                strokeWidth: 3,
                              ),
                        ),
                      ),
                  ],
                ),
              ),
              const Spacer(),
              isTimerRunning
                  ? Stack(
                      alignment: Alignment.center,
                      children: [
                        Text(
                              context.strings.tooManyIncorrectAttempts,
                              style: TextStyles.body,
                            )
                            .animate(delay: const Duration(milliseconds: 2000))
                            .fadeOut(
                              duration: 400.ms,
                              curve: Curves.easeInOutCirc,
                            ),
                        Text(
                              _formatTime(remainingTimeInSeconds),
                              style: TextStyles.body,
                            )
                            .animate(delay: const Duration(milliseconds: 2250))
                            .fadeIn(
                              duration: 400.ms,
                              curve: Curves.easeInOutCirc,
                            ),
                      ],
                    )
                  : GestureDetector(
                      onTap: () => _showLockScreen(),
                      child: Text(
                        context.strings.tapToUnlock,
                        style: TextStyles.large.copyWith(
                          color: colorTheme.primary,
                        ),
                      ),
                    ),
              const Padding(padding: EdgeInsets.only(bottom: 24)),
            ],
          ),
        ),
      ),
    );
  }

  void _onLogoutTapped(BuildContext context) {
    unawaited(
      showBottomSheetComponent(
        context: context,
        builder: (_) => BottomSheetComponent(
          title: context.strings.warning,
          message: _settings.logoutWarning(context),
          illustration: SymbolComponent(
            icon: HugeIcons.strokeRoundedAlert02,
            color: context.componentColors.caution,
          ),
          actions: [
            ButtonComponent(
              label: context.strings.yes,
              variant: ButtonComponentVariant.critical,
              onTap: () async {
                if (widget.onLogout != null) {
                  await widget.onLogout!(context);
                } else {
                  await UserService.instance.logout(context);
                }
                // Restart from a clean process after logout.
                Process.killPid(pid, ProcessSignal.sigkill);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _cooldownTimer?.cancel();
      if (!_prompting && _resumePrompt != _ResumePrompt.suppressed) {
        _resumePrompt = _ResumePrompt.pending;
      }
    } else {
      final prompt = _resumePrompt == _ResumePrompt.pending;
      _resumePrompt = _ResumePrompt.none;
      if (prompt) unawaited(_showLockScreen());
    }
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  double _getFractionOfTimeElapsed() {
    if (_cooldownMs == 0) return 1;
    return (1 - remainingTimeInSeconds * 1000 / _cooldownMs).clamp(0.0, 1.0);
  }

  String _formatTime(int seconds) {
    final int hours = seconds ~/ 3600;
    final int minutes = (seconds % 3600) ~/ 60;
    final int remainingSeconds = seconds % 60;

    if (hours > 0) {
      return "${hours}h ${minutes}m";
    } else if (minutes > 0) {
      return "${minutes}m ${remainingSeconds}s";
    } else {
      return "${remainingSeconds}s";
    }
  }

  Future<bool> _applyAttemptPolicy({required bool promptWhenResumed}) async {
    _cooldownTimer?.cancel();
    if (_settings.sharesAttempts) {
      await _settings.reloadAttempts();
      if (!mounted) return false;
    }
    final status = _settings.attemptStatus;
    if (status.logout) {
      final appLock = AppLock.of(context)!;
      final lockRoute = ModalRoute.of(context)!;
      final dialog = createProgressDialog(context, context.strings.loggingOut);
      await dialog.show();
      try {
        await widget.config.logout();
      } finally {
        await dialog.hide();
      }
      if (mounted) await appLock.didLogOut(lockRoute);
      return false;
    }
    final remaining = Duration(milliseconds: status.remainingMs);
    final seconds = (remaining.inMilliseconds + 999) ~/ 1000;
    if (remainingTimeInSeconds != seconds || _cooldownMs != status.cooldownMs) {
      setState(() {
        remainingTimeInSeconds = seconds;
        _cooldownMs = status.cooldownMs;
      });
    }
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null && lifecycle != AppLifecycleState.resumed) {
      _resumePrompt = promptWhenResumed || seconds > 0
          ? _ResumePrompt.pending
          : _ResumePrompt.suppressed;
      return false;
    }
    if (seconds == 0) return true;
    _cooldownTimer = Timer(
      seconds == 1 ? remaining : const Duration(seconds: 1),
      _showLockScreen,
    );
    return false;
  }

  Future<void> _showLockScreen() async {
    if (_prompting) return;
    _prompting = true;
    try {
      await widget.visible;
      if (!mounted) return;
      if (!await _applyAttemptPolicy(promptWhenResumed: true) || !mounted) {
        return;
      }
      final result = await requestAuthentication(
        context,
        widget.authReasonBuilder?.call(context) ??
            context.strings.authToViewSecrets,
        macOSReason: context.strings.unlock,
        isOpeningApp: true,
      );
      if (!mounted) return;
      if (result) {
        AppLock.of(context)?.didUnlock();
      } else {
        await _applyAttemptPolicy(promptWhenResumed: false);
      }
    } on WindowsLocalAuthenticationException catch (e, s) {
      _logger.warning("Windows local authentication failed", e, s);
      if (mounted) {
        showToast(context, e.userMessage);
      }
    } on LocalAuthenticationUnavailableException catch (e, s) {
      _logger.warning("System local authentication unavailable", e, s);
      if (mounted) {
        await showLocalAuthenticationUnavailableMessage(context, e);
      }
    } catch (e, s) {
      _logger.severe("Failed to show lock screen", e, s);
    } finally {
      _prompting = false;
    }
  }
}
