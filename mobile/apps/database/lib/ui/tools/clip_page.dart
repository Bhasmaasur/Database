import 'dart:async';
import 'dart:io';

import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:database/services/documents/document_kind.dart';
import 'package:database/services/pdf/pdf_engine.dart';
import 'package:database/ui/tools/result_page.dart';
import 'package:database/ui/tools/tool_file.dart';
import 'package:database/ui/tools/tool_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:video_player/video_player.dart';

const mediaKinds = {
  '.mp4',
  '.m4v',
  '.mov',
  '.m4a',
  '.3gp',
  '.aac',
  '.mp3',
  '.webm',
  '.mkv',
  '.wav',
  '.flac',
  '.ogg',
  '.avi',
  '.opus',
  '.amr',
  '.oga',
  '.ts',
};
const _clipKinds = {'.mp4', '.m4v', '.mov', '.m4a', '.3gp', '.aac', '.mp3'};

class ClipPage extends StatefulWidget {
  const ClipPage({
    super.key,
    required this.source,
    required this.file,
    required this.onBytes,
  });
  final ToolFile source;
  final File file;
  final VoidCallback onBytes;
  @override
  State<ClipPage> createState() => _ClipPageState();
}

class _ClipPageState extends State<ClipPage> {
  late final _player = VideoPlayerController.file(widget.file);
  late final _ext = p.extension(widget.source.name).toLowerCase();
  late final _video = DocumentKind.of(widget.source.name) == DocumentKind.video;
  RangeValues? _range;
  bool _failed = false;
  bool _mute = false;
  bool _audioOnly = false;
  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  Future<void> _start() async {
    try {
      await _player.initialize();
      if (!mounted) return;
      final ms = _player.value.duration.inMilliseconds;
      if (ms <= 0) throw const FormatException();
      setState(() => _range = RangeValues(0, ms.toDouble()));
      _player.addListener(_watch);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _watch() {
    final range = _range;
    if (range != null &&
        _player.value.isPlaying &&
        _player.value.position.inMilliseconds >= range.end) {
      unawaited(_player.pause());
    }
  }

  @override
  void dispose() {
    _player.removeListener(_watch);
    unawaited(_player.dispose());
    super.dispose();
  }

  String _time(double ms) {
    final t = Duration(milliseconds: ms.round());
    return '${t.inMinutes}:${t.inSeconds.remainder(60).toString().padLeft(2, '0')}.${t.inMilliseconds.remainder(1000) ~/ 100}';
  }

  Future<void> _save() async {
    final range = _range!;
    await _player.pause();
    if (!mounted) return;
    final ext = _ext == '.mp3'
        ? '.mp3'
        : _video && !_audioOnly
        ? '.mp4'
        : '.m4a';
    final target = await runJob(context, 'Saving clip…', (_) async {
      final out = File(newPdfPath('clip$ext'));
      await out.parent.create(recursive: true);
      try {
        await PdfEngine.instance.run<Object?>('trimMedia', {
          'path': widget.file.path,
          'out': out.path,
          'start': (range.start * 1000).round(),
          'end': (range.end * 1000).round(),
          'mute': _mute,
          'audioOnly': _audioOnly || !_video,
        });
        if (!await out.exists() || await out.length() == 0) {
          throw const FormatException();
        }
        return ToolResult(out, '${widget.source.title} clip$ext');
      } catch (_) {
        throw const PdfProblem(
          'This track or time range could not be exported. Try a different clip or format.',
        );
      }
    });
    if (mounted && target != null) {
      await showResults(
        context,
        [target],
        original: widget.source.stored,
        closesPage: true,
        note: 'Check the clip before sharing',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final range = _range;
    final supported = _clipKinds.contains(_ext);
    return ToolFrame(
      title: widget.source.name,
      actions: [
        RoundButtonComponent(
          icon: const HugeIcon(icon: HugeIcons.strokeRoundedSourceCode),
          tooltip: 'Byte editor',
          onTap: widget.onBytes,
        ),
      ],
      actionLabel: supported && range != null ? 'Save clip' : null,
      onAction: range != null && range.end - range.start >= 100 ? _save : null,
      body: Builder(
        builder: (ctx) => ListView(
          padding: EdgeInsets.fromLTRB(16, 12, 16, ToolInset.of(ctx) + 20),
          children: [
            if (_failed)
              const Text(
                'This phone cannot play this file. The byte editor is still available.',
              )
            else if (range == null)
              const Center(child: CircularProgressIndicator())
            else ...[
              if (_video)
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(ctx).height * .42,
                  ),
                  child: Center(
                    child: AspectRatio(
                      aspectRatio: _player.value.aspectRatio,
                      child: VideoPlayer(_player),
                    ),
                  ),
                )
              else
                const Center(
                  child: SymbolComponent(
                    icon: HugeIcons.strokeRoundedMusicNote01,
                  ),
                ),
              const SizedBox(height: 20),
              VideoProgressIndicator(
                _player,
                allowScrubbing: true,
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
              ValueListenableBuilder<VideoPlayerValue>(
                valueListenable: _player,
                builder: (ctx, v, _) => TextButton(
                  onPressed: () async {
                    if (v.isPlaying) {
                      await _player.pause();
                      return;
                    }
                    if (v.position.inMilliseconds < range.start ||
                        v.position.inMilliseconds >= range.end - 100 ||
                        v.isCompleted) {
                      await _player.seekTo(
                        Duration(milliseconds: range.start.round()),
                      );
                    }
                    await _player.play();
                  },
                  child: Text(
                    '${v.isPlaying ? 'Pause' : 'Play'}  ·  ${_time(v.position.inMilliseconds.toDouble())}',
                  ),
                ),
              ),
              if (supported) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('From ${_time(range.start)}'),
                    Text('To ${_time(range.end)}'),
                  ],
                ),
                RangeSlider(
                  values: range,
                  max: _player.value.duration.inMilliseconds.toDouble(),
                  onChanged: (r) => setState(() => _range = r),
                  onChangeEnd: (r) async {
                    await _player.pause();
                    await _player.seekTo(
                      Duration(milliseconds: r.start.round()),
                    );
                  },
                ),
                if (_video) ...[
                  SegmentedComponent<int>(
                    selected: _mute
                        ? 1
                        : _audioOnly
                        ? 2
                        : 0,
                    segments: const [
                      (0, 'Video'),
                      (1, 'Mute'),
                      (2, 'Audio only'),
                    ],
                    onChanged: (v) => setState(() {
                      _mute = v == 1;
                      _audioOnly = v == 2;
                    }),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'Video clips can start at an earlier keyframe. Check the first frames before sharing. Export depends on the phone codec.',
                    style: TextStyles.mini.copyWith(
                      color: ctx.componentColors.textLight,
                    ),
                  ),
                ],
              ] else
                const Text(
                  'Playback only for this format. Use the byte editor for raw changes.',
                ),
            ],
          ],
        ),
      ),
    );
  }
}
