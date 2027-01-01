import "dart:async";

import "package:database/services/documents/document.dart";
import "package:database/services/documents/text_window.dart";
import "package:database/services/workbench/vector_art.dart";
import "package:database/ui/viewer/vector_preview.dart";
import "package:database/ui/viewer/viewer_states.dart";
import "package:database/ui/viewer/viewer_toolbar.dart";
import "package:dbui_components/dbui_components.dart";
import "package:logging/logging.dart";
import "package:material_ui/material_ui.dart";
import "package:vault_strings/vault_strings.dart";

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
  final _window = TextWindow();
  int _page = 0;

  List<String>? _lines;

  Object? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load([int? page]) async {
    setState(() {
      _error = null;
      _lines = null;
      _page = page ?? _page;
    });
    try {
      final stream = await widget.document.stream();
      final lines = await _window.read(stream, _page);
      if (mounted) setState(() => _lines = lines);
    } catch (e, s) {
      _logger.warning("Could not show a text", e, s);
      if (mounted) setState(() => _error = e);
    }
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
    if (lines == null) return const ViewerLoading(preview: null, progress: 0);
    final colors = context.componentColors;
    final reader = SelectionArea(
      child: Scrollbar(
        child: ListView.builder(
          key: ValueKey(_page),
          padding: EdgeInsets.fromLTRB(
            Spacing.lg,
            Spacing.sm,
            Spacing.lg,
            Spacing.xxl + MediaQuery.paddingOf(context).bottom,
          ),
          itemCount:
              lines.length +
              (_window.hasNext(_page) ? 1 : 0) +
              (_page > 0 ? 1 : 0),
          itemBuilder: (context, index) {
            if (_page > 0 && index == 0) {
              return TextButton(
                onPressed: () => _load(_page - 1),
                child: Text(context.strings.previous),
              );
            }
            final line = _page == 0 ? index : index - 1;
            if (line == lines.length) {
              return TextButton(
                onPressed: () => _load(_page + 1),
                child: Text(context.strings.next),
              );
            }
            return Text(
              lines[line],
              style: TextStyles.body.copyWith(color: colors.textBase),
            );
          },
        ),
      ),
    );
    if (widget.document.name.toLowerCase().endsWith('.xml') &&
        _page == 0 &&
        !_window.hasNext(0) &&
        looksLikeVector(lines.take(64).join('\n'))) {
      return Padding(
        padding: const EdgeInsets.all(12),
        child: VectorPreview(source: () => lines.join('\n'), editor: reader),
      );
    }
    return reader;
  }
}
