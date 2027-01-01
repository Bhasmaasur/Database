import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_screen_cover/dbui_screen_cover.dart';
import 'package:flutter/services.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:password_strength/password_strength.dart';
import 'package:styled_text/styled_text.dart';
import 'package:vault_accounts/vault_accounts.dart';
import 'package:vault_configuration/base_configuration.dart';
import 'package:vault_pure_utils/vault_pure_utils.dart';
import 'package:vault_strings/vault_strings.dart';
import "package:vault_ui/components/alert_bottom_sheet.dart";
import 'package:vault_ui/components/buttons/dynamic_fab.dart';
import 'package:vault_ui/pages/base_home_page.dart';
import 'package:vault_ui/theme/vault_theme.dart';
import 'package:vault_ui/utils/dialog_util.dart';
import 'package:vault_ui/utils/toast_util.dart';

enum PasswordEntryMode { set, update, reset }

class PasswordEntryPage extends StatefulWidget {
  final BaseConfiguration config;
  final PasswordEntryMode mode;
  final BaseHomePage homePage;

  /// With [PasswordEntryMode.set]: the keys exist already, and get their first password here.
  final Future<void> Function(BuildContext context)? onFirstPassword;

  const PasswordEntryPage(
    this.config,
    this.mode,
    this.homePage, {
    super.key,
    this.onFirstPassword,
  });

  @override
  State<PasswordEntryPage> createState() => _PasswordEntryPageState();
}

class _PasswordEntryPageState extends State<PasswordEntryPage>
    with PrivateScreen {
  static const kMildPasswordStrengthThreshold = 0.4;
  static const kStrongPasswordStrengthThreshold = 0.7;

  final _logger = Logger((_PasswordEntryPageState).toString());
  final _passwordController1 = TextEditingController(),
      _passwordController2 = TextEditingController();
  String? _volatilePassword;
  String _passwordInInputBox = '';
  String _passwordInInputConfirmationBox = '';
  double _passwordStrength = 0.0;
  bool _password1Visible = false;
  bool _password2Visible = false;
  final _password1FocusNode = FocusNode();
  final _password2FocusNode = FocusNode();
  bool _password1InFocus = false;
  bool _password2InFocus = false;

  bool _passwordsMatch = false;
  bool _isPasswordValid = false;

  bool get _hasValidMatchingPasswords =>
      _isPasswordValid &&
      _passwordInInputBox.isNotEmpty &&
      _passwordInInputConfirmationBox.isNotEmpty &&
      _passwordInInputBox == _passwordInInputConfirmationBox;

  @override
  void initState() {
    super.initState();
    if (widget.mode == PasswordEntryMode.set) {
      _volatilePassword = widget.config.getVolatilePassword();
    }
    if (_volatilePassword != null) {
      Future.delayed(
        Duration.zero,
        () => _showRecoveryCodeDialog(
          _volatilePassword!,
          usingVolatilePassword: true,
        ),
      );
    }
    _password1FocusNode.addListener(() {
      setState(() {
        _password1InFocus = _password1FocusNode.hasFocus;
      });
    });
    _password2FocusNode.addListener(() {
      setState(() {
        _password2InFocus = _password2FocusNode.hasFocus;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final isKeypadOpen = MediaQuery.of(context).viewInsets.bottom > 100;

    FloatingActionButtonLocation? fabLocation() {
      return FloatingActionButtonLocation.centerFloat;
    }

    final colorScheme = getVaultColorScheme(context);

    String title = context.strings.setPasswordTitle;
    if (widget.mode == PasswordEntryMode.update) {
      title = context.strings.changePasswordTitle;
    } else if (widget.mode == PasswordEntryMode.reset) {
      title = context.strings.resetPasswordTitle;
    } else if (_volatilePassword != null) {
      title = context.strings.encryptionKeys;
    }
    return PageGlow(
      ground: colorScheme.backgroundBase,
      child: Scaffold(
        resizeToAvoidBottomInset: isKeypadOpen,
        backgroundColor: Colors.transparent,
        appBar: widget.mode != PasswordEntryMode.reset
            ? const PlainBarComponent()
            : null,
        body: _getBody(title),
        floatingActionButton: DynamicFAB(
          isKeypadOpen: isKeypadOpen,
          isFormValid: _passwordsMatch && _isPasswordValid,
          buttonText: title,
          onPressedFunction: () {
            if (widget.mode == PasswordEntryMode.set &&
                widget.onFirstPassword == null) {
              _showRecoveryCodeDialog(_passwordController1.text);
            } else {
              _updatePassword();
            }
            FocusScope.of(context).unfocus();
          },
        ),
        floatingActionButtonLocation: fabLocation(),
        floatingActionButtonAnimator: NoScalingAnimation(),
      ),
    );
  }

  Widget _getBody(String title) {
    final email = widget.config.getEmail();
    final colorScheme = getVaultColorScheme(context);
    final textTheme = getVaultTextTheme(context);

    var passwordStrengthText = context.strings.weakStrength;
    var passwordStrengthColor = const Color(0xFFF5392F);
    if (_passwordStrength > kStrongPasswordStrengthThreshold) {
      passwordStrengthText = context.strings.strongStrength;
      passwordStrengthColor = const Color(0xFF289848);
    } else if (_passwordStrength > kMildPasswordStrengthThreshold) {
      passwordStrengthText = context.strings.moderateStrength;
      passwordStrengthColor = const Color(0xFFD97706);
    }

    if (_volatilePassword != null) {
      return Container();
    }
    return Column(
      children: [
        Expanded(
          child: AutofillGroup(
            child: FocusTraversalGroup(
              policy: OrderedTraversalPolicy(),
              child: ListView(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 4),
                        Text(
                          title,
                          style: TextStyles.display1.copyWith(
                            color: colorScheme.textBase,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          widget.mode == PasswordEntryMode.set
                              ? context.strings.enterPasswordToEncrypt
                              : context.strings.enterNewPasswordToEncrypt,
                          textAlign: TextAlign.start,
                          style: TextStyles.body.copyWith(
                            color: colorScheme.textMuted,
                          ),
                        ),
                        const SizedBox(height: 8),
                        StyledText(
                          text: context.strings.passwordWarning,
                          style: TextStyles.body.copyWith(
                            color: colorScheme.textMuted,
                          ),
                          tags: {
                            'underline': StyledTextTag(
                              style: TextStyles.bodyBold.copyWith(
                                color: colorScheme.textBase,
                              ),
                            ),
                          },
                        ),
                        const SizedBox(height: 24),
                        Text(
                          context.strings.password,
                          style: TextStyles.mini.copyWith(
                            color: colorScheme.textMuted,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Visibility(
                          // Prompts platform password saving.
                          visible: false,
                          child: TextFormField(
                            autofillHints: const [AutofillHints.email],
                            autocorrect: false,
                            keyboardType: TextInputType.emailAddress,
                            initialValue: email,
                            textInputAction: TextInputAction.next,
                          ),
                        ),
                        TextFormField(
                          autofillHints: const [AutofillHints.newPassword],
                          onFieldSubmitted: (_) {
                            do {
                              FocusScope.of(context).nextFocus();
                            } while (FocusScope.of(
                                  context,
                                ).focusedChild!.context ==
                                null);
                          },
                          decoration: InputDecoration(
                            fillColor: colorScheme.backdropBase,
                            filled: true,
                            hintText: context.strings.enterYourPasswordHint,
                            hintStyle: TextStyle(color: colorScheme.textMuted),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 16,
                            ),
                            border: OutlineInputBorder(
                              borderSide: BorderSide.none,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderSide: BorderSide.none,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            suffixIcon: _password1InFocus
                                ? IconButton(
                                    icon: Icon(
                                      _password1Visible
                                          ? Icons.visibility
                                          : Icons.visibility_off,
                                      color: colorScheme.textMuted,
                                      size: 20,
                                    ),
                                    onPressed: () {
                                      setState(() {
                                        _password1Visible = !_password1Visible;
                                      });
                                    },
                                  )
                                : _isPasswordValid
                                ? Icon(
                                    Icons.check,
                                    color: colorScheme.primary700,
                                  )
                                : null,
                          ),
                          style: textTheme.body.copyWith(
                            color: colorScheme.textBase,
                          ),
                          obscureText: !_password1Visible,
                          controller: _passwordController1,
                          autofocus: false,
                          autocorrect: false,
                          keyboardType: TextInputType.visiblePassword,
                          onChanged: (password) {
                            setState(() {
                              _passwordInInputBox = password;
                              _passwordStrength = estimatePasswordStrength(
                                password,
                              );
                              _isPasswordValid =
                                  _passwordStrength >=
                                  kMildPasswordStrengthThreshold;
                              _passwordsMatch = _hasValidMatchingPasswords;
                            });
                          },
                          textInputAction: TextInputAction.next,
                          focusNode: _password1FocusNode,
                        ),
                        Opacity(
                          opacity:
                              (_passwordInInputBox != '') && _password1InFocus
                              ? 1
                              : 0,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Text(
                              context.strings.passwordStrength(
                                passwordStrengthValue: passwordStrengthText,
                              ),
                              style: TextStyles.mini.copyWith(
                                color: passwordStrengthColor,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          context.strings.confirmPassword,
                          style: TextStyles.mini.copyWith(
                            color: colorScheme.textMuted,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          keyboardType: TextInputType.visiblePassword,
                          controller: _passwordController2,
                          obscureText: !_password2Visible,
                          autofillHints: const [AutofillHints.newPassword],
                          onEditingComplete: () =>
                              TextInput.finishAutofillContext(),
                          decoration: InputDecoration(
                            fillColor: colorScheme.backdropBase,
                            filled: true,
                            hintText: context.strings.enterYourPasswordHint,
                            hintStyle: TextStyle(color: colorScheme.textMuted),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 16,
                            ),
                            suffixIcon: _password2InFocus
                                ? IconButton(
                                    icon: Icon(
                                      _password2Visible
                                          ? Icons.visibility
                                          : Icons.visibility_off,
                                      color: colorScheme.textMuted,
                                      size: 20,
                                    ),
                                    onPressed: () {
                                      setState(() {
                                        _password2Visible = !_password2Visible;
                                      });
                                    },
                                  )
                                : _passwordsMatch
                                ? Icon(
                                    Icons.check,
                                    color: colorScheme.primary700,
                                  )
                                : null,
                            border: OutlineInputBorder(
                              borderSide: BorderSide.none,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderSide: BorderSide.none,
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          style: textTheme.body.copyWith(
                            color: colorScheme.textBase,
                          ),
                          focusNode: _password2FocusNode,
                          onChanged: (cnfPassword) {
                            setState(() {
                              _passwordInInputConfirmationBox = cnfPassword;
                              _passwordsMatch = _hasValidMatchingPasswords;
                            });
                          },
                        ),
                        const SizedBox(height: 20),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _updatePassword() async {
    final dialog = mounted
        ? createProgressDialog(
            context,
            context.strings.generatingEncryptionKeys,
          )
        : null;
    await dialog?.show();
    try {
      await UserService.instance.changePassword(_passwordController1.text);
      await dialog?.hide();
      final onFirstPassword = widget.onFirstPassword;
      if (onFirstPassword != null) {
        if (mounted) await onFirstPassword(context);
        return;
      }
      if (mounted) {
        showShortToast(context, context.strings.passwordChangedSuccessfully);
        Navigator.of(context).pop();
        if (widget.mode == PasswordEntryMode.reset) {
          Navigator.of(context).popUntil((route) => route.isFirst);
        }
      }
    } catch (e, s) {
      _logger.severe("Failed to change password", e, s);
      await dialog?.hide();
      if (mounted) {
        // ignore: unawaited_futures
        showGenericErrorDialog(context: context, error: e);
      }
    }
  }

  Future<void> _showRecoveryCodeDialog(
    String password, {
    bool usingVolatilePassword = false,
  }) async {
    final dialog = createProgressDialog(
      context,
      context.strings.generatingEncryptionKeysTitle,
    );
    await dialog.show();
    try {
      if (usingVolatilePassword) {
        _logger.info('Using volatile password');
      }
      final result = await UserService.instance.generateKey(password);
      widget.config.resetVolatilePassword();
      await dialog.hide();
      if (!mounted) {
        return;
      }
      onDone() async {
        final dialog = mounted
            ? createProgressDialog(context, context.strings.pleaseWait)
            : null;
        await dialog?.show();
        try {
          await UserService.instance.setAttributes(result);
          await dialog?.hide();
          widget.config.resetVolatilePassword();
          if (mounted) {
            // ignore: unawaited_futures
            Navigator.of(context).pushAndRemoveUntil(
              MaterialPageRoute(
                builder: (BuildContext context) {
                  return widget.homePage;
                },
              ),
              (route) => false,
            );
          }
        } catch (e, s) {
          _logger.severe("Failed to configure account", e, s);
          await dialog?.hide();
          if (mounted) {
            // ignore: unawaited_futures
            showGenericErrorDialog(context: context, error: e);
          }
        }
      }

      // ignore: unawaited_futures
      routeToPage(
        context,
        RecoveryKeyPage(
          widget.config,
          result.recoveryKey,
          context.strings.continueLabel,
          showAppBar: false,
          isDismissible: false,
          onDone: onDone,
        ),
      );
    } catch (e) {
      _logger.severe(e);
      await dialog.hide();
      if (!mounted) {
        return;
      }
      if (e == const AccountsError.keyDerivation()) {
        // ignore: unawaited_futures
        showAlertBottomSheet(
          context,
          title: context.strings.insecureDevice,
          message: context
              .strings
              .sorryWeCouldNotGenerateSecureKeysOnThisDevicennplease,
        );
      } else {
        // ignore: unawaited_futures
        showGenericErrorDialog(context: context, error: e);
      }
    }
  }
}
