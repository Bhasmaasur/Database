import 'package:dbui_screen_cover/dbui_screen_cover.dart';
import 'package:database/pages/ui/page_style.dart';
import 'package:database/services/configuration.dart';
import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:material_ui/material_ui.dart';
import "package:share_plus/share_plus.dart";
import 'package:vault_configuration/base_configuration.dart';
import 'package:vault_configuration/private_transfer.dart';
import 'package:vault_strings/vault_strings.dart';
import 'package:vault_ui/utils/toast_util.dart';

class RecoveryKeySheet extends StatefulWidget {
  final String recoveryKey;

  const RecoveryKeySheet({super.key, required this.recoveryKey});

  @override
  State<RecoveryKeySheet> createState() => _RecoveryKeySheetState();
}

class _RecoveryKeySheetState extends State<RecoveryKeySheet> with RecoveryWindow<RecoveryKeySheet> {
  late final BaseConfiguration _config;

  @override
  void initState() {
    super.initState();
    _config = Configuration.instance;
  }

  @override
  Widget buildProtected(BuildContext context) {
    final colors = context.componentColors;

    final String recoveryKeyMnemonic = _config.recoveryKeyToMnemonic(
      widget.recoveryKey,
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.strings.recoveryKeyOnForgotPassword,
          style: TextStyles.body.copyWith(color: colors.textLight),
        ),
        const SizedBox(height: 24),
        Container(
          decoration: BoxDecoration(
            color: colors.primary,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 24,
                ),
                child: SelectableText(
                  recoveryKeyMnemonic,
                  style: TextStyles.body.copyWith(
                    color: colors.onPrimary,
                    fontFamily: PageStyle.mono,
                    package: PageStyle.package,
                    height: 1.5,
                  ),
                  textAlign: TextAlign.justify,
                ),
              ),
              Positioned(
                right: 0,
                top: 0,
                child: IconButtonComponent(
                  variant: IconButtonComponentVariant.secondary,
                  tooltip: 'Copy to clipboard',
                  shouldSurfaceExecutionStates: false,
                  icon: HugeIcon(
                    icon: HugeIcons.strokeRoundedCopy01,
                    size: IconSizes.small,
                    color: colors.onPrimary,
                  ),
                  onTap: () => _copyToClipboard(recoveryKeyMnemonic),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(
          '${context.strings.recoveryKeySaveDescription}\n\n'
          'Anyone with these words may recover your vault. Only share with a destination you control.',
          style: TextStyles.body.copyWith(color: colors.textLight),
        ),
        const SizedBox(height: 24),
        ButtonComponent(
          label: 'Share recovery key',
          onTap: () => _shareRecoveryKey(recoveryKeyMnemonic),
        ),
      ],
    );
  }

  Future<void> _copyToClipboard(String recoveryKey) async {
    if (!await copyPrivateText(recoveryKey)) {
      if (mounted) showShortToast(context, 'Clipboard unavailable');
      return;
    }
    if (mounted) {
      showShortToast(context, context.strings.recoveryKeyCopiedToClipboard);
    }
  }

  Future<void> _shareRecoveryKey(String recoveryKey) async {
    try {
      await withRecoveryExport(_config.getTempDirectory(), recoveryKey, (
        path,
      ) async {
        await SharePlus.instance.share(ShareParams(files: [XFile(path)]));
      });
    } catch (e) {
      if (mounted) {
        await showErrorBottomSheetComponent<void>(
          context: context,
          message: 'Could not share the recovery key.',
          title: context.strings.somethingWentWrong,
        );
      }
    }
  }
}

Future<void> showRecoveryKeySheet(
  BuildContext context, {
  required String recoveryKey,
}) {
  return showBottomSheetComponent<void>(
    context: context,
    isDismissible: false,
    enableDrag: false,
    builder: (_) => BottomSheetComponent(
      title: context.strings.recoveryKey,
      showCloseButton: true,
      content: RecoveryKeySheet(recoveryKey: recoveryKey),
    ),
  );
}
