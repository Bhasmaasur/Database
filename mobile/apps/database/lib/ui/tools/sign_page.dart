import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:vault_ui/utils/toast_util.dart';
import 'package:database/services/files/phone_files.dart';
import 'package:database/services/pdf/signature_matte.dart';
import 'package:database/ui/components/text_input_sheet.dart';
import 'package:database/ui/tools/pdf_tool.dart';
import 'package:database/ui/tools/signature_placement.dart';
import 'package:database/ui/tools/tool_page.dart';
import 'package:material_ui/material_ui.dart';

/// A transparent signature held only for the current document.
class Signature {
  final File file;
  final ui.Image image;

  const Signature(this.file, this.image);

  double get shape => image.height / image.width;

  void dispose() {
    image.dispose();
    deleteLater([file]);
  }
}

class _Placed extends SignaturePlacement {
  final Signature signature;
  final int page;

  _Placed(this.signature, this.page, Offset middle, Size size)
    : super(size, signature.shape, middle);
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
  Offset _rotationArm = Offset.zero;
  double _armStart = 0;
  Signature? _lastSignature;
  final _signatures = <Signature>{};

  @override
  void dispose() {
    for (final signature in _signatures) {
      signature.dispose();
    }
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _page = pageCount - 1;
    if (_lastSignature == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_draw());
      });
    }
  }

  Future<void> _draw() async {
    final signature = await showBottomSheetComponent<Signature>(
      context: context,
      enableDrag: false,
      builder: (_) => const _SignatureSheet(),
    );
    if (signature == null) return;
    if (!mounted) {
      signature.dispose();
      return;
    }
    _signatures.add(signature);
    _lastSignature = signature;
    _place(signature, const Offset(.68, .8));
  }

  void _place(Signature signature, Offset middle) {
    setState(() {
      _chosen = _Placed(signature, _page, middle, document.pages[_page]);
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
      settings: _chosen == null
          ? ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Center(
                child: Text(
                  _lastSignature == null
                      ? 'Tap the pen to draw, type or import a signature.'
                      : 'Tap a signature to edit it or a blank area to sign again.',
                  textAlign: TextAlign.center,
                  style: TextStyles.mini.copyWith(color: colors.textLight),
                ),
              ),
            )
          : _rotationControls(_chosen!),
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
          final signature = _lastSignature;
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
              if (placed.page == _page && placed != _chosen)
                ..._signature(placed, page),
            if (_chosen case final chosen?) ..._signature(chosen, page),
          ],
        ),
      ),
    );
  }

  void _quarterTurn(_Placed placed) => setState(() {
    placed.degrees = (placed.degrees + 90) % 360;
  });

  Widget _rotationControls(_Placed placed) {
    final colors = context.componentColors;
    return Row(
      children: [
        IconButton(
          tooltip: 'Rotate 90° clockwise',
          icon: HugeIcon(
            icon: HugeIcons.strokeRoundedRotateClockwise,
            color: colors.primary,
            size: 22,
          ),
          onPressed: () => _quarterTurn(placed),
        ),
        Expanded(
          child: Semantics(
            label: 'Signature rotation',
            child: GlassSlider(
              value: placed.degrees.toDouble(),
              max: 360,
              semanticFormatterCallback: (v) => '${v.round()} degrees',
              onChanged: (v) => setState(() => placed.degrees = v.round()),
            ),
          ),
        ),
        Tooltip(
          message: 'Enter angle',
          child: TextButton(
            onPressed: () => showTextInputSheet(
              context,
              title: 'Signature angle',
              hintText: '0–360°',
              submitButtonLabel: 'Apply',
              initialValue: placed.degrees.toString(),
              selectInitialValue: true,
              keyboardType: TextInputType.number,
              validator: (text) {
                final angle = int.tryParse(text);
                return angle == null || angle < 0 || angle > 360
                    ? 'Enter a whole number from 0 to 360.'
                    : null;
              },
              onSubmit: (text) async {
                if (mounted) setState(() => placed.degrees = int.parse(text));
              },
            ),
            child: Text(
              '${placed.degrees}°',
              style: TextStyles.miniBold.copyWith(color: colors.primary),
            ),
          ),
        ),
        IconButton(
          tooltip: 'Reset rotation',
          icon: HugeIcon(
            icon: HugeIcons.strokeRoundedRotateTopLeft,
            color: colors.textBase,
            size: 22,
          ),
          onPressed: () => setState(() => placed.degrees = 0),
        ),
      ],
    );
  }

  List<Widget> _signature(_Placed placed, Rect page) {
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
      Offset corner,
      String label,
      Color color,
      List<List<dynamic>> icon, {
      VoidCallback? onTap,
      VoidCallback? onStart,
      void Function(Offset by)? onDrag,
    }) => Positioned.fromRect(
      key: ValueKey((placed, label)),
      rect: Rect.fromCenter(
        center: middle + placed.rotate(corner),
        width: edge * 2,
        height: edge * 2,
      ),
      child: Semantics(
        button: true,
        label: label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          onPanStart: onStart == null ? null : (_) => onStart(),
          onPanUpdate: onDrag == null
              ? null
              : (details) => onDrag(details.delta),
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
      ),
    );
    final x = math.max(width / 2, edge + 2);
    final y = math.max(height / 2, edge + 2);
    final arm = Offset(-x, -y);
    return [
      Positioned.fromRect(
        key: ObjectKey(placed),
        rect: Rect.fromCenter(center: middle, width: width, height: height),
        child: Transform.rotate(
          angle: placed.radians,
          child: Semantics(
            label: 'Signature',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _chosen = isChosen ? null : placed),
              onPanStart: (_) => setState(() => _chosen = placed),
              // The detector receives local deltas in the rotated frame.
              onPanUpdate: (details) => setState(() {
                placed.move(fraction(placed.rotate(details.delta)));
              }),
              child: DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: colors.primary.withValues(alpha: isChosen ? 1 : 0),
                    width: 1.6,
                  ),
                ),
                child: RawImage(
                  image: placed.signature.image,
                  fit: BoxFit.fill,
                ),
              ),
            ),
          ),
        ),
      ),
      if (isChosen) ...[
        handle(
          arm,
          'Rotate signature',
          colors.primary,
          HugeIcons.strokeRoundedRotateClockwise,
          onTap: () => _quarterTurn(placed),
          onStart: () {
            _rotationArm = placed.rotate(arm);
            _armStart = arm.direction;
          },
          onDrag: (by) {
            _rotationArm += by;
            if (_rotationArm.distance < 6) return;
            setState(() {
              placed.degrees =
                  ((_rotationArm.direction - _armStart) * 180 / math.pi)
                      .round() %
                  360;
            });
          },
        ),
        handle(
          Offset(x, -y),
          'Remove signature',
          colors.warning,
          HugeIcons.strokeRoundedCancel01,
          onTap: () => setState(() {
            _placed.remove(placed);
            _chosen = null;
          }),
        ),
        handle(
          Offset(x, y),
          'Change size',
          colors.primary,
          HugeIcons.strokeRoundedArrowDiagonal,
          onDrag: (by) => setState(() => placed.resize(by / page.width)),
        ),
      ],
    ];
  }

  Future<void> _save() => make('stamp', {
    'stamps': [
      for (final placed in _placed)
        placed.stamp(placed.signature.file.path, placed.page),
    ],
  });
}

enum _SignatureKind { draw, type, gallery }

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
  bool _picking = false, _saving = false;
  ui.Image? _cutout;
  String? _photoError;

  void _changeKind(_SignatureKind kind) {
    if (_saving || _picking) return;
    FocusScope.of(context).unfocus();
    setState(() => _kind = kind);
    if (kind == _SignatureKind.gallery && _cutout == null) {
      unawaited(_pickPhoto());
    }
  }

  Future<void> _pickPhoto() async {
    if (_picking || _saving) return;
    setState(() {
      _picking = true;
      _photoError = null;
    });
    final phone = PhoneFiles.instance;
    List<File> files = const [];
    try {
      files = await phone.pick();
      if (!mounted || files.isEmpty) return;
      if (files.length != 1) {
        setState(() => _photoError = 'Choose one signature photo at a time.');
        return;
      }
      final file = files.single;
      await phone.prepare(file);
      if (!mounted) return;
      final matte = await cleanSignatureFile(file);
      if (!mounted) return;
      if (matte == null) {
        setState(
          () => _photoError =
              'No clear ink found. Try a closer photo on plain, light paper.',
        );
        return;
      }
      final image = await _decodePng(matte.png);
      if (!mounted) {
        image.dispose();
        return;
      }
      final old = _cutout;
      setState(() => _cutout = image);
      old?.dispose();
    } catch (_) {
      if (mounted)
        setState(
          () => _photoError = 'Could not read this photo. Try a JPG or PNG.',
        );
    } finally {
      if (mounted) setState(() => _picking = false);
      for (final file in files) {
        await phone.discard(file);
      }
    }
  }

  Widget _gallery() {
    final image = _cutout;
    if (_picking) {
      return const Center(
        child: SizedBox.square(
          dimension: 26,
          child: CircularProgressIndicator(strokeWidth: 2.5),
        ),
      );
    }
    if (image == null) {
      return Semantics(
        button: true,
        label: 'Choose a signature photo',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _pickPhoto,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const HugeIcon(
                  icon: HugeIcons.strokeRoundedImage02,
                  color: Color(0xff007aff),
                  size: 30,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Choose photo',
                  style: TextStyle(
                    color: Color(0xff007aff),
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  _photoError ?? 'Use dark ink on plain, light paper.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xff55565e),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return Semantics(
      label: 'Signature with transparent background',
      child: CustomPaint(
        painter: const _TransparencyGrid(),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: RawImage(
            image: image,
            color: _ink,
            colorBlendMode: BlendMode.srcIn,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.high,
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _cutout?.dispose();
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

  bool get _isEmpty =>
      _saving ||
      _picking ||
      switch (_kind) {
        _SignatureKind.draw => _strokes.isEmpty,
        _SignatureKind.type => _name.text.trim().isEmpty,
        _SignatureKind.gallery => _cutout == null,
      };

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
    if (_isEmpty) return;
    if (_kind == _SignatureKind.gallery) {
      final photo = _cutout!;
      size = Size(photo.width.toDouble(), photo.height.toDouble());
      paint = (canvas, _) => canvas.drawImage(
        photo,
        Offset.zero,
        Paint()..colorFilter = ColorFilter.mode(_ink, BlendMode.srcIn),
      );
    } else if (_kind == _SignatureKind.type) {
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
    final width = _kind == _SignatureKind.gallery
        ? size.width.round()
        : (size.width * 5).clamp(400, 2000).round();
    setState(() => _saving = true);
    File? file;
    try {
      file = await savePicture(size, width, paint);
      final image = await _decodePng(await file.readAsBytes());
      final signature = Signature(file, image);
      if (mounted) {
        Navigator.of(context).pop(signature);
      } else {
        signature.dispose();
      }
    } catch (_) {
      if (file != null) deleteLater([file]);
      if (mounted) {
        setState(() => _saving = false);
        showShortToast(context, 'Could not prepare the signature. Try again.');
      }
    }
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
              (_SignatureKind.gallery, 'Gallery'),
            ],
            selected: _kind,
            onChanged: _changeKind,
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
            child: switch (_kind) {
              _SignatureKind.draw => _pad(),
              _SignatureKind.type => _typed(),
              _SignatureKind.gallery => _gallery(),
            },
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
              if (_kind == _SignatureKind.gallery && _cutout != null)
                Flexible(
                  flex: 3,
                  child: GlassTextButton(
                    label: 'Change',
                    onTap: _saving || _picking ? null : _pickPhoto,
                  ),
                ),
              if (_kind == _SignatureKind.draw && _strokes.isNotEmpty)
                GlassTextButton(
                  label: 'Clear',
                  onTap: () => setState(_strokes.clear),
                ),
            ],
          ),
          if (_kind == _SignatureKind.gallery && _cutout != null)
            Text(
              _photoError ?? 'Background removed on this device.',
              textAlign: TextAlign.center,
              style: TextStyles.mini.copyWith(color: colors.textLight),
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

Future<ui.Image> _decodePng(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  try {
    return (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
  }
}

/// Bound the decoded photo before copying pixels into the worker isolate.
Future<SignatureMatte?> cleanSignatureFile(File file) async {
  final buffer = await ui.ImmutableBuffer.fromFilePath(file.path);
  final codec = await ui.instantiateImageCodecWithSize(
    buffer,
    getTargetSize: (w, h) {
      const limit = 2560;
      if (math.max(w, h) <= limit) return const ui.TargetImageSize();
      return w >= h
          ? const ui.TargetImageSize(width: limit)
          : const ui.TargetImageSize(height: limit);
    },
  );
  late final ui.Image image;
  try {
    image = (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
  }
  final w = image.width, h = image.height;
  late final ByteData data;
  try {
    data = (await image.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    ))!;
  } finally {
    image.dispose();
  }
  return _processPixels(
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    w,
    h,
  );
}

Future<SignatureMatte?> _processPixels(Uint8List pixels, int w, int h) =>
    Isolate.run(() => extractSignature(pixels, w, h));

class _TransparencyGrid extends CustomPainter {
  const _TransparencyGrid();
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0xffeff0f4);
    const side = 12.0;
    for (int r = 0; r * side < size.height; r++) {
      for (int c = r % 2; c * side < size.width; c += 2) {
        canvas.drawRect(Rect.fromLTWH(c * side, r * side, side, side), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_TransparencyGrid oldDelegate) => false;
}
