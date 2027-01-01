import "dart:io";

import "package:dbui_components/dbui_components.dart";
import 'package:dbui_screen_cover/dbui_screen_cover.dart';
import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";
import "package:vault_lock_screen/lock_screen_settings.dart";
import "package:vault_lock_screen/ui/custom_pin_keypad.dart";
import "package:vault_lock_screen/ui/lock_screen_pin_input.dart";
import "package:vault_strings/vault_strings.dart";

class LockScreenConfirmPin extends StatefulWidget {
  const LockScreenConfirmPin({super.key, required this.pin});
  final String pin;
  @override
  State<LockScreenConfirmPin> createState() => _LockScreenConfirmPinState();
}

class _LockScreenConfirmPinState extends State<LockScreenConfirmPin>
    with PrivateScreen {
  final _confirmPinController = TextEditingController(text: null);
  bool isConfirmPinValid = false;
  bool isPlatformDesktop = false;
  final LockScreenSettings _lockscreenSetting = LockScreenSettings.instance;

  @override
  void initState() {
    super.initState();
    isPlatformDesktop =
        Platform.isLinux || Platform.isMacOS || Platform.isWindows;
  }

  @override
  void dispose() {
    super.dispose();
    _confirmPinController.dispose();
  }

  Future<void> _confirmPinMatch() async {
    if (widget.pin == _confirmPinController.text) {
      await _lockscreenSetting.setPin(_confirmPinController.text);

      if (mounted) {
        Navigator.of(context).pop(true);
        Navigator.of(context).pop(true);
      }
      return;
    }
    setState(() {
      isConfirmPinValid = true;
    });
    await HapticFeedback.vibrate();
    await Future.delayed(const Duration(milliseconds: 75));
    if (mounted) {
      _confirmPinController.clear();
      setState(() {
        isConfirmPinValid = false;
      });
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
            : CustomPinKeypad(controller: _confirmPinController),
        floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
        body: SingleChildScrollView(
          child: LockScreenPinInput(
            title: context.strings.reEnterPin,
            length: _lockscreenSetting.newPinLength,
            controller: _confirmPinController,
            useNativeKeyboard: isPlatformDesktop,
            forceErrorState: isConfirmPinValid,
            onCompleted: (_) async {
              await _confirmPinMatch();
            },
          ),
        ),
      ),
    );
  }
}
