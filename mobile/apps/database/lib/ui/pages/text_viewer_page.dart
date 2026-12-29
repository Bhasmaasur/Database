import "dart:async";
import "dart:convert";
import "dart:typed_data";

import "package:dbui_components/dbui_components.dart";
import "package:vault_strings/vault_strings.dart";
import "package:database/services/documents/document.dart";
import "package:database/ui/viewer/viewer_states.dart";
import "package:database/ui/viewer/viewer_toolbar.dart";
import "package:logging/logging.dart";
import "package:material_ui/material_ui.dart";

/// Shows a text file.
class TextViewerPage extends StatefulWidget {
  const TextViewerPage({
    super.key,
    required this.document,
    required this.actions,
  });

  final Document document;
  final ViewerActions actions;

  @override
  State<TextViewerPage> createState() => _TextViewerPageState();
}

class _TextViewerPageState extends State<TextViewerPage> {
  static final _logger = Logger("TextViewerPage");
  static const _longest = 2 * 1024 * 1024;

  List<String>? _lines;
  bool _isShortened = false;
  double _progress = 0;
  Object? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() {
      _error = null;
      _progress = 0;
    });
    try {
      final stream = await widget.document.stream();
      final bytes = await stream.chunk(
        0,
        onProgress: (received, total) {
          if (mounted && total > 0) {
            setState(() => _progress = received / total);
          }
        },
      );
      if (!mounted) return;
      setState(() {
        _isShortened = stream.size > _longest;
        _lines = const LineSplitter().convert(
          _decode(
            Uint8List.sublistView(
              bytes,
              0,
              _isShortened ? _longest : bytes.length,
            ),
          ),
        );
      });
    } catch (e, s) {
      _logger.warning("Could not show a text", e, s);
      if (mounted) setState(() => _error = e);
    }
  }

  /// Windows still writes some files with two bytes for every letter.
  static String _decode(Uint8List bytes) {
    if (bytes.length >= 2) {
      final isLittle = bytes[0] == 0xff && bytes[1] == 0xfe;
      final isBig = bytes[0] == 0xfe && bytes[1] == 0xff;
      if (isLittle || isBig) {
        final data = ByteData.sublistView(bytes);
        return String.fromCharCodes([
          for (var i = 2; i + 1 < bytes.length; i += 2)
            data.getUint16(i, isLittle ? Endian.little : Endian.big),
        ]);
      }
    }
    final text = utf8.decode(bytes, allowMalformed: true);
    return text.startsWith('\ufeff') ? text.substring(1) : text;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return Scaffold(
      backgroundColor: colors.backgroundBase,
      appBar: PlainBarComponent(
        title: widget.document.name,
        actions: [ViewerButtons(actions: widget.actions)],
      ),
      body: _body(context),
    );
  }

  Widget _body(BuildContext context) {
    final lines = _lines;
    if (_error != null) {
      return ViewerError(
        error: _error,
        onRetry: _load,
        onOpenExternally: widget.actions.openExternally,
      );
    }
    if (lines == null) return ViewerLoading(preview: null, progress: _progress);
    final colors = context.componentColors;
    return SelectionArea(
      child: Scrollbar(
        child: ListView.builder(
          padding: EdgeInsets.fromLTRB(
            Spacing.lg,
            Spacing.sm,
            Spacing.lg,
            Spacing.xxl + MediaQuery.paddingOf(context).bottom,
          ),
          itemCount: lines.length + (_isShortened ? 1 : 0),
          itemBuilder: (context, index) => index == lines.length
              ? Padding(
                  padding: const EdgeInsets.only(top: Spacing.xl),
                  child: Text(
                    context.strings.onlyBeginningShown,
                    style: TextStyles.mini.copyWith(color: colors.textLight),
                  ),
                )
              : Text(
                  lines[index],
                  style: TextStyles.body.copyWith(color: colors.textBase),
                ),
        ),
      ),
    );
  }
}
