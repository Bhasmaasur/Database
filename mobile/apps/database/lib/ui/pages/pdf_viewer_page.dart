import "dart:async";
import 'dart:io';
import 'dart:math' as math;

import "package:database/services/documents/document.dart";
import "package:database/services/ocr/document_ocr.dart";
import 'package:database/ui/components/text_input_sheet.dart';
import "package:database/ui/viewer/copy_recognized_text.dart";
import 'package:database/ui/viewer/document_paper.dart';
import "package:database/ui/viewer/document_text_selection.dart";
import "package:database/ui/viewer/pdf_page_layout.dart";
import 'package:database/ui/viewer/reading_pen.dart';
import "package:database/ui/viewer/viewer_states.dart";
import "package:database/ui/viewer/viewer_toolbar.dart";
import "package:dbui_components/dbui_components.dart";
import 'package:dbui_components/hugeicons.dart';
import "package:dbui_pdf_renderer/dbui_pdf_renderer.dart";
import "package:flutter/foundation.dart";
import "package:logging/logging.dart";
import "package:material_ui/material_ui.dart";
import "package:vault_strings/vault_strings.dart";

enum _Status { loading, ready, locked, unsupported, failed }

class PdfViewerPage extends StatefulWidget {
  const PdfViewerPage({
    super.key,
    required this.document,
    required this.actions,
  });

  final Document document;
  final ViewerActions actions;

  @override
  State<PdfViewerPage> createState() => _PdfViewerPageState();
}

class _PdfViewerPageState extends State<PdfViewerPage> {
  static final _logger = Logger("PdfViewerPage");
  static const _maxScale = 5.0;
  static const _doubleTapScale = 2.5;
  static const _maxRenderPixels = 8 * 1024 * 1024;
  // The native renderer accepts an Android Int. Pass its full range.
  static const _rendererPageRange = 0x7fffffff;

  /// Larger ones are read from a file while they are open, to leave memory for the pages.
  static const _maxInMemory = 16 * 1024 * 1024;

  final _transformation = TransformationController();
  final _ink = ReadingInk();
  bool _writing = false;
  String? _openedWith;
  final _ocr = DocumentOcr();
  final _currentPage = ValueNotifier(1);
  final _password = TextEditingController();
  final _tiles = <int, (MemoryImage, int)>{};
  final _queue = <int>{};
  final _failed = <int>{};

  late final ImageProvider? _preview = switch (widget.document.preview) {
    final preview? => MemoryImage(preview),
    null => null,
  };
  double _progress = 0;
  Uint8List? _bytes;
  Object? _error;
  VaultPdfDocument? _document;
  PdfPageLayout? _layout;
  _Status _status = _Status.loading;
  bool _wrongPassword = false;
  int? _selectionPage;
  int _renderScale = 1;
  double _pixelRatio = 1;
  bool _opening = false;
  bool _rendering = false;
  Timer? _settle;
  bool _moving = false;
  bool _forward = true;
  double _lastTop = 0;
  int _first = 0, _last = -1;
  int _visibleStart = 0, _visibleEnd = -1;
  (int, int, int, int, bool, int, bool)? _window;
  final _soft = <(int, int)>{};
  int _revision = 0;
  bool _toolbarVisible = true;
  Offset _doubleTapAt = Offset.zero;

  @override
  void initState() {
    super.initState();
    _transformation.addListener(_updateCurrentPage);
    unawaited(_open(null));
  }

  @override
  void dispose() {
    _settle?.cancel();
    _ink.dispose();
    _ocr.dispose();
    _transformation.dispose();
    _currentPage.dispose();
    _password.dispose();
    _evictTiles();
    unawaited(_document?.close());
    super.dispose();
  }

  Future<void> _open(String? password) async {
    if (_opening || !mounted) return;
    _opening = true;
    setState(() {
      _progress = 0;
      _status = _Status.loading;
      _wrongPassword = false;
      _error = null;
    });
    try {
      final document = await _openDocument(password);
      if (!mounted || document.pageCount == 0) {
        await document.close();
        if (mounted) setState(() => _status = _Status.failed);
        return;
      }
      setState(() {
        _openedWith = password;
        _document = document;
        _bytes = null;
        _status = _Status.ready;
      });
      // OCR loads on demand so reading does not compete with model startup.
    } on PdfPasswordRequiredException {
      if (mounted) setState(() => _status = _Status.locked);
    } on PdfPasswordIncorrectException {
      _wrongPassword = true;
      if (mounted) setState(() => _status = _Status.locked);
    } on PdfPasswordUnsupportedException {
      if (mounted) setState(() => _status = _Status.unsupported);
    } catch (e, s) {
      _logger.warning("Failed to open PDF", e, s);
      if (mounted) {
        setState(() {
          _error = e;
          _status = _Status.failed;
        });
      }
    } finally {
      _opening = false;
    }
  }

  Future<VaultPdfDocument> _openDocument(String? password) async {
    void received(int done, int total) {
      if (!mounted || total <= 0) return;
      final next = (done / total).clamp(0.0, 1.0);
      if (next >= _progress + .01 || next == 1) {
        setState(() => _progress = next);
      }
    }

    final source = widget.document;
    if (source is StoredDocument && Platform.isAndroid) {
      final stream = await source.stream();
      if (!mounted) throw StateError('Viewer closed');
      return VaultPdfRenderer.openRange(
        length: stream.size,
        read: stream.readAt,
        password: password,
        maxPages: _rendererPageRange,
      );
    }
    if (source is StoredDocument &&
        (await source.stream()).size <= _maxInMemory) {
      final bytes = _bytes ??= await source.original(onProgress: received);
      return VaultPdfRenderer.openBytes(
        bytes,
        password: password,
        maxPages: _rendererPageRange,
      );
    }
    final file = await source.asFile(onProgress: received);
    if (!mounted) throw StateError('Viewer closed');
    return VaultPdfRenderer.open(
      file.path,
      password: password,
      maxPages: _rendererPageRange,
    );
  }

  Future<void> _copyPageText(BuildContext context) {
    final document = _document!;
    final page = _currentPage.value;
    return copyRecognizedText(
      context,
      () => _ocr.recognizePdfPageText(document, page),
    );
  }

  void _evictTiles() {
    for (final (image, _) in _tiles.values) {
      unawaited(image.evict());
    }
    _tiles.clear();
    _queue.clear();
    _failed.clear();
    _soft.clear();
    _window = null;
    _revision++;
  }

  PdfPageLayout _layoutFor(Size viewport) {
    final current = _layout;
    if (current?.viewportWidth != viewport.width) {
      _evictTiles();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final target = (_currentPage.value - 1).clamp(
          0,
          _document!.pageCount - 1,
        );
        final next = _layout!;
        _transformation.value = Matrix4.translationValues(
          0,
          next.clampTranslationY(next.topInset - next.pageTop(target), 1),
          0,
        );
        _updateRenderScale();
      });
    } else if (current!.viewportHeight == viewport.height) {
      return current;
    }
    final padding = MediaQuery.paddingOf(context);
    return _layout = PdfPageLayout(
      pageSizes: _document!.pageSizes,
      viewportWidth: viewport.width,
      viewportHeight: viewport.height,
      topInset: padding.top + kToolbarHeight + Spacing.lg,
      bottomPadding: 144 + padding.bottom,
    );
  }

  bool _onScreen(int i) => i >= _visibleStart && i <= _visibleEnd;
  int _wantedWidth(int index) {
    final full = _layout!.renderWidth(
      index,
      pixelRatio: _pixelRatio,
      scale: _renderScale,
      maxPixels: _maxRenderPixels,
    );
    if (!_moving && _onScreen(index)) return full;
    return math.min(
      full,
      _layout!.renderWidth(
        index,
        pixelRatio: 1.25,
        scale: 1,
        maxPixels: 500000,
      ),
    );
  }

  // Rebuild the queue only when the visible range or target detail changes.
  // Always render missing visible pages before sharpening or prefetching.
  void _requestTiles(int first, int last, int start, int end) {
    final window = (first, last, start, end, _moving, _renderScale, _forward);
    if (_window == window) return;
    _window = window;
    _first = first;
    _last = last;
    _visibleStart = start;
    _visibleEnd = end;
    bool far(int index) => index < first - 2 || index > last + 2;
    _tiles.removeWhere((index, tile) {
      final pixels = tile.$2 * _layout!.renderHeight(index, tile.$2);
      if (!far(index) && (_onScreen(index) || pixels < 4000000)) return false;
      unawaited(tile.$1.evict());
      return true;
    });
    _failed.removeWhere(far);
    _soft.removeWhere((entry) => far(entry.$1));
    _queue.clear();
    void request(int i) {
      if (i < first || i > last || _failed.contains(i)) return;
      final wanted = _wantedWidth(i);
      if ((_tiles[i]?.$2 ?? 0) < wanted && !_soft.contains((i, wanted))) {
        _queue.add(i);
      }
    }

    for (var i = start; i <= end; i++) {
      if (!_tiles.containsKey(i)) request(i);
    }
    for (var i = start; i <= end; i++) {
      request(i);
    }
    request(_forward ? end + 1 : start - 1);
    if (!_moving) request(_forward ? start - 1 : end + 1);
    if (!_rendering && _queue.isNotEmpty) unawaited(_drainQueue());
  }

  Future<void> _drainQueue() async {
    _rendering = true;
    try {
      while (_queue.isNotEmpty && mounted) {
        final index = _queue.first;
        _queue.remove(index);
        var width = _wantedWidth(index);
        if ((_tiles[index]?.$2 ?? 0) >= width ||
            _failed.contains(index) ||
            _soft.contains((index, width))) {
          continue;
        }
        final revision = _revision;
        bool relevant() =>
            mounted &&
            revision == _revision &&
            index >= _first &&
            index <= _last;
        Future<Uint8List> render(int w) => _document!.render(
          index + 1,
          width: w,
          height: _layout!.renderHeight(index, w),
        );
        try {
          if (await _document!.measure(index) && mounted) {
            // The initial layout uses page one as an estimate for distant pages.
            final layout = _layout!;
            final matrix = _transformation.value.clone();
            final scale = matrix.storage[5];
            final top = -matrix.storage[13] / scale;
            final shift = layout.measured(index, top);
            matrix.storage[13] = layout.clampTranslationY(
              matrix.storage[13] - shift * scale,
              scale,
            );
            _transformation.value = matrix;
            setState(() => _window = null);
          }
          if (!relevant()) continue;
          width = _wantedWidth(index);
          var actual = width;
          Uint8List bytes;
          try {
            bytes = await render(width);
          } catch (_) {
            if (!relevant()) continue;
            if (_tiles.containsKey(index) || width <= 480) rethrow;
            actual = width ~/ 2;
            bytes = await render(actual);
          }
          if (!relevant()) continue;
          if (actual < width) _soft.add((index, width));
          unawaited(_tiles[index]?.$1.evict());
          setState(() => _tiles[index] = (MemoryImage(bytes), actual));
        } catch (e, s) {
          if (!relevant()) continue;
          _logger.warning("Failed to render PDF page ${index + 1}", e, s);
          if (_tiles.containsKey(index)) {
            _soft.add((index, width));
          } else if (_onScreen(index)) {
            setState(() => _failed.add(index));
          }
        }
      }
    } finally {
      _rendering = false;
    }
  }

  Future<void> _goToPage() async {
    final count = _document!.pageCount;
    int? target;
    await showTextInputSheet(
      context,
      title: 'Go to page',
      hintText: '1–$count',
      submitButtonLabel: 'Go',
      keyboardType: TextInputType.number,
      initialValue: '${_currentPage.value}',
      selectInitialValue: true,
      validator: (s) {
        final page = int.tryParse(s);
        return page == null || page < 1 || page > count
            ? 'Enter a page from 1 to $count'
            : null;
      },
      onSubmit: (s) async {
        target = int.parse(s) - 1;
      },
    );
    if (!mounted || target == null) return;
    final layout = _layout!;
    final y = layout.clampTranslationY(
      layout.topInset - layout.pageTop(target!),
      1,
    );
    _transformation.value = Matrix4.translationValues(0, y, 0);
    _updateRenderScale();
  }

  void _updateCurrentPage() {
    final layout = _layout;
    if (layout == null) return;
    // InteractiveViewer applies uniform scale and translation only.
    // Avoid inverting its matrix twice on every animation tick.
    final matrix = _transformation.value.storage;
    final top = -matrix[13] / matrix[5];
    final bottom = top + layout.viewportHeight / matrix[5];
    final delta = top - _lastTop;
    _lastTop = top;
    if (delta != 0) _forward = delta > 0;
    if (delta.abs() > 5 || (_moving && delta.abs() > 1)) {
      _moving = true;
      _settle?.cancel();
      _settle = Timer(const Duration(milliseconds: 85), () {
        if (mounted) setState(() => _moving = false);
      });
    }
    _currentPage.value = layout.currentPage(top, bottom) + 1;
  }

  void _updateRenderScale() {
    final scale = PdfPageLayout.zoomBucket(
      _transformation.value.getMaxScaleOnAxis(),
      maxScale: _maxScale,
    );
    if (scale != _renderScale) setState(() => _renderScale = scale);
  }

  void _toggleZoom() {
    final layout = _layout!;
    final zoomedIn = _transformation.value.getMaxScaleOnAxis() > 1.01;
    final scale = zoomedIn ? 1.0 : _doubleTapScale;
    final scene = _transformation.toScene(_doubleTapAt);
    final x = (_doubleTapAt.dx - scene.dx * scale).clamp(
      layout.viewportWidth * (1 - scale),
      0.0,
    );
    final y = layout.clampTranslationY(
      _doubleTapAt.dy - scene.dy * scale,
      scale,
    );
    _transformation.value = Matrix4.translationValues(x, y, 0)
      ..scaleByDouble(scale, scale, 1, 1);
    _updateRenderScale();
  }

  void _scrollBy(double direction) {
    final layout = _layout!;
    final matrix = _transformation.value.clone();
    final translation = matrix.getTranslation();
    final scale = matrix.getMaxScaleOnAxis();
    final step = (layout.viewportHeight - kToolbarHeight) * 0.8;
    final y = layout.clampTranslationY(translation.y - direction * step, scale);
    matrix.setTranslationRaw(translation.x, y, 0);
    _transformation.value = matrix;
  }

  void _toggleToolbar() => setState(() => _toolbarVisible = !_toolbarVisible);

  void _hideToolbar() {
    if (_toolbarVisible) setState(() => _toolbarVisible = false);
  }

  @override
  Widget build(BuildContext context) {
    final ready = _status == _Status.ready;
    final canHideToolbar = ready && !MediaQuery.accessibleNavigationOf(context);
    return ListenableBuilder(
      listenable: _ink,
      builder: (context, child) => PopScope(
        canPop: !_writing && !_ink.dirty,
        onPopInvokedWithResult: (popped, _) async {
          if (popped) return;
          if (_writing) {
            setState(() => _writing = false);
            return;
          }
          if (!_ink.dirty) return;
          final discard = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Leave without saving?'),
              content: const Text(
                'Your latest handwriting will be lost. Choose Keep editing to save a marked copy.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Discard'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Keep editing'),
                ),
              ],
            ),
          );
          if (!context.mounted || !mounted) return;
          if (discard == true) {
            Navigator.of(context).pop();
          } else {
            setState(() => _writing = true);
          }
        },
        child: child!,
      ),
      child: Scaffold(
        backgroundColor: context.componentColors.backgroundBase,
        extendBodyBehindAppBar: true,
        appBar: _Toolbar(
          visible: _toolbarVisible || !canHideToolbar,
          fileName: widget.document.name,
          actions: widget.actions,
          onCopyText: ready ? _copyPageText : null,
          writing: _writing,
          pen: ready
              ? () => setState(() {
                  _writing = !_writing;
                  _selectionPage = null;
                  _toolbarVisible = true;
                })
              : null,
        ),
        body: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onTap: canHideToolbar ? _toggleToolbar : null,
                onDoubleTapDown: (details) =>
                    _doubleTapAt = details.localPosition,
                onDoubleTap: ready ? _toggleZoom : null,
                child: Stack(
                  children: [
                    Positioned.fill(child: _body()),
                    if (ready && !_writing)
                      _PageIndicator(
                        page: _currentPage,
                        onTap: _goToPage,
                        total: _document!.pageCount,
                      ),
                  ],
                ),
              ),
            ),
            if (_writing && ready)
              Positioned.fill(
                child: ReadingPen(
                  ink: _ink,
                  transform: _transformation,
                  layout: () => _layout!,
                  total: _document!.pageCount,
                  current: _currentPage,
                  zoomChanged: _updateRenderScale,
                  save: () => _ink.save(context, widget.document, _openedWith),
                  close: () => setState(() => _writing = false),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    final l10n = context.strings;
    final openExternally = ButtonComponent(
      label: l10n.openInAnotherApp,
      onTap: () => widget.actions.openExternally(context),
    );
    switch (_status) {
      case _Status.loading:
        return ViewerLoading(
          preview: _preview,
          progress: _progress,
          paper: true,
        );
      case _Status.failed:
        return ViewerError(
          error: _error,
          onRetry: () => _open(null),
          onOpenExternally: widget.actions.openExternally,
        );
      case _Status.unsupported:
        return _Message(
          text: l10n.pdfPasswordNotSupportedOnDevice,
          action: openExternally,
        );
      case _Status.locked:
        return _Message(
          text: l10n.pdfNeedsPassword,
          field: TextInputComponent(
            controller: _password,
            label: l10n.password,
            isPasswordInput: true,
            autofocus: true,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.done,
            message: _wrongPassword ? l10n.incorrectPasswordTitle : null,
            messageType: TextInputComponentMessageType.error,
            onSubmit: _open,
          ),
          action: ButtonComponent(
            label: l10n.unlockPdf,
            shouldSurfaceExecutionStates: false,
            onTap: () => _open(_password.text),
          ),
        );
      case _Status.ready:
        return LayoutBuilder(
          builder: (context, constraints) => _pages(constraints),
        );
    }
  }

  Widget _pages(BoxConstraints constraints) {
    final layout = _layoutFor(constraints.biggest);
    final ratio = MediaQuery.devicePixelRatioOf(context);
    if (ratio != _pixelRatio) _window = null;
    _pixelRatio = ratio;
    (int, int)? lastRange;
    Widget? scene;
    return Semantics(
      container: true,
      onScrollUp: () => _scrollBy(-1),
      onScrollDown: () => _scrollBy(1),
      child: InteractiveViewer.builder(
        transformationController: _transformation,
        // Flutter uses exponential drag. A larger base carries the fling farther.
        interactionEndFrictionCoefficient: .014,
        minScale: 1,
        maxScale: _maxScale,
        onInteractionEnd: (_) => _updateRenderScale(),
        builder: (context, viewport) {
          final margin = _renderScale == 1 ? 1 : 0;
          final (start, end) = layout.visibleRange(
            viewport.point0.y,
            viewport.point2.y,
            margin: 0,
          );
          final first = math.max(0, start - margin);
          final last = math.min(layout.pageCount - 1, end + margin);
          _requestTiles(first, last, start, end);
          // InteractiveViewer moves this subtree every frame. The page widgets
          // need rebuilding only on a range change or parent state update.
          if (lastRange == (first, last)) return scene!;
          lastRange = (first, last);
          return scene = SizedBox(
            width: layout.viewportWidth,
            height: layout.contentHeight,
            child: Stack(
              children: [
                for (var index = first; index <= last; index++)
                  Positioned(
                    key: ValueKey(index),
                    top: layout.pageTop(index),
                    left: PdfPageLayout.horizontalPadding,
                    width: layout.contentWidth,
                    height: layout.pageHeight(index),
                    child: RepaintBoundary(child: _pageTile(index, layout)),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _pageTile(int index, PdfPageLayout layout) {
    final image = _tiles[index]?.$1;
    final tile = CustomPaint(
      foregroundPainter: InkLayer(
        _ink,
        index,
        dark: DocumentPaper.isDark(context),
      ),
      child: RepaintBoundary(
        child: _PageTile(
          image: image,
          failed: _failed.contains(index),
          onRetry: () => setState(() {
            _failed.remove(index);
            _window = null;
          }),
          externalLabel: widget.actions.openExternallyLabel,
          onOpenExternally: widget.actions.openExternally,
        ),
      ),
    );
    if (image == null || _writing) return tile;
    final canHideToolbar = !MediaQuery.accessibleNavigationOf(context);
    return DocumentTextSelection(
      transformation: _transformation,
      viewport: Size(layout.viewportWidth, layout.viewportHeight),
      sceneOrigin: Offset(
        PdfPageLayout.horizontalPadding,
        layout.pageTop(index),
      ),
      active: _selectionPage == index,
      panFirst: true,
      onActivate: () => setState(() => _selectionPage = index),
      recognize: () => _ocr.recognizePdfPageText(_document!, index + 1),
      onTap: canHideToolbar ? _toggleToolbar : null,
      onLongPressSelection: canHideToolbar ? _hideToolbar : null,
      topInset:
          MediaQuery.viewPaddingOf(context).top +
          (canHideToolbar ? 0 : kToolbarHeight),
      child: tile,
    );
  }
}

class _Toolbar extends StatelessWidget implements PreferredSizeWidget {
  const _Toolbar({
    required this.visible,
    required this.fileName,
    required this.actions,
    required this.pen,
    required this.writing,
    this.onCopyText,
  });

  final bool visible;
  final String fileName;
  final ViewerActions actions;
  final VoidCallback? pen;
  final bool writing;
  final ViewerAction? onCopyText;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedSlide(
        offset: visible ? Offset.zero : const Offset(0, -1),
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 180),
        child: PlainBarComponent(
          title: fileName,
          backgroundColor: colors.backgroundBase,
          onBack: () => Navigator.maybePop(context),
          actions: [
            if (pen != null)
              IconButton(
                tooltip: writing ? 'Finish writing' : 'Write on PDF',
                onPressed: pen,
                icon: HugeIcon(
                  icon: writing
                      ? HugeIcons.strokeRoundedTick02
                      : HugeIcons.strokeRoundedPen01,
                  color: colors.primary,
                  size: 22,
                ),
              ),
            if (!writing)
              ViewerButtons(
                opensPdfTools: true,
                actions: actions,
                onCopyText: onCopyText,
                copyTextLabel: context.strings.copyPageText,
              ),
          ],
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.text, required this.action, this.field});

  final String text;
  final Widget action;
  final Widget? field;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          Spacing.xxl,
          MediaQuery.paddingOf(context).top + kToolbarHeight + Spacing.xxl,
          Spacing.xxl,
          Spacing.xxl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyles.body.copyWith(
                color: context.componentColors.textBase,
              ),
            ),
            if (field != null) ...[const SizedBox(height: Spacing.xl), field!],
            const SizedBox(height: Spacing.xl),
            action,
          ],
        ),
      ),
    );
  }
}

class _PageTile extends StatelessWidget {
  const _PageTile({
    required this.image,
    required this.failed,
    required this.onRetry,
    required this.externalLabel,
    required this.onOpenExternally,
  });

  final MemoryImage? image;
  final bool failed;
  final VoidCallback onRetry;
  final String? externalLabel;
  final ViewerAction onOpenExternally;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: DocumentPaper.background(context),
        boxShadow: [
          BoxShadow(
            color: colors.specialScrim.withValues(alpha: 0.2),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: failed
          ? ColoredBox(
              color: colors.fillLight,
              child: Center(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        context.strings.errorOpeningFile,
                        textAlign: TextAlign.center,
                        style: TextStyles.body.copyWith(color: colors.textBase),
                      ),
                      TextButton(
                        onPressed: onRetry,
                        child: Text(context.strings.retry),
                      ),
                      TextButton(
                        onPressed: () => onOpenExternally(context),
                        child: Text(
                          externalLabel ?? context.strings.openInAnotherApp,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          : image == null
          ? const Center(
              child: SizedBox.square(
                dimension: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Color(0xff007aff),
                ),
              ),
            )
          : DocumentPaper.display(
              context,
              Image(
                image: image!,
                fit: BoxFit.fill,
                gaplessPlayback: true,
                filterQuality: FilterQuality.low,
              ),
            ),
    );
  }
}

class _PageIndicator extends StatelessWidget {
  const _PageIndicator({
    required this.page,
    required this.total,
    required this.onTap,
  });
  final VoidCallback onTap;

  final ValueListenable<int> page;
  final int total;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return Positioned(
      right: Spacing.md,
      bottom: Spacing.xl + MediaQuery.paddingOf(context).bottom,
      child: ValueListenableBuilder<int>(
        valueListenable: page,
        builder: (context, page, _) => Material(
          color: colors.fillLight,
          elevation: 3,
          shadowColor: const Color(0x33000000),
          borderRadius: BorderRadius.circular(24),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    "$page / $total",
                    semanticsLabel:
                        "${context.strings.scanPageOfTotal(current: page, total: total)}. Go to page",
                    style: TextStyles.mini.copyWith(
                      color: colors.textBase,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 6),
                  HugeIcon(
                    icon: HugeIcons.strokeRoundedArrowDown01,
                    size: 14,
                    color: colors.primary,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
