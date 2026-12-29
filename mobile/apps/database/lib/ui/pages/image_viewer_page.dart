import "dart:async";
import "dart:typed_data";

import "package:dbui_components/dbui_components.dart";
import "package:vault_ui/ocr/text_detection.dart";
import "package:database/services/app_colors.dart";
import "package:database/services/documents/document.dart";
import "package:database/services/ocr/document_ocr.dart";
import "package:database/ui/components/system_bars.dart";
import "package:database/ui/viewer/copy_recognized_text.dart";
import "package:database/ui/viewer/document_text_selection.dart";
import "package:database/ui/viewer/viewer_states.dart";
import "package:database/ui/viewer/viewer_toolbar.dart";
import "package:database/vault/remote_store.dart";
import "package:logging/logging.dart";
import "package:material_ui/material_ui.dart";

/// Shows a picture. The preview is there at once, and gives way to the picture as soon as it has
/// arrived from the backup.
///
/// Large photos have a lighter version, which is sharp enough to fill the screen. The original is
/// only fetched to look closer.
class ImageViewerPage extends StatefulWidget {
  const ImageViewerPage({
    super.key,
    required this.document,
    required this.actions,
  });

  final Document document;
  final ViewerActions actions;

  @override
  State<ImageViewerPage> createState() => _ImageViewerPageState();
}

class _ImageViewerPageState extends State<ImageViewerPage> {
  static final _logger = Logger("ImageViewerPage");
  static const _maxScale = 4.0;
  static const _doubleTapScale = 2.5;
  static const _maxDimension = 3072;

  /// The lighter version is sharp up to about here.
  static const _originalFrom = 1.3;

  final _transformation = TransformationController();
  final _ocr = DocumentOcr();
  late final ImageProvider? _preview = switch (widget.document.preview) {
    final preview? => MemoryImage(preview),
    null => null,
  };
  ImageProvider? _image;
  bool _hasOriginal = false;
  bool _isLoading = false;
  double _progress = 0;
  Object? _error;
  bool _toolbarVisible = true;
  Offset _doubleTapAt = Offset.zero;
  Size _viewport = Size.zero;

  bool get _failed => _image == null && _error != null;

  @override
  void initState() {
    super.initState();
    _transformation.addListener(_lookCloser);
    unawaited(_load(original: !widget.document.hasViewCopy));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_failed) {
        _ocr.preloadWhenOpened(ModalRoute.of(context)?.animation);
      }
    });
  }

  @override
  void dispose() {
    _ocr.dispose();
    _transformation.dispose();
    unawaited(_image?.evict());
    super.dispose();
  }

  Future<void> _load({required bool original}) async {
    if (_isLoading) return;
    setState(() {
      _isLoading = true;
      _progress = 0;
      _error = null;
    });
    try {
      final bytes = await _fetch(original);
      if (!mounted) return;
      final image = ResizeImage(
        MemoryImage(bytes),
        width: _maxDimension,
        height: _maxDimension,
        policy: ResizeImagePolicy.fit,
      );
      Object? problem;
      await precacheImage(image, context, onError: (e, _) => problem = e);
      if (problem case final problem?) throw problem;
      if (!mounted) return;
      final before = _image;
      setState(() {
        _image = image;
        _hasOriginal = original;
      });
      unawaited(before?.evict());
    } catch (e, s) {
      _logger.warning("Could not show a picture", e, s);
      // Without the original, the lighter version is still there.
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
    if (mounted) _lookCloser();
  }

  Future<Uint8List> _fetch(bool original) async {
    void onProgress(int received, int total) {
      if (mounted && total > 0) setState(() => _progress = received / total);
    }

    if (!original) {
      try {
        return await widget.document.viewCopy(onProgress: onProgress);
      } on ObjectMissing {
        // Deleted by hand. The photo itself is a file of its own.
      }
    }
    return widget.document.original(onProgress: onProgress);
  }

  /// Fetches the original once somebody zooms in.
  void _lookCloser() {
    if (_image == null || _hasOriginal || _isLoading || _error != null) return;
    if (_transformation.value.getMaxScaleOnAxis() < _originalFrom) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_hasOriginal) unawaited(_load(original: true));
    });
  }

  void _toggleZoom() {
    final zoomedIn = _transformation.value.getMaxScaleOnAxis() > 1.01;
    final scale = zoomedIn ? 1.0 : _doubleTapScale;
    final scene = _transformation.toScene(_doubleTapAt);
    final x = (_doubleTapAt.dx - scene.dx * scale).clamp(
      _viewport.width * (1 - scale),
      0.0,
    );
    final y = (_doubleTapAt.dy - scene.dy * scale).clamp(
      _viewport.height * (1 - scale),
      0.0,
    );
    _transformation.value = Matrix4.translationValues(x, y, 0)
      ..scaleByDouble(scale, scale, 1, 1);
  }

  void _toggleToolbar() => setState(() => _toolbarVisible = !_toolbarVisible);

  void _hideToolbar() {
    if (_toolbarVisible) setState(() => _toolbarVisible = false);
  }

  @override
  Widget build(BuildContext context) {
    final canHideToolbar =
        !_failed && !MediaQuery.accessibleNavigationOf(context);
    return Theme(
      data: AppColors.instance.darkPageTheme,
      child: DarkPage(
        child: Scaffold(
          backgroundColor: Colors.black,
          extendBodyBehindAppBar: true,
          appBar: ViewerToolbar(
            visible: _toolbarVisible || !canHideToolbar,
            fileName: widget.document.name,
            actions: widget.actions,
            onCopyText: _image == null
                ? null
                : (context) => copyRecognizedText(context, _recognize),
          ),
          body: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTap: canHideToolbar ? _toggleToolbar : null,
            onDoubleTapDown: (details) => _doubleTapAt = details.localPosition,
            onDoubleTap: _failed ? null : _toggleZoom,
            child: _failed
                ? ViewerError(
                    error: _error,
                    onRetry: () =>
                        _load(original: !widget.document.hasViewCopy),
                    onOpenExternally: widget.actions.openExternally,
                  )
                : _buildImage(canHideToolbar),
          ),
        ),
      ),
    );
  }

  Future<TextDetectionResult> _recognize() async =>
      _ocr.recognizeImageText((await widget.document.asFile()).path);

  Widget _buildImage(bool canHideToolbar) {
    final topInset =
        MediaQuery.viewPaddingOf(context).top +
        (canHideToolbar ? 0 : kToolbarHeight);
    return LayoutBuilder(
      builder: (context, constraints) {
        if (_viewport != Size.zero && _viewport != constraints.biggest) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _transformation.value = Matrix4.identity();
          });
        }
        _viewport = constraints.biggest;
        final shown = _image ?? _preview;
        final image = shown == null
            ? const Center(
                child: LoadingComponent(
                  size: LoadingComponentSize.large,
                  color: Colors.white,
                ),
              )
            : Image(
                image: shown,
                width: _viewport.width,
                height: _viewport.height,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.medium,
                gaplessPlayback: true,
                semanticLabel: widget.document.name,
              );
        final viewer = InteractiveViewer(
          transformationController: _transformation,
          minScale: 1,
          maxScale: _maxScale,
          child: DocumentTextSelection(
            transformation: _transformation,
            viewport: _viewport,
            recognize: _recognize,
            onTap: canHideToolbar ? _toggleToolbar : null,
            onLongPressSelection: canHideToolbar ? _hideToolbar : null,
            topInset: topInset,
            child: image,
          ),
        );
        if (!_isLoading) return viewer;
        return Stack(
          children: [
            viewer,
            IgnorePointer(child: ViewerProgress(progress: _progress)),
          ],
        );
      },
    );
  }
}
