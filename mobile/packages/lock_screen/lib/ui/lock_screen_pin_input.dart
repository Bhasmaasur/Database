import "package:dbui_components/dbui_components.dart";
import "package:dbui_components/hugeicons.dart";
import "package:material_ui/material_ui.dart";

class LockScreenPinInput extends StatelessWidget {
  const LockScreenPinInput({
    super.key,
    required this.title,
    required this.length,
    required this.controller,
    required this.useNativeKeyboard,
    this.allowNonNumeric = false,
    required this.forceErrorState,
    required this.onCompleted,
  });

  final String title;
  final int length;
  final TextEditingController controller;
  final bool useNativeKeyboard;
  final bool allowNonNumeric;
  final bool forceErrorState;
  final ValueChanged<String> onCompleted;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const SizedBox(height: 12),
            const SymbolComponent(
              icon: HugeIcons.strokeRoundedSquareLock02,
              size: 72,
            ),
            const SizedBox(height: 18),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyles.display2.copyWith(
                color: context.componentColors.textBase,
              ),
            ),
            const SizedBox(height: 26),
            PinInputComponent(
              length: length,
              controller: controller,
              autofocus: true,
              useNativeKeyboard: useNativeKeyboard,
              allowNonNumeric: allowNonNumeric,
              obscureText: true,
              isError: forceErrorState,
              onCompleted: onCompleted,
            ),
          ],
        ),
      ),
    );
  }
}
