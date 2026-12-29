import "dart:io";

import "package:dbui_components/dbui_components.dart";
import "package:vault_strings/vault_strings.dart";
import "package:database/ui/components/app_logo.dart";
import "package:database/ui/pages/save_page.dart";
import "package:material_ui/material_ui.dart";

/// The home page of someone who has saved nothing yet.
class SaveToDatabaseEmptyStateWidget extends StatelessWidget {
  const SaveToDatabaseEmptyStateWidget({
    super.key,
    required this.onUploadDocument,
    required this.onUploadFiles,
  });

  final Future<bool> Function() onUploadDocument;
  final Future<bool> Function(List<File> files) onUploadFiles;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Spacing.lg, 36, Spacing.lg, 0),
      child: Column(
        children: [
          const AppLogo(size: 84),
          const SizedBox(height: Spacing.xl),
          Text(
            context.strings.saveToDatabase,
            textAlign: TextAlign.center,
            style: TextStyles.display2.copyWith(color: colors.textBase),
          ),
          const SizedBox(height: 4),
          Text(
            context.strings.informationDescription,
            textAlign: TextAlign.center,
            style: TextStyles.body.copyWith(color: colors.textLight),
          ),
          const SizedBox(height: 30),
          MenuGroupComponent(
            items: [
              for (final option in saveOptions(context))
                option.row(
                  onTap: () => handleSaveOption(
                    context,
                    option.type,
                    onUploadDocument: onUploadDocument,
                    onUploadFiles: onUploadFiles,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
