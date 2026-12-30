import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:database/services/pdf/pdf_engine.dart';
import 'package:database/ui/tools/erase_selection.dart';
import 'package:database/ui/tools/page_canvas.dart';
import 'package:database/ui/tools/page_images.dart';
import 'package:material_ui/material_ui.dart';

class _Doc implements OpenPdf {
  @override
  final pages = const [Size(600, 800)];
  @override
  Future<ui.Image> render(int page, {required int width}) async {
    final buffer = ui.PictureRecorder();
    ui.Canvas(buffer).drawColor(const Color(0xffffffff), ui.BlendMode.src);
    final picture = buffer.endRecording();
    final image = picture.toImageSync(10, 10);
    picture.dispose();
    return image;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  const sheet = Rect.fromLTWH(25, 35, 600, 800);
  EraseSelection selection() => EraseSelection()
    ..down(const Offset(125, 335), sheet)
    ..move(const Offset(525, 375))
    ..finish();
  test('Restore transmits a rotated region and undo returns to Erase', () {
    final s = selection();
    s.setMode(EraseRegion.restore);
    s.rotate(25, sheet.size);
    expect(s.active!.wire[1], 10);
    expect(s.active!.wire.last, 25);
    s.undo();
    s.undo();
    expect(s.active!.wire[1], 2);
  });
  test('default Erase box moves and resizes with independent undo steps', () {
    final s = selection();
    expect(s.active!.mode, 2);
    final first = s.active!;
    final rect = first.placed(sheet);
    s
      ..down(rect.center, sheet)
      ..move(rect.center + const Offset(20, 50))
      ..finish();
    final moved = s.active!.placed(sheet);
    expect(moved.center.dx, closeTo(345, .001));
    expect(moved.center.dy, closeTo(405, .001));
    s
      ..down(moved.topLeft, sheet)
      ..move(moved.topLeft - const Offset(25, 40))
      ..finish();
    expect(s.active!.placed(sheet).width, closeTo(425, .001));
    expect(s.active!.placed(sheet).height, closeTo(80, .001));
    s.undo();
    expect(s.active!.placed(sheet), moved);
    s.undo();
    expect(s.active, first);
    s.undo();
    expect(s.regions, isEmpty);
  });
  test('handle rotates clockwise and typed degrees use page aspect ratio', () {
    final s = selection();
    final r = s.active!;
    final rect = r.placed(sheet);
    s
      ..down(r.handle(rect, sheet), sheet)
      ..move(rect.center + const Offset(51, 0))
      ..finish();
    expect(s.active!.angle, 90);
    s.rotate(-32.5, sheet.size);
    final a = s.active!;
    expect(a.wire.last, -32.5);
    final d = a.corner(a.placed(sheet), 1) - a.corner(a.placed(sheet), 0);
    expect(d.direction, closeTo(-.567232, .00001));
    final start = a.corner(a.placed(sheet), 2);
    final opposite = a.corner(a.placed(sheet), 0);
    s
      ..down(start, sheet)
      ..move(start + const Offset(30, 20))
      ..finish();
    final b = s.active!;
    expect((b.corner(b.placed(sheet), 0) - opposite).distance, lessThan(.001));
    s.rotate(725.5, sheet.size);
    expect(s.active!.angle, 5.5);
  });
  test('cancel, change page, repeat, edit mode, delete and restore', () {
    final s = selection();
    final r = s.active!;
    s
      ..down(r.placed(sheet).center, sheet)
      ..move(Offset.zero)
      ..cancel();
    expect(s.active, r);
    s
      ..setRepeat(true)
      ..changePage(23)
      ..setMode(1);
    expect(s.active!.wire.take(2), [-1, 1]);
    s
      ..setRepeat(false)
      ..setMode(2);
    expect(s.active!.wire.take(2), [23, 2]);
    s
      ..remove()
      ..undo();
    expect(s.regions.length, 1);
    s.changePage(24);
    expect(s.active, isNull);
    s
      ..changePage(23)
      ..down(r.placed(sheet).center, sheet)
      ..finish();
    expect(s.active!.page, 23);
  });
  test('repeating an Erase box keeps the page that supplied the label', () {
    final s = EraseSelection()
      ..changePage(6)
      ..setRepeat(true)
      ..down(const Offset(120, 40), sheet)
      ..move(const Offset(320, 70))
      ..finish()
      ..changePage(10)
      ..rotate(0, sheet.size)
      ..setMode(1)
      ..setMode(2);
    expect(s.active!.wire, hasLength(8));
    expect(s.active!.wire.last, 6);
    s.setRepeat(false);
    expect(s.active!.wire, hasLength(7));
    expect(s.active!.wire.first, 10);
  });

  test('rotated footer stays inside the sheet after an extreme drag', () {
    final s = selection()..rotate(35, sheet.size);
    s
      ..down(s.active!.placed(sheet).center, sheet)
      ..move(const Offset(999, 999))
      ..finish();
    final r = s.active!;
    for (int k = 0; k < 4; k++) {
      expect(
        sheet.inflate(.001).contains(r.corner(r.placed(sheet), k)),
        isTrue,
      );
    }
  });
  testWidgets('page pointer events move a footer and pinch cancels an edit', (
    tester,
  ) async {
    final s = EraseSelection();
    final images = PageImages(_Doc());
    addTearDown(images.close);
    late Rect page;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, refresh) => PageCanvas(
              images: images,
              page: 0,
              onCanvasDown: (p, b) => refresh(() => s.down(p, b)),
              onMove: (p) => refresh(() => s.move(p)),
              onUp: () => refresh(s.finish),
              onCancel: () => refresh(s.cancel),
              foreground: (ctx, b) {
                page = b;
                return IgnorePointer(
                  child: CustomPaint(painter: ErasePainter(b, s, 0)),
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final start = page.bottomLeft + const Offset(40, -62);
    final pen = await tester.startGesture(start);
    await pen.moveBy(const Offset(300, 35));
    await pen.up();
    await tester.pump();
    final old = s.active!.placed(page);
    await tester.dragFrom(old.center, const Offset(0, -60));
    await tester.pump();
    final moved = s.active!;
    expect(moved.placed(page).center.dy, closeTo(old.center.dy - 60, .01));
    final initialWidth = page.width;
    final first = await tester.startGesture(
      moved.placed(page).center,
      pointer: 11,
    );
    await first.moveBy(const Offset(0, -20));
    final second = await tester.startGesture(page.center, pointer: 12);
    await second.moveBy(const Offset(0, -80));
    await second.up();
    await first.up();
    await tester.pumpAndSettle();
    expect(s.active, moved);
    expect(page.width, greaterThan(initialWidth));
    expect(s.regions.length, 1);
    expect(tester.takeException(), isNull);
  });
}
