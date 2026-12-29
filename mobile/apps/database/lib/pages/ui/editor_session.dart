import 'dart:async';

import 'package:flutter/services.dart';
import 'package:database/pages/model/block.dart';
import 'package:database/pages/model/smart_table.dart';
import 'package:database/pages/model/styled_text.dart';
import 'package:database/pages/page_editor.dart';
import 'package:database/pages/ui/page_style.dart';
import 'package:database/pages/ui/page_symbol.dart';
import 'package:database/pages/ui/styled_controller.dart';
import 'package:material_ui/material_ui.dart';

/// What a page can do for the blocks in it.
abstract interface class PageHost {
  /// Asks for what a block of [type] needs, like which picture. Empty if the user cancels.
  /// [isSmartTable] is for pages: whether it should be a table.
  Future<List<Block>> makeBlocks(
    BuildContext context,
    BlockType type, {
    bool isSmartTable = false,
  });

  /// The table that is the page with this ID, to show it in another page. Null if it is an ordinary
  /// page.
  Future<SmartTable>? tableIn(String page);

  /// What was not there yet when a page was last drawn, like the name of another page.
  Listenable get news;

  Future<void> openPage(BuildContext context, String page);

  Future<void> openLink(BuildContext context, String link);

  Future<void> openFile(BuildContext context, Block block);

  /// Before the links to [pages] are deleted: asks whether these pages should go to the trash too.
  /// Returns false if the user wants to keep everything.
  Future<bool> releasePages(BuildContext context, List<String> pages);

  /// The names and icons of pages.
  ({String name, String icon})? pageName(String id);

  /// Pages that [words] could mean, for links to them.
  List<({String id, String name, String icon})> findPages(String words);
}

/// What is typed after `/` or `@`, for which the editor offers something.
@immutable
class Asked {
  const Asked(this.block, this.sign, this.start, this.words);

  final String block;
  final String sign;

  /// Where the sign is.
  final int start;
  final String words;

  @override
  bool operator ==(Object other) =>
      other is Asked &&
      other.block == block &&
      other.sign == sign &&
      other.start == start &&
      other.words == words;

  @override
  int get hashCode => Object.hash(block, sign, start, words);
}

class EditorField {
  EditorField(this.controller, this.focus);

  final StyledController controller;
  final FocusNode focus;

  void dispose() {
    controller.dispose();
    focus.dispose();
  }
}

/// Holds the text fields of a page that is edited, and knows which one is typed in.
class EditorSession extends ChangeNotifier {
  EditorSession({
    required this.editor,
    required PageStyle style,
    required this.host,
    this.isLocked = false,
  }) : _style = style {
    editor.addListener(_onEditor);
  }

  final PageEditor editor;
  final PageHost host;

  /// Of the page. The tools come and go while something is asked for.
  late BuildContext pageContext;
  PageStyle _style;
  bool isLocked;

  final Map<String, EditorField> _fields = {};

  /// So that a text field stays the same, with its keyboard, when its block gets a tick or a point
  /// in front of it.
  final Map<String, GlobalKey> _keys = {};

  /// The blocks that have a text field. The others are drawn as text, which is less work.
  Set<String> _live = const {};
  String? _focused;
  int _generation = 0;
  Asked? _asked;
  Asked? _refused;

  /// Where the blocks are on the screen, for those that are.
  final Map<String, BuildContext> places = {};

  /// Scrolls to a block. Set by the page.
  void Function(String id)? onGoTo;

  void goTo(String id) {
    editor.reveal(id);
    onGoTo?.call(id);
  }

  PageStyle get style => _style;

  set style(PageStyle style) {
    if (style == _style) return;
    _style = style;
    for (final field in _fields.values) {
      field.controller.style = style;
    }
    notifyListeners();
  }

  void setLocked(bool isLocked) {
    if (this.isLocked == isLocked) return;
    this.isLocked = isLocked;
    if (isLocked) stopTyping();
    notifyListeners();
  }

  bool isLive(String id) => _live.contains(id);

  /// The block with the caret.
  String? get focused => _focused;

  EditorField? get field => _fields[_focused];

  Asked? get asked => _asked == _refused ? null : _asked;

  GlobalKey keyOf(String id) =>
      _keys[id] ??= GlobalKey(debugLabel: 'text of a block');

  EditorField fieldOf(Block block) => _fields[block.id] ??= () {
    final id = block.id;
    final focus = FocusNode(debugLabel: 'block');
    focus.addListener(() => _onFocus(id, focus));
    late final StyledController controller;
    controller = StyledController(
      block.text,
      style: _style,
      onEdited: () => _onEdited(id, controller),
      onEnter: (start, end) => editor.breakLine(id, start, end),
      onEraseAtStart: () => editor.eraseAtStart(id),
      onPaste: (start, end, text) => editor.paste(id, start, end, text),
    )..addListener(_onCaret);
    return EditorField(controller, focus);
  }();

  @override
  void dispose() {
    editor.removeListener(_onEditor);
    for (final field in _fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  void _onEditor() {
    if (editor.generation != _generation) {
      _generation = editor.generation;
      final gone = <EditorField>[];
      _fields.removeWhere((id, field) {
        final block = editor.block(id);
        if (block != null && block.type.hasText) {
          if (field.controller.styled != block.text) {
            field.controller.show(block.text);
          }
          return false;
        }
        gone.add(field);
        return true;
      });
      if (gone.isNotEmpty) {
        // They may still be on the screen until the next frame.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          for (final field in gone) {
            field.dispose();
          }
        });
        if (!_fields.containsKey(_focused)) _focused = null;
        _live = {..._live}..removeWhere((id) => editor.block(id) == null);
      }
      _setAsked(null);
    }
    if (editor.selected.isNotEmpty && _focused != null) stopTyping();
    if (editor.takeCaret() case final caret?) type(caret.block, caret.offset);
    notifyListeners();
  }

  /// Puts the caret into the text of the block with [id].
  void type(String id, int offset) {
    final block = editor.block(id);
    if (block == null || !block.type.hasText || isLocked) return;
    final field = fieldOf(block);
    editor.clearSelection();
    _live = {id, ?_focused};
    notifyListeners();
    void place() {
      if (!_fields.containsKey(id)) return;
      field.focus.requestFocus();
      field.controller.selection = TextSelection.collapsed(
        offset: offset.clamp(0, field.controller.styled.length) + 1,
      );
    }

    if (field.focus.context != null) {
      place();
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => place());
      WidgetsBinding.instance.scheduleFrame();
    }
  }

  void _onFocus(String id, FocusNode focus) {
    if (focus.hasFocus) {
      _focused = id;
      _live = {id};
      notifyListeners();
    } else if (_focused == id) {
      _setAsked(null);
      notifyListeners();
    }
  }

  bool get isTyping => field?.focus.hasFocus ?? false;

  void stopTyping() {
    final focus = field?.focus;
    _focused = null;
    _live = const {};
    _setAsked(null);
    focus?.unfocus();
    notifyListeners();
  }

  void _onCaret() {
    _findAsked();
    notifyListeners();
  }

  void _onEdited(String id, StyledController controller) {
    editor.type(id, controller.styled);
    final block = editor.block(id);
    if (block == null || block.type.hasLines) return;
    final marked = controller.marked;
    if (!marked.isCollapsed) return;
    final before = controller.styled.text.substring(0, marked.start);
    if (before.endsWith(' ') && editor.applyShortcut(id)) return;
    if ((before == '```' || before == '---') && editor.applyShortcut(id)) {
      return;
    }
    if (_styleTyped(controller, before)) return;
    _findAsked();
  }

  static final _typedMarks = [
    (RegExp(r'\*\*([^*\n]+)\*\*$'), Mark.bold),
    (RegExp(r'(?<![\w_])__([^_\n]+)__$'), Mark.bold),
    (RegExp(r'~~([^~\n]+)~~$'), Mark.strike),
    (RegExp(r'`([^`\n]+)`$'), Mark.code),
    (RegExp(r'(?<!\*)\*([^*\s\n](?:[^*\n]*[^*\s\n])?)\*$'), Mark.italic),
    (RegExp(r'(?<![\w_])_([^_\s\n](?:[^_\n]*[^_\s\n])?)_$'), Mark.italic),
  ];
  static final _address = RegExp(r'(?:^|\s)(https?://\S{3,}|www\.\S{3,})\s$');

  /// `**bold**` becomes bold, and addresses become links.
  bool _styleTyped(StyledController controller, String before) {
    if (before.isEmpty) return false;
    final text = controller.styled;
    if ('*_~`'.contains(before[before.length - 1])) {
      for (final (pattern, mark) in _typedMarks) {
        final match = pattern.firstMatch(before);
        if (match == null) continue;
        final sign = (match.end - match.start - match[1]!.length) ~/ 2;
        final words = text.slice(match.start + sign, match.end - sign);
        controller
          ..insert(
            match.start,
            match.end,
            words.paint(0, words.length, (look) => look.set(mark, true)),
          )
          // What comes next is not bold.
          ..paint((look) => look.set(mark, false));
        return true;
      }
    } else if (before.endsWith(' ')) {
      final match = _address.firstMatch(before);
      if (match != null) {
        final address = match[1]!;
        final end = match.end - 1;
        final start = end - address.length;
        if (text.inkAt(start).link == null) {
          controller
            ..show(
              text.paint(
                start,
                end,
                (look) => look.withLink(
                  address.startsWith('www.') ? 'https://$address' : address,
                ),
              ),
            )
            ..onEdited?.call();
          return true;
        }
      }
    }
    return false;
  }

  static final _asking = RegExp(
    r'(?:^|\s)([/@])([^\s/@]{0,24}(?: [^\s/@]{1,24})?)$',
  );

  void _findAsked() {
    final controller = field?.controller;
    final id = _focused;
    if (controller == null || id == null || !isTyping) return;
    final marked = controller.marked;
    final match =
        marked.isCollapsed && !(editor.block(id)?.type.hasLines ?? true)
        ? _asking.firstMatch(controller.styled.text.substring(0, marked.start))
        : null;
    _setAsked(
      match == null
          ? null
          : Asked(
              id,
              match[1]!,
              marked.start - match[2]!.length - 1,
              match[2]!,
            ),
    );
  }

  void _setAsked(Asked? asked) {
    if (asked == null) _refused = null;
    // Once closed, it stays closed while the same word goes on.
    if (_refused != null &&
        asked != null &&
        asked.block == _refused!.block &&
        asked.start == _refused!.start) {
      _refused = asked;
    }
    if (_asked == asked) return;
    _asked = asked;
    notifyListeners();
  }

  void refuse() {
    _refused = _asked;
    notifyListeners();
  }

  /// Takes the `/word` away again, and returns which block it was in.
  String? takeAsked() {
    final asked = _asked;
    final field = _fields[asked?.block];
    if (asked == null || field == null) return null;
    field.controller.insert(
      asked.start,
      asked.start + 1 + asked.words.length,
      StyledText.empty,
    );
    _setAsked(null);
    return asked.block;
  }

  /// Puts text with a style where the caret is, or instead of what is marked.
  void insertText(StyledText text) {
    final controller = field?.controller;
    if (controller == null) return;
    final marked = controller.marked;
    controller.insert(marked.start, marked.end, text);
  }

  /// Adds a block of [type] below the one with [id], after asking for what it needs.
  Future<void> addBlock(
    BlockType type, {
    String? below,
    bool isSmartTable = false,
  }) async {
    final id = below ?? _focused ?? editor.blocks.last.id;
    final block = editor.block(id);
    if (type.hasText && block != null && block.type.hasText) {
      if (block.text.isEmpty) return editor.turnInto([id], type);
      return editor.insert(id, [
        Block(
          type: type,
          data: type == BlockType.callout
              ? {'icon': PageSymbol.idea.id}
              : const {},
        ),
      ]);
    }
    final blocks = switch (type) {
      BlockType.divider || BlockType.contents => [Block(type: type)],
      BlockType.table => [Block.newTable()],
      _ when type.hasText => [
        Block(
          type: type,
          data: type == BlockType.callout
              ? {'icon': PageSymbol.idea.id}
              : const {},
        ),
      ],
      _ => await host.makeBlocks(pageContext, type, isSmartTable: isSmartTable),
    };
    if (blocks.isNotEmpty) editor.insert(id, blocks);
  }

  /// Takes blocks away. If pages go with them, the user is asked what should become of those.
  Future<void> delete(Iterable<String> ids) async {
    final pages = [
      for (final block in editor.branchesOf(ids))
        if (block.type == BlockType.page) ?block.word('page'),
    ];
    if (pages.isNotEmpty && !await host.releasePages(pageContext, pages)) {
      return;
    }
    editor.delete(ids);
  }

  Future<void> copy(Iterable<String> ids) =>
      Clipboard.setData(ClipboardData(text: editor.copy(ids)));
}
