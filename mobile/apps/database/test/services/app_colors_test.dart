import 'package:dbui_components/dbui_components.dart';
import 'package:vault_events/event_bus.dart';
import 'package:vault_events/models/signed_out_event.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:database/services/app_colors.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const green = Color(0xFF17A34A), cream = Color(0xFFFFF3DB);
  final colors = AppColors.instance;

  test('remembers what was picked', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    colors.init(preferences);
    expect(colors.isEmpty, isTrue);
    var changes = 0;
    void count() => changes++;
    colors.addListener(count);

    colors
      ..pick(ColorPart.app, Brightness.light, green)
      ..pick(ColorPart.background, Brightness.light, cream)
      ..pick(ColorPart.background, Brightness.light, cream);
    expect(changes, 2);
    await colors.saved;

    colors.init(preferences);
    // The app colour is for both themes, the background only for the one it was picked in.
    expect(
      colors.choiceFor(Brightness.light),
      const ColorChoice(app: green, background: cream),
    );
    expect(colors.choiceFor(Brightness.dark), const ColorChoice(app: green));

    // Logging out empties the preferences
    await preferences.clear();
    Bus.instance.fire(SignedOutEvent());
    await pumpEventQueue();
    colors.init(preferences);
    expect(colors.pickedFor(ColorPart.app, Brightness.dark), green);

    colors.reset();
    await colors.saved;
    colors.init(preferences);
    expect(colors.isEmpty, isTrue);
    expect(preferences.getKeys().where((key) => key != 'glass'), isEmpty);
    colors.removeListener(count);
  });

  test('remembers the glass', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    colors.init(preferences);
    expect(colors.glass, GlassClarity.clear);
    colors.pickGlass(GlassClarity.tinted);
    await colors.saved;

    // Logging out empties the preferences
    await preferences.clear();
    Bus.instance.fire(SignedOutEvent());
    await pumpEventQueue();
    colors.init(preferences);
    expect(colors.glass, GlassClarity.tinted);
    colors.pickGlass(GlassClarity.clear);
  });

  test('themes', () {
    expect(
      colors.themeFor(Brightness.dark).scaffoldBackgroundColor,
      ColorTokens.forApp(
        ComponentApp.database,
        brightness: Brightness.dark,
      ).backgroundBase,
    );
    colors.pick(ColorPart.background, Brightness.dark, cream);
    final theme = colors.themeFor(Brightness.dark);
    expect(theme.brightness, Brightness.light);
    expect(theme.scaffoldBackgroundColor, cream);
    expect(colors.darkPageTheme.brightness, Brightness.dark);
    colors.reset();
  });
}
