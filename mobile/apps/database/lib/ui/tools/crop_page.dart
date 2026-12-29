import 'package:dbui_components/dbui_components.dart';
import 'package:database/ui/tools/pdf_tool.dart';
import 'package:database/ui/tools/tool_page.dart';
import 'package:material_ui/material_ui.dart';

/// Leaves only a part of the pages to be seen.
class CropPage extends PdfToolPage {
  const CropPage({super.key, required super.file, required super.document});

  @override
  PdfTool get tool => PdfTool.crop;

  @override
  State<CropPage> createState() => _CropPageState();
}

class _CropPageState extends PdfToolState<CropPage> {
  static const _smallest = .08;

  int _page = 0;
  bool _isAll = true;
  Rect _frame = const Rect.fromLTRB(.08, .06, .92, .94);

  /// Which sides follow the finger: -1 for left or top, 1 for right or bottom.
  (int, int)? _side;
  Offset _last = Offset.zero;

  void _onDown(Offset place) {
    int side(double at, double from, double to) {
      final reach = ((to - from) * .3).clamp(.03, .12);
      if ((at - from).abs() < reach) return -1;
      if ((at - to).abs() < reach) return 1;
      return 0;
    }

    _last = place;
    _side = (
      side(place.dx, _frame.left, _frame.right),
      side(place.dy, _frame.top, _frame.bottom),
    );
  }

  void _onMove(Offset place) {
    final side = _side;
    if (side == null) return;
    final by = place - _last;
    _last = place;
    setState(() {
      if (side == (0, 0)) {
        final x = by.dx.clamp(-_frame.left, 1 - _frame.right);
        final y = by.dy.clamp(-_frame.top, 1 - _frame.bottom);
        _frame = _frame.translate(x, y);
        return;
      }
      _frame = Rect.fromLTRB(
        side.$1 < 0 ? place.dx.clamp(0, _frame.right - _smallest) : _frame.left,
        side.$2 < 0 ? place.dy.clamp(0, _frame.bottom - _smallest) : _frame.top,
        side.$1 > 0 ? place.dx.clamp(_frame.left + _smallest, 1) : _frame.right,
        side.$2 > 0 ? place.dy.clamp(_frame.top + _smallest, 1) : _frame.bottom,
      );
    });
  }

  @override
  Widget build(BuildContext context) => ToolFrame(
    title: 'Crop Page',
    settings: pageCount < 2
        ? null
        : SettingLine(
            label: 'All pages',
            child: GlassSwitch(
              value: _isAll,
              onChanged: (value) => setState(() => _isAll = value),
            ),
          ),
    actionLabel: 'Crop',
    onAction: () => make('crop', {
      'place': [_frame.left, _frame.top, _frame.right, _frame.bottom],
      if (!_isAll) 'pages': [_page],
    }),
    body: PagedCanvas(
      images: images,
      page: _page,
      onPage: (page) => setState(() => _page = page),
      pickPage: pickPage,
      onDown: _onDown,
      onMove: _onMove,
      onUp: () => _side = null,
      onCancel: () => _side = null,
      foreground: (context, page) => IgnorePointer(
        child: CustomPaint(
          size: Size.infinite,
          painter: _FramePainter(page, _frame),
        ),
      ),
    ),
  );
}

class _FramePainter extends CustomPainter {
  _FramePainter(this.page, this.frame);

  final Rect page;
  final Rect frame;

  @override
  void paint(Canvas canvas, Size size) {
    final inside = Rect.fromLTRB(
      page.left + frame.left * page.width,
      page.top + frame.top * page.height,
      page.left + frame.right * page.width,
      page.top + frame.bottom * page.height,
    );
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRect(page),
        Path()..addRect(inside),
      ),
      Paint()..color = Colors.black.withValues(alpha: .5),
    );
    final thin = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawRect(inside, thin);
    final faint = Paint()
      ..color = Colors.black.withValues(alpha: .16)
      ..strokeWidth = .8;
    for (final part in [1 / 3, 2 / 3]) {
      final x = inside.left + inside.width * part;
      final y = inside.top + inside.height * part;
      canvas
        ..drawLine(Offset(x, inside.top), Offset(x, inside.bottom), faint)
        ..drawLine(Offset(inside.left, y), Offset(inside.right, y), faint);
    }
    // Corners to hold
    final thick = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final dark = Paint()
      ..color = Colors.black.withValues(alpha: .35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final (corner, x, y) in [
      (inside.topLeft, 1, 1),
      (inside.topRight, -1, 1),
      (inside.bottomLeft, 1, -1),
      (inside.bottomRight, -1, -1),
    ]) {
      final path = Path()
        ..moveTo(corner.dx, corner.dy + 20 * y)
        ..lineTo(corner.dx, corner.dy)
        ..lineTo(corner.dx + 20 * x, corner.dy);
      canvas
        ..drawPath(path, dark)
        ..drawPath(path, thick);
    }
  }

  @override
  bool shouldRepaint(_FramePainter oldDelegate) =>
      oldDelegate.page != page || oldDelegate.frame != frame;
}
