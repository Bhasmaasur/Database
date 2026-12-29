import 'dart:async';
import 'dart:typed_data';

import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:database/services/workbench/review.dart';
import 'package:database/ui/components/text_input_sheet.dart';
import 'package:database/ui/tools/pdf_tool.dart';
import 'package:database/ui/tools/read_pdf.dart';
import 'package:database/ui/tools/tool_page.dart';
import 'package:database/utils/bottom_sheet_illustration.dart';
import 'package:material_ui/material_ui.dart';

/// Blackens places, and takes out what is under them.
class RedactPage extends PdfToolPage {
  const RedactPage({super.key, required super.file, required super.document});

  @override
  PdfTool get tool => PdfTool.redact;

  @override
  State<RedactPage> createState() => _RedactPageState();
}

class _RedactPageState extends PdfToolState<RedactPage> {
  int _page = 0;
  List<(int, Rect)> _areas = [];
  final _undo = <List<(int, Rect)>>[];
  Offset? _from;
  Rect? _new;

  void _change(List<(int, Rect)> areas) => setState(() {
    _undo.add(_areas);
    _areas = areas;
  });

  void _onUp() {
    final area = _new;
    _from = null;
    _new = null;
    if (area == null || area.width < .008 || area.height < .004) {
      setState(() {});
      return;
    }
    _change([..._areas, (_page, area)]);
  }

  void _onTap(Offset place) {
    final left = _areas
        .where((area) => area.$1 != _page || !area.$2.contains(place))
        .toList();
    if (left.length != _areas.length) _change(left);
  }

  Future<void> _suggest() async {
    final page = _page;
    final result = await runJob(context, 'Checking page ${page + 1}…', (
      _,
    ) async {
      final boxes = <Rect>[];
      final kinds = <String>{};
      bool scanned = true;
      void add(Rect region, String kind) {
        final area = region
            .inflate(.002)
            .intersect(const Rect.fromLTWH(0, 0, 1, 1));
        if (!area.isFinite || area.isEmpty) return;
        if (boxes.any(
          (b) => b.contains(area.center) || area.contains(b.center),
        )) {
          return;
        }
        boxes.add(area);
        kinds.add(kind);
      }

      try {
        final layer = await document.letters(page);
        for (final hit in privateHits(layer.text)) {
          for (final area in layer.between(hit.start, hit.end - 1)) {
            add(area, hit.kind);
          }
        }
      } on Object {
        /* image-only pages can still be scanned */
      }
      final reader = ScanReader();
      try {
        final rows = await scanLines(document, page, reader);
        scanned = rows.isNotEmpty;
        for (final r in rows) {
          final hits = privateHits(r[4] as String);
          if (hits.isEmpty) continue;
          final area = Rect.fromLTRB(
            (r[0] as num).toDouble(),
            (r[1] as num).toDouble(),
            (r[2] as num).toDouble(),
            (r[3] as num).toDouble(),
          );
          if (boxes.any((b) => area.contains(b.center))) continue;
          add(area, hits.first.kind);
        }
      } on Object {
        scanned = false;
      } finally {
        await reader.close();
      }
      return (boxes, kinds, scanned);
    });
    if (result == null || !mounted) return;
    final (boxes, kinds, scanned) = result;
    if (boxes.isEmpty) {
      showToolMessage(
        context,
        scanned
            ? 'No common ID or contact patterns found. Check manually.'
            : 'No suggestions. OCR was inconclusive. Check manually.',
      );
      return;
    }
    final pending = [
      for (final b in boxes)
        if (!_areas.any((a) => a.$1 == page && a.$2.contains(b.center)))
          (page, b),
    ];
    if (pending.isEmpty) {
      showToolMessage(context, 'These areas are already marked.');
      return;
    }
    _change([..._areas, ...pending]);
    showToolMessage(
      context,
      '${kinds.join(", ")} · Review the boxes. OCR can mark entire lines.',
    );
  }

  Future<void> _find() async {
    String? words;
    await showTextInputSheet(
      context,
      title: 'Find and blacken',
      hintText: 'Name, number, address…',
      submitButtonLabel: 'Find all',
      textCapitalization: TextCapitalization.none,
      onSubmit: (value) async => words = value,
    );
    if (words == null || !mounted) return;
    final found = await runJob(
      context,
      'Searching…',
      (_) => document.search(words!),
    );
    if (found == null || !mounted) return;
    if (found.isEmpty) {
      showToolMessage(
        context,
        'Not found. Text in pictures has to be marked by hand.',
      );
      return;
    }
    final count = found.values.fold(0, (sum, places) => sum + places.length);
    _change([
      ..._areas,
      for (final MapEntry(key: page, value: places) in found.entries)
        for (final place in places) (page, place),
    ]);
    setState(() => _page = found.keys.first);
    showToolMessage(context, count == 1 ? 'Found once' : 'Found $count times');
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final count = _areas.length;
    return ToolFrame(
      title: 'Redact',
      canPop: _areas.isEmpty,
      actions: [
        RoundButtonComponent(
          icon: HugeIcon(
            icon: HugeIcons.strokeRoundedArrowTurnBackward,
            strokeWidth: 2,
            color: _undo.isEmpty ? colors.textLightest : null,
          ),
          tooltip: 'Undo',
          onTap: _undo.isEmpty
              ? null
              : () => setState(() => _areas = _undo.removeLast()),
        ),
        const SizedBox(width: 8),
        RoundButtonComponent(
          icon: const HugeIcon(
            icon: HugeIcons.strokeRoundedSearch01,
            strokeWidth: 2,
          ),
          tooltip: 'Find and blacken',
          onTap: _find,
        ),
      ],
      settings: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextButton(
            onPressed: _suggest,
            child: Text('Find private details on page ${_page + 1}'),
          ),
          Text(
            count == 0
                ? 'Check suggested boxes or draw your own. Scans may mark a whole line.'
                : '$count ${count == 1 ? 'place' : 'places'} marked. Tap one to remove it.',
            textAlign: TextAlign.center,
            style: TextStyles.mini.copyWith(color: colors.textLight),
          ),
        ],
      ),
      actionLabel: 'Blacken for good',
      onAction: count == 0 ? null : _save,
      body: PagedCanvas(
        images: images,
        page: _page,
        onPage: (page) => setState(() => _page = page),
        pickPage: pickPage,
        onDown: (place) => _from = place,
        onMove: (place) =>
            setState(() => _new = Rect.fromPoints(_from ?? place, place)),
        onUp: _onUp,
        onCancel: () => setState(() {
          _from = null;
          _new = null;
        }),
        onTap: _onTap,
        foreground: (context, page) => IgnorePointer(
          child: CustomPaint(
            size: Size.infinite,
            painter: _AreaPainter([
              for (final (index, area) in _areas)
                if (index == _page) area,
              ?_new,
            ], page),
          ),
        ),
      ),
    );
  }

  Future<void> _save() async {
    final isSure = await showBottomSheetComponent<bool>(
      context: context,
      builder: (context) => BottomSheetComponent(
        title: 'Blacken for good?',
        message:
            'The words and pictures under the black boxes are taken out of the file. They cannot '
            'be brought back.',
        illustration: DatabaseBottomSheetIllustration.danger(),
        actions: [
          ButtonComponent(
            label: 'Blacken',
            variant: ButtonComponentVariant.critical,
            shouldSurfaceExecutionStates: false,
            onTap: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
    if (isSure != true || !mounted) return;
    await make('redact', {
      'areas': Float64List.fromList([
        for (final (page, area) in _areas) ...[
          page.toDouble(),
          area.left,
          area.top,
          area.right,
          area.bottom,
        ],
      ]),
    });
  }
}

class _AreaPainter extends CustomPainter {
  _AreaPainter(this.areas, this.page);

  final List<Rect> areas;
  final Rect page;

  @override
  void paint(Canvas canvas, Size size) {
    for (final area in areas) {
      canvas.drawRect(
        Rect.fromLTRB(
          page.left + area.left * page.width,
          page.top + area.top * page.height,
          page.left + area.right * page.width,
          page.top + area.bottom * page.height,
        ),
        // A little is seen through until it is done.
        Paint()..color = Colors.black.withValues(alpha: .82),
      );
    }
  }

  @override
  bool shouldRepaint(_AreaPainter oldDelegate) => true;
}
