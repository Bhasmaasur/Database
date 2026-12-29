import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:vault_ui/utils/toast_util.dart';
import 'package:database/ui/tools/pdf_tool.dart';
import 'package:database/ui/tools/tool_page.dart';
import 'package:material_ui/material_ui.dart';

/// A signature as a picture with a clear background. Only kept while the app is open.
class Signature {
  final File file;
  final ui.Image image;

  const Signature(this.file, this.image);

  double get shape => image.height / image.width;

  static Signature? last;
}

class _Placed {
  final Signature signature;
  final int page;
  Offset middle;
  double width;

  _Placed(this.signature, this.page, this.middle, this.width);
}

/// Signs a document by hand.
class SignPage extends PdfToolPage {
  const SignPage({super.key, required super.file, required super.document});

  @override
  PdfTool get tool => PdfTool.sign;

  @override
  State<SignPage> createState() => _SignPageState();
}

class _SignPageState extends PdfToolState<SignPage> {
  int _page = 0;
  final _placed = <_Placed>[];
  _Placed? _chosen;

  @override
  void initState() {
    super.initState();
    _page = pageCount - 1;
    if (Signature.last == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _draw());
    }
  }

  Future<void> _draw() async {
    final signature = await showBottomSheetComponent<Signature>(
      context: context,
      enableDrag: false,
      builder: (_) => const _SignatureSheet(),
    );
    if (signature == null || !mounted) return;
    Signature.last = signature;
    _place(signature, const Offset(.68, .8));
  }

  void _place(Signature signature, Offset middle) {
    final width = math.min(.34, .16 / signature.shape);
    setState(() {
      _chosen = _Placed(signature, _page, middle, width);
      _placed.add(_chosen!);
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return ToolFrame(
      title: 'E-Signature',
      canPop: _placed.isEmpty,
      actions: [
        RoundButtonComponent(
          icon: const HugeIcon(
            icon: HugeIcons.strokeRoundedPen01,
            strokeWidth: 1.9,
          ),
          tooltip: 'New signature',
          onTap: _draw,
        ),
      ],
      settings: Text(
        _placed.isEmpty
            ? Signature.last == null
                  ? 'Draw your signature with the pen above'
                  : 'Tap where you want to sign'
            : 'Drag it to its place, and its corner to change the size. Tap to sign once more.',
        textAlign: TextAlign.center,
        style: TextStyles.mini.copyWith(color: colors.textLight),
      ),
      actionLabel: 'Sign',
      onAction: _placed.isEmpty ? null : _save,
      body: PagedCanvas(
        images: images,
        page: _page,
        onPage: (page) => setState(() {
          _page = page;
          _chosen = null;
        }),
        pickPage: pickPage,
        onTap: (place) {
          final signature = Signature.last;
          if (_chosen != null) {
            setState(() => _chosen = null);
          } else if (signature != null) {
            _place(signature, place);
          } else {
            unawaited(_draw());
          }
        },
        foreground: (context, page) => Stack(
          clipBehavior: Clip.none,
          children: [
            for (final placed in _placed)
              if (placed.page == _page) _signature(placed, page),
          ],
        ),
      ),
    );
  }

  Widget _signature(_Placed placed, Rect page) {
    const edge = 18.0;
    final colors = context.componentColors;
    final isChosen = placed == _chosen;
    final width = placed.width * page.width;
    final height = width * placed.signature.shape;
    final middle = Offset(
      page.left + placed.middle.dx * page.width,
      page.top + placed.middle.dy * page.height,
    );
    Offset fraction(Offset by) =>
        Offset(by.dx / page.width, by.dy / page.height);
    Widget handle(
      String label,
      Color color,
      List<List<dynamic>> icon, {
      VoidCallback? onTap,
      void Function(Offset by)? onDrag,
    }) => Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        onPanUpdate: onDrag == null ? null : (details) => onDrag(details.delta),
        child: Container(
          width: edge * 2,
          height: edge * 2,
          alignment: Alignment.center,
          child: Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color,
              border: Border.all(color: Colors.white, width: 2),
              boxShadow: Shadows.soft,
            ),
            child: HugeIcon(
              icon: icon,
              color: Colors.white,
              size: 13,
              strokeWidth: 2.6,
            ),
          ),
        ),
      ),
    );
    return Positioned(
      left: middle.dx - width / 2 - edge,
      top: middle.dy - height / 2 - edge,
      width: width + 2 * edge,
      height: height + 2 * edge,
      child: Stack(
        children: [
          Positioned.fill(
            child: Padding(
              padding: const EdgeInsets.all(edge),
              child: Semantics(
                label: 'Signature',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () =>
                      setState(() => _chosen = isChosen ? null : placed),
                  onPanStart: (_) => setState(() => _chosen = placed),
                  onPanUpdate: (details) => setState(() {
                    final next = placed.middle + fraction(details.delta);
                    placed.middle = Offset(
                      next.dx.clamp(0, 1),
                      next.dy.clamp(0, 1),
                    );
                  }),
                  child: DecoratedBox(
                    position: DecorationPosition.foreground,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: colors.primary.withValues(
                          alpha: isChosen ? 1 : 0,
                        ),
                        width: 1.6,
                      ),
                    ),
                    child: RawImage(
                      image: placed.signature.image.clone(),
                      fit: BoxFit.fill,
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (isChosen) ...[
            Positioned(
              right: 0,
              top: 0,
              child: handle(
                'Remove signature',
                colors.warning,
                HugeIcons.strokeRoundedCancel01,
                onTap: () => setState(() {
                  _placed.remove(placed);
                  _chosen = null;
                }),
              ),
            ),
            Positioned(
              right: 0,
              bottom: 0,
              child: handle(
                'Change size',
                colors.primary,
                HugeIcons.strokeRoundedArrowDiagonal,
                onDrag: (by) => setState(() {
                  // The upper left corner stays where it is.
                  final before = placed.width;
                  placed.width = (before + by.dx / page.width).clamp(.08, .95);
                  final more = placed.width - before;
                  placed.middle += Offset(
                    more / 2,
                    more *
                        placed.signature.shape /
                        2 *
                        page.width /
                        page.height,
                  );
                }),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _save() => make('stamp', {
    'stamps': [
      for (final placed in _placed)
        {
          'image': placed.signature.file.path,
          'pages': [placed.page],
          'x': placed.middle.dx,
          'y': placed.middle.dy,
          'width': placed.width,
          'height': placed.width * placed.signature.shape,
        },
    ],
  });
}

enum _SignatureKind { draw, type }

class _SignatureSheet extends StatefulWidget {
  const _SignatureSheet();

  @override
  State<_SignatureSheet> createState() => _SignatureSheetState();
}

class _SignatureSheetState extends State<_SignatureSheet> {
  static const _inks = [
    Color(0xFF16181D),
    Color(0xFF0A3FB5),
    Color(0xFFB3261E),
  ];

  _SignatureKind _kind = _SignatureKind.draw;
  Color _ink = _inks[1];
  final _strokes = <List<(Offset, double)>>[];
  final _name = TextEditingController();
  Offset? _last;
  Duration _lastTime = Duration.zero;
  double _pen = 3;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _add(PointerEvent event) {
    // Thinner when the pen is fast, like ink
    final last = _last;
    if (last != null) {
      final time = (event.timeStamp - _lastTime).inMicroseconds / 1000;
      final speed = (event.localPosition - last).distance / math.max(time, 1);
      _pen += ((4.6 - speed * 1.5).clamp(1.5, 4.6) - _pen) * .28;
    }
    _last = event.localPosition;
    _lastTime = event.timeStamp;
    setState(() => _strokes.last.add((event.localPosition, _pen)));
  }

  bool get _isEmpty => _kind == _SignatureKind.draw
      ? _strokes.isEmpty
      : _name.text.trim().isEmpty;

  TextPainter _written() => TextPainter(
    text: TextSpan(
      text: _name.text.trim(),
      style: TextStyle(
        fontFamily: 'Caveat',
        package: 'dbui_components',
        fontSize: 64,
        height: 1.2,
        color: _ink,
      ),
    ),
    textDirection: TextDirection.ltr,
    textScaler: TextScaler.noScaling,
  )..layout();

  Future<void> _done() async {
    final Size size;
    final void Function(Canvas, Size) paint;
    if (_kind == _SignatureKind.type) {
      final painter = _written();
      size = painter.size + const Offset(16, 4);
      paint = (canvas, _) => painter.paint(canvas, const Offset(8, 2));
    } else {
      final points = [for (final stroke in _strokes) ...stroke];
      if (points.length < 4) {
        showShortToast(context, 'That is too short for a signature');
        return;
      }
      var box = points.first.$1 & Size.zero;
      for (final (point, _) in points) {
        box = box.expandToInclude(point & Size.zero);
      }
      box = box.inflate(6);
      size = box.size;
      paint = (canvas, _) {
        canvas.translate(-box.left, -box.top);
        paintInk(canvas, _strokes, _ink);
      };
    }
    final width = (size.width * 5).clamp(400, 2000).round();
    final file = await savePicture(size, width, paint);
    final codec = await ui.instantiateImageCodec(await file.readAsBytes());
    final image = (await codec.getNextFrame()).image;
    if (mounted) Navigator.of(context).pop(Signature(file, image));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return BottomSheetComponent(
      title: 'Your signature',
      isKeyboardAware: true,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedComponent<_SignatureKind>(
            segments: const [
              (_SignatureKind.draw, 'Draw'),
              (_SignatureKind.type, 'Type'),
            ],
            selected: _kind,
            onChanged: (kind) => setState(() => _kind = kind),
          ),
          const SizedBox(height: 14),
          Container(
            height: 190,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: colors.textBase.withValues(alpha: .1)),
            ),
            child: _kind == _SignatureKind.draw ? _pad() : _typed(),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              for (final ink in _inks)
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: SizedBox(
                    width: 38,
                    child: ColorRow(
                      color: _ink,
                      colors: [ink],
                      onChanged: (ink) => setState(() => _ink = ink),
                    ),
                  ),
                ),
              const Spacer(),
              if (_kind == _SignatureKind.draw && _strokes.isNotEmpty)
                GlassTextButton(
                  label: 'Clear',
                  onTap: () => setState(_strokes.clear),
                ),
            ],
          ),
        ],
      ),
      actions: [
        ButtonComponent(
          label: 'Use',
          isDisabled: _isEmpty,
          shouldSurfaceExecutionStates: false,
          onTap: _isEmpty ? null : _done,
        ),
      ],
    );
  }

  Widget _pad() => Semantics(
    label: 'Draw here',
    child: Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (event) {
        _last = null;
        _pen = 3;
        _strokes.add([]);
        _add(event);
      },
      onPointerMove: _add,
      child: CustomPaint(
        size: Size.infinite,
        painter: _InkPainter(_strokes, _ink, isEmpty: _strokes.isEmpty),
      ),
    ),
  );

  Widget _typed() => Column(
    children: [
      Expanded(
        child: Center(
          child: FittedBox(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                _name.text.trim().isEmpty ? 'Your name' : _name.text.trim(),
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  fontFamily: 'Caveat',
                  package: 'dbui_components',
                  fontSize: 64,
                  height: 1.2,
                  color: _name.text.trim().isEmpty
                      ? const Color(0xFFD0D0D6)
                      : _ink,
                ),
              ),
            ),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.all(12),
        child: TextInputComponent(
          controller: _name,
          hintText: 'Your name',
          textCapitalization: TextCapitalization.words,
          onChanged: (_) => setState(() {}),
        ),
      ),
    ],
  );
}

/// Draws strokes whose width changes along the way.
void paintInk(
  Canvas canvas,
  List<List<(Offset, double)>> strokes,
  Color color,
) {
  final paint = Paint()
    ..color = color
    ..strokeCap = StrokeCap.round;
  for (final stroke in strokes) {
    if (stroke.length == 1) {
      canvas.drawCircle(stroke.single.$1, 2.2, paint);
      continue;
    }
    // Through the middles between the points, in small steps
    var from = stroke.first.$1;
    for (var i = 1; i < stroke.length; i++) {
      final (point, _) = stroke[i - 1];
      final (next, width) = stroke[i];
      final to = i == stroke.length - 1 ? next : (point + next) / 2;
      const steps = 6;
      var last = from;
      for (var step = 1; step <= steps; step++) {
        final t = step / steps;
        final at = Offset.lerp(
          Offset.lerp(from, point, t),
          Offset.lerp(point, to, t),
          t,
        )!;
        canvas.drawLine(
          last,
          at,
          paint..strokeWidth = ui.lerpDouble(stroke[i - 1].$2, width, t)!,
        );
        last = at;
      }
      from = to;
    }
  }
}

class _InkPainter extends CustomPainter {
  _InkPainter(this.strokes, this.color, {required this.isEmpty});

  final List<List<(Offset, double)>> strokes;
  final Color color;
  final bool isEmpty;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawLine(
      Offset(24, size.height * .76),
      Offset(size.width - 24, size.height * .76),
      Paint()
        ..color = const Color(0xFFD8D8DE)
        ..strokeWidth = 1.2,
    );
    paintInk(canvas, strokes, color);
  }

  @override
  bool shouldRepaint(_InkPainter oldDelegate) => true;
}
