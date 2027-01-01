import 'package:database/src/rust/api/telegram_api.dart';
import 'package:database/ui/components/database_progress_dialog.dart';
import 'package:database/vault/stores/telegram_store.dart';
import 'package:database/vault/ui/connect_flow.dart';
import 'package:database/vault/ui/connect_scaffold.dart';
import 'package:database/vault/ui/telegram_code_page.dart';
import 'package:database/vault/vault.dart';
import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:dbui_screen_cover/dbui_screen_cover.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:styled_text/styled_text.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:vault_strings/vault_strings.dart';

/// A Telegram sign-in that is under way.
class TelegramSignInSession {
  final TelegramClient client;
  final int apiID;
  final String apiHash;
  final String phone;

  const TelegramSignInSession({
    required this.client,
    required this.apiID,
    required this.apiHash,
    required this.phone,
  });

  /// Turns the finished sign-in into the app's cloud account.
  Future<void> finish(BuildContext context) async {
    final account = await client.account();
    final session = client.exportSession();
    final connection = TelegramStore.connectionFor(
      account,
      apiID: apiID,
      apiHash: apiHash,
      session: session,
    );
    // Reopened from what is saved, so that a restart is sure to work too.
    final store = await TelegramStore.reopen(
      connection,
      Vault.instance.saveCredentials,
    );
    if (!context.mounted) return;
    await ConnectFlow.finish(context, connection, store);
  }
}

/// Asks for the API ID and hash that the user gets from Telegram, and for their phone number.
class TelegramConnectPage extends StatefulWidget {
  const TelegramConnectPage({super.key});

  @override
  State<TelegramConnectPage> createState() => _TelegramConnectPageState();
}

class _TelegramConnectPageState extends State<TelegramConnectPage>
    with PrivateScreen {
  final _logger = Logger('TelegramConnectPage');
  final _apiID = TextEditingController();
  final _apiHash = TextEditingController();
  final _phone = TextEditingController();
  bool _isBusy = false;

  static final _hashPattern = RegExp(r'^[0-9a-fA-F]{32}$');
  static final _phonePattern = RegExp(r'^\+[0-9]{7,15}$');

  int? get _parsedID {
    final id = int.tryParse(_apiID.text.trim());
    return id != null && id > 0 && id <= 0x7fffffff ? id : null;
  }

  String get _parsedHash => _apiHash.text.trim();

  String get _parsedPhone {
    final phone = _phone.text.replaceAll(RegExp(r'[\s()\-.]'), '');
    return phone.startsWith('00') ? '+${phone.substring(2)}' : phone;
  }

  bool get _isHashValid => _hashPattern.hasMatch(_parsedHash);

  bool get _isPhoneValid => _phonePattern.hasMatch(_parsedPhone);

  bool get _isValid => _parsedID != null && _isHashValid && _isPhoneValid;

  @override
  void initState() {
    super.initState();
    final saved = Vault.instance.connection?.credentials;
    if (saved != null && saved['apiID'] != null) {
      _apiID.text = '${saved['apiID']}';
      _apiHash.text = saved['apiHash'] as String;
      _phone.text = Vault.instance.connection!.label;
    }
    for (final controller in [_apiID, _apiHash, _phone]) {
      controller.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    _apiID.dispose();
    _apiHash.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_isValid || _isBusy) return;
    _isBusy = true;
    FocusScope.of(context).unfocus();
    final dialog = await showDatabaseProgressDialog(
      context,
      context.strings.pleaseWait,
    );
    TelegramClient? client;
    try {
      client = await TelegramStore.openClient(
        apiID: _parsedID!,
        apiHash: _parsedHash,
      );
      final sent = await client.sendCode(phone: _parsedPhone);
      await dialog.hide();
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => TelegramCodePage(
            session: TelegramSignInSession(
              client: client!,
              apiID: _parsedID!,
              apiHash: _parsedHash,
              phone: _parsedPhone,
            ),
            sent: sent,
          ),
        ),
      );
    } catch (e, s) {
      _logger.warning('Could not ask for a login code', e, s);
      await dialog.hide();
      if (mounted) await ConnectFlow.showError(context, e);
    } finally {
      client?.dispose();
      _isBusy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.strings;
    final colors = context.componentColors;
    return ConnectScaffold(
      icon: HugeIcons.strokeRoundedSent,
      title: l10n.connectTelegram,
      buttonText: l10n.logInLabel,
      isFormValid: _isValid,
      onPressed: _submit,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ConnectField(
            label: l10n.telegramApiId,
            hint: l10n.telegramApiIdHint,
            controller: _apiID,
            isValid: _parsedID != null && _apiID.text.trim().length >= 4,
            keyboardType: TextInputType.number,
          ),
          const SizedBox(height: 16),
          ConnectField(
            label: l10n.telegramApiHash,
            hint: l10n.telegramApiHashHint,
            controller: _apiHash,
            isValid: _isHashValid,
            keyboardType: TextInputType.visiblePassword,
          ),
          const SizedBox(height: 10),
          StyledText(
            text: l10n.telegramApiHelp,
            style: TextStyles.mini.copyWith(color: colors.textLight),
            tags: {
              'link': StyledTextActionTag(
                (_, _) => launchUrl(
                  Uri.parse('https://my.telegram.org/apps'),
                  mode: LaunchMode.externalApplication,
                ),
                style: TextStyle(color: colors.primary),
              ),
            },
          ),
          const SizedBox(height: 16),
          ConnectField(
            label: l10n.telegramPhone,
            hint: l10n.telegramPhoneHint,
            controller: _phone,
            isValid: _isPhoneValid,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.telephoneNumber],
            onSubmitted: _submit,
          ),
        ],
      ),
    );
  }
}
