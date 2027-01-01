import 'dart:async';

import 'package:adaptive_theme/adaptive_theme.dart';
import 'package:database/core/locale.dart';
import 'package:database/services/app_colors.dart';
import 'package:database/services/collections/collections_service.dart';
import 'package:database/services/configuration.dart';
import 'package:database/services/files/working_copies.dart';
import 'package:database/ui/components/app_update_dialog.dart';
import 'package:database/ui/components/system_bars.dart';
import 'package:database/ui/pages/home_page.dart';
import 'package:database/ui/pages/onboarding_page.dart';
import 'package:database/vault/vault.dart';
import 'package:dbui_components/dbui_components.dart';
import "package:material_ui/material_ui.dart";
import 'package:vault_accounts/services/user_service.dart';
import 'package:vault_events/event_bus.dart';
import 'package:vault_events/models/signed_in_event.dart';
import 'package:vault_events/models/signed_out_event.dart';
import 'package:vault_strings/vault_strings.dart';
import 'package:vault_ui/theme/material_compatibility.dart';

class App extends StatefulWidget {
  final Locale? locale;
  final AdaptiveThemeMode? savedThemeMode;

  const App({super.key, this.locale = const Locale("en"), this.savedThemeMode});

  static void setLocale(BuildContext context, Locale newLocale) {
    final _AppState state = context.findAncestorStateOfType<_AppState>()!;
    state.setLocale(newLocale);
  }

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> with WidgetsBindingObserver {
  late StreamSubscription<SignedOutEvent> _signedOutEvent;
  late StreamSubscription<SignedInEvent> _signedInEvent;
  Locale? locale;

  /// The colours change while the app is open, but it keeps the theme that it began with.
  final _theme = GlobalKey();

  void setLocale(Locale newLocale) {
    setState(() {
      locale = newLocale;
    });
  }

  @override
  void initState() {
    WidgetsBinding.instance.addObserver(this);

    _signedOutEvent = Bus.instance.on<SignedOutEvent>().listen((event) {
      if (mounted) {
        setState(() {});
      }
    });
    _signedInEvent = Bus.instance.on<SignedInEvent>().listen((event) {
      UserService.instance.getUserDetails().ignore();
      if (mounted) {
        setState(() {});
      }
    });
    AppColors.instance.addListener(_onColorsChanged);
    locale = widget.locale;
    super.initState();
  }

  void _onColorsChanged() {
    (_theme.currentState as AdaptiveThemeManager<ThemeData>?)?.setTheme(
      light: AppColors.instance.themeFor(Brightness.light),
      dark: AppColors.instance.themeFor(Brightness.dark),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AppColors.instance.removeListener(_onColorsChanged);
    _signedOutEvent.cancel();
    _signedInEvent.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(deleteHandedOverCopies());
      if (Configuration.instance.hasConfiguredAccount()) {
        CollectionService.instance.sync().ignore();
        Vault.instance.pullSoon();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget buildApp() {
      return AdaptiveTheme(
        key: _theme,
        light: AppColors.instance.themeFor(Brightness.light),
        dark: AppColors.instance.themeFor(Brightness.dark),
        initial: widget.savedThemeMode ?? AdaptiveThemeMode.system,
        builder: (lightTheme, dartTheme) => MaterialApp(
          builder: (context, child) => AnnotatedRegion(
            // Pages without a bar of their own would keep the look of the page before them.
            value: systemBarsOn(
              context,
              context.componentColors.backgroundBase,
              isDark: Theme.of(context).brightness == Brightness.dark,
            ),
            child: buildWithLegacyMaterial(context, child),
          ),
          scrollBehavior: const _ScrollBehavior(),
          title: "Database",
          themeMode: ThemeMode.system,
          theme: lightTheme,
          darkTheme: dartTheme,
          debugShowCheckedModeBanner: false,
          locale: locale,
          supportedLocales: appSupportedLocales,
          localeListResolutionCallback: localResolutionCallBack,
          localizationsDelegates: StringsLocalizations.localizationsDelegates,
          routes: _getRoutes,
        ),
      );
    }

    return MediaQuery.withClampedTextScaling(
      minScaleFactor: 0.8,
      maxScaleFactor: 1.3,
      child: buildApp(),
    );
  }

  Map<String, WidgetBuilder> get _getRoutes {
    return {
      "/": (context) => Configuration.instance.hasConfiguredAccount()
          ? const HomePage()
          : const UpdateWatch(child: OnboardingPage()),
    };
  }
}

/// Pages can be pulled a little over their ends and come back.
class _ScrollBehavior extends MaterialScrollBehavior {
  const _ScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const BouncingScrollPhysics(
        decelerationRate: ScrollDecelerationRate.fast,
        parent: AlwaysScrollableScrollPhysics(),
      );

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;
}
