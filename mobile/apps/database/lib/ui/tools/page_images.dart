import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:database/services/pdf/pdf_engine.dart';
import 'package:database/ui/viewer/document_paper.dart';
import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:material_ui/material_ui.dart';

/// Pictures of the pages of one document. The latest ones are kept.
class PageImages {
  PageImages(this.document, {this.maxBytes = 48 * 1024 * 1024});

  final OpenPdf document;
  final _images = <(int, int), Future<ui.Image>>{};
  bool _isClosed = false;

  final int maxBytes;
  int _bytes = 0;

  // Rendering makes a native pixmap and a platform-channel copy in addition
  // to the decoded image. Bound the preview, never the exported document.
  int previewWidth(int page, int requested) {
    final size = document.pages[page];
    final aspect = size.width / size.height;
    if (!aspect.isFinite || aspect <= 0) return 1;
    final limit = math.min(math.sqrt(5200000 * aspect), 8000 * aspect);
    return math.max(1, math.min(requested, limit.floor()));
  }

  /// A picture that belongs to the caller.
  Future<ui.Image> of(int page, int width) async {
    if (_isClosed) throw StateError('Preview closed');
    final key = (page, previewWidth(page, width));
    final existing = _images.remove(key);
    final image = existing ?? _render(key);
    _images[key] = image;
    if (existing == null) {
      _bytes += _sizeOf(key);
      _tidy();
    }
    try {
      return (await image).clone();
    } catch (_) {
      if (identical(_images[key], image)) {
        unawaited(_images.remove(key));
        _bytes -= _sizeOf(key);
      }
      rethrow;
    }
  }

  Future<ui.Image> _render((int, int) key) async {
    try {
      return await document.render(key.$1, width: key.$2);
    } catch (_) {
      if (_isClosed || key.$2 <= 480) rethrow;
      return document.render(key.$1, width: key.$2 ~/ 2);
    }
  }

  int _sizeOf((int, int) key) {
    final (page, width) = key;
    final size = document.pages[page];
    final bytes = width * width * size.height / size.width * 4;
    return bytes.isFinite && bytes > 0 ? bytes.ceil() : maxBytes;
  }

  void _tidy() {
    while (_bytes > maxBytes && _images.length > 1) {
      final oldest = _images.keys.first;
      _bytes -= _sizeOf(oldest);
      _drop(_images.remove(oldest)!);
    }
  }

  static void _drop(Future<ui.Image> image) =>
      unawaited(image.then((image) => image.dispose(), onError: (_) {}));

  void close() {
    if (_isClosed) return;
    _isClosed = true;
    _images.values.forEach(_drop);
    _images.clear();
    _bytes = 0;
  }
}

/// Android has one preview worker. Keep waiting work here so disposed
/// rows can drop their requests before submitting another native render.
class PreviewQueue {
  Future<void> _tail = Future<void>.value();

  Future<void> schedule(Future<void> Function() task) {
    final next = _tail.then((_) => task());
    _tail = next.catchError((Object _) {});
    return next;
  }
}

/// A page of a document, as sharp as the space it has.
class PagePicture extends StatefulWidget {
  const PagePicture({
    super.key,
    required this.images,
    required this.page,
    this.sharpness = 1,
    this.queue,
  });

  final PageImages images;
  final int page;

  /// More for a page that is looked at closely.
  final double sharpness;
  final PreviewQueue? queue;

  @override
  State<PagePicture> createState() => _PagePictureState();
}

class _PagePictureState extends State<PagePicture> {
  ui.Image? _image;
  (PageImages, int, int)? _wanted;
  bool _failed = false;

  @override
  void didUpdateWidget(PagePicture oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.page != widget.page || oldWidget.images != widget.images) {
      _image?.dispose();
      _image = null;
      _wanted = null;
      _failed = false;
    }
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  Future<void> _load(int width) async {
    final key = (widget.images, widget.page, width);
    if (_wanted == key) return;
    _wanted = key;
    _failed = false;
    try {
      final queue = widget.queue;
      Future<void> render() async {
        if (!mounted || _wanted != key) return;
        final image = await widget.images.of(widget.page, width);
        if (!mounted || _wanted != key) return image.dispose();
        setState(() {
          _image?.dispose();
          _image = image;
        });
      }

      if (queue == null || widget.images._images.containsKey((key.$2, width))) {
        await render();
      } else {
        // Defer cache misses during fast flings, but show cached pages at once.
        while (mounted &&
            _wanted == key &&
            Scrollable.recommendDeferredLoadingForContext(context)) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
        if (mounted && _wanted == key) await queue.schedule(render);
      }
    } catch (_) {
      if (mounted && _wanted == key) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final density = MediaQuery.devicePixelRatioOf(context);
      final width = constraints.maxWidth * density * widget.sharpness;
      // In steps, so that a small change does not draw it again.
      final pixels = widget.images.previewWidth(
        widget.page,
        ((width / 60).ceil() * 60).clamp(60, 3600),
      );
      unawaited(_load(pixels));
      return CustomPaint(
        size: Size.infinite,
        painter: _PicturePainter(_image, DocumentPaper.isDark(context)),
        child: _image != null
            ? null
            : Center(
                child: _failed
                    ? IconButton(
                        tooltip: 'Retry page preview',
                        color: const Color(0xff0066cc),
                        icon: const HugeIcon(
                          icon: HugeIcons.strokeRoundedRefresh,
                        ),
                        onPressed: () => setState(() => _wanted = null),
                      )
                    : const SizedBox.square(
                        dimension: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Color(0xff007aff),
                        ),
                      ),
              ),
      );
    },
  );
}

class _PicturePainter extends CustomPainter {
  _PicturePainter(this.image, this.dark);
  final bool dark;

  final ui.Image? image;

  @override
  void paint(Canvas canvas, Size size) {
    final all = Offset.zero & size;
    canvas.drawRect(
      all,
      Paint()..color = dark ? DocumentPaper.night : Colors.white,
    );
    if (image case final image?) {
      canvas.drawImageRect(
        image,
        Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
        all,
        Paint()
          ..filterQuality = FilterQuality.medium
          ..colorFilter = dark ? DocumentPaper.filter : null,
      );
    }
  }

  @override
  bool shouldRepaint(_PicturePainter oldDelegate) =>
      oldDelegate.image != image || oldDelegate.dark != dark;
}

/// A page as a small sheet of paper, with its number.
class PageSheet extends StatelessWidget {
  const PageSheet({
    super.key,
    required this.child,
    this.isMarked = false,
    this.radius = 8,
  });

  final Widget child;
  final bool isMarked;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: isMarked
              ? colors.primary
              : colors.textBase.withValues(alpha: .12),
          width: isMarked ? 2.4 : .8,
        ),
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: DocumentPaper.background(context),
          borderRadius: BorderRadius.circular(radius),
          boxShadow: Shadows.soft,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: child,
        ),
      ),
    );
  }
}
