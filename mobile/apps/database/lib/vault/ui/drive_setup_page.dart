import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:vault_strings/vault_strings.dart';
import 'package:vault_ui/utils/toast_util.dart';
import 'package:flutter/services.dart';
import 'package:database/vault/stores/drive_store.dart';
import 'package:database/vault/ui/connect_flow.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// Explains how to register this app with Google, which only its owner can do.
class DriveSetupPage extends StatefulWidget {
  /// False hides the button that tries to connect.
  final bool canConnect;

  /// What Google said when it refused the sign-in just now.
  final String? refusal;

  const DriveSetupPage({super.key, this.canConnect = true, this.refusal});

  @override
  State<DriveSetupPage> createState() => _DriveSetupPageState();
}

class _DriveSetupPageState extends State<DriveSetupPage> {
  static const _console = 'https://console.cloud.google.com';

  final _identity = const DriveAuthorizer().identity();

  @override
  Widget build(BuildContext context) {
    final l10n = context.strings;
    final colors = context.componentColors;
    final refusal = widget.refusal;
    return SettingsPageScaffold(
      title: l10n.setUpGoogleDrive,
      children: [
        if (refusal != null) ...[
          SettingsItem(
            title: l10n.driveSetupRefused,
            subtitle: [
              l10n.driveSetupRefusedDetails,
              if (refusal.isNotEmpty) refusal,
            ].join('\n\n'),
            wrapText: true,
            icon: HugeIcons.strokeRoundedAlert02,
            showChevron: false,
          ),
          const SizedBox(height: Spacing.xl),
        ],
        Text(
          l10n.driveSetupIntro,
          style: TextStyles.body.copyWith(color: colors.textLight),
        ),
        const SizedBox(height: Spacing.xl),
        StepList(
          steps: [
            (l10n.driveSetupStep1, _link('/projectcreate')),
            (l10n.driveSetupStep2, _link('/apis/library/drive.googleapis.com')),
            (l10n.driveSetupStep3, _link('/auth/overview')),
            (l10n.driveSetupStep4, _link('/auth/audience')),
            (
              l10n.driveSetupStep5,
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _link('/auth/clients'),
                  const SizedBox(height: Spacing.md),
                  FutureBuilder(
                    future: _identity,
                    builder: (context, snapshot) => Column(
                      children: [
                        _CopyItem(
                          label: l10n.packageName,
                          value: snapshot.data?.package ?? '',
                        ),
                        const SizedBox(height: Spacing.sm),
                        _CopyItem(
                          label: l10n.certificateFingerprint,
                          value: snapshot.data?.fingerprint ?? '',
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            (l10n.driveSetupStep6, null),
          ],
        ),
        const SizedBox(height: Spacing.sm),
        if (widget.canConnect)
          ButtonComponent(
            label: l10n.connectGoogleDrive,
            onTap: () => ConnectFlow.connectDrive(context),
            shouldSurfaceExecutionStates: false,
          ),
        const SizedBox(height: Spacing.xxl),
      ],
    );
  }

  Widget _link(String path) => Builder(
    builder: (context) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => launchUrl(
        Uri.parse('$_console$path'),
        mode: LaunchMode.externalApplication,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Spacing.sm),
        child: Text(
          context.strings.openThisPage,
          style: TextStyles.body.copyWith(
            color: context.componentColors.primary,
          ),
        ),
      ),
    ),
  );
}

/// Numbered steps, each with something under it if needed.
class StepList extends StatelessWidget {
  final List<(String, Widget?)> steps;

  const StepList({super.key, required this.steps});

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return Column(
      children: [
        for (final (index, (text, extra)) in steps.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: Spacing.lg),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: colors.primary,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '${index + 1}',
                    style: TextStyles.miniBold.copyWith(
                      color: colors.onPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: Spacing.md),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          text,
                          style: TextStyles.body.copyWith(
                            color: colors.textBase,
                          ),
                        ),
                        ?extra,
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _CopyItem extends StatelessWidget {
  final String label;
  final String value;

  const _CopyItem({required this.label, required this.value});

  @override
  Widget build(BuildContext context) => SettingsItem(
    title: label,
    subtitle: value,
    wrapText: true,
    icon: HugeIcons.strokeRoundedCopy01,
    showChevron: false,
    onTap: () async {
      await Clipboard.setData(ClipboardData(text: value));
      if (context.mounted) showShortToast(context, context.strings.copied);
    },
  );
}
