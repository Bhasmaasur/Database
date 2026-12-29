import 'dart:io';
import 'dart:math' as math;

import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:flutter/services.dart';
import 'package:database/services/pdf/pdf_engine.dart';
import 'package:database/ui/tools/file_picker_page.dart';
import 'package:database/ui/tools/pdf_tool.dart';
import 'package:database/ui/tools/simple_pages.dart';
import 'package:database/ui/tools/tool_page.dart';
import 'package:material_ui/material_ui.dart';

/// Puts words or a picture on every page.
class WatermarkPage extends PdfToolPage {
  const WatermarkPage({
    super.key,
    required super.file,
    required super.document,
  });

  @override
  PdfTool get tool => PdfTool.watermark;

  @override
  State<WatermarkPage> createState() => _WatermarkPageState();
}

class _WatermarkPageState extends PdfToolState<WatermarkPage> {
  final _text = TextEditingController(text: 'CONFIDENTIAL');
  Color _color = toolColors[1];
  double _size = .7;
  double _angle = -45;
  double _opacity = .22;
  bool _isRepeated = false;

  /// A picture instead of words, and how high it is for its width
  File? _picture;
  double _shape = 1;

  @override
  void dispose() {
    _text.dispose();
    if (_picture case final picture?) deleteLater([picture]);
    super.dispose();
  }

  static const _drawn = 1000.0;

  TextPainter _layout() {
    TextPainter painter(double size) => TextPainter(
      text: TextSpan(
        text: _text.text.trim().isEmpty ? ' ' : _text.text.trim(),
        style: TextStyles.h1Bold.copyWith(
          color: _color,
          fontSize: size,
          height: 1.15,
          letterSpacing: size * .02,
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();
    // As large as fits the width
    final first = painter(100);
    final size = 100 * _drawn / math.max(first.width, 1);
    first.dispose();
    return painter(size);
  }

  /// The middles of all copies, in fractions of a page.
  List<Offset> _places(Size page) {
    if (!_isRepeated) return const [Offset(.5, .5)];
    final across = (1 / (_size * 1.15)).ceil().clamp(2, 6);
    final down = (across * page.height / page.width * 1.1).round().clamp(2, 10);
    return [
      for (var row = 0; row < down; row++)
        for (var column = 0; column < across; column++)
          Offset((column + .5) / across, (row + .5) / down),
    ];
  }

  double get _width => _isRepeated ? math.min(_size, .45) : _size;

  Future<void> _pick() async {
    final files = await pickToolFiles(
      context,
      title: 'Picture',
      kinds: imageKinds,
      kindName: 'pictures',
    );
    if (files.isEmpty || !mounted) return;
    final picked = files.single;
    final result = await runJob(context, 'Opening…', (_) async {
      final source = await PdfEngine.instance.prepareImage(
        await picked.content(),
        longest: 1600,
      );
      final copy = File(
        newPdfPath('picture${source.path.endsWith('.png') ? '.png' : '.jpg'}'),
      );
      await copy.parent.create(recursive: true);
      await source.copy(copy.path);
      final image = await decodeImageFromList(await copy.readAsBytes());
      final shape = image.height / image.width;
      image.dispose();
      return (copy, shape);
    });
    picked.close();
    if (result == null || !mounted) return;
    setState(() {
      _picture = result.$1;
      _shape = result.$2;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final picture = _picture;
    return ToolFrame(
      title: 'Watermark',
      settings: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: picture == null
                    ? TextInputComponent(
                        controller: _text,
                        hintText: 'Text',
                        fillColor: colors.fillDark,
                        textCapitalization: TextCapitalization.characters,
                        inputFormatters: [LengthLimitingTextInputFormatter(60)],
                        onChanged: (_) => setState(() {}),
                      )
                    : Text(
                        'A picture',
                        style: TextStyles.body.copyWith(color: colors.textBase),
                      ),
              ),
              const SizedBox(width: 10),
              RoundButtonComponent(
                icon: HugeIcon(
                  icon: picture == null
                      ? HugeIcons.strokeRoundedImage02
                      : HugeIcons.strokeRoundedText,
                  strokeWidth: 1.9,
                ),
                tooltip: picture == null ? 'Use a picture' : 'Use words',
                onTap: picture == null
                    ? _pick
                    : () {
                        deleteLater([picture]);
                        setState(() => _picture = null);
                      },
              ),
            ],
          ),
          if (picture == null) ...[
            const SizedBox(height: 12),
            ColorRow(
              color: _color,
              onChanged: (color) => setState(() => _color = color),
            ),
          ],
          const SizedBox(height: 8),
          SettingSlider(
            label: 'Size',
            value: _size,
            min: .15,
            max: 1.1,
            describe: (value) => '${(value * 100).round()}%',
            onChanged: (value) => setState(() => _size = value),
          ),
          const SizedBox(height: 6),
          SettingSlider(
            label: 'Angle',
            value: _angle,
            min: -90,
            max: 90,
            describe: (value) => '${-value.round()}°',
            onChanged: (value) => setState(
              // Straight is easy to hit.
              () => _angle = value.abs() < 4 ? 0 : value,
            ),
          ),
          const SizedBox(height: 6),
          SettingSlider(
            label: 'Strength',
            value: _opacity,
            min: .05,
            max: 1,
            describe: (value) => '${(value * 100).round()}%',
            onChanged: (value) => setState(() => _opacity = value),
          ),
          SettingLine(
            label: 'All over the page',
            child: GlassSwitch(
              value: _isRepeated,
              onChanged: (value) => setState(() => _isRepeated = value),
            ),
          ),
        ],
      ),
      actionLabel: 'Add watermark',
      onAction: picture == null && _text.text.trim().isEmpty ? null : _save,
      body: PagedPreview(state: this, foreground: _preview),
    );
  }

  Widget _preview(BuildContext context, int index, Rect page) {
    final places = _places(document.pages[index]);
    return Positioned.fromRect(
      rect: page,
      child: IgnorePointer(
        child: ClipRect(
          child: CustomPaint(
            painter: _WordsPainter(
              _picture == null ? _layout() : null,
              places,
              _width,
              _angle,
              _opacity,
            ),
            child: _picture == null
                ? const SizedBox.expand()
                : Stack(
                    clipBehavior: Clip.none,
                    children: [
                      for (final place in places)
                        Positioned(
                          left: (place.dx - _width / 2) * page.width,
                          top:
                              place.dy * page.height -
                              _width * _shape * page.width / 2,
                          width: _width * page.width,
                          height: _width * _shape * page.width,
                          child: Transform.rotate(
                            angle: _angle * math.pi / 180,
                            child: Opacity(
                              opacity: _opacity,
                              child: Image.file(_picture!, fit: BoxFit.fill),
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    File? words;
    var shape = _shape;
    if (_picture == null) {
      final painter = _layout();
      shape = painter.height / painter.width;
      words = await savePicture(
        painter.size,
        2200,
        (canvas, _) => painter.paint(canvas, Offset.zero),
      );
      painter.dispose();
    }
    if (!mounted) return;
    // Pages of the same shape have the same places.
    final byShape = <Size, List<int>>{};
    for (final (index, size) in document.pages.indexed) {
      byShape.putIfAbsent(size, () => []).add(index);
    }
    await make('stamp', {
      'stamps': [
        for (final MapEntry(key: size, value: pages) in byShape.entries)
          for (final place in _places(size))
            {
              'image': (words ?? _picture!).path,
              'pages': pages,
              'x': place.dx,
              'y': place.dy,
              'width': _width,
              'height': _width * shape,
              'angle': _angle,
              'opacity': _opacity,
            },
      ],
    });
    if (words != null) deleteLater([words]);
  }
}

class _WordsPainter extends CustomPainter {
  _WordsPainter(this.words, this.places, this.width, this.angle, this.opacity);

  final TextPainter? words;
  final List<Offset> places;
  final double width;
  final double angle;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    final words = this.words;
    if (words == null) return;
    final scale = width * size.width / words.width;
    for (final place in places) {
      canvas
        ..save()
        ..translate(place.dx * size.width, place.dy * size.height)
        ..rotate(angle * math.pi / 180)
        ..scale(scale);
      final box = words.size.center(Offset.zero);
      canvas.saveLayer(
        Rect.fromCenter(
          center: Offset.zero,
          width: words.width,
          height: words.height,
        ),
        Paint()..color = Colors.black.withValues(alpha: opacity),
      );
      words.paint(canvas, -box);
      canvas
        ..restore()
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_WordsPainter oldDelegate) => true;
}
