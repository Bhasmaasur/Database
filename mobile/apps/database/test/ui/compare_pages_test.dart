import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:database/services/pdf/pdf_engine.dart';
import 'package:database/services/workbench/passage_index.dart';
import 'package:database/services/workbench/review.dart';
import 'package:database/ui/tools/compare_pages.dart';
import 'package:database/ui/tools/page_images.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Document extends Fake implements OpenPdf {
  _Document(this.renderPage, int count)
    : pages = List.filled(count, const ui.Size(300, 600));

  final Future<ui.Image> Function(int, int) renderPage;

  @override
  final List<ui.Size> pages;

  @override
  Future<ui.Image> render(int page, {required int width}) =>
      renderPage(page, width);
}

class _Model extends Fake implements Potion {
  int calls = 0;

  @override
  Float32List encode(List<String> words) {
    calls++;
    return Float32List(256);
  }
}

ui.Image _pixel() {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder);
  final picture = recorder.endRecording();
  final image = picture.toImageSync(1, 1);
  picture.dispose();
  return image;
}

void main() {
  testWidgets('compare skips superseded renders and sharpens after zoom', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final pending = Completer<ui.Image>();
    final requests = <(int, int)>[];
    Future<ui.Image> render(int page, int width) async {
      requests.add((page, width));
      if (requests.length == 1) return pending.future;
      return _pixel();
    }

    final images = [
      PageImages(_Document(render, 500)),
      PageImages(_Document(render, 100)),
    ];
    addTearDown(() {
      for (final image in images) {
        image.close();
      }
    });
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: ComparePages(images: images))),
    );
    await tester.pump();
    // 192 physical pixels rounded up to a multiple of 60, not 420.
    expect(requests, [(0, 240)]);
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable));
    scroll.position.jumpTo(5000);
    await tester.pump();
    pending.complete(_pixel());
    await tester.pumpAndSettle();
    expect(requests.length, inInclusiveRange(3, 7));
    expect(requests.skip(1).every((r) => r.$1 > 8 && r.$2 == 240), isTrue);

    final viewer = tester.widget<InteractiveViewer>(
      find.byType(InteractiveViewer).first,
    );
    final transform = viewer.transformationController!;
    final before = requests.length;
    transform.value = transform.value.clone()..scale(2.0);
    await tester.pump();
    expect(requests.length, before);
    viewer.onInteractionEnd!(ScaleEndDetails());
    await tester.pumpAndSettle();
    expect(requests.skip(before).map((r) => r.$2), [420, 420]);

    scroll.position.jumpTo(60000);
    await tester.pumpAndSettle();
    expect(find.text('No page'), findsWidgets);
    await tester.pumpWidget(const SizedBox());
  });

  test('unchanged pages avoid embedding but changed digits are reported', () {
    final model = _Model();
    final text = List.generate(500, (i) => 'Invoice number $i');
    expect(differences(text, [...text], model), isEmpty);
    expect(model.calls, 0);
    final changed = [...text]..[240] = 'Invoice number 920';
    final diff = differences(text, changed, model).single;
    expect((diff.before, diff.after), (241, 241));
    expect(diff.right, contains('920'));
    expect(model.calls, inInclusiveRange(2, 22));
    changed.insert(0, 'Cover');
    expect(differences(text, changed, model).first.before, isNull);
    expect(differences([''], [''], model).single.uncertain, isTrue);
  });
}
