import 'package:database/src/rust/api/telegram_api.dart';
import 'package:database/ui/components/database_progress_dialog.dart';
import 'package:database/vault/ui/connect_flow.dart';
import 'package:database/vault/ui/connect_scaffold.dart';
import 'package:database/vault/ui/telegram_connect_page.dart';
import 'package:database/vault/ui/telegram_password_page.dart';
import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:dbui_screen_cover/dbui_screen_cover.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_strings/vault_strings.dart';

/// Asks for the login code that Telegram just sent.
class TelegramCodePage extends StatefulWidget {
  final TelegramSignInSession session;
  final TelegramSentCode sent;

  const TelegramCodePage({
    super.key,
    required this.session,
    required this.sent,
  });

  @override
  State<TelegramCodePage> createState() => _TelegramCodePageState();
}

class _TelegramCodePageState extends State<TelegramCodePage>
    with PrivateScreen {
  final _logger = Logger('TelegramCodePage');
  final _code = TextEditingController();
  late TelegramSentCode _sent = widget.sent;
  bool _isBusy = false;

  int get _length => _sent.length ?? 5;

  bool get _isValid => _code.text.length == _length;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_isBusy) return;
    _isBusy = true;
    FocusScope.of(context).unfocus();
    final dialog = await showDatabaseProgressDialog(
      context,
      context.strings.pleaseWait,
    );
    try {
      await action();
      await dialog.hide();
    } catch (e, s) {
      _logger.warning('Telegram did not accept the request', e, s);
      await dialog.hide();
      _code.clear();
      if (mounted) {
        setState(() {});
        await ConnectFlow.showError(context, e);
      }
    } finally {
      _isBusy = false;
    }
  }

  Future<void> _submit() async {
    if (!_isValid) return;
    TelegramSignIn? result;
    await _run(() async {
      result = await widget.session.client.signIn(
        code: _code.text,
        byEmail: _sent.byEmail != null,
      );
    });
    if (!mounted) return;
    switch (result) {
      case TelegramSignIn_Done():
        await _finish();
      case TelegramSignIn_PasswordNeeded(:final hint):
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) =>
                TelegramPasswordPage(session: widget.session, hint: hint),
          ),
        );
      case null:
        break;
    }
  }

  Future<void> _finish() async {
    try {
      await widget.session.finish(context);
    } catch (e, s) {
      _logger.warning('Could not finish connecting', e, s);
      if (mounted) await ConnectFlow.showError(context, e);
    }
  }

  Future<void> _resend() => _run(() async {
    final sent = await widget.session.client.resendCode();
    if (mounted) setState(() => _sent = sent);
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.strings;
    return ConnectScaffold(
      icon: HugeIcons.strokeRoundedMessageLock01,
      title: _sent.byEmail != null
          ? l10n.telegramCodeSentByEmail(email: _sent.byEmail!)
          : _sent.inApp
          ? l10n.telegramCodeSentInApp
          : l10n.telegramCodeSentBySms(phone: widget.session.phone),
      description: l10n.telegramCodeWarning,
      buttonText: l10n.verify,
      isFormValid: _isValid,
      onPressed: _submit,
      body: Column(
        children: [
          PinInputComponent(
            key: ValueKey(_length),
            length: _length,
            controller: _code,
            autofocus: true,
            autofillHints: const [AutofillHints.oneTimeCode],
            onCompleted: (_) => _submit(),
            onChanged: (_) => setState(() {}),
          ),
          if (_sent.canResend) ...[
            const SizedBox(height: 8),
            ButtonComponent(
              label: l10n.telegramResendCode,
              variant: ButtonComponentVariant.link,
              shouldSurfaceExecutionStates: false,
              onTap: _resend,
            ),
          ],
        ],
      ),
    );
  }
}
