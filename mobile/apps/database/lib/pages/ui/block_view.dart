import 'dart:async';

import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:database/pages/model/block.dart';
import 'package:database/pages/model/styled_text.dart';
import 'package:database/pages/ui/block_menu.dart';
import 'package:database/pages/ui/editor_session.dart';
import 'package:database/pages/ui/icon_picker.dart';
import 'package:database/pages/ui/media_blocks.dart';
import 'package:database/pages/ui/page_style.dart';
import 'package:database/pages/ui/page_symbol.dart';
import 'package:database/pages/ui/simple_table.dart';
import 'package:database/pages/ui/styled_controller.dart';
import 'package:material_ui/material_ui.dart';

/// How far the text of a page is from the side of the screen.
const pageMargin = 22.0;
const _step = 24.0;

/// All blocks of a page, as part of a page that scrolls.
class BlockList extends StatefulWidget {
  const BlockList({super.key, required this.session});

  final EditorSession session;

  @override
  State<BlockList> createState() => _BlockListState();
}

class _BlockListState extends State<BlockList> {
  EditorSession get session => widget.session;
  int _held = -1;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session.editor,
    builder: (context, _) {
      final editor = session.editor;
      final shown = shownBlocks(editor.blocks);
      return SliverReorderableList(
        itemCount: shown.length,
        itemBuilder: (context, i) => BlockView(
          key: ValueKey(editor.blocks[shown[i]].id),
          session: session,
          id: editor.blocks[shown[i]].id,
          place: i,
        ),
        proxyDecorator: (child, _, animation) => AnimatedBuilder(
          animation: animation,
          builder: (context, child) =>
              Transform.scale(scale: 1 + .025 * animation.value, child: child),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: GlassSurface(
              kind: GlassKind.panel,
              borderRadius: BorderRadius.circular(18),
              child: Transform.translate(
                offset: const Offset(-8, 0),
                child: Material(type: MaterialType.transparency, child: child),
              ),
            ),
          ),
        ),
        onReorderStart: (i) {
          _held = i;
          session.stopTyping();
          unawaited(HapticFeedback.mediumImpact());
        },
        onReorderEnd: (i) {
          // Held, but not moved: it is marked.
          if (i == _held && i < shown.length) {
            editor.toggleSelection(editor.blocks[shown[i]].id);
          }
        },
        onReorderItem: (from, to) {
          final id = editor.blocks[shown[from]].id;
          final rest = [...shown]..removeAt(from);
          // Not into its own branch
          final place = to >= rest.length ? editor.blocks.length : rest[to];
          editor.moveTo(id, place);
        },
      );
    },
  );
}

class BlockView extends StatefulWidget {
  const BlockView({
    super.key,
    required this.session,
    required this.id,
    required this.place,
  });

  final EditorSession session;
  final String id;
  final int place;

  @override
  State<BlockView> createState() => _BlockViewState();
}

class _BlockViewState extends State<BlockView> {
  EditorSession get session => widget.session;
  String get id => widget.id;
  int get place => widget.place;

  /// What was drawn last, and what it depended on. While one block is typed in, the others stay as
  /// they are.
  Widget? _drawn;
  Object? _reasons;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) {
      session.places[id] = context;
      final editor = session.editor;
      final index = editor.indexOf(id);
      if (index < 0) return const SizedBox.shrink();
      final block = editor.blocks[index];
      final reasons = (
        block,
        place,
        index == 0,
        editor.blocks.length == 1,
        block.type == BlockType.number ? numberOf(editor.blocks, index) : 0,
        // Shows the headings of all others
        block.type == BlockType.contents ? editor.blocks : null,
        (editor.selected.isNotEmpty, editor.selected.contains(id)),
        (session.isLive(id), session.focused == id && session.isTyping),
        session.isLocked,
        session.style,
      );
      if (_drawn case final drawn? when reasons == _reasons) return drawn;
      _reasons = reasons;
      return _drawn = _draw(context, block, index);
    },
  );

  Widget _draw(BuildContext context, Block block, int index) {
    final editor = session.editor;
    final style = session.style;
    final isSelected = editor.selected.contains(id);
    final isSelecting = editor.selected.isNotEmpty;
    final canType = block.type.hasText && !session.isLocked && !isSelecting;
    final ground = PageColor.of(block.ground);
    Widget content = Padding(
      padding: EdgeInsets.only(
        top: (index == 0 ? 0 : PageStyle.gapAbove(block.type)) + 1.5,
        bottom: 1.5,
      ),
      child: ground == null || block.type == BlockType.callout
          ? _content(context, block, index, style)
          : DecoratedBox(
              decoration: BoxDecoration(
                color: style.ground(ground),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: _content(context, block, index, style),
              ),
            ),
    );
    if (isSelecting) {
      content = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          unawaited(HapticFeedback.selectionClick());
          editor.toggleSelection(id);
        },
        child: IgnorePointer(child: content),
      );
    }
    content = Stack(
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          decoration: BoxDecoration(
            color: style.colors.primary.withValues(alpha: isSelected ? .13 : 0),
            borderRadius: BorderRadius.circular(10),
          ),
          margin: const EdgeInsets.symmetric(horizontal: 8),
          padding: EdgeInsets.only(
            left: pageMargin - 8 + block.depth * _step,
            right: pageMargin - 8,
          ),
          child: content,
        ),
        if (canType && session.focused == id && session.isTyping)
          Positioned(
            left: block.depth * _step - 2,
            top: 0,
            bottom: 0,
            child: _Handle(session: session, block: block),
          ),
      ],
    );
    if (session.isLocked) return content;
    return ReorderableDelayedDragStartListener(
      index: place,
      enabled: !session.isLive(id) || !session.isTyping,
      child: content,
    );
  }

  Widget _content(
    BuildContext context,
    Block block,
    int index,
    PageStyle style,
  ) {
    final colors = style.colors;
    if (!block.type.hasText) {
      return switch (block.type) {
        BlockType.divider => Padding(
          padding: const EdgeInsets.symmetric(vertical: 11),
          child: Container(
            height: 1.2,
            color: colors.textBase.withValues(alpha: .13),
          ),
        ),
        BlockType.image => PictureBlock(session: session, block: block),
        BlockType.file => FileBlock(session: session, block: block),
        BlockType.bookmark => BookmarkBlock(session: session, block: block),
        BlockType.page => PageLinkBlock(session: session, block: block),
        BlockType.table => SimpleTableBlock(session: session, block: block),
        _ => ContentsBlock(session: session),
      };
    }
    final text = _BlockText(
      key: session.keyOf(block.id),
      session: session,
      block: block,
    );
    final line = style.forBlock(block);
    final lineHeight = line.fontSize! * line.height!;

    Widget beside(Widget sign, {double width = 26}) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: width,
          height: MediaQuery.textScalerOf(context).scale(lineHeight),
          child: Align(alignment: const Alignment(-.6, 0), child: sign),
        ),
        Expanded(child: text),
      ],
    );

    return switch (block.type) {
      BlockType.todo => beside(
        _Tick(
          isOn: block.isChecked,
          colors: colors,
          onTap: () => session.editor.check(block.id, !block.isChecked),
        ),
        width: 30,
      ),
      BlockType.bullet => beside(
        Container(
          width: block.depth.isEven ? 6 : 6.5,
          height: block.depth.isEven ? 6 : 6.5,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: block.depth.isEven ? line.color : null,
            border: block.depth.isEven
                ? null
                : Border.all(color: line.color!, width: 1.4),
          ),
        ),
      ),
      BlockType.number => beside(
        FittedBox(
          child: Text(
            '${numberOf(session.editor.blocks, index)}.',
            style: line.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
      BlockType.toggle => beside(
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => session.editor.setClosed(block.id, !block.isClosed),
          child: Semantics(
            button: true,
            label: block.isClosed ? 'Open' : 'Close',
            child: AnimatedRotation(
              turns: block.isClosed ? 0 : .25,
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              child: Icon(
                Icons.play_arrow_rounded,
                size: 23,
                color: colors.textBase.withValues(alpha: .75),
              ),
            ),
          ),
        ),
      ),
      BlockType.quote => DecoratedBox(
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: line.color!, width: 3)),
        ),
        child: Padding(
          padding: const EdgeInsets.only(left: 14, top: 3, bottom: 3),
          child: text,
        ),
      ),
      BlockType.callout => _Callout(
        session: session,
        block: block,
        child: text,
      ),
      BlockType.code => _Code(session: session, block: block, child: text),
      _ => text,
    };
  }
}

/// Comes up beside the block that is typed in: it opens what can be done with it.
class _Handle extends StatelessWidget {
  const _Handle({required this.session, required this.block});

  final EditorSession session;
  final Block block;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: () => unawaited(showBlockMenu(session, block.id)),
    child: Semantics(
      button: true,
      label: 'Block',
      child: SizedBox(
        width: 22,
        child: Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: EdgeInsets.only(top: PageStyle.gapAbove(block.type) + 5),
            child: Icon(
              Icons.drag_indicator_rounded,
              size: 18,
              color: session.style.colors.textLighter,
            ),
          ),
        ),
      ),
    ),
  );
}

class _Tick extends StatelessWidget {
  const _Tick({required this.isOn, required this.colors, required this.onTap});

  final bool isOn;
  final ColorTokens colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    checked: isOn,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        unawaited(HapticFeedback.lightImpact());
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: 20,
        height: 20,
        decoration: BoxDecoration(
          color: isOn ? colors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(6.5),
          border: Border.all(
            color: isOn ? colors.primary : colors.textLighter,
            width: 1.7,
          ),
        ),
        child: isOn
            ? Icon(Icons.check_rounded, size: 15, color: colors.onPrimary)
            : null,
      ),
    ),
  );
}

class _Callout extends StatelessWidget {
  const _Callout({
    required this.session,
    required this.block,
    required this.child,
  });

  final EditorSession session;
  final Block block;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final style = session.style;
    final ground = PageColor.of(block.ground);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: ground == null ? style.colors.fillLight : style.ground(ground),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 11, 14, 11),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: session.isLocked
                  ? null
                  : () async {
                      final icon = await pickIcon(context, canRemove: false);
                      final latest = session.editor.block(block.id);
                      if (icon == null || latest == null) return;
                      session.editor.change(latest.withData({'icon': icon}));
                    },
              child: Padding(
                padding: const EdgeInsets.only(right: 10, top: 1),
                child: IconView(
                  icon: PageSymbol.ofNote(block.word('icon')),
                  size: 23,
                ),
              ),
            ),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}

class _Code extends StatelessWidget {
  const _Code({
    required this.session,
    required this.block,
    required this.child,
  });

  final EditorSession session;
  final Block block;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = session.style.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.fillLight,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 6, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    block.word('language') ?? 'Code',
                    style: TextStyles.tiny.copyWith(color: colors.textLight),
                  ),
                ),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () =>
                      Clipboard.setData(ClipboardData(text: block.text.text)),
                  child: Semantics(
                    button: true,
                    label: 'Copy',
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: HugeIcon(
                        icon: HugeIcons.strokeRoundedCopy01,
                        size: 16,
                        color: colors.textLight,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            Padding(padding: const EdgeInsets.only(right: 8), child: child),
          ],
        ),
      ),
    );
  }
}

/// The text of a block: a text field while it is typed in, and text otherwise.
class _BlockText extends StatefulWidget {
  const _BlockText({super.key, required this.session, required this.block});

  final EditorSession session;
  final Block block;

  @override
  State<_BlockText> createState() => _BlockTextState();
}

class _BlockTextState extends State<_BlockText> {
  final _text = GlobalKey();
  final List<GestureRecognizer> _taps = [];

  void _forgetTaps() {
    for (final tap in _taps) {
      tap.dispose();
    }
    _taps.clear();
  }

  @override
  void dispose() {
    _forgetTaps();
    super.dispose();
  }

  void _onTap(TapUpDetails details) {
    final box = _text.currentContext?.findRenderObject();
    var offset = widget.block.text.length;
    if (box is RenderParagraph) {
      offset = box
          .getPositionForOffset(box.globalToLocal(details.globalPosition))
          .offset;
    }
    widget.session.type(widget.block.id, offset);
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final block = widget.block;
    final style = session.style;
    final base = style.forBlock(block);
    final strut = StrutStyle(
      fontSize: base.fontSize,
      height: base.height,
      fontFamily: base.fontFamily,
      fontWeight: base.fontWeight,
      leadingDistribution: TextLeadingDistribution.even,
    );
    _forgetTaps();

    if (session.isLive(block.id) && !session.isLocked) {
      final field = session.fieldOf(block);
      return Stack(
        children: [
          if (block.text.isEmpty) _hint(block, base, strut),
          TextField(
            // The keyboard stays while tools or other blocks are tapped.
            onTapOutside: (_) {},
            controller: field.controller,
            focusNode: field.focus,
            decoration: null,
            maxLines: null,
            keyboardType: TextInputType.multiline,
            textInputAction: TextInputAction.newline,
            textCapitalization: block.type.hasLines
                ? TextCapitalization.none
                : TextCapitalization.sentences,
            autocorrect: !block.type.hasLines,
            enableSuggestions: !block.type.hasLines,
            style: base,
            strutStyle: strut,
            cursorWidth: 2,
            cursorHeight: base.fontSize! * 1.22,
            cursorColor: style.colors.primary,
            inputFormatters: [field.controller.keys],
            onChanged: (_) => field.controller.onEdited?.call(),
            contextMenuBuilder: (_, state) => GlassTextMenu(state: state),
            // Above the tools
            scrollPadding: const EdgeInsets.fromLTRB(20, 60, 20, 96),
          ),
        ],
      );
    }

    final paragraph = Padding(
      // As much as a text field keeps for its caret, so that lines break at the same places
      padding: const EdgeInsets.only(right: 3),
      child: block.text.isEmpty
          ? _hint(block, base, strut, isShown: session.isLocked)
          : Text.rich(
              key: _text,
              TextSpan(
                children: styledSpans(
                  block.text,
                  base,
                  style,
                  tapOn: (link) {
                    final tap = TapGestureRecognizer()
                      ..onTap = () =>
                          unawaited(session.host.openLink(context, link));
                    _taps.add(tap);
                    return tap;
                  },
                ),
              ),
              style: base,
              strutStyle: strut,
            ),
    );
    if (session.isLocked) return paragraph;
    return Semantics(
      textField: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: _onTap,
        child: SizedBox(width: double.infinity, child: paragraph),
      ),
    );
  }

  Widget _hint(
    Block block,
    TextStyle base,
    StrutStyle strut, {
    bool isShown = true,
  }) {
    final isOnly = widget.session.editor.blocks.length == 1;
    final hint = switch (block.type) {
      BlockType.text =>
        widget.session.isLive(block.id) || isOnly
            ? 'Write, or type / for more'
            : ' ',
      BlockType.code => 'Code',
      BlockType.quote => 'Quote',
      BlockType.callout => 'Something to remember',
      BlockType.todo => 'To-do',
      BlockType.bullet || BlockType.number || BlockType.toggle => 'List',
      _ => block.type.label,
    };
    return IgnorePointer(
      child: Text(
        widget.session.isLocked ? ' ' : hint,
        maxLines: 1,
        overflow: TextOverflow.fade,
        softWrap: false,
        strutStyle: strut,
        style: base.copyWith(
          color: widget.session.style.colors.textLighter,
          decoration: TextDecoration.none,
        ),
      ),
    );
  }
}
