import "package:vault_base/typedefs.dart";
import "package:dbui_components/dbui_components.dart";
import "package:material_ui/material_ui.dart";

Future<dynamic> showTextInputSheet(
  BuildContext context, {
  required String title,
  required String hintText,
  required String submitButtonLabel,
  required FutureVoidCallbackParamStr onSubmit,
  String? Function(String)? validator,
  String? initialValue,
  TextCapitalization textCapitalization = TextCapitalization.words,
  int? maxLength,
  TextInputType? keyboardType,
  bool isPasswordInput = false,
  bool selectInitialValue = false,
}) async {
  var currentText = initialValue ?? '';
  var isSubmitting = false;

  final canSubmit = ValueNotifier<bool>(currentText.trim().isNotEmpty);
  final validationError = ValueNotifier<String?>(null);
  final controller = selectInitialValue
      ? TextEditingController.fromValue(
          TextEditingValue(
            text: currentText,
            selection: TextSelection(
              baseOffset: 0,
              extentOffset: currentText.length,
            ),
          ),
        )
      : null;

  Future<void> submit(BuildContext sheetContext, String value) async {
    final text = isPasswordInput ? value : value.trim();
    if (text.trim().isEmpty || isSubmitting) {
      return;
    }

    validationError.value = validator?.call(text);
    if (validationError.value != null) return;

    isSubmitting = true;

    try {
      await onSubmit(text);
      if (sheetContext.mounted) {
        Navigator.of(sheetContext).pop();
      }
    } catch (e) {
      isSubmitting = false;
      if (sheetContext.mounted) {
        Navigator.of(sheetContext).pop(e);
      }
    }
  }

  return showBottomSheetComponent<dynamic>(
    context: context,
    builder: (sheetContext) => _Keeper(
      onGone: () {
        canSubmit.dispose();
        validationError.dispose();
        controller?.dispose();
      },
      child: BottomSheetComponent(
        title: title,
        isKeyboardAware: true,
        content: ValueListenableBuilder<String?>(
          valueListenable: validationError,
          builder: (_, error, _) => TextInputComponent(
            controller: controller,
            initialValue: controller == null ? initialValue : null,
            hintText: hintText,
            autofocus: true,
            maxLength: maxLength,
            keyboardType: keyboardType,
            textCapitalization: textCapitalization,
            isPasswordInput: isPasswordInput,
            message: error,
            messageType: error == null
                ? TextInputComponentMessageType.helper
                : TextInputComponentMessageType.error,
            onChanged: (value) {
              currentText = value;
              canSubmit.value = value.trim().isNotEmpty;
              validationError.value = null;
            },
            onSubmit: (value) => submit(sheetContext, value),
          ),
        ),
        actions: [
          ValueListenableBuilder<bool>(
            valueListenable: canSubmit,
            builder: (_, enabled, _) => ButtonComponent(
              label: submitButtonLabel,
              onTap: enabled ? () => submit(sheetContext, currentText) : null,
            ),
          ),
        ],
      ),
    ),
  );
}

/// The sheet is still on the screen for a moment after it was closed. What it needs has to stay as
/// long.
class _Keeper extends StatefulWidget {
  const _Keeper({required this.onGone, required this.child});

  final VoidCallback onGone;
  final Widget child;

  @override
  State<_Keeper> createState() => _KeeperState();
}

class _KeeperState extends State<_Keeper> {
  @override
  void dispose() {
    widget.onGone();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
