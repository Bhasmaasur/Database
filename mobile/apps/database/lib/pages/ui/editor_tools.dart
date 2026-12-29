import 'dart:async';

import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:flutter/services.dart';
import 'package:database/pages/model/block.dart';
import 'package:database/pages/model/styled_text.dart';
import 'package:database/pages/ui/block_menu.dart';
import 'package:database/pages/ui/editor_session.dart';
import 'package:database/pages/ui/icon_picker.dart';
import 'package:material_ui/material_ui.dart';

/// The tools above the keyboard, on glass: what can be added and how text can look, what `/` and `@`
/// find, and what can be done with marked blocks.
class EditorTools extends StatelessWidget {
  const EditorTools({super.key, required this.session});

  final EditorSession session;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([session, session.editor]),
    builder: (context, _) {
      final selected = session.editor.selected;
      final Widget child;
      if (session.isLocked) {
        child = const SizedBox.shrink();
      } else if (selected.isNotEmpty) {
        child = _SelectionTools(
          session: session,
          key: const ValueKey('marked'),
        );
      } else if (session.isTyping) {
        child = Column(
          key: const ValueKey('typing'),
          mainAxisSize: MainAxisSize.min,
          children: [
            if (session.asked case final asked?)
              _Offers(session: session, asked: asked),
            _TypingTools(session: session),
          ],
        );
      } else {
        child = const SizedBox.shrink();
      }
      // The phone's Back gives up the selection before it leaves the page.
      return PopScope(
        canPop: selected.isEmpty,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) session.editor.clearSelection();
        },
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          switchInCurve: Curves.easeOutCubic,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween(
                begin: const Offset(0, .3),
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          ),
          child: child,
        ),
      );
    },
  );
}

class _Tool extends StatelessWidget {
  const _Tool({
    required this.icon,
    required this.label,
    required this.onTap,
    this.isOn = false,
    this.color,
  });

  final List<List<dynamic>> icon;
  final String label;
  final VoidCallback? onTap;
  final bool isOn;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final ink = color ?? (isOn ? colors.primary : colors.textBase);
    return Semantics(
      button: true,
      selected: isOn,
      label: label,
      child: Tooltip(
        message: label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap == null
              ? null
              : () {
                  unawaited(HapticFeedback.selectionClick());
                  onTap!();
                },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: 42,
            height: 38,
            decoration: BoxDecoration(
              color: colors.primary.withValues(alpha: isOn ? .15 : 0),
              borderRadius: BorderRadius.circular(19),
            ),
            child: Center(
              child: HugeIcon(
                icon: icon,
                size: 21,
                strokeWidth: 1.9,
                color: ink.withValues(alpha: onTap == null ? .28 : 1),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ToolBar extends StatelessWidget {
  const _ToolBar({required this.tools, this.last});

  final List<Widget> tools;

  /// Always in sight at the end
  final Widget? last;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
    child: GlassSurface(
      kind: GlassKind.panel,
      child: SizedBox(
        height: 50,
        child: Row(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(25),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 6,
                  ),
                  child: Row(children: tools),
                ),
              ),
            ),
            if (last case final last?) ...[
              Container(
                width: 1,
                height: 24,
                color: context.componentColors.textBase.withValues(alpha: .12),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: last,
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

class _TypingTools extends StatelessWidget {
  const _TypingTools({required this.session});

  final EditorSession session;

  @override
  Widget build(BuildContext context) {
    final editor = session.editor;
    final id = session.focused!;
    final block = editor.block(id);
    final controller = session.field?.controller;
    if (block == null || controller == null) return const SizedBox.shrink();
    final isMarked = !controller.marked.isCollapsed;
    final look = controller.look;

    final styles = block.type.hasLines
        ? const <Widget>[]
        : [
            for (final (mark, icon, label) in [
              (Mark.bold, HugeIcons.strokeRoundedTextBold, 'Bold'),
              (Mark.italic, HugeIcons.strokeRoundedTextItalic, 'Italic'),
              (
                Mark.underline,
                HugeIcons.strokeRoundedTextUnderline,
                'Underlined',
              ),
              (
                Mark.strike,
                HugeIcons.strokeRoundedTextStrikethrough,
                'Struck through',
              ),
              (Mark.code, HugeIcons.strokeRoundedSourceCode, 'Code'),
            ])
              _Tool(
                icon: icon,
                label: label,
                isOn: controller.has(mark),
                onTap: () => controller.toggle(mark),
              ),
            _Tool(
              icon: HugeIcons.strokeRoundedLink01,
              label: 'Link',
              isOn: look.link != null,
              onTap: () => unawaited(_link()),
            ),
            _Tool(
              icon: HugeIcons.strokeRoundedPaintBrush01,
              label: 'Colour',
              isOn: look.color != null || look.ground != null,
              onTap: () => unawaited(_color()),
            ),
          ];
    final adding = [
      _Tool(
        icon: HugeIcons.strokeRoundedPlusSign,
        label: 'Add',
        color: context.componentColors.primary,
        onTap: () => unawaited(_add(id)),
      ),
      _Tool(
        icon: HugeIcons.strokeRoundedText,
        label: 'Turn into',
        onTap: () => unawaited(turnBlocksInto(session, {id})),
      ),
      _Tool(
        icon: HugeIcons.strokeRoundedCheckmarkSquare01,
        label: 'To-do',
        isOn: block.type == BlockType.todo,
        onTap: () => editor.turnInto([
          id,
        ], block.type == BlockType.todo ? BlockType.text : BlockType.todo),
      ),
      _Tool(
        icon: HugeIcons.strokeRoundedLeftToRightListBullet,
        label: 'List',
        isOn: block.type == BlockType.bullet,
        onTap: () => editor.turnInto([
          id,
        ], block.type == BlockType.bullet ? BlockType.text : BlockType.bullet),
      ),
      _Tool(
        icon: HugeIcons.strokeRoundedImage02,
        label: 'Image',
        onTap: () => unawaited(session.addBlock(BlockType.image, below: id)),
      ),
    ];
    final moving = [
      _Tool(
        icon: HugeIcons.strokeRoundedTextIndentLess,
        label: 'Move out',
        onTap: editor.canOutdent(id) ? () => editor.outdent([id]) : null,
      ),
      _Tool(
        icon: HugeIcons.strokeRoundedTextIndentMore,
        label: 'Move in',
        onTap: editor.canIndent(id) ? () => editor.indent([id]) : null,
      ),
      _Tool(
        icon: HugeIcons.strokeRoundedArrowUp01,
        label: 'Move up',
        onTap: () => editor.moveBy([id], isUp: true),
      ),
      _Tool(
        icon: HugeIcons.strokeRoundedArrowDown01,
        label: 'Move down',
        onTap: () => editor.moveBy([id], isUp: false),
      ),
      _Tool(
        icon: HugeIcons.strokeRoundedMoreHorizontal,
        label: 'More',
        onTap: () => unawaited(showBlockMenu(session, id)),
      ),
    ];
    return _ToolBar(
      tools: isMarked
          ? [...styles, ...adding, ...moving]
          : [...adding, ...styles, ...moving],
      last: _Tool(
        icon: HugeIcons.strokeRoundedArrowDown01,
        label: 'Close the keyboard',
        onTap: session.stopTyping,
      ),
    );
  }

  Future<void> _add(String id) async {
    final choice = await chooseBlock(session.pageContext, title: 'Add');
    if (choice == null) return;
    await session.addBlock(
      choice.type,
      below: id,
      isSmartTable: choice.isSmartTable,
    );
  }

  Future<void> _link() async {
    final field = session.field!.controller;
    var marked = field.marked;
    final text = field.styled;
    // All of the link that the caret is in
    if (marked.isCollapsed && text.isNotEmpty) {
      final link = marked.start > 0 ? text.inkAt(marked.start - 1).link : null;
      if (link != null) {
        var start = marked.start - 1;
        var end = marked.start;
        while (start > 0 && text.inkAt(start - 1).link == link) {
          start--;
        }
        while (end < text.length && text.inkAt(end).link == link) {
          end++;
        }
        marked = TextRange(start: start, end: end);
      }
    }
    final before = marked.isCollapsed ? null : text.inkAt(marked.start).link;
    final link = await askForLink(session.pageContext, link: before);
    if (link == null) return;
    if (marked.isCollapsed) {
      if (link.isEmpty) return;
      field.insert(
        marked.start,
        marked.end,
        StyledText([Run(link, Look(link: link)), const Run(' ')]),
      );
    } else {
      field
        ..show(
          field.styled.paint(
            marked.start,
            marked.end,
            (look) => look.withLink(link.isEmpty ? null : link),
          ),
        )
        ..onEdited?.call();
    }
  }

  Future<void> _color() async {
    final field = session.field!.controller;
    final marked = field.marked;
    final look = field.look;
    final choice = await chooseColor(
      session.pageContext,
      session.style,
      color: look.color,
      ground: look.ground,
    );
    if (choice == null) return;
    Look change(Look look) =>
        look.withColor(choice.color).withGround(choice.ground);
    if (marked.isCollapsed) {
      field.paint(change);
    } else {
      field
        ..show(field.styled.paint(marked.start, marked.end, change))
        ..onEdited?.call();
    }
  }
}

/// What fits to the word after `/` or `@`.
class _Offers extends StatelessWidget {
  const _Offers({required this.session, required this.asked});

  final EditorSession session;
  final Asked asked;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final offers = <(Widget, String, String?, VoidCallback)>[];
    if (asked.sign == '/') {
      for (final choice in blockChoices) {
        if (!choice.matches(asked.words)) continue;
        offers.add((
          SymbolTile(icon: choice.icon, color: choice.color(colors), size: 28),
          choice.label,
          choice.about,
          () {
            final id = session.takeAsked();
            if (id != null) {
              unawaited(
                session.addBlock(
                  choice.type,
                  below: id,
                  isSmartTable: choice.isSmartTable,
                ),
              );
            }
          },
        ));
      }
    } else {
      for (final (name, day) in daysFor(asked.words)) {
        offers.add((
          SymbolTile(
            icon: HugeIcons.strokeRoundedCalendar03,
            color: colors.warning,
            size: 28,
          ),
          name,
          day,
          () {
            session.takeAsked();
            session.insertText(StyledText.plain('$day '));
          },
        ));
      }
      for (final page in session.host.findPages(asked.words)) {
        offers.add((
          PageIcon(icon: page.icon, size: 22),
          page.name,
          null,
          () {
            session.takeAsked();
            session.insertText(pageMention(page.id, page.name));
          },
        ));
      }
    }
    if (offers.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
      child: GlassSurface(
        kind: GlassKind.panel,
        borderRadius: BorderRadius.circular(26),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: (offers.length * 44.0 + 12).clamp(56, 188),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(26),
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 6),
              itemExtent: 44,
              itemCount: offers.length,
              itemBuilder: (context, i) {
                final (icon, title, about, onTap) = offers[i];
                return Semantics(
                  button: true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onTap,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Row(
                        children: [
                          icon,
                          const SizedBox(width: 12),
                          Flexible(
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyles.body.copyWith(
                                color: colors.textBase,
                              ),
                            ),
                          ),
                          if (about != null) ...[
                            const SizedBox(width: 10),
                            Flexible(
                              child: Text(
                                about,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyles.mini.copyWith(
                                  color: colors.textLight,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _SelectionTools extends StatelessWidget {
  const _SelectionTools({super.key, required this.session});

  final EditorSession session;

  @override
  Widget build(BuildContext context) {
    final editor = session.editor;
    final ids = editor.selected;
    final hasText = editor.blocks.any(
      (block) => ids.contains(block.id) && block.type.hasText,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: GlassTextButton(
            label: ids.length == 1
                ? '1 block  ·  Done'
                : '${ids.length} blocks  ·  Done',
            height: 38,
            onTap: editor.clearSelection,
          ),
        ),
        _ToolBar(
          tools: [
            if (hasText)
              _Tool(
                icon: HugeIcons.strokeRoundedText,
                label: 'Turn into',
                onTap: () => unawaited(turnBlocksInto(session, ids)),
              ),
            _Tool(
              icon: HugeIcons.strokeRoundedPaintBoard,
              label: 'Colour',
              onTap: () => unawaited(colorBlocks(session, ids)),
            ),
            _Tool(
              icon: HugeIcons.strokeRoundedCopy01,
              label: 'Duplicate',
              onTap: () => editor.duplicate(ids),
            ),
            _Tool(
              icon: HugeIcons.strokeRoundedClipboard,
              label: 'Copy',
              onTap: () => unawaited(session.copy(ids)),
            ),
            _Tool(
              icon: HugeIcons.strokeRoundedTextIndentLess,
              label: 'Move out',
              onTap: () => editor.outdent(ids),
            ),
            _Tool(
              icon: HugeIcons.strokeRoundedTextIndentMore,
              label: 'Move in',
              onTap: () => editor.indent(ids),
            ),
            _Tool(
              icon: HugeIcons.strokeRoundedArrowUp01,
              label: 'Move up',
              onTap: () => editor.moveBy(ids, isUp: true),
            ),
            _Tool(
              icon: HugeIcons.strokeRoundedArrowDown01,
              label: 'Move down',
              onTap: () => editor.moveBy(ids, isUp: false),
            ),
          ],
          last: _Tool(
            icon: HugeIcons.strokeRoundedDelete02,
            label: 'Delete',
            color: context.componentColors.warning,
            onTap: () => unawaited(session.delete(ids)),
          ),
        ),
      ],
    );
  }
}
