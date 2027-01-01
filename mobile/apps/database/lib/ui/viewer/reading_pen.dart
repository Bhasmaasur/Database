import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show PointerDeviceKind;

import 'package:database/services/documents/document.dart';
import 'package:database/services/pdf/pdf_engine.dart'
    show PdfEngine, newPdfPath;
import 'package:database/ui/components/glass_windows.dart';
import 'package:database/ui/tools/annotate_page.dart' show InkMark;
import 'package:database/ui/tools/result_page.dart';
import 'package:database/ui/tools/tool_file.dart';
import 'package:database/ui/tools/tool_page.dart' show runJob, showToolMessage;
import 'package:database/ui/viewer/pdf_page_layout.dart';
import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

enum _Nib { pen, marker, eraser, hand }

typedef _Step = ({int page, List<InkMark> before, List<InkMark> after});

/// Coordinates are normalized to the actual PDF page, never the screen.
class ReadingInk extends ChangeNotifier {
  final pages = <int, List<InkMark>>{};
  final _undo = <_Step>[], _redo = <_Step>[];
  _Step? _saved;
  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;
  bool get dirty => !identical(_saved, _undo.lastOrNull);
  void markSaved() {
    _saved = _undo.lastOrNull;
    notifyListeners();
  }

  void change(int page, List<InkMark> marks) {
    final before = pages[page] ?? const <InkMark>[];
    if (identical(marks, before)) return;
    _undo.add((page: page, before: before, after: marks));
    _redo.clear();
    _set(page, marks);
  }

  void preview(int page, List<InkMark> marks) => _set(page, marks);
  void _set(int page, List<InkMark> marks) {
    if (marks.isEmpty) {
      pages.remove(page);
    } else {
      pages[page] = marks;
    }
    notifyListeners();
  }

  void undo() {
    if (canUndo) {
      final s = _undo.removeLast();
      _redo.add(s);
      _set(s.page, s.before);
    }
  }

  void redo() {
    if (canRedo) {
      final s = _redo.removeLast();
      _undo.add(s);
      _set(s.page, s.after);
    }
  }

  List<Map<String, Object>> encode() => [
    for (final list in pages.values)
      for (final m in list)
        {
          'page': m.page,
          'kind': 'ink',
          'color': m.color.toARGB32(),
          'opacity': m.opacity,
          'width': m.width,
          'points': Float64List.fromList([
            for (final pt in m.points) ...[pt.dx, pt.dy],
            if (m.points.length == 1) ...[m.points.first.dx, m.points.first.dy],
          ]),
        },
  ];
  Future<void> save(
    BuildContext context,
    Document doc,
    String? password,
  ) async {
    final name = '${p.basenameWithoutExtension(doc.name)} • Markup.pdf';
    final target = File(newPdfPath('markup.pdf'));
    try {
      final done = await runJob(context, 'Saving handwriting…', (
        progress,
      ) async {
        final source = await doc.asFile(onProgress: progress);
        await target.parent.create(recursive: true);
        await PdfEngine.instance.run<Object?>('annotate', {
          'path': source.path,
          'password': password,
          'out': target.path,
          'marks': encode(),
        }, onProgress: progress);
        return true;
      });
      if (done == true && context.mounted) {
        final saved = await showResults(context, [ToolResult(target, name)]);
        if (saved && context.mounted) markSaved();
      }
    } catch (_) {
      if (context.mounted) {
        showToolMessage(
          context,
          'Could not save this PDF. Your marks are still here.',
        );
      }
    } finally {
      if (await target.exists()) {
        await target.delete().catchError((_) => target);
      }
    }
  }
}

class InkLayer extends CustomPainter {
  InkLayer(this.ink, this.index, {this.dark = false}) : super(repaint: ink);
  final bool dark;
  final ReadingInk ink;
  final int index;
  @override
  void paint(Canvas canvas, Size size) {
    final page = Offset.zero & size;
    canvas.clipRect(page);
    for (final m in ink.pages[index] ?? const <InkMark>[]) {
      m.paint(canvas, page, dark: dark);
    }
  }

  @override
  bool shouldRepaint(InkLayer old) =>
      old.index != index || old.ink != ink || old.dark != dark;
}

class ReadingPen extends StatefulWidget {
  const ReadingPen({
    super.key,
    required this.ink,
    required this.transform,
    required this.layout,
    required this.zoomChanged,
    required this.save,
    required this.close,
    required this.total,
    required this.current,
  });
  final ReadingInk ink;
  final TransformationController transform;
  final PdfPageLayout Function() layout;
  final VoidCallback zoomChanged, close;
  final Future<void> Function() save;
  final int total;
  final ValueNotifier<int> current;
  @override
  State<ReadingPen> createState() => _ReadingPenState();
}

class _ReadingPenState extends State<ReadingPen> {
  static const palette = [
    Color(0xff1b2230),
    Color(0xff0064f5),
    Color(0xffd92839),
    Color(0xff00976b),
    Color(0xffffd21c),
    Color(0xffa95de6),
  ];
  _Nib tool = _Nib.pen;
  bool finger = true, saving = false, stylus = false, pinching = false;
  int penColor = 1, markerColor = 4, weight = 1;
  final touches = <int, Offset>{};
  int? writer;
  int page = 0;
  InkMark? draft;
  List<InkMark>? erased;
  final live = ValueNotifier(0);
  bool get marker => tool == _Nib.marker;
  Color get color => palette[marker ? markerColor : penColor];
  double get scale => widget.transform.value.getMaxScaleOnAxis();
  Rect rect(int i) {
    final l = widget.layout();
    final pos = widget.transform.value.getTranslation();
    return Rect.fromLTWH(
      pos.x + PdfPageLayout.horizontalPadding * scale,
      pos.y + l.pageTop(i) * scale,
      l.contentWidth * scale,
      l.pageHeight(i) * scale,
    );
  }

  @override
  void dispose() {
    live.dispose();
    super.dispose();
  }

  void down(PointerDownEvent e) {
    final pen =
        e.kind == PointerDeviceKind.stylus ||
        e.kind == PointerDeviceKind.invertedStylus;
    if (stylus || saving) return;
    if (pen) {
      cancel();
      touches.clear();
      pinching = false;
      stylus = true;
      if (finger) setState(() => finger = false);
    }
    touches[e.pointer] = e.localPosition;
    if (touches.length > 1) {
      cancel();
      pinching = true;
      return;
    }
    if (!pen &&
        (tool == _Nib.hand || !finger && e.kind == PointerDeviceKind.touch)) {
      return;
    }
    page = widget.layout().pageAt(widget.transform.toScene(e.localPosition).dy);
    if (!rect(page).contains(e.localPosition)) return;
    writer = e.pointer;
    if (tool == _Nib.eraser || e.kind == PointerDeviceKind.invertedStylus) {
      original = erased = widget.ink.pages[page] ?? const [];
    } else {
      final width = (marker
          ? [.015, .026, .043]
          : [.0014, .0028, .005])[weight];
      draft = InkMark(
        page,
        color,
        points: [],
        width: width,
        opacity: marker ? .38 : 1,
      );
    }
    point(e.localPosition);
  }

  void point(Offset pt) {
    final r = rect(page);
    final pos = Offset(
      ((pt.dx - r.left) / r.width).clamp(0, 1),
      ((pt.dy - r.top) / r.height).clamp(0, 1),
    );
    if (erased != null) {
      final keep = erased!.where((m) => !m.isAt(pos, r.size)).toList();
      if (keep.length != erased!.length) {
        erased = keep;
        widget.ink.preview(page, keep);
      }
    } else if (draft != null) {
      final points = draft!.points;
      if (points.isNotEmpty && (points.last - pos).distance * r.width < .42) {
        return;
      }
      points.add(pos);
      live.value++;
    }
  }

  List<InkMark>? original;
  void move(PointerMoveEvent e) {
    if (!touches.containsKey(e.pointer)) return;
    if (writer == e.pointer) {
      point(e.localPosition);
      return;
    }
    final a = touches.values.take(2).toList();
    touches[e.pointer] = e.localPosition;
    final b = touches.values.take(2).toList();
    final before = a.length == 1 ? a.first : (a.first + a.last) / 2;
    final after = b.length == 1 ? b.first : (b.first + b.last) / 2;
    final anchor = widget.transform.toScene(before);
    double z = scale;
    if (a.length == 2) {
      z =
          (z *
                  (b.first - b.last).distance /
                  math.max(1, (a.first - a.last).distance))
              .clamp(1.0, 5.0);
    }
    final layout = widget.layout();
    final x = (after.dx - anchor.dx * z).clamp(
      layout.viewportWidth * (1 - z),
      0.0,
    );
    final y = layout.clampTranslationY(after.dy - anchor.dy * z, z);
    widget.transform.value = Matrix4.translationValues(x, y, 0)
      ..scaleByDouble(z, z, 1, 1);
  }

  void cancel() {
    if (original != null) widget.ink.preview(page, original!);
    original = null;
    writer = null;
    draft = null;
    erased = null;
    live.value++;
  }

  void end(PointerEvent e) {
    if (touches.remove(e.pointer) == null) return;
    if (writer == e.pointer) {
      if (e is! PointerCancelEvent) {
        if (draft case final line?) {
          widget.ink.change(page, [...?widget.ink.pages[page], line]);
        } else if (original != null && !identical(original, erased)) {
          widget.ink.preview(page, original!);
          original = null;
          widget.ink.change(page, erased!);
        }
      }
      cancel();
    }
    if (touches.isEmpty) {
      stylus = false;
      if (pinching) widget.zoomChanged();
      pinching = false;
    }
  }

  Future<void> options() async {
    await showGlassOptions<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: StatefulBuilder(
          builder: (ctx, update) {
            final c = ctx.componentColors;
            return Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      for (int i = 0; i < palette.length; i++)
                        Semantics(
                          label: [
                            'Black',
                            'Blue',
                            'Red',
                            'Green',
                            'Yellow',
                            'Purple',
                          ][i],
                          selected: color == palette[i],
                          child: InkWell(
                            onTap: () {
                              setState(() {
                                if (marker) {
                                  markerColor = i;
                                } else {
                                  penColor = i;
                                  tool = _Nib.pen;
                                }
                              });
                              update(() {});
                            },
                            child: Container(
                              width: 40,
                              height: 40,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: palette[i],
                                shape: BoxShape.circle,
                              ),
                              child: color == palette[i]
                                  ? HugeIcon(
                                      icon: HugeIcons.strokeRoundedTick02,
                                      color: i == 4
                                          ? Colors.black
                                          : Colors.white,
                                    )
                                  : null,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      for (var i = 0; i < 3; i++)
                        Expanded(
                          child: TextButton(
                            onPressed: () {
                              setState(() => weight = i);
                              update(() {});
                            },
                            child: Text(
                              ['Fine', 'Medium', 'Bold'][i],
                              style: TextStyle(
                                color: i == weight ? c.primary : c.textLight,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  SwitchListTile(
                    title: const Text('Draw with a finger'),
                    subtitle: const Text(
                      'Two fingers move and zoom. Using a stylus switches touch to scrolling.',
                    ),
                    value: finger,
                    onChanged: (v) {
                      setState(() => finger = v);
                      update(() {});
                    },
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.componentColors;
    Widget button(
      String label,
      List<List<dynamic>> icon,
      VoidCallback? tap, {
      bool active = false,
      Color? tint,
    }) => Tooltip(
      message: label,
      child: Semantics(
        button: true,
        selected: active,
        child: Material(
          shape: const CircleBorder(),
          color: active ? c.primary.withValues(alpha: .15) : Colors.transparent,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: tap,
            child: SizedBox.square(
              dimension: 42,
              child: Center(
                child: HugeIcon(
                  icon: icon,
                  size: 22,
                  color: tap == null
                      ? c.textLighter
                      : tint ?? (active ? c.primary : c.textBase),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return Stack(
      children: [
        Positioned.fill(
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: down,
            onPointerMove: move,
            onPointerUp: end,
            onPointerCancel: end,
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _LivePen(live, () => draft, () => rect(page)),
              ),
            ),
          ),
        ),
        Positioned(
          bottom: 12,
          left: 8,
          right: 8,
          child: SafeArea(
            top: false,
            child: Center(
              child: Material(
                elevation: 5,
                shadowColor: Colors.black38,
                color: c.backgroundBase,
                borderRadius: BorderRadius.circular(24),
                child: ListenableBuilder(
                  listenable: widget.ink,
                  builder: (ctx, _) => Padding(
                    padding: const EdgeInsets.all(5),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Wrap(
                          alignment: WrapAlignment.center,
                          children: [
                            button(
                              'Move page',
                              HugeIcons.strokeRoundedHandGrab,
                              () => setState(() => tool = _Nib.hand),
                              active: tool == _Nib.hand,
                            ),
                            button(
                              'Pen',
                              HugeIcons.strokeRoundedPen01,
                              () => setState(() {
                                tool = _Nib.pen;
                              }),
                              active: tool == _Nib.pen,
                            ),
                            button(
                              'Highlighter',
                              HugeIcons.strokeRoundedHighlighter,
                              () => setState(() {
                                tool = _Nib.marker;
                              }),
                              active: marker,
                            ),
                            button(
                              'Eraser',
                              HugeIcons.strokeRoundedEraser,
                              () => setState(() => tool = _Nib.eraser),
                              active: tool == _Nib.eraser,
                            ),
                            button(
                              'Colour and width',
                              HugeIcons.strokeRoundedPaintBoard,
                              options,
                              tint: color,
                            ),
                            button(
                              'Undo',
                              HugeIcons.strokeRoundedArrowTurnBackward,
                              widget.ink.canUndo ? widget.ink.undo : null,
                            ),
                            button(
                              'Redo',
                              HugeIcons.strokeRoundedArrowTurnForward,
                              widget.ink.canRedo ? widget.ink.redo : null,
                            ),
                          ],
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TextButton(
                              onPressed: widget.close,
                              child: const Text('Read'),
                            ),
                            const SizedBox(width: 12),
                            ValueListenableBuilder<int>(
                              valueListenable: widget.current,
                              builder: (_, n, _) => Text(
                                '$n / ${widget.total}',
                                style: TextStyles.mini.copyWith(
                                  color: c.textLight,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            TextButton(
                              onPressed: saving || widget.ink.pages.isEmpty
                                  ? null
                                  : () async {
                                      setState(() => saving = true);
                                      try {
                                        await widget.save();
                                      } finally {
                                        if (mounted) {
                                          setState(() => saving = false);
                                        }
                                      }
                                    },
                              child: const Text('Save copy'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _LivePen extends CustomPainter {
  _LivePen(Listenable live, this.line, this.bounds) : super(repaint: live);
  final InkMark? Function() line;
  final Rect Function() bounds;
  @override
  void paint(Canvas canvas, Size size) {
    final stroke = line();
    if (stroke == null || stroke.points.isEmpty) return;
    final page = bounds();
    canvas.clipRect(page);
    stroke.paint(canvas, page);
  }

  @override
  bool shouldRepaint(_LivePen old) => true;
}
