import 'package:database/events/collections_updated_event.dart';
import 'package:database/models/selected_collections.dart';
import 'package:database/models/selected_files.dart';
import 'package:database/services/files/sync/models/file.dart';
import 'package:database/ui/pages/archive_page.dart';
import 'package:database/ui/pages/image_viewer_page.dart';
import 'package:database/ui/pages/media_viewer_page.dart';
import 'package:database/ui/pages/pdf_viewer_page.dart';
import 'package:database/ui/pages/text_viewer_page.dart';
import 'package:database/ui/viewer/actions/collection_selection_overlay_bar.dart';
import 'package:database/ui/viewer/actions/file_selection_overlay_bar.dart';
import 'package:database/utils/folder_tree.dart';
import 'package:dbui_components/dbui_components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_events/event_bus.dart';
import 'package:vault_strings/vault_strings.dart';

import '../test_utils/configuration_test_util.dart';
import '../utils/folder_tree_test.dart' show folder;

class _ViewerObserver extends NavigatorObserver {
  Route<dynamic>? latest;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    latest = route;
  }
}

DatabaseFile _file(int id, String name, {bool archived = true}) =>
    DatabaseFile()
      ..title = name
      ..uploadedFileID = id
      ..ownerID = 1
      ..mMdEncodedJson = archived ? '{"visibility":1}' : '{}';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final directory = await setupDatabaseConfigurationForTest('archive');
    addTearDown(() async {
      clearDatabaseConfigurationTestHandlers();
      await directory.delete(recursive: true);
    });
  });

  Future<void> show(
    WidgetTester tester,
    Widget page, {
    NavigatorObserver? observer,
  }) async {
    tester.view.physicalSize = const Size(390, 840);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: ComponentTheme.lightTheme(app: ComponentApp.database),
        localizationsDelegates: StringsLocalizations.localizationsDelegates,
        supportedLocales: const [Locale('en')],
        navigatorObservers: [?observer],
        home: page,
      ),
    );
    await tester.pumpAndSettle();
  }

  test('parent visibility is inherited without modifying descendants', () {
    final parent = folder(1, 'Parent')
      ..mMdVersion = 1
      ..mMdEncodedJson = '{"visibility":1}';
    final child = folder(2, 'Child', into: 1);
    final separate = folder(3, 'Separate', into: 2)
      ..mMdVersion = 1
      ..mMdEncodedJson = '{"visibility":1}';
    final active = folder(4, 'Other');
    final tree = FolderTree([parent, child, separate, active]);
    expect(tree.archivedIDs, {1, 2, 3});
    expect(tree.archivedRoots, [parent, separate]);
    expect(tree.active.list().map((row) => row.$1.id), [4]);
    expect(tree.childrenOf(parent), [child]);
    parent.mMdEncodedJson = '{"visibility":0}';
    final restored = FolderTree([parent, child, separate, active]);
    expect(restored.active.childrenOf(parent), [child]);
    expect(restored.active.childrenOf(child), isEmpty);
    expect(restored.archivedRoots, [separate]);
    expect(restored.parentOf(separate), child);
  });

  test('only uploaded standalone files can be archived', () {
    expect(DatabaseFile().canArchive, isFalse);
    expect(
      (_file(
        4,
        'embedded',
      )..pubMmdEncodedJson = '{"page":{"kind":"part"}}').canArchive,
      isFalse,
    );
    expect(
      (_file(5, 'hidden')..mMdEncodedJson = '{"visibility":2}').canArchive,
      isFalse,
    );
    expect(_file(7, 'PDF', archived: false).canArchive, isTrue);
  });

  testWidgets('file and folder selection expose Archive', (tester) async {
    final selected = SelectedFiles()
      ..selectAll({
        _file(1, 'a', archived: false),
        _file(2, 'b', archived: false),
      });
    final folders = SelectedCollections()..select({folder(5, 'Trips')});
    await show(
      tester,
      Scaffold(
        body: Column(
          children: [
            FileSelectionOverlayBar(selectedFiles: selected),
            CollectionSelectionOverlayBar(selectedCollections: folders),
          ],
        ),
      ),
    );
    expect(find.text('Archive'), findsNWidgets(2));
  });

  testWidgets('open documents and media directly and return still archived', (
    tester,
  ) async {
    final observer = _ViewerObserver();
    final kinds = {
      'book.pdf': PdfViewerPage,
      'photo.png': ImageViewerPage,
      'music.mp3': MediaViewerPage,
      'movie.mp4': MediaViewerPage,
      'memo.txt': TextViewerPage,
    };
    final files = [
      for (final (i, name) in kinds.keys.indexed) _file(i + 1, name),
    ];
    await show(
      tester,
      ArchivePage(load: (_) async => (tree: FolderTree([]), files: files)),
      observer: observer,
    );
    for (final file in files) {
      await tester.tap(find.text(file.displayName));
      // Inspect the actual pushed viewer before the native player starts.
      final route = observer.latest! as MaterialPageRoute<dynamic>;
      final viewer = route.builder(tester.element(find.byType(ArchivePage)));
      expect(viewer.runtimeType, kinds[file.displayName]);
      observer.navigator!.removeRoute(route);
      await tester.pumpAndSettle();
      expect(file.isArchived, isTrue);
      expect(find.text(file.displayName), findsOneWidget);
    }
  });

  testWidgets('browse archived folder and child, select parent for restore', (
    tester,
  ) async {
    final parent = folder(10, 'Projects')
      ..mMdVersion = 1
      ..mMdEncodedJson = '{"visibility":1}';
    final child = folder(11, 'Letters', into: 10);
    final tree = FolderTree([parent, child]);
    final file = _file(14, 'letter.pdf', archived: false);
    await show(
      tester,
      ArchivePage(
        load: (folder) async =>
            (tree: tree, files: folder?.id == 11 ? [file] : <DatabaseFile>[]),
      ),
    );
    expect(find.text('Letters'), findsNothing);
    await tester.tap(find.text('Projects'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Letters'));
    await tester.pumpAndSettle();
    expect(find.text('letter.pdf'), findsOneWidget);
    for (var i = 0; i < 2; i++) {
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }
    await tester.longPress(find.text('Projects'));
    await tester.pumpAndSettle();
    expect(find.text('Unarchive'), findsOneWidget);
    expect(parent.isArchived(), isTrue);
    expect(file.isArchived, isFalse);
  });

  testWidgets('search and restore selection follow sync, ignore active files', (
    tester,
  ) async {
    final files = [
      _file(1, 'Receipt.pdf'),
      _file(2, 'Photo.png'),
      _file(3, 'Active.txt', archived: false),
    ];
    await show(
      tester,
      ArchivePage(load: (_) async => (tree: FolderTree([]), files: files)),
    );
    expect(find.text('Active.txt'), findsNothing);
    await tester.enterText(find.byType(EditableText), 'RECEIPT');
    await tester.pumpAndSettle();
    expect(find.text('Photo.png'), findsNothing);
    await tester.longPress(find.text('Receipt.pdf'));
    await tester.pumpAndSettle();
    expect(find.text('Unarchive'), findsOneWidget);
    files.first.mMdEncodedJson = '{}';
    Bus.instance.fire(CollectionsUpdatedEvent('sync'));
    await tester.pumpAndSettle();
    expect(find.text('Unarchive'), findsNothing);
    expect(find.text('No matching files'), findsOneWidget);
    files[1].mMdEncodedJson = '{}';
    Bus.instance.fire(CollectionsUpdatedEvent('sync'));
    await tester.pumpAndSettle();
    expect(find.text('Archive is empty'), findsOneWidget);
  });
}
