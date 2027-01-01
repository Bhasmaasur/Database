import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:database/services/pdf/pdf_engine.dart';
import 'package:database/ui/tools/organise_page.dart';
import 'package:database/ui/tools/pdf_tool.dart';
import 'package:database/ui/tools/tool_page.dart';
import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:material_ui/material_ui.dart';

/// Something that was drawn on a page. Places are fractions of the page, and sizes of its width.
sealed class Mark {
  final int page;
  final Color color;

  const Mark(this.page, this.color);

  void paint(Canvas canvas, Rect page);

  /// Whether the eraser touches it.
  bool isAt(Offset place, Size page);
}

Offset _at(Offset place, Rect page) => Offset(
  page.left + place.dx * page.width,
  page.top + place.dy * page.height,
);

double _distance(Offset place, Offset from, Offset to, Size page) {
  Offset scaled(Offset at) => Offset(at.dx, at.dy * page.height / page.width);
  final (p, a, b) = (scaled(place), scaled(from), scaled(to));
  final along = b - a;
  final length = along.distanceSquared;
  final t = length == 0
      ? 0.0
      : (((p - a).dx * along.dx + (p - a).dy * along.dy) / length).clamp(
          0.0,
          1.0,
        );
  return (p - (a + along * t)).distance;
}

class InkMark extends Mark {
  final List<Offset> points;
  final double width;
  final double opacity;

  const InkMark(
    super.page,
    super.color, {
    required this.points,
    required this.width,
    this.opacity = 1,
  });

  @override
  void paint(Canvas canvas, Rect page, {bool dark = false}) {
    final path = Path();
    final first = _at(points.first, page);
    path.moveTo(first.dx, first.dy);
    if (points.length < 3) {
      final last = _at(points.last, page);
      path.lineTo(last.dx + .01, last.dy);
    }
    // Round through the middles between the points
    for (var i = 1; i < points.length - 1; i++) {
      final point = _at(points[i], page);
      final next = _at(points[i + 1], page);
      final middle = (point + next) / 2;
      path.quadraticBezierTo(point.dx, point.dy, middle.dx, middle.dy);
    }
    if (points.length >= 3) {
      final last = _at(points.last, page);
      path.lineTo(last.dx, last.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = (dark ? Color.lerp(color, Colors.white, .40)! : color)
            .withValues(alpha: opacity)
        ..blendMode = opacity == 1
            ? BlendMode.srcOver
            : dark
            ? BlendMode.screen
            : BlendMode.multiply
        ..style = PaintingStyle.stroke
        ..strokeWidth = width * page.width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool isAt(Offset place, Size page) {
    for (var i = 0; i < points.length; i++) {
      final to = points[math.min(i + 1, points.length - 1)];
      if (_distance(place, points[i], to, page) < width / 2 + .02) return true;
    }
    return false;
  }
}

enum LineKind { highlight, underline, strike }

/// Lines of text that are marked.
class TextMark extends Mark {
  final LineKind kind;
  final List<Rect> lines;

  const TextMark(super.page, super.color, this.kind, this.lines);

  @override
  void paint(Canvas canvas, Rect page) {
    for (final line in lines) {
      final place = Rect.fromPoints(
        _at(line.topLeft, page),
        _at(line.bottomRight, page),
      );
      switch (kind) {
        case LineKind.highlight:
          canvas.drawRRect(
            RRect.fromRectAndRadius(place, Radius.circular(place.height * .2)),
            Paint()
              ..color = color.withValues(alpha: .5)
              ..blendMode = BlendMode.multiply,
          );
        case LineKind.underline || LineKind.strike:
          final y = kind == LineKind.underline
              ? place.bottom - place.height * .08
              : place.center.dy + place.height * .04;
          canvas.drawLine(
            Offset(place.left, y),
            Offset(place.right, y),
            Paint()
              ..color = color
              ..strokeWidth = place.height * .07,
          );
      }
    }
  }

  @override
  bool isAt(Offset place, Size page) =>
      lines.any((line) => line.inflate(.008).contains(place));
}

enum ShapeKind { rectangle, ellipse, line, arrow }

class ShapeMark extends Mark {
  final ShapeKind kind;
  final Offset from;
  final Offset to;
  final double width;

  const ShapeMark(
    super.page,
    super.color, {
    required this.kind,
    required this.from,
    required this.to,
    required this.width,
  });

  @override
  void paint(Canvas canvas, Rect page) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width * page.width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.miter;
    final (a, b) = (_at(from, page), _at(to, page));
    switch (kind) {
      case ShapeKind.rectangle:
        canvas.drawRect(Rect.fromPoints(a, b), paint);
      case ShapeKind.ellipse:
        canvas.drawOval(Rect.fromPoints(a, b), paint);
      case ShapeKind.line:
        canvas.drawLine(a, b, paint);
      case ShapeKind.arrow:
        canvas.drawLine(a, b, paint);
        final angle = (b - a).direction;
        final head = paint.strokeWidth * 6;
        for (final turn in [2.6, -2.6]) {
          canvas.drawLine(
            b,
            b + Offset.fromDirection(angle + turn, head),
            paint,
          );
        }
    }
  }

  @override
  bool isAt(Offset place, Size page) {
    final reach = width / 2 + .02;
    if (kind == ShapeKind.line || kind == ShapeKind.arrow) {
      return _distance(place, from, to, page) < reach;
    }
    final box = Rect.fromPoints(from, to);
    return box.inflate(reach).contains(place) &&
        !box.deflate(math.min(reach, box.shortestSide / 2)).contains(place);
  }
}

/// Text written on a page, around a middle.
class NoteMark extends Mark {
  final String text;
  final Offset middle;

  /// Of the letters
  final double size;

  const NoteMark(
    super.page,
    super.color, {
    required this.text,
    required this.middle,
    required this.size,
  });

  TextPainter layout(double pageWidth) => TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyles.body.copyWith(
        color: color,
        fontSize: size * pageWidth,
        height: 1.25,
      ),
    ),
    textDirection: TextDirection.ltr,
    textScaler: TextScaler.noScaling,
  )..layout(maxWidth: pageWidth * .94);

  @override
  void paint(Canvas canvas, Rect page) {
    final painter = layout(page.width);
    painter.paint(canvas, _at(middle, page) - painter.size.center(Offset.zero));
    painter.dispose();
  }

  Rect box(Size page) {
    final painter = layout(page.width);
    final box = Rect.fromCenter(
      center: middle,
      width: painter.width / page.width,
      height: painter.height / page.height,
    );
    painter.dispose();
    return box;
  }

  @override
  bool isAt(Offset place, Size page) => box(page).inflate(.015).contains(place);

  NoteMark copyWith({
    String? text,
    Offset? middle,
    double? size,
    Color? color,
  }) => NoteMark(
    page,
    color ?? this.color,
    text: text ?? this.text,
    middle: middle ?? this.middle,
    size: size ?? this.size,
  );
}

enum _Tool {
  pen('Pen', HugeIcons.strokeRoundedPen01),
  highlight('Marker', HugeIcons.strokeRoundedHighlighter),
  underline('Underline', HugeIcons.strokeRoundedTextUnderline),
  strike('Strike', HugeIcons.strokeRoundedTextStrikethrough),
  text('Text', HugeIcons.strokeRoundedText),
  arrow('Arrow', HugeIcons.strokeRoundedArrowUpRight01),
  rectangle('Box', HugeIcons.strokeRoundedSquare),
  ellipse('Circle', HugeIcons.strokeRoundedCircle),
  line('Line', HugeIcons.strokeRoundedSolidLine01),
  eraser('Eraser', HugeIcons.strokeRoundedEraser);

  final String label;
  final List<List<dynamic>> icon;

  const _Tool(this.label, this.icon);

  LineKind? get lineKind => switch (this) {
    highlight => LineKind.highlight,
    underline => LineKind.underline,
    strike => LineKind.strike,
    _ => null,
  };

  ShapeKind? get shape => switch (this) {
    arrow => ShapeKind.arrow,
    rectangle => ShapeKind.rectangle,
    ellipse => ShapeKind.ellipse,
    line => ShapeKind.line,
    _ => null,
  };
}

/// Drawing, marking and writing on a document.
class AnnotatePage extends PdfToolPage {
  const AnnotatePage({super.key, required super.file, required super.document});

  @override
  PdfTool get tool => PdfTool.annotate;

  @override
  State<AnnotatePage> createState() => _AnnotatePageState();
}

class _AnnotatePageState extends PdfToolState<AnnotatePage> {
  int _page = 0;
  _Tool _tool = _Tool.pen;
  Color _color = toolColors[1];
  Color _marker = toolColors[3];
  double _width = 4;
  double _letters = 16;

  List<Mark> _marks = [];
  final _undo = <List<Mark>>[];
  final _redo = <List<Mark>>[];

  /// What the finger is drawing now
  Mark? _new;
  final _texts = <int, Future<PageText>>{};
  PageText? _text;
  int? _firstLetter;
  Offset _start = Offset.zero;
  NoteMark? _moved;
  bool _isErasing = false;

  Size get _size => document.pages[_page];

  @override
  void initState() {
    super.initState();
    unawaited(_readText());
  }

  Future<void> _readText() async {
    final page = _page;
    _text = null;
    try {
      final text = await (_texts[page] ??= document.letters(page));
      if (mounted && page == _page) _text = text;
    } on Exception catch (_) {
      // Marked freely then
    }
  }

  void _open(int page) {
    setState(() => _page = page);
    unawaited(_readText());
  }

  void _change(List<Mark> marks) => setState(() {
    _undo.add(_marks);
    _redo.clear();
    _marks = marks;
  });

  void _go(List<List<Mark>> from, List<List<Mark>> to) => setState(() {
    to.add(_marks);
    _marks = from.removeLast();
  });

  double get _line => _width / 595;

  void _onDown(Offset place) {
    _start = place;
    final lineKind = _tool.lineKind;
    final text = _text;
    if (_tool == _Tool.eraser) {
      _isErasing = false;
      _erase(place);
    } else if (_tool == _Tool.text) {
      _moved = _marks
          .whereType<NoteMark>()
          .where((mark) => mark.page == _page && mark.isAt(place, _size))
          .lastOrNull;
    } else if (lineKind != null && text != null && !text.isEmpty) {
      _firstLetter = text.nearest(place);
      if (_firstLetter case final first?) {
        setState(
          () => _new = TextMark(
            _page,
            _markColor,
            lineKind,
            text.between(first, first),
          ),
        );
      }
    } else if (_tool.shape case final shape?) {
      setState(
        () => _new = ShapeMark(
          _page,
          _color,
          kind: shape,
          from: place,
          to: place,
          width: _line,
        ),
      );
    } else {
      final isMarker = _tool == _Tool.highlight;
      setState(
        () => _new = InkMark(
          _page,
          isMarker ? _marker : _color,
          points: [place],
          width: isMarker ? .028 : _line,
          opacity: isMarker ? .5 : 1,
        ),
      );
    }
  }

  Color get _markColor => _tool == _Tool.highlight ? _marker : _color;

  void _onMove(Offset place) {
    if (_tool == _Tool.eraser) return _erase(place);
    if (_moved case final moved?) {
      setState(() {
        final now = moved.copyWith(middle: moved.middle + place - _start);
        _new = now;
      });
      return;
    }
    setState(() {
      _new = switch (_new) {
        final InkMark ink => InkMark(
          ink.page,
          ink.color,
          points: [
            ...ink.points,
            if ((place - ink.points.last).distance > .0015) place,
          ],
          width: ink.width,
          opacity: ink.opacity,
        ),
        final TextMark mark => TextMark(
          mark.page,
          mark.color,
          mark.kind,
          _text!.between(_firstLetter!, _text!.nearest(place) ?? _firstLetter!),
        ),
        final ShapeMark shape => ShapeMark(
          shape.page,
          shape.color,
          kind: shape.kind,
          from: shape.from,
          to: place,
          width: shape.width,
        ),
        _ => _new,
      };
    });
  }

  void _onUp() {
    final mark = _new;
    final moved = _moved;
    _new = null;
    _moved = null;
    if (mark == null) return;
    if (moved != null) {
      _change([for (final other in _marks) other == moved ? mark : other]);
      return;
    }
    // A shape of nothing is a tap.
    if (mark is ShapeMark && (mark.to - mark.from).distance < .01) {
      setState(() {});
      return;
    }
    _change([..._marks, mark]);
  }

  void _onCancel() => setState(() {
    _new = null;
    _moved = null;
  });

  void _erase(Offset place) {
    final left = _marks
        .where((mark) => mark.page != _page || !mark.isAt(place, _size))
        .toList();
    if (left.length == _marks.length) return;
    // One stroke of the eraser is one step.
    if (_isErasing) {
      setState(() => _marks = left);
    } else {
      _isErasing = true;
      _change(left);
    }
  }

  Future<void> _onTap(Offset place) async {
    if (_tool != _Tool.text) return;
    final known = _marks
        .whereType<NoteMark>()
        .where((mark) => mark.page == _page && mark.isAt(place, _size))
        .lastOrNull;
    final text = await askForText(context, initial: known?.text);
    if (text == null || !mounted) return;
    if (known != null) {
      _change([
        for (final mark in _marks)
          if (mark != known)
            mark
          else if (text.trim().isNotEmpty)
            known.copyWith(text: text.trim()),
      ]);
    } else if (text.trim().isNotEmpty) {
      _change([
        ..._marks,
        NoteMark(
          _page,
          _color,
          text: text.trim(),
          middle: place,
          size: _letters / 595,
        ),
      ]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final marks = [
      for (final mark in _marks)
        if (mark.page == _page && mark != _moved) mark,
      if (_moved != null && _new == null) _moved!,
      ?_new,
    ];
    Widget step(String tooltip, List<List<dynamic>> icon, VoidCallback? go) =>
        RoundButtonComponent(
          icon: HugeIcon(
            icon: icon,
            strokeWidth: 2,
            color: go == null ? colors.textLightest : null,
          ),
          tooltip: tooltip,
          onTap: go,
        );
    return ToolFrame(
      title: 'Annotate',
      canPop: _marks.isEmpty,
      actions: [
        step(
          'Undo',
          HugeIcons.strokeRoundedArrowTurnBackward,
          _undo.isEmpty ? null : () => _go(_undo, _redo),
        ),
        const SizedBox(width: 8),
        step(
          'Redo',
          HugeIcons.strokeRoundedArrowTurnForward,
          _redo.isEmpty ? null : () => _go(_redo, _undo),
        ),
      ],
      settings: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 58,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final tool in _Tool.values)
                  SizedBox(
                    width: 66,
                    child: ToolButton(
                      icon: tool.icon,
                      label: tool.label,
                      isChosen: tool == _tool,
                      onTap: () => setState(() => _tool = tool),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (_tool == _Tool.eraser)
            SizedBox(
              height: 36,
              child: Center(
                child: Text(
                  'Wipe over what you drew here',
                  style: TextStyles.mini.copyWith(color: colors.textLight),
                ),
              ),
            )
          else
            ColorRow(
              color: _markColor,
              onChanged: (color) => setState(() {
                _tool == _Tool.highlight ? _marker = color : _color = color;
              }),
            ),
          if (_tool == _Tool.pen || _tool.shape != null)
            SettingSlider(
              label: 'Width',
              value: _width,
              min: 1,
              max: 16,
              describe: (value) => '${value.round()}',
              onChanged: (value) => setState(() => _width = value),
            )
          else if (_tool == _Tool.text)
            SettingSlider(
              label: 'Size',
              value: _letters,
              min: 8,
              max: 60,
              describe: (value) => '${value.round()}',
              onChanged: (value) => setState(() => _letters = value),
            ),
        ],
      ),
      actionLabel: 'Done',
      onAction: _marks.isEmpty ? null : _save,
      body: PagedCanvas(
        images: images,
        page: _page,
        onPage: _open,
        pickPage: pickPage,
        onDown: _onDown,
        onMove: _onMove,
        onUp: _onUp,
        onCancel: _onCancel,
        onTap: _onTap,
        foreground: (context, page) => IgnorePointer(
          child: CustomPaint(
            size: Size.infinite,
            painter: _MarksPainter(marks, page),
          ),
        ),
      ),
    );
  }

  Future<void> _save() async {
    final pictures = <File>[];
    try {
      final marks = [for (final mark in _marks) await _toTool(mark, pictures)];
      if (!mounted) return;
      await make('annotate', {'marks': marks});
    } finally {
      deleteLater(pictures);
    }
  }

  Float64List _points(Iterable<Offset> points) => Float64List.fromList([
    for (final point in points) ...[point.dx, point.dy],
  ]);

  Future<Map<String, Object?>> _toTool(Mark mark, List<File> pictures) async {
    final color = mark.color.toARGB32();
    switch (mark) {
      case InkMark():
        return {
          'kind': 'ink',
          'page': mark.page,
          'points': _points(
            mark.points.length == 1
                ? [mark.points.single, mark.points.single]
                : mark.points,
          ),
          'width': mark.width,
          'opacity': mark.opacity,
          'color': color,
        };
      case TextMark():
        return {
          'kind': mark.kind.name,
          'page': mark.page,
          'points': _points([
            for (final line in mark.lines) ...[line.topLeft, line.bottomRight],
          ]),
          'opacity': mark.kind == LineKind.highlight ? .5 : 1.0,
          'color': color,
        };
      case ShapeMark():
        return {
          'kind': mark.kind.name,
          'page': mark.page,
          'points': _points([mark.from, mark.to]),
          'width': mark.width,
          'color': color,
        };
      case NoteMark():
        // As a picture, so that every language and emoji looks the same everywhere.
        const pageWidth = 1000.0;
        final painter = mark.layout(pageWidth);
        final size = painter.size + const Offset(8, 8);
        final picture = await savePicture(
          size,
          (size.width * 2.4).ceil().clamp(1, 3600),
          (canvas, _) => painter.paint(canvas, const Offset(4, 4)),
        );
        painter.dispose();
        pictures.add(picture);
        return {
          'kind': 'picture',
          'pages': [mark.page],
          'image': picture.path,
          'x': mark.middle.dx,
          'y': mark.middle.dy,
          'width': size.width / pageWidth,
          'height': size.height / pageWidth,
        };
    }
  }
}

class _MarksPainter extends CustomPainter {
  _MarksPainter(this.marks, this.page);

  final List<Mark> marks;
  final Rect page;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(page);
    for (final mark in marks) {
      mark.paint(canvas, page);
    }
  }

  @override
  bool shouldRepaint(_MarksPainter oldDelegate) => true;
}

/// Asks for a few lines. Null if the user does not want to after all.
Future<String?> askForText(BuildContext context, {String? initial}) {
  final controller = TextEditingController(text: initial);
  return showBottomSheetComponent<String>(
    context: context,
    builder: (context) => BottomSheetComponent(
      title: 'Text',
      isKeyboardAware: true,
      content: TextInputComponent(
        controller: controller,
        hintText: 'Write something',
        autofocus: true,
        minLines: 2,
        maxLines: 6,
        keyboardType: TextInputType.multiline,
        textCapitalization: TextCapitalization.sentences,
      ),
      actions: [
        ButtonComponent(
          label: 'Done',
          shouldSurfaceExecutionStates: false,
          onTap: () => Navigator.of(context).pop(controller.text),
        ),
      ],
    ),
  );
}
