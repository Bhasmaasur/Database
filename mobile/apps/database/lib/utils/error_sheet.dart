import "package:dbui_components/dbui_components.dart";
import "package:vault_strings/vault_strings.dart";
import "package:vault_ui/utils/dialog_util.dart";
import "package:vault_utils/email_util.dart" show sendLogs;
import "package:database/utils/bottom_sheet_illustration.dart";
import "package:material_ui/material_ui.dart";

Future<void> showDatabaseErrorSheet(BuildContext context, Object? error) {
  return showErrorBottomSheetComponent<void>(
    context: context,
    title: context.strings.error,
    message: parseErrorForUI(
      context,
      context.strings.itLooksLikeSomethingWentWrongPleaseRetryAfterSome,
      error: error,
    ),
    illustration: DatabaseBottomSheetIllustration.notice(),
    actionLabel: context.strings.exportLogs,
    onActionTap: () => sendLogs(context),
  );
}
