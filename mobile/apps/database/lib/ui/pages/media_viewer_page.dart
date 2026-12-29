import "dart:async";

import "package:dbui_components/dbui_components.dart";
import "package:dbui_components/hugeicons.dart";
import "package:vault_strings/vault_strings.dart";
import "package:flutter/services.dart";
import "package:database/services/app_colors.dart";
import "package:database/services/documents/document.dart";
import "package:database/services/documents/document_kind.dart";
import "package:database/services/documents/document_server.dart";
import "package:database/services/documents/preview_service.dart";
import "package:database/services/files/phone_files.dart";
import "package:database/ui/components/system_bars.dart";
import "package:database/ui/viewer/viewer_states.dart";
import "package:database/ui/viewer/viewer_toolbar.dart";
import "package:logging/logging.dart";
import "package:material_ui/material_ui.dart";
import "package:video_player/video_player.dart";

/// Plays a film or music while it is still arriving from the backup.
class MediaViewerPage extends StatefulWidget {
  const MediaViewerPage({
    super.key,
    required this.document,
    required this.actions,
  });

  final Document document;
  final ViewerActions actions;

  @override
  State<MediaViewerPage> createState() => _MediaViewerPageState();
}

class _MediaViewerPageState extends State<MediaViewerPage> {
  static final _logger = Logger("MediaViewerPage");
  static const _hideAfter = Duration(seconds: 3);
  static const _skip = Duration(seconds: 10);

  late final ImageProvider? _preview = switch (widget.document.preview) {
    final preview? => MemoryImage(preview),
    null => null,
  };
  Uri? _address;
  VideoPlayerController? _player;
  Object? _error;
  bool _controlsVisible = true;
  bool _isFullScreen = false;

  /// By the user. The player also stops to wait for more of the film.
  bool _isPaused = false;
  Offset _doubleTapAt = Offset.zero;
  Timer? _hideTimer;

  bool get _isAudio => widget.document.kind == DocumentKind.audio;

  @override
  void initState() {
    super.initState();
    PhoneFiles.instance.keepAwake(true);
    unawaited(_start());
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    PhoneFiles.instance.keepAwake(false);
    if (_isFullScreen) unawaited(_leaveFullScreen());
    unawaited(_stop());
    super.dispose();
  }

  Future<void> _stop() async {
    final player = _player, address = _address;
    _player = null;
    _address = null;
    await player?.dispose();
    if (address != null) await DocumentServer.instance.remove(address);
  }

  Future<void> _start() async {
    setState(() {
      _error = null;
      _isPaused = false;
    });
    await _stop();
    VideoPlayerController? player;
    try {
      // Says what is wrong with the backup or the connection, which the player could not.
      await (await widget.document.stream()).chunk(0);
      if (!mounted) return;
      _address = await DocumentServer.instance.add(widget.document);
      if (!mounted) return await _stop();
      player = VideoPlayerController.networkUrl(_address!);
      _player = player;
      await player.initialize();
      if (!mounted) return;
      player.addListener(_onChanged);
      setState(() {});
      await player.play();
      _hideControlsSoon();
      final document = widget.document;
      if (document is StoredDocument && _address != null) {
        unawaited(PreviewService.instance.learnFrom(document.file, _address!));
      }
    } catch (e, s) {
      _logger.warning("Could not play a file", e, s);
      if (mounted && identical(_player, player)) setState(() => _error = e);
    }
  }

  void _onChanged() {
    final player = _player;
    if (!mounted || player == null) return;
    if (player.value.hasError && _error == null) {
      _logger.warning("Playing stopped", player.value.errorDescription);
      setState(() => _error = player.value.errorDescription ?? "");
    }
    if (player.value.isCompleted && !_isPaused) {
      setState(() {
        _isPaused = true;
        _controlsVisible = true;
      });
    }
  }

  void _hideControlsSoon() {
    _hideTimer?.cancel();
    if (_isAudio || MediaQuery.accessibleNavigationOf(context)) return;
    _hideTimer = Timer(_hideAfter, () {
      if (mounted && (_player?.value.isPlaying ?? false)) {
        setState(() => _controlsVisible = false);
      }
    });
  }

  void _toggleControls() {
    if (_isAudio) return;
    setState(() => _controlsVisible = !_controlsVisible);
    if (_controlsVisible) _hideControlsSoon();
  }

  Future<void> _togglePlay() async {
    final player = _player;
    if (player == null) return;
    setState(() => _isPaused = !_isPaused);
    if (_isPaused) {
      await player.pause();
    } else {
      if (player.value.isCompleted) await player.seekTo(Duration.zero);
      await player.play();
    }
    if (mounted) _hideControlsSoon();
  }

  /// A double tap on the left or right goes back or ahead.
  Future<void> _skipFrom(Offset at) async {
    final player = _player;
    if (player == null || !player.value.isInitialized) return;
    final isBack = at.dx < MediaQuery.sizeOf(context).width / 2;
    await player.seekTo(player.value.position + (isBack ? -_skip : _skip));
  }

  Future<void> _toggleFullScreen() async {
    final isFullScreen = !_isFullScreen;
    setState(() => _isFullScreen = isFullScreen);
    if (!isFullScreen) return _leaveFullScreen();
    final isWide = (_player?.value.aspectRatio ?? 1) >= 1;
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    await SystemChrome.setPreferredOrientations([
      if (isWide) ...[
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ] else
        DeviceOrientation.portraitUp,
    ]);
  }

  static Future<void> _leaveFullScreen() async {
    await SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.manual,
      overlays: SystemUiOverlay.values,
    );
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    await SystemChrome.setPreferredOrientations(const []);
  }

  @override
  Widget build(BuildContext context) {
    final showControls = _controlsVisible || _isAudio || _error != null;
    return Theme(
      data: AppColors.instance.darkPageTheme,
      child: PopScope(
        canPop: !_isFullScreen,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) unawaited(_toggleFullScreen());
        },
        child: DarkPage(
          child: Scaffold(
            backgroundColor: Colors.black,
            extendBodyBehindAppBar: true,
            appBar: ViewerToolbar(
              visible: showControls,
              fileName: widget.document.name,
              actions: widget.actions,
            ),
            body: GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTap: _toggleControls,
              onDoubleTapDown: (details) =>
                  _doubleTapAt = details.localPosition,
              onDoubleTap: () => _skipFrom(_doubleTapAt),
              child: Builder(
                builder: (context) => _error != null
                    ? ViewerError(
                        error: _error,
                        message: context.strings.cannotPlayFile,
                        onRetry: _start,
                        onOpenExternally: widget.actions.openExternally,
                      )
                    : _content(context, showControls),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _content(BuildContext context, bool showControls) {
    final player = _player;
    if (player == null || !player.value.isInitialized) {
      return Stack(
        fit: StackFit.expand,
        children: [
          if (_isAudio) _Cover(preview: _preview),
          if (!_isAudio && _preview != null)
            Image(
              image: _preview,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.medium,
              excludeFromSemantics: true,
            ),
          const Center(
            child: LoadingComponent(
              size: LoadingComponentSize.large,
              color: Colors.white,
            ),
          ),
        ],
      );
    }
    return ValueListenableBuilder(
      valueListenable: player,
      builder: (context, value, _) => Stack(
        fit: StackFit.expand,
        children: [
          if (_isAudio)
            _Cover(preview: _preview)
          else
            Center(
              child: AspectRatio(
                aspectRatio: value.aspectRatio,
                child: VideoPlayer(player),
              ),
            ),
          if (value.isBuffering && !value.isCompleted)
            const Center(
              child: LoadingComponent(
                size: LoadingComponentSize.large,
                color: Colors.white,
              ),
            ),
          IgnorePointer(
            ignoring: !showControls,
            // Glass cannot fade, so it moves out of the way.
            child: AnimatedSlide(
              offset: showControls ? Offset.zero : const Offset(0, .3),
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeInOutCubic,
              child: _Controls(
                value: value,
                isPaused: _isPaused,
                isAudio: _isAudio,
                onTogglePlay: _togglePlay,
                onSeek: (position) async {
                  await player.seekTo(position);
                  if (mounted) _hideControlsSoon();
                },
                onSeekStart: () => _hideTimer?.cancel(),
                onToggleFullScreen: _isAudio ? null : _toggleFullScreen,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Cover extends StatelessWidget {
  const _Cover({required this.preview});

  final ImageProvider? preview;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final preview = this.preview;
    return Center(
      child: Container(
        width: 220,
        height: 220,
        margin: const EdgeInsets.only(bottom: 80),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: colors.fillLight,
          borderRadius: BorderRadius.circular(24),
        ),
        child: preview != null
            ? Image(image: preview, fit: BoxFit.cover)
            : Center(
                child: HugeIcon(
                  icon: HugeIcons.strokeRoundedMusicNote01,
                  color: colors.textLight,
                  size: 72,
                ),
              ),
      ),
    );
  }
}

class _Controls extends StatefulWidget {
  const _Controls({
    required this.value,
    required this.isPaused,
    required this.isAudio,
    required this.onTogglePlay,
    required this.onSeek,
    required this.onSeekStart,
    required this.onToggleFullScreen,
  });

  final VideoPlayerValue value;
  final bool isPaused;
  final bool isAudio;
  final VoidCallback onTogglePlay;
  final ValueChanged<Duration> onSeek;
  final VoidCallback onSeekStart;
  final VoidCallback? onToggleFullScreen;

  @override
  State<_Controls> createState() => _ControlsState();
}

class _ControlsState extends State<_Controls> {
  /// Where the finger is, while it moves.
  double? _seeking;

  static String _time(Duration time) {
    final hours = time.inHours;
    final minutes = time.inMinutes % 60, seconds = time.inSeconds % 60;
    final short = '$minutes:${seconds.toString().padLeft(2, '0')}';
    return hours == 0 ? short : '$hours:${short.padLeft(5, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.strings;
    final value = widget.value;
    final total = value.duration.inMilliseconds.toDouble();
    final position = (_seeking ?? value.position.inMilliseconds.toDouble())
        .clamp(0.0, total);
    final style = TextStyles.mini.copyWith(color: Colors.white);
    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          14,
          0,
          14,
          14 + MediaQuery.viewPaddingOf(context).bottom,
        ),
        child: GlassSurface(
          borderRadius: BorderRadius.circular(30),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: SizedBox(
              height: 60,
              child: Row(
                children: [
                  IconButton(
                    tooltip: widget.isPaused ? l10n.playMedia : l10n.pauseMedia,
                    onPressed: widget.onTogglePlay,
                    iconSize: 34,
                    color: Colors.white,
                    icon: Icon(
                      widget.isPaused
                          ? Icons.play_arrow_rounded
                          : Icons.pause_rounded,
                    ),
                  ),
                  Expanded(
                    child: SliderTheme(
                      data: SliderThemeData(
                        trackHeight: 5,
                        activeTrackColor: Colors.white,
                        inactiveTrackColor: Colors.white.withValues(alpha: .28),
                        secondaryActiveTrackColor: Colors.white.withValues(
                          alpha: .3,
                        ),
                        thumbShape: const _PillThumb(),
                        overlayShape: const RoundSliderOverlayShape(
                          overlayRadius: 14,
                        ),
                        overlayColor: Colors.transparent,
                      ),
                      child: Slider(
                        max: total <= 0 ? 1 : total,
                        value: position,
                        secondaryTrackValue: value.buffered.isEmpty
                            ? null
                            : value.buffered.last.end.inMilliseconds
                                  .toDouble()
                                  .clamp(0.0, total),
                        onChangeStart: (_) => widget.onSeekStart(),
                        onChanged: (at) => setState(() => _seeking = at),
                        onChangeEnd: (at) {
                          setState(() => _seeking = null);
                          widget.onSeek(Duration(milliseconds: at.round()));
                        },
                      ),
                    ),
                  ),
                  MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 1.2,
                    child: Text(
                      '${_time(Duration(milliseconds: position.round()))} / '
                      '${_time(value.duration)}',
                      style: style,
                    ),
                  ),
                  if (widget.onToggleFullScreen != null)
                    IconButton(
                      tooltip: l10n.fullScreen,
                      onPressed: widget.onToggleFullScreen,
                      color: Colors.white,
                      icon: const Icon(Icons.fullscreen_rounded),
                    )
                  else
                    const SizedBox(width: 14),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A white capsule that grows a little while it is moved.
class _PillThumb extends SliderComponentShape {
  const _PillThumb();

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => const Size(24, 16);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final grown = 1 + .22 * activationAnimation.value;
    final pill = RRect.fromRectAndRadius(
      Rect.fromCenter(center: center, width: 24 * grown, height: 16 * grown),
      const Radius.circular(20),
    );
    context.canvas
      ..drawRRect(
        pill.shift(const Offset(0, 1.5)),
        Paint()
          ..color = Colors.black.withValues(alpha: .28)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      )
      ..drawRRect(pill, Paint()..color = Colors.white);
  }
}
