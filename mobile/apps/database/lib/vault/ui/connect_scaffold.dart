import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:material_ui/material_ui.dart';

/// A page of signing in: a sign, what it is about, and one button at the bottom.
class ConnectScaffold extends StatelessWidget {
  final List<List<dynamic>> icon;
  final String title;
  final String? description;
  final Widget body;
  final String buttonText;
  final bool isFormValid;
  final VoidCallback onPressed;

  const ConnectScaffold({
    super.key,
    required this.icon,
    required this.title,
    this.description,
    required this.body,
    required this.buttonText,
    required this.isFormValid,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return PageGlow(
      ground: colors.backgroundBase,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: const PlainBarComponent(),
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                  children: [
                    Center(child: SymbolComponent(icon: icon, size: 72)),
                    const SizedBox(height: 18),
                    Semantics(
                      header: true,
                      child: Text(
                        title,
                        textAlign: TextAlign.center,
                        style: TextStyles.display2.copyWith(
                          color: colors.textBase,
                        ),
                      ),
                    ),
                    if (description case final description?) ...[
                      const SizedBox(height: 8),
                      Text(
                        description,
                        textAlign: TextAlign.center,
                        style: TextStyles.body.copyWith(
                          color: colors.textLight,
                        ),
                      ),
                    ],
                    const SizedBox(height: 28),
                    body,
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: ButtonComponent(
                  label: buttonText,
                  onTap: isFormValid ? onPressed : null,
                  shouldSurfaceExecutionStates: false,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ConnectField extends StatelessWidget {
  final String label;
  final String hint;
  final TextEditingController controller;
  final bool isValid;
  final bool isPassword;
  final bool autofocus;
  final TextInputType? keyboardType;
  final TextInputAction textInputAction;
  final Iterable<String>? autofillHints;
  final VoidCallback? onSubmitted;

  const ConnectField({
    super.key,
    required this.label,
    required this.hint,
    required this.controller,
    this.isValid = false,
    this.isPassword = false,
    this.autofocus = false,
    this.keyboardType,
    this.textInputAction = TextInputAction.next,
    this.autofillHints,
    this.onSubmitted,
  });

  @override
  Widget build(BuildContext context) => TextInputComponent(
    label: label,
    hintText: hint,
    controller: controller,
    isPasswordInput: isPassword,
    autofocus: autofocus,
    autocorrect: false,
    enableSuggestions: false,
    keyboardType: keyboardType,
    textInputAction: textInputAction,
    autofillHints: autofillHints,
    onSubmit: onSubmitted == null ? null : (_) => onSubmitted!(),
    suffix: isValid
        ? HugeIcon(
            icon: HugeIcons.strokeRoundedCheckmarkCircle02,
            color: context.componentColors.green,
            size: 22,
            strokeWidth: 2,
          )
        : null,
  );
}
