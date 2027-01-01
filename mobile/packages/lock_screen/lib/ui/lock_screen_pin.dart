import "dart:io";

import "package:dbui_components/dbui_components.dart";
import 'package:dbui_screen_cover/dbui_screen_cover.dart';
import "package:flutter/services.dart";
import "package:logging/logging.dart";
import "package:material_ui/material_ui.dart";
import "package:vault_lock_screen/lock_screen_settings.dart";
import "package:vault_lock_screen/ui/custom_pin_keypad.dart";
import "package:vault_lock_screen/ui/lock_screen_confirm_pin.dart";
import "package:vault_lock_screen/ui/lock_screen_pin_input.dart";
import "package:vault_strings/vault_strings.dart";
import 'package:vault_ui/utils/toast_util.dart' show showToast;

class LockScreenPin extends StatefulWidget {
  const LockScreenPin({super.key, this.verify = false});

  final bool verify;
  @override
  State<LockScreenPin> createState() => _LockScreenPinState();
}

class _LockScreenPinState extends State<LockScreenPin> with PrivateScreen {
  final _pinController = TextEditingController(text: null);

  final LockScreenSettings _lockscreenSetting = LockScreenSettings.instance;
  bool isPinValid = false;
  bool _submitting = false;
  bool isPlatformDesktop = false;

  @override
  void initState() {
    super.initState();
    isPlatformDesktop =
        Platform.isLinux || Platform.isMacOS || Platform.isWindows;
  }

  @override
  void dispose() {
    super.dispose();
    _pinController.dispose();
  }

  Future<void> _verifyPin(String inputtedPin) async {
    if (await _lockscreenSetting.verifySecret(inputtedPin)) {
      if (mounted) {
        Navigator.of(context).pop(true);
      }
      return;
    }
    if (mounted) {
      setState(() {
        isPinValid = true;
      });
    }
    await HapticFeedback.vibrate();
    await Future.delayed(const Duration(milliseconds: 75));
    if (mounted) {
      _pinController.clear();
      setState(() {
        isPinValid = false;
      });
    }

    if (!_lockscreenSetting.canAttempt && mounted) {
      Navigator.of(context).pop(false);
    }
  }

  Future<void> _confirmPin(String inputtedPin) async {
    if (widget.verify) {
      if (_submitting) return;
      _submitting = true;
      try {
        await _verifyPin(inputtedPin);
      } catch (error, stack) {
        Logger("AppLock").warning("Could not verify the PIN", error, stack);
        if (mounted) {
          _pinController.clear();
          showToast(context, context.strings.somethingWentWrong);
        }
      } finally {
        _submitting = false;
      }
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (BuildContext context) =>
            LockScreenConfirmPin(pin: inputtedPin),
      ),
    );
    if (mounted) {
      _pinController.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorTheme = context.componentColors;
    return PageAurora(
      ground: colorTheme.backgroundBase,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: PlainBarComponent(
          onBack: () => Navigator.of(context).pop(false),
        ),
        floatingActionButton: isPlatformDesktop
            ? null
            : CustomPinKeypad(controller: _pinController),
        floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
        body: SingleChildScrollView(
          child: LockScreenPinInput(
            title: widget.verify
                ? context.strings.enterAppLockPin
                : context.strings.setNewPin,
            length: widget.verify
                ? _lockscreenSetting.pinLength
                : _lockscreenSetting.newPinLength,
            controller: _pinController,
            useNativeKeyboard: isPlatformDesktop,
            allowNonNumeric: isPlatformDesktop && widget.verify,
            forceErrorState: isPinValid,
            onCompleted: (_) async {
              await _confirmPin(_pinController.text);
            },
          ),
        ),
      ),
    );
  }
}
