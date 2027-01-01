import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoPageTransitionsBuilder;
import 'package:dbui_components/theme/color_choice.dart';
import 'package:dbui_components/theme/colors.dart';
import 'package:dbui_components/theme/text_styles.dart';
import 'package:material_ui/material_ui.dart';

// Retain the interactive edge gesture without running a half-second slide
// behind the keyboard on every form.
class _AndroidSlide extends CupertinoPageTransitionsBuilder {
  const _AndroidSlide();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 210);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 170);
}

class ComponentTheme {
  const ComponentTheme._();

  static ComponentApp _currentApp = ComponentApp.photos;

  static void configure({required ComponentApp app}) {
    _currentApp = app;
  }

  static ColorTokens colorsOf(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<ComponentColorTokens>()?.colors ??
        colorsForApp(_currentApp, brightness: theme.brightness);
  }

  static ColorTokens colorsForApp(
    ComponentApp app, {
    Brightness brightness = Brightness.light,
  }) {
    return ColorTokens.forApp(app, brightness: brightness);
  }

  static ThemeData lightTheme({ComponentApp app = ComponentApp.photos}) {
    return _theme(colorsForApp(app), Brightness.light);
  }

  static ThemeData darkTheme({ComponentApp app = ComponentApp.photos}) {
    return _theme(
      colorsForApp(app, brightness: Brightness.dark),
      Brightness.dark,
    );
  }

  static ThemeData themeForApp(
    ComponentApp app, {
    Brightness brightness = Brightness.light,
  }) {
    return brightness == Brightness.dark
        ? darkTheme(app: app)
        : lightTheme(app: app);
  }

  /// The theme for [app] in the colours that somebody picked.
  static ThemeData themeWithChoice(
    ComponentApp app,
    ColorChoice choice, {
    Brightness brightness = Brightness.light,
  }) {
    if (choice.isEmpty) return themeForApp(app, brightness: brightness);
    final (colors, look) = choice.applyTo(app, brightness);
    final theme = _theme(colors, look);
    return theme.copyWith(
      colorScheme: theme.colorScheme.copyWith(
        onPrimary: colors.onPrimary,
        onSurface: colors.textBase,
        onSurfaceVariant: colors.textLight,
      ),
      textTheme: theme.textTheme.apply(
        bodyColor: colors.textBase,
        displayColor: colors.textBase,
      ),
      iconTheme: theme.iconTheme.copyWith(color: colors.textBase),
    );
  }

  static ThemeData _theme(ColorTokens colors, Brightness brightness) {
    final scrim = colors.specialScrim.withValues(
      alpha: brightness == Brightness.dark ? .46 : .25,
    );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(24),
    );
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: colors.backgroundBase,
      // Pages slide in from the side and can be pulled back.
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: _AndroidSlide(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.linux: CupertinoPageTransitionsBuilder(),
        },
      ),
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      scrollbarTheme: ScrollbarThemeData(
        thickness: const WidgetStatePropertyAll(3),
        radius: const Radius.circular(2),
        crossAxisMargin: 3,
        mainAxisMargin: 4,
        thumbColor: WidgetStatePropertyAll(
          colors.textLighter.withValues(alpha: .7),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: const Color(0xF0202023),
          borderRadius: BorderRadius.circular(10),
        ),
        textStyle: TextStyles.mini.copyWith(color: Colors.white),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      colorScheme: ColorScheme.fromSeed(
        seedColor: colors.primary,
        brightness: brightness,
        primary: colors.primary,
        onPrimary: colors.onPrimary,
        onSurface: colors.textBase,
        onSurfaceVariant: colors.textLight,
        surfaceContainer: colors.fillLight,
        surfaceContainerHigh: colors.fillLight,
        surfaceContainerHighest: colors.fillDark,
        secondaryContainer: Color.alphaBlend(
          colors.primary.withValues(alpha: .16),
          colors.fillLight,
        ),
        onSecondaryContainer: colors.textBase,
        error: colors.warning,
        surface: colors.backgroundBase,
      ),
      textTheme: const TextTheme(
        headlineLarge: TextStyles.h1,
        headlineMedium: TextStyles.h2,
        titleLarge: TextStyles.large,
        bodyLarge: TextStyles.body,
        bodyMedium: TextStyles.body,
        labelLarge: TextStyles.bodyBold,
        labelMedium: TextStyles.mini,
        labelSmall: TextStyles.tiny,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: colors.fillLight,
        shape: shape,
        surfaceTintColor: Colors.transparent,
      ),
      drawerTheme: DrawerThemeData(scrimColor: scrim),
      bottomSheetTheme: BottomSheetThemeData(
        modalBarrierColor: scrim,
        backgroundColor: colors.fillLight,
        surfaceTintColor: Colors.transparent,
      ),
      dialogTheme: DialogThemeData(
        shape: shape,
        barrierColor: scrim,
        backgroundColor: colors.fillLight,
        surfaceTintColor: Colors.transparent,
      ),
      extensions: [ComponentColorTokens(colors)],
    );
  }
}

@immutable
class ComponentColorTokens extends ThemeExtension<ComponentColorTokens> {
  const ComponentColorTokens(this.colors);

  final ColorTokens colors;

  @override
  ComponentColorTokens copyWith({ColorTokens? colors}) {
    return ComponentColorTokens(colors ?? this.colors);
  }

  @override
  ComponentColorTokens lerp(
    ThemeExtension<ComponentColorTokens>? other,
    double t,
  ) {
    if (other is! ComponentColorTokens) {
      return this;
    }
    return t < 0.5 ? this : other;
  }
}

extension ThemeContext on BuildContext {
  ColorTokens get componentColors => ComponentTheme.colorsOf(this);
}
