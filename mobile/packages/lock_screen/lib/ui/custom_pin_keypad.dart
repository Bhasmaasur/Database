import "dart:math" as math;

import "package:dbui_components/dbui_components.dart";
import "package:dbui_components/hugeicons.dart";
import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";

/// Round keys, like those of a phone.
class CustomPinKeypad extends StatelessWidget {
  final TextEditingController controller;
  const CustomPinKeypad({required this.controller, super.key});

  static const _rows = [
    [("1", ""), ("2", "ABC"), ("3", "DEF")],
    [("4", "GHI"), ("5", "JKL"), ("6", "MNO")],
    [("7", "PQRS"), ("8", "TUV"), ("9", "WXYZ")],
  ];

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final size = math.min(78.0, screen.height * .1);
    final gap = size * .24;
    return GlassGroup(
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.only(bottom: gap),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final row in _rows)
                Padding(
                  padding: EdgeInsets.only(bottom: gap),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    spacing: size * .32,
                    children: [
                      for (final (number, letters) in row)
                        _Key(
                          size: size,
                          number: number,
                          letters: letters,
                          onTap: () => controller.text += number,
                        ),
                    ],
                  ),
                ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: size * .32,
                children: [
                  SizedBox.square(dimension: size),
                  _Key(
                    size: size,
                    number: "0",
                    onTap: () => controller.text += "0",
                  ),
                  _Key(size: size, onTap: _deleteLast),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _deleteLast() {
    final text = controller.text;
    if (text.isNotEmpty) controller.text = text.substring(0, text.length - 1);
  }
}

class _Key extends StatelessWidget {
  const _Key({
    required this.size,
    this.number,
    this.letters = "",
    required this.onTap,
  });

  final double size;

  /// The key that deletes if it is null.
  final String? number;
  final String letters;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final number = this.number;
    final label = _label(context.componentColors);
    return Semantics(
      button: true,
      label: number ?? MaterialLocalizations.of(context).deleteButtonTooltip,
      excludeSemantics: true,
      onTap: onTap,
      child: LiquidPress(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: SizedBox.square(
          dimension: size,
          child: number == null
              ? label
              : GlassSurface(hasShadow: false, child: label),
        ),
      ),
    );
  }

  Widget _label(ColorTokens colors) => MediaQuery.withNoTextScaling(
    child: number == null
        ? Center(
            child: HugeIcon(
              icon: HugeIcons.strokeRoundedArrowLeft02,
              color: colors.textBase,
              size: size * .36,
              strokeWidth: 1.9,
            ),
          )
        : Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                number!,
                style: TextStyles.body.copyWith(
                  fontSize: size * .42,
                  height: 1.1,
                  letterSpacing: 0,
                  color: colors.textBase,
                ),
              ),
              if (letters.isNotEmpty)
                Text(
                  letters,
                  style: TextStyles.tiny.copyWith(
                    fontSize: size * .125,
                    letterSpacing: 1.6,
                    fontWeight: FontWeight.w600,
                    color: colors.textBase,
                  ),
                ),
            ],
          ),
  );
}
