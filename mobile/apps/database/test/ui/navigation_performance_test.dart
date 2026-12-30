import 'package:database/ui/pages/personal_note_page.dart';
import 'package:database/ui/pages/physical_records_page.dart';
import 'package:database/ui/pages/save_page.dart';
import 'package:database/ui/tools/tools_tab.dart';
import 'package:dbui_components/dbui_components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_strings/vault_strings.dart';

void main() {
  Future<void> phone(WidgetTester tester, Widget child) async {
    tester.view.physicalSize = const Size(390, 840);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: ComponentTheme.darkTheme(
          app: ComponentApp.database,
        ).copyWith(platform: TargetPlatform.android),
        localizationsDelegates: StringsLocalizations.localizationsDelegates,
        supportedLocales: const [Locale('en')],
        home: Scaffold(body: child),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('tools defer distant sections and build them when reached', (
    tester,
  ) async {
    await phone(tester, ToolsTab(onUploadFiles: (_) async => true));
    expect(find.text('AI eraser'), findsOneWidget);
    expect(find.text('Passwords'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Passwords'),
      450,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Passwords'), findsOneWidget);
  });

  testWidgets('plus to New page opens repeatedly without live blur', (
    tester,
  ) async {
    await phone(tester, const SizedBox());
    final context = tester.element(find.byType(Scaffold));
    for (var i = 0; i < 3; i++) {
      showSaveBottomSheet(
        context,
        onUploadFiles: (_) async => true,
        onUploadDocument: () async => true,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Page'));
      await tester.pumpAndSettle();
      expect(find.text('Empty page'), findsOneWidget);
      expect(find.byType(BackdropFilter), findsNothing);
      Navigator.pop(context);
      await tester.pumpAndSettle();
      expect(find.text('Empty page'), findsNothing);
    }
  });

  for (final (name, page, index) in [
    ('Note', const PersonalNotePage(), 1),
    ('Thing', const PhysicalRecordsPage(), 0),
  ]) {
    testWidgets('$name validates input without rebuilding the entire form', (
      tester,
    ) async {
      await phone(tester, const SizedBox());
      final context = tester.element(find.byType(Scaffold));
      final route = MaterialPageRoute<void>(builder: (_) => page);
      Navigator.push(context, route);
      await tester.pumpAndSettle();
      expect(route.transitionDuration.inMilliseconds, lessThanOrEqualTo(220));
      expect(find.byType(BackdropFilter), findsNothing);
      final field = find.byType(EditableText).at(index);
      final state = tester.state(find.byWidget(page)) as dynamic;
      final bar = tester.widget(find.byType(AppBarComponent));
      for (final text in ['A', 'A second edit', '']) {
        await tester.enterText(field, text);
        await tester.pump();
        expect(state.validateForm(), text.isNotEmpty);
        expect(tester.widget(find.byType(AppBarComponent)), same(bar));
      }
    });
  }
}
