import 'package:flutter/foundation.dart';
import 'package:database/pages/model/block.dart';
import 'package:database/pages/model/markdown.dart';
import 'package:database/pages/model/styled_text.dart';
import 'package:database/pages/ui/page_symbol.dart';

/// Where the user types: at [offset] of the text of [block].
@immutable
class Caret {
  const Caret(this.block, this.offset);

  final String block;
  final int offset;

  @override
  bool operator ==(Object other) =>
      other is Caret && other.block == block && other.offset == offset;

  @override
  int get hashCode => Object.hash(block, offset);

  @override
  String toString() => 'Caret($block, $offset)';
}

/// What typing, pressing keys and tapping on tools does to the blocks of a page. It knows nothing
/// of the screen.
class PageEditor extends ChangeNotifier {
  PageEditor(List<Block> blocks)
    : _blocks = List.unmodifiable(blocks.isEmpty ? [Block()] : blocks);

  static const _steps = 200;

  /// Letters typed one after the other are undone together.
  static const _pause = Duration(milliseconds: 900);

  List<Block> _blocks;
  final List<(List<Block>, Caret?)> _undo = [];
  final List<(List<Block>, Caret?)> _redo = [];
  String? _typingIn;
  DateTime _typedAt = DateTime(0);
  Caret? _wanted;
  Set<String> _selected = const {};

  /// Changes with every change that did not come from typing, so that text fields take over the
  /// text from here.
  int generation = 0;

  List<Block> get blocks => _blocks;

  bool get canUndo => _undo.isNotEmpty;

  bool get canRedo => _redo.isNotEmpty;

  /// The blocks that are marked to do something with all of them.
  Set<String> get selected => _selected;

  /// Where the screen should put the caret. Only once.
  Caret? takeCaret() {
    final caret = _wanted;
    _wanted = null;
    return caret;
  }

  bool get wantsCaret => _wanted != null;

  int indexOf(String id) => _blocks.indexWhere((block) => block.id == id);

  Block? block(String? id) {
    for (final block in _blocks) {
      if (block.id == id) return block;
    }
    return null;
  }

  void _change(List<Block> blocks, {Caret? caret, Caret? before}) {
    _undo.add((_blocks, before));
    if (_undo.length > _steps) _undo.removeAt(0);
    _redo.clear();
    _typingIn = null;
    _set(blocks, caret);
  }

  void _set(List<Block> blocks, Caret? caret) {
    _blocks = List.unmodifiable(_tidy(blocks));
    if (caret != null) {
      final target = block(caret.block);
      _wanted = target == null || !target.type.hasText
          ? null
          : Caret(target.id, caret.offset.clamp(0, target.text.length));
    }
    _selected = {
      for (final block in _blocks)
        if (_selected.contains(block.id)) block.id,
    };
    generation++;
    notifyListeners();
  }

  /// A block can only be moved in one step more than the one above, and there is always one.
  static List<Block> _tidy(List<Block> blocks) {
    if (blocks.isEmpty) return [Block()];
    final tidy = <Block>[];
    for (final block in blocks) {
      final deepest = tidy.isEmpty ? 0 : tidy.last.depth + 1;
      tidy.add(block.depth > deepest ? block.copyWith(depth: deepest) : block);
    }
    return tidy;
  }

  List<Block> _with(int index, Block block) => [..._blocks]..[index] = block;

  void undo() => _step(_undo, _redo);

  void redo() => _step(_redo, _undo);

  void _step(List<(List<Block>, Caret?)> from, List<(List<Block>, Caret?)> to) {
    if (from.isEmpty) return;
    final (blocks, caret) = from.removeLast();
    to.add((_blocks, caret));
    _typingIn = null;
    _set(
      blocks,
      caret != null && blocks.any((b) => b.id == caret.block) ? caret : null,
    );
  }

  /// Takes over what is typed. The screen has it already.
  void type(String id, StyledText text) {
    final index = indexOf(id);
    if (index < 0 || _blocks[index].text == text) return;
    final now = DateTime.now();
    if (_typingIn != id || now.difference(_typedAt) > _pause) {
      _undo.add((_blocks, Caret(id, _blocks[index].text.length)));
      if (_undo.length > _steps) _undo.removeAt(0);
      _redo.clear();
    }
    _typingIn = id;
    _typedAt = now;
    _blocks = List.unmodifiable(
      _with(index, _blocks[index].copyWith(text: text)),
    );
    notifyListeners();
  }

  /// Takes over what is typed into a cell of a table, for example.
  void typeBlock(Block block) {
    final index = indexOf(block.id);
    if (index < 0) return;
    final now = DateTime.now();
    if (_typingIn != block.id || now.difference(_typedAt) > _pause) {
      _undo.add((_blocks, null));
      if (_undo.length > _steps) _undo.removeAt(0);
      _redo.clear();
    }
    _typingIn = block.id;
    _typedAt = now;
    _blocks = List.unmodifiable(_with(index, block));
    notifyListeners();
  }

  /// Changes how the text of a block looks, and leaves the caret alone.
  void paint(String id, StyledText text) {
    final index = indexOf(id);
    if (index < 0) return;
    _change(
      _with(index, _blocks[index].copyWith(text: text)),
      before: Caret(id, text.length),
    );
  }

  /// Any other change of one block.
  void change(Block block) {
    final index = indexOf(block.id);
    if (index >= 0) _change(_with(index, block));
  }

  /// The Enter key, with the letters from [start] to [end] marked.
  void breakLine(String id, int start, int end) {
    final index = indexOf(id);
    if (index < 0) return;
    final block = _blocks[index];
    final before = block.text.slice(0, start);
    final after = block.text.slice(end);
    final caret = Caret(id, start);

    if (block.type.hasLines) {
      // Enter on an empty last line leaves the code.
      if (after.isEmpty && before.text.endsWith('\n')) {
        final next = Block(depth: block.depth);
        return _change(
          _with(index, block.copyWith(text: before.slice(0, before.length - 1)))
            ..insert(index + 1, next),
          caret: Caret(next.id, 0),
          before: caret,
        );
      }
      return _change(
        _with(
          index,
          block.copyWith(text: before + StyledText.plain('\n') + after),
        ),
        caret: Caret(id, start + 1),
        before: caret,
      );
    }
    // Enter in an empty item ends the list.
    if (block.text.isEmpty && (block.type.goesOn || block.depth > 0)) {
      return _change(
        _with(
          index,
          block.depth > 0
              ? block.copyWith(depth: block.depth - 1)
              : block.copyWith(type: BlockType.text, isChecked: false),
        ),
        caret: Caret(id, 0),
        before: caret,
      );
    }
    final next = Block(
      type: block.type.goesOn ? block.type : BlockType.text,
      depth: block.depth,
      color: block.type.goesOn ? block.color : null,
      ground: block.type.goesOn ? block.ground : null,
    );
    // At the start, the text moves down as it is.
    if (start == 0 && end == 0 && after.isNotEmpty) {
      return _change(
        [..._blocks]..insert(index, next),
        caret: Caret(id, 0),
        before: caret,
      );
    }
    final blocks = _with(index, block.copyWith(text: before));
    if (block.type == BlockType.toggle && !block.isClosed) {
      final inside = Block(text: after, depth: block.depth + 1);
      return _change(
        blocks..insert(index + 1, inside),
        caret: Caret(inside.id, 0),
        before: caret,
      );
    }
    final place = block.type == BlockType.toggle
        ? endOfBranch(_blocks, index)
        : index + 1;
    _change(
      blocks..insert(place, next.copyWith(text: after)),
      caret: Caret(next.id, 0),
      before: caret,
    );
  }

  /// The Backspace key with the caret in front of the first letter.
  void eraseAtStart(String id) {
    final index = indexOf(id);
    if (index < 0) return;
    final block = _blocks[index];
    final caret = Caret(id, 0);
    if (block.type != BlockType.text) {
      return _change(
        _with(
          index,
          block.copyWith(
            type: BlockType.text,
            isChecked: false,
            isClosed: false,
            data: const {},
          ),
        ),
        caret: caret,
        before: caret,
      );
    }
    if (block.depth > 0) {
      return _change(
        _with(index, block.copyWith(depth: block.depth - 1)),
        caret: caret,
        before: caret,
      );
    }
    final above = shownBlocks(
      _blocks,
    ).lastWhere((i) => i < index, orElse: () => -1);
    if (above < 0) return;
    final previous = _blocks[above];
    if (previous.type.hasText) {
      final joined = previous.type.hasLines
          ? StyledText.plain(previous.text.text + block.text.text)
          : previous.text + block.text;
      return _change(
        _with(above, previous.copyWith(text: joined))..removeAt(index),
        caret: Caret(previous.id, previous.text.length),
        before: caret,
      );
    }
    if (previous.type == BlockType.divider) {
      return _change(
        [..._blocks]..removeAt(above),
        caret: caret,
        before: caret,
      );
    }
    if (block.text.isEmpty) {
      final text = _textAbove(above);
      _change(
        [..._blocks]..removeAt(index),
        caret: text == null ? null : Caret(text.id, text.text.length),
        before: caret,
      );
    }
  }

  Block? _textAbove(int index) {
    for (var i = index; i >= 0; i--) {
      if (_blocks[i].type.hasText) return _blocks[i];
    }
    return null;
  }

  static final _start = RegExp(
    r'^(-{3}|—-|–-|#{1,3}|[-*+] \[[ xX]?\]|[-*+]|\d{1,3}[.)]|\[[ xX]?\]|>|"|“|```)( ?)',
  );

  /// Turns what was typed at the start of a block, like `# `, into the kind of block that it stands
  /// for. Returns whether there was something.
  bool applyShortcut(String id) {
    final index = indexOf(id);
    if (index < 0) return false;
    final block = _blocks[index];
    if (block.type.hasLines) return false;
    final text = block.text.text;
    final match = _start.firstMatch(text);
    if (match == null) return false;
    final sign = match[1]!;
    final isDivider = sign == '---' || sign == '—-' || sign == '–-';
    final isCode = sign == '```';
    if (isDivider || isCode) {
      if (text.trim() != sign || block.type != BlockType.text) return false;
    } else if (match[2]!.isEmpty) {
      return false;
    }
    final type = switch (sign) {
      '#' => BlockType.heading1,
      '##' => BlockType.heading2,
      '###' => BlockType.heading3,
      '-' || '*' || '+' => BlockType.bullet,
      '>' => BlockType.toggle,
      '"' || '“' => BlockType.quote,
      _ when isCode => BlockType.code,
      _ when isDivider => BlockType.divider,
      _ when sign.contains('[') => BlockType.todo,
      _ => BlockType.number,
    };
    // `- ` becomes a list at once, and `[ ] ` in it a to-do.
    if (block.type == type) return false;
    if (block.type != BlockType.text &&
        !(block.type == BlockType.bullet && type == BlockType.todo)) {
      return false;
    }
    final before = Caret(id, text.length);
    if (type == BlockType.divider) {
      final next = Block(depth: block.depth);
      _change(
        _with(index, Block(type: type, depth: block.depth))
          ..insert(index + 1, next),
        caret: Caret(next.id, 0),
        before: before,
      );
      return true;
    }
    _change(
      _with(
        index,
        block.copyWith(
          type: type,
          text: isCode ? StyledText.empty : block.text.slice(match.end),
          isChecked: sign.toLowerCase().contains('x'),
        ),
      ),
      caret: Caret(id, 0),
      before: before,
    );
    return true;
  }

  /// Makes another kind of block out of it. If its text cannot stay, it goes into a new one below.
  void turnInto(Iterable<String> ids, BlockType type) {
    final chosen = ids.toSet();
    final blocks = [
      for (final block in _blocks)
        if (!chosen.contains(block.id) || !block.type.hasText)
          block
        else
          block.copyWith(
            type: type,
            text: type.hasLines ? StyledText.plain(block.text.text) : null,
            isChecked: type == BlockType.todo && block.isChecked,
            isClosed: false,
            data: type == BlockType.callout
                ? {'icon': block.word('icon') ?? PageSymbol.idea.id}
                : const {},
          ),
    ];
    final only = chosen.length == 1 ? block(chosen.first) : null;
    _change(
      blocks,
      caret: only == null ? null : Caret(only.id, only.text.length),
      before: only == null ? null : Caret(only.id, only.text.length),
    );
  }

  /// Puts [added] below the block with the ID [id], or instead of it if that is an empty line.
  /// Behind them there is always something to type into.
  void insert(String? id, List<Block> added) {
    if (added.isEmpty) return;
    var index = id == null ? _blocks.length - 1 : indexOf(id);
    if (index < 0) index = _blocks.length - 1;
    final at = _blocks[index];
    final isEmptyLine = at.type == BlockType.text && at.text.isEmpty;
    final blocks = [..._blocks];
    var place = index + 1;
    if (isEmptyLine) {
      blocks.removeAt(index);
      place = index;
    } else if (at.type == BlockType.toggle && at.isClosed) {
      place = endOfBranch(_blocks, index);
    }
    final lowest = added.first.depth;
    final moved = [
      for (final block in added)
        block.copyWith(depth: block.depth - lowest + at.depth),
    ];
    blocks.insertAll(place, moved);
    final end = place + moved.length;
    Caret caret;
    final last = moved.last;
    if (last.type.hasText) {
      caret = Caret(last.id, last.text.length);
    } else {
      if (end >= blocks.length || !blocks[end].type.hasText) {
        blocks.insert(end, Block(depth: at.depth));
      }
      caret = Caret(blocks[end].id, 0);
    }
    _change(blocks, caret: caret, before: Caret(at.id, at.text.length));
  }

  /// Makes room to write above everything else.
  void insertAtStart(Block block) =>
      _change([block, ..._blocks], caret: Caret(block.id, 0));

  /// Puts text with several lines where the letters from [start] to [end] were.
  void paste(String id, int start, int end, String text) {
    final index = indexOf(id);
    if (index < 0) return;
    final block = _blocks[index];
    final read = Markdown.read(text);
    final before = Caret(id, start);
    if (read.isEmpty || block.type.hasLines) {
      final plain = block.type.hasLines ? text : text.trim();
      return _change(
        _with(
          index,
          block.copyWith(
            text: block.text.replace(start, end, StyledText.plain(plain)),
          ),
        ),
        caret: Caret(id, start + plain.length),
        before: before,
      );
    }
    final head = block.text.slice(0, start);
    final tail = block.text.slice(end);
    final pasted = [
      for (final other in read)
        other.copyWith(depth: other.depth + block.depth),
    ];
    final blocks = [..._blocks];
    // The first line goes on where the caret is, if it is just text.
    if (pasted.first.type.hasText &&
        (pasted.first.type == BlockType.text ||
            block.type == pasted.first.type) &&
        !(head.isEmpty && tail.isEmpty && pasted.first.type != block.type)) {
      blocks[index] = block.copyWith(text: head + pasted.removeAt(0).text);
    } else if (head.isEmpty) {
      blocks.removeAt(index);
      pasted.first = pasted.first.copyWith(id: block.id);
    } else {
      blocks[index] = block.copyWith(text: head);
    }
    final place = head.isEmpty && blocks.length < _blocks.length
        ? index
        : index + 1;
    blocks.insertAll(place, pasted);
    var last = pasted.isEmpty ? index : place + pasted.length - 1;
    if (!blocks[last].type.hasText) {
      blocks.insert(last + 1, Block(text: tail, depth: block.depth));
      last++;
      return _change(blocks, caret: Caret(blocks[last].id, 0), before: before);
    }
    final offset = blocks[last].text.length;
    blocks[last] = blocks[last].copyWith(text: blocks[last].text + tail);
    _change(blocks, caret: Caret(blocks[last].id, offset), before: before);
  }

  /// The places of the blocks with [ids], and of all that belong to them.
  Set<int> _branches(Iterable<String> ids) {
    final chosen = ids.toSet();
    final places = <int>{};
    for (var i = 0; i < _blocks.length; i++) {
      if (!chosen.contains(_blocks[i].id)) continue;
      for (var j = i; j < endOfBranch(_blocks, i); j++) {
        places.add(j);
      }
    }
    return places;
  }

  /// The blocks with [ids], and all that belong to them.
  List<Block> branchesOf(Iterable<String> ids) => [
    for (final i in _branches(ids)) _blocks[i],
  ];

  void indent(Iterable<String> ids) => _shift(ids, 1);

  void outdent(Iterable<String> ids) => _shift(ids, -1);

  bool canIndent(String id) {
    final index = indexOf(id);
    return index > 0 &&
        _blocks[index].depth <= _blocks[index - 1].depth &&
        _blocks[index].depth < Block.maxDepth;
  }

  bool canOutdent(String id) => (block(id)?.depth ?? 0) > 0;

  void _shift(Iterable<String> ids, int by) {
    final places = _branches(ids);
    if (places.isEmpty) return;
    if (by > 0 && !canIndent(_blocks[places.first].id)) return;
    if (by < 0 && _blocks[places.first].depth == 0) return;
    _change([
      for (final (i, block) in _blocks.indexed)
        places.contains(i) ? block.copyWith(depth: block.depth + by) : block,
    ]);
  }

  void delete(Iterable<String> ids) {
    final places = _branches(ids);
    if (places.isEmpty) return;
    final above = _textAbove(places.first - 1);
    _change(
      [
        for (final (i, block) in _blocks.indexed)
          if (!places.contains(i)) block,
      ],
      caret: _selected.isEmpty && above != null
          ? Caret(above.id, above.text.length)
          : null,
    );
  }

  void duplicate(Iterable<String> ids) {
    final places = _branches(ids).toList();
    if (places.isEmpty) return;
    _change(
      [..._blocks]..insertAll(places.last + 1, [
        for (final i in places) _blocks[i].copyWith(id: newID()),
      ]),
    );
  }

  /// Moves blocks over the one above or below them.
  void moveBy(Iterable<String> ids, {required bool isUp}) {
    final places = _branches(ids).toList();
    if (places.isEmpty) return;
    final first = places.first;
    final last = places.last;
    if (isUp) {
      if (first == 0) return;
      // Over the whole branch above
      var place = first - 1;
      while (place > 0 && _blocks[place].depth > _blocks[first].depth) {
        place--;
      }
      return _moveTo(places, place);
    }
    if (last + 1 >= _blocks.length) return;
    _moveTo(places, endOfBranch(_blocks, last + 1));
  }

  /// Moves the branch of a block to where the one at [place] is, or to the end.
  void moveTo(String id, int place) {
    final index = indexOf(id);
    if (index < 0) return;
    final places = _branches([id]).toList();
    if (place > index && place <= places.last + 1) return;
    _moveTo(places, place);
  }

  void _moveTo(List<int> places, int place) {
    final moved = [for (final i in places) _blocks[i]];
    final chosen = places.toSet();
    final target = place - places.where((i) => i < place).length;
    final rest = [
      for (final (i, block) in _blocks.indexed)
        if (!chosen.contains(i)) block,
    ];
    // As deep as what is there now, so that it does not get into a branch by mistake.
    final depth = target >= rest.length
        ? (rest.isEmpty ? 0 : moved.first.depth.clamp(0, rest.last.depth + 1))
        : target == 0
        ? 0
        : rest[target].depth;
    final by = depth - moved.first.depth;
    rest.insertAll(target, [
      for (final block in moved) block.copyWith(depth: block.depth + by),
    ]);
    _change(rest);
  }

  void color(Iterable<String> ids, {String? color, String? ground}) {
    final chosen = ids.toSet();
    _change([
      for (final block in _blocks)
        chosen.contains(block.id)
            ? block.copyWith(color: () => color, ground: () => ground)
            : block,
    ]);
  }

  void check(String id, bool isChecked) {
    final block = this.block(id);
    if (block != null) change(block.copyWith(isChecked: isChecked));
  }

  void setClosed(String id, bool isClosed) {
    final block = this.block(id);
    if (block != null) change(block.copyWith(isClosed: isClosed));
  }

  /// Opens the toggles that hide the block with [id].
  void reveal(String id) {
    final index = indexOf(id);
    if (index < 0) return;
    var depth = _blocks[index].depth;
    final blocks = [..._blocks];
    var isChanged = false;
    for (var i = index - 1; i >= 0 && depth > 0; i--) {
      if (blocks[i].depth >= depth) continue;
      depth = blocks[i].depth;
      if (blocks[i].type == BlockType.toggle && blocks[i].isClosed) {
        blocks[i] = blocks[i].copyWith(isClosed: false);
        isChanged = true;
      }
    }
    if (isChanged) _change(blocks);
  }

  /// Makes sure that the page ends with an empty line, and puts the caret there.
  void writeAtEnd() {
    final last = _blocks.last;
    if (last.type == BlockType.text && last.text.isEmpty) {
      _wanted = Caret(last.id, 0);
      notifyListeners();
      return;
    }
    final next = Block();
    _change([..._blocks, next], caret: Caret(next.id, 0));
  }

  void putCaret(String id, int offset) {
    _wanted = Caret(id, offset);
    notifyListeners();
  }

  void select(Set<String> ids) {
    _selected = Set.unmodifiable(ids);
    notifyListeners();
  }

  void toggleSelection(String id) => select(
    _selected.contains(id) ? ({..._selected}..remove(id)) : {..._selected, id},
  );

  void clearSelection() {
    if (_selected.isNotEmpty) select(const {});
  }

  /// Marked blocks as Markdown, for the clipboard.
  String copy(Iterable<String> ids) {
    final places = _branches(ids);
    return Markdown.writeBlocks([
      for (final (i, block) in _blocks.indexed)
        if (places.contains(i)) block,
    ]).trim();
  }
}
