import 'package:dbui_components/dbui_components.dart';
import 'package:database/services/files/phone_files.dart';
import 'package:material_ui/material_ui.dart';

Future<DatabaseProgressDialog> showDatabaseProgressDialog(
  BuildContext context,
  String message, {
  bool isDismissible = false,
}) async {
  final dialog = showLoadingComponent(
    context,
    message,
    isDismissible: isDismissible,
  );
  PhoneFiles.instance.keepAwake(true);
  var isAwake = true;
  await WidgetsBinding.instance.endOfFrame;
  await WidgetsBinding.instance.endOfFrame;
  return DatabaseProgressDialog._(true, dialog.isShowing, dialog.update, () {
    if (isAwake) PhoneFiles.instance.keepAwake(false);
    isAwake = false;
    return dialog.hide();
  });
}

class DatabaseProgressDialog {
  const DatabaseProgressDialog._(
    this.didShow,
    this.isShowing,
    this.update,
    this.hide,
  );

  final bool didShow;
  final bool Function() isShowing;
  final void Function({String? message}) update;
  final Future<void> Function() hide;
}
