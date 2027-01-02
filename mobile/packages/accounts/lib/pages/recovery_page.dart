import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_screen_cover/dbui_screen_cover.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_accounts/vault_accounts.dart';
import 'package:vault_base/models/user_facing_error.dart';
import 'package:vault_configuration/base_configuration.dart';
import 'package:vault_strings/vault_strings.dart';
import "package:vault_ui/components/alert_bottom_sheet.dart";
import 'package:vault_ui/components/buttons/dynamic_fab.dart';
import 'package:vault_ui/pages/base_home_page.dart';
import 'package:vault_ui/theme/vault_theme.dart';
import 'package:vault_ui/utils/dialog_util.dart';
import 'package:vault_ui/utils/toast_util.dart';
import "package:vault_utils/email_util.dart";

class RecoveryPage extends StatefulWidget {
  final BaseConfiguration config;
  final BaseHomePage homePage;

  const RecoveryPage(this.config, this.homePage, {super.key});

  @override
  State<RecoveryPage> createState() => _RecoveryPageState();
}

class _RecoveryPageState extends State<RecoveryPage> with RecoveryWindow<RecoveryPage> {
  final _recoveryKey = TextEditingController();

  Future<void> onPressed() async {
    FocusScope.of(context).unfocus();
    final dialog = createProgressDialog(context, "Decrypting...");
    await dialog.show();
    try {
      await UserService.instance.recoverAccount(_recoveryKey.text.trim());
      await dialog.hide();
      if (!mounted) {
        return;
      }
      showToast(context, "Recovery successful!");
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (BuildContext context) {
            return PopScope(
              canPop: false,
              child: PasswordEntryPage(
                widget.config,
                PasswordEntryMode.reset,
                widget.homePage,
              ),
            );
          },
        ),
      );
    } catch (e) {
      await dialog.hide();
      if (mounted) {
        await showAlertBottomSheet(
          context,
          title: e is UserFacingError
              ? context.strings.oops
              : context.strings.incorrectRecoveryKey,
          message: e is UserFacingError
              ? e.message
              : e == const AccountsError.malformedRecoveryKey()
              ? context.strings.invalidRecoveryKey
              : context.strings.theRecoveryKeyYouEnteredIsIncorrect,
        );
      }
    }
  }

  @override
  Widget buildProtected(BuildContext context) {
    final isKeypadOpen = MediaQuery.of(context).viewInsets.bottom > 100;
    final colorScheme = getVaultColorScheme(context);
    final textTheme = getVaultTextTheme(context);

    FloatingActionButtonLocation? fabLocation() {
      return FloatingActionButtonLocation.centerFloat;
    }

    return PageGlow(
      ground: colorScheme.backgroundBase,
      child: Scaffold(
        resizeToAvoidBottomInset: isKeypadOpen,
        backgroundColor: Colors.transparent,
        appBar: const PlainBarComponent(),
        floatingActionButton: DynamicFAB(
          isKeypadOpen: isKeypadOpen,
          isFormValid: _recoveryKey.text.isNotEmpty,
          buttonText: context.strings.recover,
          onPressedFunction: onPressed,
        ),
        floatingActionButtonLocation: fabLocation(),
        floatingActionButtonAnimator: NoScalingAnimation(),
        body: Column(
          children: [
            Expanded(
              child: ListView(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 24),
                        Text(
                          context.strings.recoveryKey,
                          style: TextStyles.mini.copyWith(
                            color: colorScheme.textMuted,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          decoration: InputDecoration(
                            fillColor: colorScheme.backdropBase,
                            filled: true,
                            hintText: context.strings.enterRecoveryKeyHint,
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
                          ),
                          style: textTheme.body.copyWith(
                            color: colorScheme.textBase,
                            fontFeatures: [const FontFeature.tabularFigures()],
                          ),
                          minLines: 4,
                          maxLines: 5,
                          controller: _recoveryKey,
                          autofocus: false,
                          autocorrect: false,
                          keyboardType: TextInputType.multiline,
                          onChanged: (_) {
                            setState(() {});
                          },
                        ),
                        const SizedBox(height: 16),
                        Align(
                          alignment: Alignment.centerRight,
                          child: GestureDetector(
                            behavior: HitTestBehavior.translucent,
                            onTap: () {
                              showAlertBottomSheet(
                                context,
                                title: context.strings.sorry,
                                message:
                                    context.strings.noRecoveryKeyNoDecryption,
                                buttons: [
                                  ButtonComponent(
                                    label: context.strings.exportLogs,
                                    onTap: () async {
                                      await sendLogs(context);
                                    },
                                    shouldSurfaceExecutionStates: false,
                                  ),
                                ],
                              );
                            },
                            child: Text(
                              context.strings.noRecoveryKeyTitle,
                              style: textTheme.body.copyWith(
                                color: colorScheme.primary700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
