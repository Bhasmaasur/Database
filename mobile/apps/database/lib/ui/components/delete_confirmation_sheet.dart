import "package:dbui_components/dbui_components.dart";
import "package:vault_strings/vault_strings.dart";
import "package:material_ui/material_ui.dart";

class DeleteConfirmationResult {
  final bool deletesItemsToo;
  final bool permanent;

  DeleteConfirmationResult({
    required this.deletesItemsToo,
    this.permanent = false,
  });
}

Future<DeleteConfirmationResult?> showDeleteConfirmationSheet(
  BuildContext context, {
  required String title,
  required String body,
  required String deleteButtonLabel,
  required Widget illustration,
  bool canDeleteItemsToo = false,
  bool driveChoice = false,
}) {
  return showBottomSheetComponent<DeleteConfirmationResult>(
    context: context,
    builder: (_) => DeleteConfirmationSheet(
      title: title,
      body: body,
      deleteButtonLabel: deleteButtonLabel,
      illustration: illustration,
      canDeleteItemsToo: canDeleteItemsToo,
      driveChoice: driveChoice,
    ),
  );
}

class DeleteConfirmationSheet extends StatefulWidget {
  final String title;
  final String body;
  final String deleteButtonLabel;
  final Widget illustration;
  final bool canDeleteItemsToo;
  final bool driveChoice;

  const DeleteConfirmationSheet({
    super.key,
    required this.title,
    required this.body,
    required this.deleteButtonLabel,
    required this.illustration,
    required this.canDeleteItemsToo,
    this.driveChoice = false,
  });

  @override
  State<DeleteConfirmationSheet> createState() =>
      _DeleteConfirmationSheetState();
}

class _DeleteConfirmationSheetState extends State<DeleteConfirmationSheet> {
  bool _deletesItemsToo = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;

    return BottomSheetComponent(
      illustration: widget.illustration,
      title: widget.driveChoice ? 'Delete files?' : widget.title,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            widget.driveChoice
                ? 'Move to Trash to keep a recoverable copy for 30 days, or permanently delete from Database and your Google Drive backup. Permanent deletion cannot be undone.'
                : widget.body,
            style: TextStyles.body.copyWith(color: colors.textLight),
            textAlign: TextAlign.center,
          ),
          if (widget.canDeleteItemsToo) ...[
            const SizedBox(height: 20),
            Center(
              child: LabeledControlComponent(
                control: CheckboxComponent(
                  selected: _deletesItemsToo,
                  onChanged: (value) {
                    setState(() {
                      _deletesItemsToo = value;
                    });
                  },
                ),
                label: context.strings.deleteFolderItemsToo,
                onTap: () {
                  setState(() {
                    _deletesItemsToo = !_deletesItemsToo;
                  });
                },
              ),
            ),
          ],
        ],
      ),
      actions: [
        ButtonComponent(
          label: widget.driveChoice
              ? 'Delete from both'
              : widget.deleteButtonLabel,
          variant: ButtonComponentVariant.critical,
          onTap: () {
            Navigator.of(context).pop(
              DeleteConfirmationResult(
                deletesItemsToo: _deletesItemsToo,
                permanent: widget.driveChoice,
              ),
            );
          },
        ),
        if (widget.driveChoice)
          ButtonComponent(
            label: 'Move to Trash',
            variant: ButtonComponentVariant.secondary,
            onTap: () => Navigator.of(
              context,
            ).pop(DeleteConfirmationResult(deletesItemsToo: false)),
          ),
      ],
    );
  }
}
