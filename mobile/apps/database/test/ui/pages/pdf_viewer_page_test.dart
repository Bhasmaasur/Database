import "dart:convert";
import "dart:io";

import "package:database/services/documents/document.dart";
import "package:database/services/documents/document_stream.dart";
import "package:database/ui/pages/pdf_viewer_page.dart";
import "package:database/ui/viewer/viewer_toolbar.dart";
import "package:database/vault/remote_store.dart";
import "package:dbui_components/dbui_components.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:vault_strings/vault_strings.dart";

class _Pdf extends Document {
  final Future<Uint8List> Function()? load;

  _Pdf({this.load});

  @override
  String get name => "sample.pdf";

  @override
  Uint8List? get preview => null;

  @override
  Future<Uint8List> viewCopy({StreamProgress? onProgress}) =>
      throw UnimplementedError();

  @override
  Future<Uint8List> original({StreamProgress? onProgress}) async =>
      await load?.call() ?? utf8.encode("%PDF-1.7");

  @override
  Future<File> asFile({StreamProgress? onProgress}) async {
    await load?.call();
    return File('/cache/sample.pdf');
  }

  @override
  Future<DocumentStream> stream() => throw UnimplementedError();
}

void main() {
  const channel = MethodChannel("io.dbui/pdf_renderer");
  final png = base64Decode(
    "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII=",
  );
  final calls = <MethodCall>[];
  var pageCount = 1;
  var pageSize = const Size(595, 842);
  var failRender = false;
  var openedExternally = 0;

  setUp(() {
    calls.clear();
    pageCount = 1;
    pageSize = const Size(595, 842);
    failRender = false;
    openedExternally = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          switch (call.method) {
            case "open":
              return {
                "id": 1,
                "widths": List.filled(pageCount, pageSize.width),
                "heights": List.filled(pageCount, pageSize.height),
              };
            case "render":
              if (failRender) {
                throw PlatformException(code: "invalid", message: "boom");
              }
              return png;
            default:
              return null;
          }
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Future<void> pumpViewer(
    WidgetTester tester, {
    Future<Uint8List> Function()? load,
    bool dark = false,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: dark
            ? ComponentTheme.darkTheme(app: ComponentApp.database)
            : ComponentTheme.lightTheme(app: ComponentApp.database),
        localizationsDelegates: StringsLocalizations.localizationsDelegates,
        supportedLocales: const [Locale("en")],
        home: PdfViewerPage(
          document: _Pdf(load: load),
          actions: ViewerActions(
            openExternally: (_) async => openedExternally++,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> doubleTapAt(WidgetTester tester, Offset position) async {
    await tester.tapAt(position);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(position);
    await tester.pumpAndSettle();
  }

  testWidgets("night mode filters paper and keeps the same open renderer", (
    tester,
  ) async {
    await pumpViewer(tester);
    final filter = find.descendant(
      of: find.byType(InteractiveViewer),
      matching: find.byType(ColorFiltered),
    );
    expect(filter, findsNothing);
    await pumpViewer(tester, dark: true);
    expect(filter, findsWidgets);
    await pumpViewer(tester);
    expect(filter, findsNothing);
    expect(calls.where((c) => c.method == 'open'), hasLength(1));
    expect(calls.where((c) => c.method == 'render'), hasLength(1));
  });

  testWidgets("More offers Copy page text for an open PDF", (tester) async {
    await pumpViewer(tester);
    await tester.tap(find.byTooltip("More"));
    await tester.pumpAndSettle();
    expect(find.text("Copy page text"), findsOneWidget);
    expect(find.text("Open in another app"), findsOneWidget);
  });

  testWidgets("a picked PDF opens by path without a second full byte copy", (
    tester,
  ) async {
    await pumpViewer(tester);
    expect(calls.first.arguments["bytes"], isNull);
    expect(calls.first.arguments["path"], "/cache/sample.pdf");
  });

  testWidgets("without a connection it says so, and tries again", (
    tester,
  ) async {
    var isOffline = true;
    await pumpViewer(
      tester,
      load: () async {
        if (isOffline) throw const StoreUnreachable("No connection");
        return utf8.encode("%PDF-1.7");
      },
    );
    expect(calls, isEmpty);
    expect(find.textContaining("connection"), findsOneWidget);
    isOffline = false;
    await tester.tap(find.text("Retry"));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(calls.map((call) => call.method), contains("render"));
  });

  testWidgets("a PDF with no pages shows the error state", (tester) async {
    pageCount = 0;
    await pumpViewer(tester);
    expect(find.text("Error opening item"), findsOneWidget);
    expect(calls.map((call) => call.method), ["open", "close"]);
  });

  testWidgets("a page that fails to render offers the external app", (
    tester,
  ) async {
    failRender = true;
    pageSize = const Size(842, 595);
    await pumpViewer(tester);

    expect(find.text("Error opening item"), findsOneWidget);
    await tester.tap(find.text("Open in another app"));
    await tester.pump(const Duration(milliseconds: 400));
    expect(openedExternally, 1);
  });

  testWidgets("double tap zooms around the tap and zooming out keeps place", (
    tester,
  ) async {
    pageCount = 6;
    await pumpViewer(tester);
    final viewer = find.byType(InteractiveViewer);
    final controller = tester
        .widget<InteractiveViewer>(viewer)
        .transformationController!;

    await tester.drag(viewer, const Offset(0, -2000));
    await tester.pumpAndSettle();
    final scrolled = controller.value.getTranslation().y;
    expect(scrolled, lessThan(-1500));

    final center = tester.getCenter(viewer);
    await doubleTapAt(tester, center);
    expect(controller.value.getMaxScaleOnAxis(), closeTo(2.5, 0.001));
    final focus = controller.toScene(center);

    await doubleTapAt(tester, center);
    expect(controller.value.getMaxScaleOnAxis(), closeTo(1, 0.001));
    expect(controller.toScene(center).dy, closeTo(focus.dy, 0.5));
    expect(controller.value.getTranslation().y, closeTo(scrolled, 0.5));
  });

  testWidgets("retry renders a failed page without reopening the document", (
    tester,
  ) async {
    failRender = true;
    pageSize = const Size(842, 595);
    await pumpViewer(tester);
    failRender = false;
    await tester.tap(find.text("Retry"));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text("Error opening item"), findsNothing);
    expect(calls.where((c) => c.method == "open"), hasLength(1));
  });

  testWidgets(
    "long PDF fast scroll prioritizes visible content and restores detail",
    (tester) async {
      pageCount = 2000;
      await pumpViewer(tester);
      final controller = tester
          .widget<InteractiveViewer>(find.byType(InteractiveViewer))
          .transformationController!;
      calls.clear();
      for (int i = 1; i <= 12; i++) {
        controller.value = Matrix4.translationValues(0, -i * 1500.0, 0);
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();
      final requests = calls.where((c) => c.method == "render").toList();
      expect(requests.length, lessThan(42));
      final last = requests.last.arguments;
      expect(last["page"], greaterThan(12));
      expect(requests.any((r) => r.arguments["width"] < 700), isTrue);
      expect(
        requests.any(
          (r) => r.arguments["width"] > 700 && r.arguments["page"] > 12,
        ),
        isTrue,
      );
      expect(find.text("Error opening item"), findsNothing);
    },
  );

  testWidgets("jump to a page and keep it at the top", (tester) async {
    pageCount = 200;
    await pumpViewer(tester);
    await tester.tap(find.text("1 / 200"));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), "121");
    await tester.tap(find.text("Go"));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(find.text("121 / 200"), findsOneWidget);
  });

  testWidgets("closes the document when the viewer is disposed", (
    tester,
  ) async {
    await pumpViewer(tester);
    calls.clear();
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(calls.map((call) => call.method), ["close"]);
  });
}
