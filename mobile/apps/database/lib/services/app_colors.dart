import 'dart:async';

import 'package:dbui_components/dbui_components.dart';
import 'package:vault_events/event_bus.dart';
import 'package:vault_events/models/signed_out_event.dart';
import 'package:vault_ui/theme/colors.dart' show VaultColorScheme;
import 'package:vault_ui/theme/theme_config.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum ColorPart { app, text, background }

/// The colours and the glass that the user picked for the app. They are kept on this phone.
///
/// The app colour is the same everywhere. Text and background belong to the light or the dark
/// theme, as what is good for one of them cannot be read in the other.
class AppColors extends ChangeNotifier {
  AppColors._();

  static final instance = AppColors._();

  SharedPreferences? _preferences;
  final _picked = <String, Color>{};

  void init(SharedPreferences preferences) {
    if (_preferences == null) {
      // Logging out empties the preferences, but this is about the phone, not the account.
      Bus.instance.on<SignedOutEvent>().listen((_) => _save());
    }
    _preferences = preferences;
    _picked.clear();
    for (final key in _keys) {
      final value = preferences.getInt(key);
      if (value != null) _picked[key] = Color(value);
    }
    LiquidGlass.clarity.value =
        GlassClarity.values.asNameMap()[preferences.getString(_glassKey)] ??
        GlassClarity.clear;
    notifyListeners();
  }

  static String _key(ColorPart part, Brightness theme) => switch (part) {
    ColorPart.app => 'colors.app',
    _ => 'colors.${theme.name}.${part.name}',
  };

  static final _keys = {
    for (final part in ColorPart.values)
      for (final theme in Brightness.values) _key(part, theme),
  };

  /// What the user picked, or null for the original.
  Color? pickedFor(ColorPart part, Brightness theme) =>
      _picked[_key(part, theme)];

  ColorChoice choiceFor(Brightness theme) => ColorChoice(
    app: pickedFor(ColorPart.app, theme),
    text: pickedFor(ColorPart.text, theme),
    background: pickedFor(ColorPart.background, theme),
  );

  static const _glassKey = 'glass';

  GlassClarity get glass => LiquidGlass.clarity.value;

  void pickGlass(GlassClarity clarity) {
    if (clarity == glass) return;
    LiquidGlass.clarity.value = clarity;
    unawaited(_save());
    notifyListeners();
  }

  bool get isEmpty => _picked.isEmpty;

  void pick(ColorPart part, Brightness theme, Color? color) {
    final key = _key(part, theme);
    if (_picked[key] == color) return;
    if (color == null) {
      _picked.remove(key);
    } else {
      _picked[key] = color;
    }
    unawaited(_save());
    notifyListeners();
  }

  void reset() {
    if (isEmpty) return;
    _picked.clear();
    unawaited(_save());
    notifyListeners();
  }

  Future<void> _save() async {
    final preferences = _preferences;
    if (preferences == null) return;
    for (final key in _keys) {
      final color = _picked[key];
      if (color == null) {
        await preferences.remove(key);
      } else {
        await preferences.setInt(key, color.toARGB32());
      }
    }
    await preferences.setString(_glassKey, glass.name);
  }

  ThemeData themeFor(Brightness brightness) =>
      _theme(choiceFor(brightness), brightness);

  /// For pages that are black whatever the theme is.
  ThemeData get darkPageTheme => _theme(
    ColorChoice(app: pickedFor(ColorPart.app, Brightness.dark)),
    Brightness.dark,
  );

  static ThemeData _theme(ColorChoice choice, Brightness brightness) {
    final theme = ComponentTheme.themeWithChoice(
      ComponentApp.database,
      choice,
      brightness: brightness,
    );
    // Some pages take their colours from the older palette.
    return theme.copyWith(
      extensions: [
        ...theme.extensions.values,
        VaultColorScheme.fromTokens(
          VaultApp.database,
          theme.extension<ComponentColorTokens>()!.colors,
          brightness: theme.brightness,
        ),
      ],
    );
  }

  @visibleForTesting
  Future<void> get saved => _save();
}
