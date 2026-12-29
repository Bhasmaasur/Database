import 'dart:async';

import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:database/pages/model/block.dart';
import 'package:database/pages/model/styled_text.dart';
import 'package:database/pages/ui/editor_session.dart';
import 'package:database/pages/ui/styled_controller.dart';
import 'package:material_ui/material_ui.dart';

/// A table with text in it. Tapping a cell writes in it, and its row and column can be changed then.
class SimpleTableBlock extends StatefulWidget {
  const SimpleTableBlock({
    super.key,
    required this.session,
    required this.block,
  });

  final EditorSession session;
  final Block block;

  @override
  State<SimpleTableBlock> createState() => _SimpleTableBlockState();
}

class _SimpleTableBlockState extends State<SimpleTableBlock> {
  List<List<StyledText>> _rows = [];
  (int, int)? _cell;
  StyledController? _controller;
  final _focus = FocusNode(debugLabel: 'cell');

  @override
  void initState() {
    super.initState();
    _rows = widget.block.rows;
    _focus.addListener(_onFocus);
  }

  @override
  void didUpdateWidget(SimpleTableBlock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(oldWidget.block, widget.block)) return;
    _rows = widget.block.rows;
    // Undone, for example
    if (_cell case (final y, final x)) {
      if (y >= _rows.length || x >= _rows[y].length) {
        _cell = null;
      } else if (_controller?.styled != _rows[y][x]) {
        _controller?.show(_rows[y][x]);
      }
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    _controller?.dispose();
    super.dispose();
  }

  void _onFocus() {
    if (!_focus.hasFocus && mounted) setState(() => _cell = null);
  }

  void _write(int y, int x) {
    if (widget.session.isLocked) return;
    widget.session.stopTyping();
    final old = _controller;
    late final StyledController controller;
    controller = StyledController(
      _rows[y][x],
      style: widget.session.style,
      hasGuard: false,
      onEdited: () {
        final rows = [
          for (final row in _rows) [...row],
        ];
        rows[y][x] = controller.styled;
        _rows = rows;
        widget.session.editor.typeBlock(widget.block.withRows(rows));
      },
    );
    setState(() {
      _cell = (y, x);
      _controller = controller;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      old?.dispose();
      if (!mounted || _controller != controller) return;
      _focus.requestFocus();
      controller.selection = TextSelection.collapsed(
        offset: controller.text.length,
      );
    });
  }

  void _change(List<List<StyledText>> rows) {
    _focus.unfocus();
    if (rows.isEmpty || rows.first.isEmpty) {
      return widget.session.editor.delete([widget.block.id]);
    }
    widget.session.editor.change(widget.block.withRows(rows));
  }

  Future<void> _menu(BuildContext context, int y, int x) async {
    final width = _rows.first.length;
    final hasHeader = widget.block.data['header'] == true;
    List<List<StyledText>> rows() => [
      for (final row in _rows) [...row],
    ];
    List<StyledText> blank() => List.filled(width, StyledText.empty);
    VaultPopupMenuOption<VoidCallback> option(
      String label,
      List<List<dynamic>> icon,
      VoidCallback action, {
      bool isDangerous = false,
    }) => VaultPopupMenuOption(
      value: action,
      label: label,
      labelColor: isDangerous ? context.componentColors.warning : null,
      leadingWidget: HugeIcon(icon: icon, size: 19),
    );
    final chosen = await showVaultPopupMenu<VoidCallback>(
      context: context,
      menuWidth: 250,
      options: [
        option(
          'Row below',
          HugeIcons.strokeRoundedArrowDown01,
          () => _change(rows()..insert(y + 1, blank())),
        ),
        option('Column to the right', HugeIcons.strokeRoundedArrowRight01, () {
          _change([
            for (final row in rows()) row..insert(x + 1, StyledText.empty),
          ]);
        }),
        option(
          hasHeader ? 'No heading row' : 'First row is a heading',
          HugeIcons.strokeRoundedGridTable,
          () => widget.session.editor.change(
            widget.block.withData({'header': hasHeader ? null : true}),
          ),
        ),
        option(
          'Delete row ${y + 1}',
          HugeIcons.strokeRoundedDelete02,
          () => _change(rows()..removeAt(y)),
          isDangerous: true,
        ),
        option(
          'Delete column ${x + 1}',
          HugeIcons.strokeRoundedDelete02,
          () => _change([for (final row in rows()) row..removeAt(x)]),
          isDangerous: true,
        ),
      ],
    );
    chosen?.call();
  }

  @override
  Widget build(BuildContext context) {
    if (_rows.isEmpty) return const SizedBox.shrink();
    final style = widget.session.style;
    final colors = style.colors;
    final line = colors.textBase.withValues(alpha: .13);
    final hasHeader = widget.block.data['header'] == true;
    final base = style.body.copyWith(
      fontSize: style.body.fontSize! - 1.5,
      height: 1.35,
    );
    final width = _rows.first.length;
    return LayoutBuilder(
      builder: (context, box) {
        // Wide enough to read, and as wide as the page if there are few columns
        final column = (box.maxWidth / width).clamp(112.0, double.infinity);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: BoxDecoration(
                    border: Border.all(color: line),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Table(
                    defaultColumnWidth: FixedColumnWidth(column),
                    border: TableBorder(
                      horizontalInside: BorderSide(color: line),
                      verticalInside: BorderSide(color: line),
                    ),
                    children: [
                      for (final (y, row) in _rows.indexed)
                        TableRow(
                          decoration: BoxDecoration(
                            color: y == 0 && hasHeader
                                ? colors.textBase.withValues(alpha: .05)
                                : null,
                          ),
                          children: [
                            for (var x = 0; x < width; x++)
                              _cellView(
                                context,
                                y,
                                x,
                                x < row.length ? row[x] : StyledText.empty,
                                y == 0 && hasHeader
                                    ? base.copyWith(fontWeight: FontWeight.w600)
                                    : base,
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),
            if (_cell case (final y, final x))
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Builder(
                  builder: (context) => GlassTextButton(
                    label: 'Row and column',
                    onTap: () => unawaited(_menu(context, y, x)),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _cellView(
    BuildContext context,
    int y,
    int x,
    StyledText text,
    TextStyle base,
  ) {
    final session = widget.session;
    const padding = EdgeInsets.symmetric(horizontal: 10, vertical: 8);
    if (_cell == (y, x) && _controller != null) {
      return Padding(
        padding: padding,
        child: TextField(
          // The keyboard stays while tools or other blocks are tapped.
          onTapOutside: (_) {},
          controller: _controller,
          focusNode: _focus,
          decoration: null,
          maxLines: null,
          style: base,
          cursorColor: session.style.colors.primary,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (_) => _controller?.onEdited?.call(),
          scrollPadding: const EdgeInsets.fromLTRB(20, 60, 20, 96),
        ),
      );
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _write(y, x),
      child: Padding(
        padding: padding,
        child: Text.rich(
          TextSpan(children: styledSpans(text, base, session.style)),
          style: base,
        ),
      ),
    );
  }
}
