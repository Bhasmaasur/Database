import 'package:dbui_components/dbui_components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _app = ComponentApp.database;

void main() {
  test('nothing picked is the original', () {
    for (final brightness in Brightness.values) {
      final (colors, look) = const ColorChoice().applyTo(_app, brightness);
      final original = ColorTokens.forApp(_app, brightness: brightness);
      expect(look, brightness);
      expect(colors.primary, original.primary);
      expect(colors.textBase, original.textBase);
      expect(colors.backgroundBase, original.backgroundBase);
      expect(colors.fillLight, original.fillLight);
    }
  });

  test('good colours are used as they are', () {
    const app = Color(0xFF17A34A);
    const text = Color(0xFF12336B);
    const background = Color(0xFFFFF3DB);
    final (colors, look) = const ColorChoice(
      app: app,
      text: text,
      background: background,
    ).applyTo(_app, Brightness.light);
    expect(look, Brightness.light);
    expect(colors.primary, app);
    expect(colors.textBase, text);
    expect(colors.backgroundBase, background);
    expect(colors.onPrimary, const Color(0xFFFFFFFF));
  });

  test('the background decides whether the app is dark', () {
    const navy = ColorChoice(background: Color(0xFF0F1B2D));
    final (dark, look) = navy.applyTo(_app, Brightness.light);
    expect(look, Brightness.dark);
    expect(dark.textBase, const Color(0xFFFFFFFF));
    const cream = ColorChoice(background: Color(0xFFFFF3DB));
    expect(cream.applyTo(_app, Brightness.dark).$2, Brightness.light);
  });

  test('what is on a pale app colour is dark', () {
    final (colors, _) = const ColorChoice(
      app: Color(0xFFFFE96B),
    ).applyTo(_app, Brightness.dark);
    expect(colors.primary, const Color(0xFFFFE96B));
    expect(
      ColorChoice.contrast(colors.onPrimary, colors.primary),
      greaterThan(7),
    );
  });

  test('whatever is picked, everything can be seen', () {
    final some = [
      for (var hue = 0.0; hue < 360; hue += 45)
        for (final saturation in [.4, 1.0])
          for (final value in [.15, .55, 1.0])
            HSVColor.fromAHSV(1, hue, saturation, value).toColor(),
      for (final grey in [0, 60, 128, 200, 255])
        Color.fromARGB(255, grey, grey, grey),
    ];
    for (final background in some) {
      for (final other in some) {
        final (colors, _) = ColorChoice(
          app: other,
          text: other,
          background: background,
        ).applyTo(_app, Brightness.light);
        final reason = '$other on $background';
        for (final behind in [colors.backgroundBase, colors.fillLight]) {
          double contrast(Color color) => ColorChoice.contrast(color, behind);
          expect(
            contrast(colors.textBase),
            greaterThanOrEqualTo(3),
            reason: reason,
          );
          expect(contrast(colors.textLight), greaterThan(2.9), reason: reason);
          expect(
            contrast(colors.primary),
            greaterThanOrEqualTo(ColorChoice.visibleApp),
            reason: reason,
          );
          expect(contrast(colors.warning), greaterThan(1.7), reason: reason);
        }
        expect(
          ColorChoice.contrast(colors.onPrimary, colors.primary),
          greaterThan(2),
          reason: reason,
        );
      }
    }
  });
}
