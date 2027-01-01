import 'dart:async';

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

  testWidgets(
    'return flings reuse mounted tool cards and the title returns to top',
    (tester) async {
      await phone(tester, ToolsTab(onUploadFiles: (_) async => true));
      final first = tester.element(find.text('AI eraser'));
      final scroll = tester
          .widget<CustomScrollView>(find.byType(CustomScrollView).first)
          .controller!;
      for (var pass = 0; pass < 3; pass++) {
        await tester.fling(find.text('Merge'), const Offset(0, -800), 3800);
        await tester.pumpAndSettle();
        expect(find.text('Passwords').hitTestable(), findsOneWidget);
        expect(scroll.offset, greaterThan(0));
        await tester.tap(find.text('Tools'));
        await tester.pumpAndSettle();
        expect(scroll.offset, 0);
        expect(tester.element(find.text('AI eraser')), same(first));
      }
    },
  );

  testWidgets(
    'glass Add menu preserves folder and import actions with one shared filter',
    (tester) async {
      await phone(tester, const SizedBox());
      final context = tester.element(find.byType(Scaffold));
      var folders = 0, imports = 0;
      void open({bool scan = true}) {
        showSaveBottomSheet(
          context,
          onUploadFiles: (_) async => true,
          onUploadDocument: () async {
            imports++;
            return true;
          },
          onNewFolder: () => folders++,
          folderName: 'Research',
          includeScanner: scan,
        );
      }

      open();
      await tester.pumpAndSettle();
      expect(find.byType(BackdropFilter), findsOneWidget);
      expect(
        tester.widget<BackdropFilter>(find.byType(BackdropFilter)).enabled,
        isTrue,
      );
      expect(find.byType(GlassSurface), findsOneWidget);
      for (final label in [
        'Scan document',
        'Import file',
        'Page',
        'Note',
        'Physical record',
        'Login details',
        'New folder',
        'Research',
      ]) {
        expect(find.text(label), findsOneWidget);
      }
      await tester.tap(find.text('New folder'));
      await tester.pumpAndSettle();
      expect(folders, 1);
      open(scan: false);
      await tester.pumpAndSettle();
      expect(find.text('Scan document'), findsNothing);
      await tester.tap(find.text('Import file'));
      await tester.pumpAndSettle();
      expect(imports, 1);
      expect(find.byType(SaveBottomSheet), findsNothing);
    },
  );

  testWidgets('short screens and reduced motion keep Add actions reachable', (
    tester,
  ) async {
    await phone(tester, const SizedBox());
    tester.view.physicalSize = const Size(320, 420);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(Scaffold));
    unawaited(
      showSaveBottomSheet(
        context,
        onUploadFiles: (_) async => true,
        onUploadDocument: () async => true,
      ),
    );
    await tester.pumpAndSettle();
    final sheet = tester.element(find.byType(SaveBottomSheet));
    expect(ModalRoute.of(sheet)!.transitionDuration, Duration.zero);
    expect(find.text('New folder'), findsNothing);
    await tester.ensureVisible(find.text('Login details'));
    await tester.pumpAndSettle();
    expect(find.text('Login details').hitTestable(), findsOneWidget);
    Navigator.pop(context);
    await tester.pumpAndSettle();
  });

  testWidgets(
    'plus to New page uses one shared glass surface and releases it on close',
    (tester) async {
      await phone(tester, const SizedBox());
      final context = tester.element(find.byType(Scaffold));
      for (var i = 0; i < 3; i++) {
        unawaited(
          showSaveBottomSheet(
            context,
            onUploadFiles: (_) async => true,
            onUploadDocument: () async => true,
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Page'));
        await tester.pumpAndSettle();
        expect(find.text('Empty page'), findsOneWidget);
        expect(find.byType(BackdropFilter), findsOneWidget);
        Navigator.pop(context);
        await tester.pumpAndSettle();
        expect(find.text('Empty page'), findsNothing);
        expect(find.byType(BackdropFilter), findsNothing);
      }
    },
  );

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
