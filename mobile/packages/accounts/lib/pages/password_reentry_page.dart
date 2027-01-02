import 'dart:async';

import 'package:vault_accounts/vault_accounts.dart';
import 'package:vault_base/models/user_facing_error.dart';
import 'package:dbui_components/dbui_components.dart';
import 'package:vault_configuration/base_configuration.dart';
import 'package:vault_strings/vault_strings.dart';
import "package:vault_ui/components/alert_bottom_sheet.dart";
import 'package:vault_ui/components/buttons/dynamic_fab.dart';
import 'package:vault_ui/pages/base_home_page.dart';
import 'package:vault_ui/theme/vault_theme.dart';
import 'package:vault_ui/utils/dialog_util.dart';
import 'package:vault_utils/email_util.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';

class PasswordReentryPage extends StatefulWidget {
  final BaseConfiguration config;
  final BaseHomePage homePage;

  const PasswordReentryPage(this.config, this.homePage, {super.key});

  @override
  State<PasswordReentryPage> createState() => _PasswordReentryPageState();
}

class _PasswordReentryPageState extends State<PasswordReentryPage> {
  final _logger = Logger((_PasswordReentryPageState).toString());
  final _passwordController = TextEditingController();
  String? email;
  bool _passwordVisible = false;

  @override
  void initState() {
    super.initState();
    email = widget.config.getEmail();
    final password = widget.config.getVolatilePassword();
    if (password != null) {
      _passwordController.text = password;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(verifyPassword(password, usingVolatilePassword: true));
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isKeypadOpen = MediaQuery.of(context).viewInsets.bottom > 100;
    final colorScheme = getVaultColorScheme(context);

    FloatingActionButtonLocation? fabLocation() {
      return FloatingActionButtonLocation.centerFloat;
    }

    return PageGlow(
      ground: colorScheme.backgroundBase,
      child: Scaffold(
        resizeToAvoidBottomInset: isKeypadOpen,
        backgroundColor: Colors.transparent,
        appBar: const PlainBarComponent(),
        body: _getBody(),
        floatingActionButton: DynamicFAB(
          key: const ValueKey("verifyPasswordButton"),
          isKeypadOpen: isKeypadOpen,
          isFormValid: _passwordController.text.isNotEmpty,
          buttonText: context.strings.logInLabel,
          onPressedFunction: () async {
            FocusScope.of(context).unfocus();
            await verifyPassword(_passwordController.text);
          },
        ),
        floatingActionButtonLocation: fabLocation(),
        floatingActionButtonAnimator: NoScalingAnimation(),
      ),
    );
  }

  Future<void> verifyPassword(
    String password, {
    bool usingVolatilePassword = false,
  }) async {
    FocusScope.of(context).unfocus();
    final dialog = createProgressDialog(context, context.strings.pleaseWait);
    await dialog.show();
    if (usingVolatilePassword) {
      _logger.info("Using volatile password");
    }
    try {
      await UserService.instance.unlockAccount(
        password,
        widget.config.getKeyAttributes()!,
      );
    } on AccountsError_KeyDerivation catch (e, s) {
      _logger.severe("Password verification failed", e, s);
      await dialog.hide();
      if (!mounted) {
        return;
      }

      final result = await showAlertBottomSheet<bool>(
        context,
        title: context.strings.recreatePasswordTitle,
        message: context.strings.recreatePasswordBody,
        buttons: [
          ButtonComponent(
            label: context.strings.useRecoveryKey,
            onTap: () {
              Navigator.of(context).pop(true);
            },
            shouldSurfaceExecutionStates: false,
          ),
        ],
      );
      if (result == true && mounted) {
        // ignore: unawaited_futures
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (BuildContext context) {
              return RecoveryPage(widget.config, widget.homePage);
            },
          ),
        );
      }
      return;
    } catch (e, s) {
      final incorrectPassword = e == const AccountsError.incorrectPassword();
      if (incorrectPassword) {
        _logger.info("Incorrect password");
      } else {
        _logger.severe("Password verification failed", e, s);
      }
      await dialog.hide();
      if (!mounted) {
        return;
      }

      final result = await showAlertBottomSheet<bool>(
        context,
        title: incorrectPassword
            ? context.strings.incorrectPasswordTitle
            : context.strings.oops,
        message: incorrectPassword
            ? context.strings.pleaseTryAgain
            : e is UserFacingError
            ? e.message
            : context.strings.verificationFailedPleaseTryAgain,
        buttons: [
          ButtonComponent(
            label: context.strings.exportLogs,
            onTap: () {
              Navigator.of(context).pop(true);
            },
            shouldSurfaceExecutionStates: false,
          ),
        ],
      );
      if (result == true && mounted) {
        await sendLogs(context);
      }
      return;
    }
    widget.config.resetVolatilePassword();
    await dialog.hide();
    if (mounted) {
      unawaited(
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(
            builder: (BuildContext context) {
              return widget.homePage;
            },
          ),
          (route) => false,
        ),
      );
    }
  }

  Widget _getBody() {
    final colorScheme = getVaultColorScheme(context);
    final textTheme = getVaultTextTheme(context);

    return Column(
      children: [
        Expanded(
          child: AutofillGroup(
            child: ListView(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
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
                        key: const ValueKey("passwordInputField"),
                        autofillHints: const [AutofillHints.password],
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
                          suffixIcon: IconButton(
                            icon: Icon(
                              _passwordVisible
                                  ? Icons.visibility
                                  : Icons.visibility_off,
                              color: colorScheme.textMuted,
                              size: 20,
                            ),
                            onPressed: () {
                              setState(() {
                                _passwordVisible = !_passwordVisible;
                              });
                            },
                          ),
                        ),
                        style: textTheme.body.copyWith(
                          color: colorScheme.textBase,
                        ),
                        controller: _passwordController,
                        autofocus: true,
                        autocorrect: false,
                        obscureText: !_passwordVisible,
                        keyboardType: TextInputType.visiblePassword,
                        onChanged: (_) {
                          setState(() {});
                        },
                      ),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (BuildContext context) {
                                    return RecoveryPage(
                                      widget.config,
                                      widget.homePage,
                                    );
                                  },
                                ),
                              );
                            },
                            child: Text(
                              "${context.strings.forgotPassword}?",
                              style: textTheme.body.copyWith(
                                color: colorScheme.primary700,
                              ),
                            ),
                          ),
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () async {
                              final dialog = createProgressDialog(
                                context,
                                context.strings.pleaseWait,
                              );
                              await dialog.show();
                              try {
                                await widget.config.logout();
                              } catch (_) {
                                await dialog.hide();
                                if (mounted) {
                                  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                                    const SnackBar(content: Text('Back up changes before signing out.')),
                                  );
                                }
                                return;
                              }
                              UserService.instance.emailValueNotifier.value =
                                  null;
                              await dialog.hide();
                              if (mounted) {
                                Navigator.of(
                                  context,
                                ).popUntil((route) => route.isFirst);
                              }
                            },
                            child: Text(
                              context.strings.useAnotherAccount,
                              style: textTheme.body.copyWith(
                                color: colorScheme.primary700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
