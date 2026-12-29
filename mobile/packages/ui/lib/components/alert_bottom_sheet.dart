import "package:dbui_components/dbui_components.dart";
import "package:dbui_components/hugeicons.dart";
import "package:material_ui/material_ui.dart";

Future<T?> showAlertBottomSheet<T>(
  BuildContext context, {
  required String title,
  required String message,
  List<Widget>? buttons,
  bool isDismissible = true,
  bool showCloseButton = true,
}) {
  return showBottomSheetComponent<T>(
    context: context,
    isDismissible: isDismissible,
    enableDrag: isDismissible,
    builder: (context) => BottomSheetComponent(
      title: title,
      message: message,
      illustration: SymbolComponent(
        icon: HugeIcons.strokeRoundedAlert02,
        color: context.componentColors.caution,
      ),
      actions: buttons ?? const [],
      showCloseButton: showCloseButton,
    ),
  );
}
