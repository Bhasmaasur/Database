import 'package:database/ui/components/database_progress_dialog.dart';
import 'package:database/vault/ui/connect_flow.dart';
import 'package:database/vault/ui/connect_scaffold.dart';
import 'package:database/vault/ui/telegram_connect_page.dart';
import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:dbui_screen_cover/dbui_screen_cover.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_strings/vault_strings.dart';

/// Asks for the password of Telegram's two-step verification, which this app never stores.
class TelegramPasswordPage extends StatefulWidget {
  final TelegramSignInSession session;
  final String? hint;

  const TelegramPasswordPage({super.key, required this.session, this.hint});

  @override
  State<TelegramPasswordPage> createState() => _TelegramPasswordPageState();
}

class _TelegramPasswordPageState extends State<TelegramPasswordPage>
    with PrivateScreen {
  final _logger = Logger('TelegramPasswordPage');
  final _password = TextEditingController();
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    _password.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_password.text.isEmpty || _isBusy) return;
    _isBusy = true;
    FocusScope.of(context).unfocus();
    final dialog = await showDatabaseProgressDialog(
      context,
      context.strings.pleaseWait,
    );
    try {
      await widget.session.client.checkPassword(password: _password.text);
      await dialog.hide();
      if (mounted) await widget.session.finish(context);
    } catch (e, s) {
      _logger.warning('Could not check the password', e, s);
      await dialog.hide();
      if (mounted) await ConnectFlow.showError(context, e);
    } finally {
      _isBusy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.strings;
    final hint = widget.hint;
    return ConnectScaffold(
      icon: HugeIcons.strokeRoundedSquareLock02,
      title: l10n.telegramPassword,
      buttonText: l10n.logInLabel,
      isFormValid: _password.text.isNotEmpty,
      onPressed: _submit,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ConnectField(
            label: l10n.telegramPassword,
            hint: l10n.enterYourPasswordHint,
            controller: _password,
            isPassword: true,
            autofocus: true,
            keyboardType: TextInputType.visiblePassword,
            textInputAction: TextInputAction.done,
            onSubmitted: _submit,
          ),
          const SizedBox(height: 16),
          Text(
            [
              l10n.telegramPasswordDescription,
              if (hint != null && hint.isNotEmpty)
                l10n.telegramPasswordHint(hint: hint),
            ].join('\n\n'),
            style: TextStyles.mini.copyWith(
              color: context.componentColors.textLight,
            ),
          ),
        ],
      ),
    );
  }
}
