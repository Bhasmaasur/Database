import 'package:database/ui/components/glass_windows.dart';
import 'package:dbui_components/dbui_components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_strings/vault_strings.dart';

void main() {
  Future<BuildContext> phone(WidgetTester tester, Brightness brightness) async {
    tester.view.physicalSize = const Size(340, 580);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: ComponentTheme.themeForApp(
          ComponentApp.database,
          brightness: brightness,
        ).copyWith(platform: TargetPlatform.android),
        localizationsDelegates: StringsLocalizations.localizationsDelegates,
        supportedLocales: const [Locale('en')],
        home: const Scaffold(body: Text('Editor')),
      ),
    );
    return tester.element(find.text('Editor'));
  }

  for (final brightness in Brightness.values) {
    testWidgets('ink discard dialog respects $brightness and both choices', (
      tester,
    ) async {
      final context = await phone(tester, brightness);
      for (final leave in [false, true]) {
        final result = confirmDiscardInk(context);
        await tester.pumpAndSettle();
        expect(find.byType(GlassAlert), findsOneWidget);
        expect(find.byType(BackdropFilter), findsOneWidget);
        final surface =
            tester
                    .widgetList<DecoratedBox>(
                      find.descendant(
                        of: find.byType(BackdropFilter),
                        matching: find.byType(DecoratedBox),
                      ),
                    )
                    .first
                    .decoration
                as BoxDecoration;
        final stops = surface.gradient!.colors;
        final tint = GlassLook.of(context, GlassKind.panel).tint;
        expect(stops, contains(tint));
        expect(stops.every((color) => color.a >= tint.a), isTrue);
        final title = tester.element(find.text('Leave without saving?'));
        expect(Theme.of(title).brightness, brightness);
        expect(
          DefaultTextStyle.of(title).style.color,
          context.componentColors.textBase,
        );
        await tester.tap(find.text(leave ? 'Discard' : 'Keep editing'));
        await tester.pumpAndSettle();
        expect(await result, leave);
        expect(find.text('Editor'), findsOneWidget);
      }
    });
  }

  testWidgets(
    'discard sheet frosts after transition and respects high contrast',
    (tester) async {
      final context = await phone(tester, Brightness.dark);
      final prompt = showBottomSheetComponent<bool>(
        context: context,
        builder: (ctx) => BottomSheetComponent(
          title: 'Discard changes?',
          actions: [
            ButtonComponent(
              label: 'Leave',
              onTap: () => Navigator.pop(ctx, true),
            ),
          ],
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 35));
      expect(
        tester.widget<BackdropFilter>(find.byType(BackdropFilter)).enabled,
        isFalse,
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<BackdropFilter>(find.byType(BackdropFilter)).enabled,
        isTrue,
      );
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(highContrast: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.pumpAndSettle();
      expect(find.byType(BackdropFilter), findsNothing);
      expect(find.text('Discard changes?'), findsOneWidget);
      await tester.tap(find.text('Leave'));
      await tester.pumpAndSettle();
      expect(await prompt, isTrue);
    },
  );
}
