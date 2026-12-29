import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:vault_strings/vault_strings.dart';
import 'package:database/vault/ui/connect_flow.dart';
import 'package:database/vault/ui/connect_scaffold.dart';
import 'package:database/vault/ui/drive_setup_page.dart';
import 'package:material_ui/material_ui.dart';

/// Connects Google Drive by a folder that the user picks, without any registration.
class DriveFolderPage extends StatefulWidget {
  const DriveFolderPage({super.key});

  @override
  State<DriveFolderPage> createState() => _DriveFolderPageState();
}

class _DriveFolderPageState extends State<DriveFolderPage> {
  bool _isBusy = false;

  Future<void> _choose() async {
    if (_isBusy) return;
    _isBusy = true;
    try {
      await ConnectFlow.connectFolder(context);
    } finally {
      _isBusy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.strings;
    final colors = context.componentColors;
    return ConnectScaffold(
      icon: HugeIcons.strokeRoundedFolderCloud,
      title: l10n.googleDrive,
      description: l10n.driveFolderIntro,
      buttonText: l10n.driveFolderButton,
      isFormValid: true,
      onPressed: _choose,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          StepList(
            steps: [
              (l10n.driveFolderStep1, null),
              (l10n.driveFolderStep2, null),
              (l10n.driveFolderStep3, null),
            ],
          ),
          Text(
            l10n.driveFolderNewPhone,
            style: TextStyles.body.copyWith(color: colors.textLight),
          ),
          const SizedBox(height: Spacing.lg),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const DriveSetupPage()),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: Spacing.sm),
              child: Text(
                l10n.driveFolderMissing,
                style: TextStyles.body.copyWith(color: colors.primary),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
