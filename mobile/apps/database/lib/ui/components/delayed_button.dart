import "package:dbui_components/dbui_components.dart";
import "package:material_ui/material_ui.dart";

/// A button for what cannot be undone: it only works after a pause, so that a double tap on the
/// button before it does no harm.
class DelayedButton extends StatefulWidget {
  final String label;
  final VoidCallback onConfirmed;

  const DelayedButton({
    super.key,
    required this.label,
    required this.onConfirmed,
  });

  @override
  State<DelayedButton> createState() => _DelayedButtonState();
}

class _DelayedButtonState extends State<DelayedButton> {
  static const _seconds = 5;
  int _remaining = _seconds;

  @override
  void initState() {
    super.initState();
    _countDown();
  }

  Future<void> _countDown() async {
    while (_remaining > 0) {
      await Future<void>.delayed(const Duration(seconds: 1));
      if (!mounted) return;
      setState(() => _remaining--);
    }
  }

  @override
  Widget build(BuildContext context) => ButtonComponent(
    label: _remaining > 0 ? "${widget.label} ($_remaining)" : widget.label,
    variant: ButtonComponentVariant.critical,
    isDisabled: _remaining > 0,
    onTap: widget.onConfirmed,
    shouldSurfaceExecutionStates: false,
  );
}
