import "package:dbui_components/dbui_components.dart";
import "package:dbui_components/hugeicons.dart";
import "package:material_ui/material_ui.dart";

/// The sign at the top of a question or a message.
enum DatabaseBottomSheetIllustration {
  /// Something to think about, or that went wrong.
  notice(HugeIcons.strokeRoundedAlert02),

  /// Something that cannot be undone.
  danger(HugeIcons.strokeRoundedAlert02),
  delete(HugeIcons.strokeRoundedDelete02);

  const DatabaseBottomSheetIllustration(this._icon);

  final List<List<dynamic>> _icon;

  Widget call() => Builder(
    builder: (context) {
      final colors = context.componentColors;
      return SymbolComponent(
        icon: _icon,
        color: this == notice ? colors.caution : colors.warning,
      );
    },
  );
}
