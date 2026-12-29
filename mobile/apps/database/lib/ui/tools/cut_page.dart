import 'package:dbui_components/dbui_components.dart';
import 'package:database/ui/tools/pdf_tool.dart';
import 'package:database/ui/tools/tool_page.dart';
import 'package:material_ui/material_ui.dart';

/// Cuts pages into halves or quarters, for books that were scanned two pages at a time.
class CutPage extends PdfToolPage {
  const CutPage({super.key, required super.file, required super.document});

  @override
  PdfTool get tool => PdfTool.cut;

  @override
  State<CutPage> createState() => _CutPageState();
}

class _CutPageState extends PdfToolState<CutPage> {
  int _page = 0;
  (int, int) _parts = (2, 1);
  bool _isAll = true;

  @override
  Widget build(BuildContext context) {
    final color = context.componentColors.warning;
    return ToolFrame(
      title: 'Cut Page',
      settings: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedComponent<(int, int)>(
            segments: const [
              ((2, 1), 'Left, right'),
              ((1, 2), 'Top, bottom'),
              ((2, 2), 'Quarters'),
            ],
            selected: _parts,
            onChanged: (parts) => setState(() => _parts = parts),
          ),
          if (pageCount > 1) ...[
            const SizedBox(height: 10),
            SettingLine(
              label: 'All pages',
              child: GlassSwitch(
                value: _isAll,
                onChanged: (value) => setState(() => _isAll = value),
              ),
            ),
          ],
        ],
      ),
      actionLabel: 'Cut',
      onAction: () => make('cut', {
        'columns': _parts.$1,
        'rows': _parts.$2,
        if (!_isAll) 'pages': [_page],
      }),
      body: PagedCanvas(
        images: images,
        page: _page,
        onPage: (page) => setState(() => _page = page),
        pickPage: pickPage,
        foreground: (context, page) => IgnorePointer(
          child: CustomPaint(
            size: Size.infinite,
            painter: _CutPainter(page, _parts, color),
          ),
        ),
      ),
    );
  }
}

class _CutPainter extends CustomPainter {
  _CutPainter(this.page, this.parts, this.color);

  final Rect page;
  final (int, int) parts;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    void line(Offset from, Offset to) {
      final length = (to - from).distance;
      final step = (to - from) / length;
      for (var at = 0.0; at < length; at += 13) {
        canvas.drawLine(
          from + step * at,
          from + step * (at + 7).clamp(0, length),
          paint,
        );
      }
    }

    if (parts.$1 == 2) line(page.topCenter, page.bottomCenter);
    if (parts.$2 == 2) line(page.centerLeft, page.centerRight);
  }

  @override
  bool shouldRepaint(_CutPainter oldDelegate) =>
      oldDelegate.page != page || oldDelegate.parts != parts;
}
