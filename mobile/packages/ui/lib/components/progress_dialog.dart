import 'dart:async';

import 'package:dbui_components/dbui_components.dart';
import 'package:material_ui/material_ui.dart';

/// Says that something is being done, from [show] to [hide].
class ProgressDialog {
  ProgressDialog(this._context, this._message, {this.isDismissible = false});

  final BuildContext _context;
  final bool isDismissible;
  String _message;
  LoadingComponentHandle? _dialog;

  bool isShowing() => _dialog?.isShowing() ?? false;

  /// Completes when the dialog can be seen.
  Future<bool> show() async {
    if (isShowing() || !_context.mounted) return false;
    final dialog = _dialog = showLoadingComponent(
      _context,
      _message,
      isDismissible: isDismissible,
    );
    // It starts to appear in the first of these frames.
    for (var frame = 0; frame < 2 && dialog.isShowing(); frame++) {
      await WidgetsBinding.instance.endOfFrame;
    }
    return true;
  }

  void update({required String message}) {
    _message = message;
    _dialog?.update(message: message);
  }

  /// Completes when it is gone, with whether it was there.
  Future<bool> hide() async {
    final wasShowing = isShowing();
    // Callers can navigate safely once the dialog's overlay is gone.
    await _dialog?.hide();
    return wasShowing;
  }
}
