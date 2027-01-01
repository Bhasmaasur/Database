import 'dart:async';

import 'package:database/services/configuration.dart';
import 'package:database/ui/components/app_logo.dart';
import 'package:database/ui/components/system_bars.dart';
import 'package:database/vault/remote_store.dart';
import 'package:database/vault/ui/connect_flow.dart';
import 'package:database/vault/ui/drive_folder_page.dart';
import 'package:database/vault/ui/telegram_connect_page.dart';
import 'package:database/vault/vault.dart';
import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_lock_screen/lock_screen_settings.dart';
import 'package:vault_strings/vault_strings.dart';

/// What the app is for, and how to begin.
class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key});

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  final _privacy = LockScreenSettings.instance;
  bool _entering = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final current = ModalRoute.isCurrentOf(context) == true;
    if (!current) {
      unawaited(_privacy.showWelcomeScreen(publicWelcome: false));
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _entering || ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      if (Vault.instance.connection == null &&
          !Configuration.instance.hasAccountOnDevice) {
        unawaited(_privacy.showWelcomeScreen(publicWelcome: true));
      }
    });
  }

  Future<void> _start(Future<void> Function(BuildContext) open) async {
    if (_entering) return;
    _entering = true;
    try {
      await _privacy.showWelcomeScreen(publicWelcome: false);
      if (mounted) await open(context);
    } finally {
      _entering = false;
    }
  }

  @override
  void dispose() {
    unawaited(_privacy.showWelcomeScreen(publicWelcome: false));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.strings;
    final colors = context.componentColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ground = isDark ? colors.backgroundBase : colors.fillLight;
    return PageAurora(
      ground: ground,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: AnnotatedRegion(
          value: systemBarsOn(context, ground, isDark: isDark),
          child: SafeArea(
            child: CustomScrollView(
              slivers: [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(24, 32, 24, 8),
                        child: Column(
                          children: [
                            const Spacer(flex: 3),
                            const AppLogo(size: 104),
                            const SizedBox(height: 26),
                            Semantics(
                              header: true,
                              child: Text(
                                'Database',
                                style: TextStyles.display1.copyWith(
                                  fontSize: 38,
                                  color: colors.textBase,
                                ),
                              ),
                            ),
                            const Spacer(flex: 2),
                            const SizedBox(height: 24),
                            _Feature(
                              icon: HugeIcons.strokeRoundedFile01,
                              color: colors.primary,
                              text: l10n.featureSaveImportant,
                            ),
                            _Feature(
                              icon: HugeIcons.strokeRoundedSquareLock02,
                              color: colors.green,
                              text: l10n.featureEncryptedOnPhone,
                            ),
                            _Feature(
                              icon: HugeIcons.strokeRoundedCloudUpload,
                              color: colors.purple,
                              text: l10n.featureYourOwnCloud,
                            ),
                            const Spacer(flex: 4),
                            const SizedBox(height: 16),
                            ButtonComponent(
                              variant: ButtonComponentVariant.neutral,
                              label: l10n.connectTelegram,
                              onTap: () => _start(_connectTelegram),
                              shouldSurfaceExecutionStates: false,
                            ),
                            const SizedBox(height: 12),
                            ButtonComponent(
                              variant: ButtonComponentVariant.neutral,
                              label: l10n.useGoogleDriveInstead,
                              onTap: () => _start(_connectDrive),
                              shouldSurfaceExecutionStates: false,
                            ),
                            const SizedBox(height: 4),
                            ButtonComponent(
                              variant: ButtonComponentVariant.link,
                              label: l10n.useWithoutAccount,
                              onTap: () => _start(ConnectFlow.usePhoneOnly),
                              shouldSurfaceExecutionStates: false,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// An account that is connected but has no password yet is not asked for again.
  bool _isConnected(StoreKind kind) => Vault.instance.connection?.kind == kind;

  Future<void> _connectTelegram(BuildContext context) async {
    if (_isConnected(StoreKind.telegram)) return ConnectFlow.resume(context);
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const TelegramConnectPage()),
    );
  }

  Future<void> _connectDrive(BuildContext context) async {
    if (_isConnected(StoreKind.googleDrive)) return ConnectFlow.resume(context);
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const DriveFolderPage()));
  }
}

class _Feature extends StatelessWidget {
  const _Feature({required this.icon, required this.color, required this.text});

  final List<List<dynamic>> icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 8),
    child: Row(
      children: [
        HugeIcon(icon: icon, color: color, size: 34, strokeWidth: 1.8),
        const SizedBox(width: 18),
        Expanded(
          child: Text(
            text,
            style: TextStyles.body.copyWith(
              color: context.componentColors.textBase,
            ),
          ),
        ),
      ],
    ),
  );
}
