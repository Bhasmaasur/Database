import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:database/pages/model/block.dart';
import 'package:database/pages/model/markdown.dart';
import 'package:database/pages/model/styled_text.dart';
import 'package:database/pages/page_editor.dart';

Block _block(
  String id, [
  String text = '',
  BlockType type = BlockType.text,
  int depth = 0,
]) => Block(id: id, text: StyledText.plain(text), type: type, depth: depth);

/// Like `text:Hello`, moved in as deep as it is.
List<String> _lines(PageEditor editor) => [
  for (final block in editor.blocks)
    '${'  ' * block.depth}${block.type.name}:${block.text.text}',
];

void main() {
  test('Enter splits a line, and Backspace puts it together', () {
    final editor = PageEditor([_block('a', 'Hello world')]);
    editor.breakLine('a', 5, 6);
    expect(_lines(editor), ['text:Hello', 'text:world']);
    final below = editor.blocks[1].id;
    expect(editor.takeCaret(), Caret(below, 0));
    expect(editor.takeCaret(), isNull);
    editor.eraseAtStart(below);
    expect(_lines(editor), ['text:Helloworld']);
    expect(editor.takeCaret(), const Caret('a', 5));
    editor.undo();
    expect(_lines(editor), ['text:Hello', 'text:world']);
    editor.undo();
    expect(_lines(editor), ['text:Hello world']);
    editor.redo();
    editor.redo();
    expect(_lines(editor), ['text:Helloworld']);
    expect(editor.canRedo, isFalse);
  });

  test('Enter goes on with a list, and ends it', () {
    final editor = PageEditor([
      _block('a', 'One', BlockType.bullet),
      _block('b', 'Two', BlockType.bullet, 1),
    ]);
    editor.breakLine('b', 3, 3);
    final next = editor.blocks[2].id;
    expect(_lines(editor), ['bullet:One', '  bullet:Two', '  bullet:']);
    editor.breakLine(next, 0, 0);
    expect(_lines(editor).last, 'bullet:');
    editor.breakLine(next, 0, 0);
    expect(_lines(editor).last, 'text:');
  });

  test('a new to-do is not done, and headings are followed by text', () {
    final editor = PageEditor([
      _block('a', 'One', BlockType.todo).copyWith(isChecked: true),
      _block('b', 'Title', BlockType.heading1),
    ]);
    editor.breakLine('a', 3, 3);
    expect(editor.blocks[1].isChecked, isFalse);
    editor.breakLine('b', 5, 5);
    expect(editor.blocks.last.type, BlockType.text);
    // At the start of a line, a new one comes above it.
    editor.breakLine('b', 0, 0);
    expect(_lines(editor), [
      'todo:One',
      'todo:',
      'text:',
      'heading1:Title',
      'text:',
    ]);
  });

  test('toggles take what is typed into them, or hide it', () {
    final editor = PageEditor([
      _block('t', 'More', BlockType.toggle),
      _block('i', 'inside', BlockType.text, 1),
      _block('z', 'after'),
    ]);
    editor.breakLine('t', 4, 4);
    expect(_lines(editor), [
      'toggle:More',
      '  text:',
      '  text:inside',
      'text:after',
    ]);
    editor.undo();
    editor.setClosed('t', true);
    expect(shownBlocks(editor.blocks), [0, 2]);
    editor.breakLine('t', 4, 4);
    expect(_lines(editor), [
      'toggle:More',
      '  text:inside',
      'toggle:',
      'text:after',
    ]);
    editor.reveal('i');
    expect(shownBlocks(editor.blocks).length, 4);
  });

  test('Backspace first takes the list away, then the step in', () {
    final editor = PageEditor([
      _block('a', 'One', BlockType.bullet),
      _block('b', 'Two', BlockType.bullet, 1),
    ]);
    editor.eraseAtStart('b');
    expect(_lines(editor), ['bullet:One', '  text:Two']);
    editor.eraseAtStart('b');
    expect(_lines(editor), ['bullet:One', 'text:Two']);
    editor.eraseAtStart('b');
    expect(_lines(editor), ['bullet:OneTwo']);
    editor.eraseAtStart('a');
    editor.eraseAtStart('a');
    expect(_lines(editor), ['text:OneTwo']);
  });

  test('Backspace below a line takes the line away', () {
    final editor = PageEditor([
      _block('a', 'One'),
      _block('d', '', BlockType.divider),
      _block('b', 'Two'),
    ]);
    editor.eraseAtStart('b');
    expect(_lines(editor), ['text:One', 'text:Two']);
  });

  test('Markdown signs at the start make blocks', () {
    void check(String typed, BlockType? type, [String text = '']) {
      final editor = PageEditor([_block('a', typed)]);
      final isApplied = editor.applyShortcut('a');
      expect(isApplied, type != null, reason: typed);
      if (type == null) return;
      expect(editor.blocks.first.type, type, reason: typed);
      expect(editor.blocks.first.text.text, text, reason: typed);
      editor.undo();
      expect(editor.blocks.single.text.text, typed);
    }

    check('# ', BlockType.heading1);
    check('## Title', BlockType.heading2, 'Title');
    check('### ', BlockType.heading3);
    check('- ', BlockType.bullet);
    check('* ', BlockType.bullet);
    check('1. ', BlockType.number);
    check('[] ', BlockType.todo);
    check('[x] ', BlockType.todo);
    check('> ', BlockType.toggle);
    check('" ', BlockType.quote);
    check('---', BlockType.divider);
    check('```', BlockType.code);
    check('#tag', null);
    check('-5', null);
    check('--- x', null);
    check('hello', null);

    final editor = PageEditor([_block('a', '[ ] Milk', BlockType.bullet)]);
    expect(editor.applyShortcut('a'), isTrue);
    expect(editor.blocks.single.type, BlockType.todo);
  });

  test('code has lines, and Enter on an empty one leaves it', () {
    final editor = PageEditor([_block('a', 'x', BlockType.code)]);
    editor.breakLine('a', 1, 1);
    expect(_lines(editor), ['code:x\n']);
    editor.breakLine('a', 2, 2);
    expect(_lines(editor), ['code:x', 'text:']);
  });

  test('moves branches as a whole', () {
    final editor = PageEditor([
      _block('a', 'A'),
      _block('b', 'B', BlockType.bullet),
      _block('c', 'C', BlockType.bullet, 1),
      _block('d', 'D'),
    ]);
    editor.moveBy({'b'}, isUp: true);
    expect(_lines(editor), ['bullet:B', '  bullet:C', 'text:A', 'text:D']);
    editor.moveBy({'b'}, isUp: false);
    editor.moveBy({'b'}, isUp: false);
    expect(_lines(editor), ['text:A', 'text:D', 'bullet:B', '  bullet:C']);
    editor.moveBy({'b'}, isUp: false);
    expect(editor.blocks.first.id, 'a');
    editor.moveTo('d', 0);
    expect(editor.blocks.map((b) => b.id), ['d', 'a', 'b', 'c']);
    editor.moveTo('b', 0);
    expect(editor.blocks.map((b) => b.id), ['b', 'c', 'd', 'a']);
    // Not into itself
    editor.moveTo('b', 1);
    expect(editor.blocks.map((b) => b.id), ['b', 'c', 'd', 'a']);
  });

  test('moves in and out with what belongs to it', () {
    final editor = PageEditor([
      _block('a', 'A', BlockType.bullet),
      _block('b', 'B', BlockType.bullet),
      _block('c', 'C', BlockType.bullet, 1),
    ]);
    expect(editor.canIndent('a'), isFalse);
    editor.indent({'b'});
    expect(_lines(editor), ['bullet:A', '  bullet:B', '    bullet:C']);
    expect(editor.canIndent('b'), isFalse);
    editor.outdent({'b'});
    expect(_lines(editor), ['bullet:A', 'bullet:B', '  bullet:C']);
  });

  test('deletes, duplicates and copies marked blocks', () {
    final editor = PageEditor([
      _block('a', 'A'),
      _block('b', 'B', BlockType.bullet),
      _block('c', 'C', BlockType.bullet, 1),
      _block('d', 'D'),
    ]);
    editor.select({'b'});
    expect(editor.copy(editor.selected), '- B\n    - C');
    editor.duplicate(editor.selected);
    expect(_lines(editor).length, 6);
    expect({for (final block in editor.blocks) block.id}.length, 6);
    editor.delete(editor.selected);
    expect(_lines(editor), ['text:A', 'bullet:B', '  bullet:C', 'text:D']);
    expect(editor.selected, isEmpty);
    editor.delete({for (final block in editor.blocks) block.id});
    expect(_lines(editor), ['text:']);
  });

  test('inserts instead of an empty line, with room to type below', () {
    final editor = PageEditor([_block('a', 'A'), _block('e')]);
    editor.insert('e', [Block(id: 'd', type: BlockType.divider)]);
    expect(_lines(editor), ['text:A', 'divider:', 'text:']);
    expect(editor.takeCaret()!.block, editor.blocks.last.id);
    editor.insert('a', [Block(type: BlockType.heading1)]);
    expect(_lines(editor)[1], 'heading1:');
  });

  test('pastes lines as blocks', () {
    final editor = PageEditor([_block('a', 'Before after')]);
    editor.paste('a', 7, 7, 'one\n- two\n- three ');
    expect(_lines(editor), [
      'text:Before one',
      'bullet:two',
      'bullet:threeafter',
    ]);
    expect(editor.takeCaret()!.offset, 5);

    final empty = PageEditor([_block('a')]);
    empty.paste('a', 0, 0, '# Title\n\nText\n\n---');
    expect(_lines(empty), ['heading1:Title', 'text:Text', 'divider:', 'text:']);

    final code = PageEditor([_block('a', 'x', BlockType.code)]);
    code.paste('a', 1, 1, '\n- y\n');
    expect(_lines(code), ['code:x\n- y\n']);
  });

  test('typing is undone in one step', () {
    final editor = PageEditor([_block('a', '')]);
    for (final text in ['H', 'He', 'Hey']) {
      editor.type('a', StyledText.plain(text));
    }
    editor.undo();
    expect(_lines(editor), ['text:']);
    editor.redo();
    expect(_lines(editor), ['text:Hey']);
  });

  test('numbers count within their list', () {
    final blocks = [
      _block('a', '', BlockType.number),
      _block('b', '', BlockType.number, 1),
      _block('c', '', BlockType.number, 1),
      _block('d', '', BlockType.number),
      _block('e'),
      _block('f', '', BlockType.number),
    ];
    expect(
      [
        for (final i in [0, 1, 2, 3, 5]) numberOf(blocks, i),
      ],
      [1, 1, 2, 2, 1],
    );
  });

  test('stays in order whatever is done, and undo brings all back', () {
    final random = Random(7);
    for (var round = 0; round < 60; round++) {
      final editor = PageEditor(
        Markdown.read(
          '# T\n- a\n    - b\n        - c\n- d\n\n---\n\ntext\n\n1. x\n2. y',
        ),
      );
      final start = _lines(editor);
      for (var step = 0; step < 60; step++) {
        final block = editor.blocks[random.nextInt(editor.blocks.length)];
        final at = random.nextInt(block.text.length + 1);
        switch (random.nextInt(14)) {
          case 0 || 1:
            if (block.type.hasText) editor.breakLine(block.id, at, at);
          case 2:
            if (block.type.hasText) editor.eraseAtStart(block.id);
          case 3:
            editor.indent({block.id});
          case 4:
            editor.outdent({block.id});
          case 5:
            editor.moveBy({block.id}, isUp: random.nextBool());
          case 6:
            editor.moveTo(block.id, random.nextInt(editor.blocks.length + 1));
          case 7:
            editor.duplicate({block.id});
          case 8:
            editor.delete({block.id});
          case 9:
            editor.turnInto({block.id}, BlockType.values[random.nextInt(11)]);
          case 10:
            if (block.type.hasText) {
              editor.paste(block.id, at, at, 'p\n- q\n    - r');
            }
          case 11:
            editor.insert(block.id, [Block(type: BlockType.divider)]);
          case 12:
            if (block.type == BlockType.toggle) {
              editor.setClosed(block.id, !block.isClosed);
            }
          case 13:
            random.nextBool() ? editor.undo() : editor.redo();
        }
        final blocks = editor.blocks;
        expect(blocks, isNotEmpty);
        expect(blocks.first.depth, 0);
        for (var i = 1; i < blocks.length; i++) {
          expect(blocks[i].depth <= blocks[i - 1].depth + 1, isTrue);
        }
        expect({for (final b in blocks) b.id}.length, blocks.length);
        final caret = editor.takeCaret();
        if (caret != null) {
          final target = editor.block(caret.block);
          expect(target, isNotNull);
          expect(target!.type.hasText, isTrue);
          expect(caret.offset <= target.text.length, isTrue);
        }
      }
      while (editor.canUndo) {
        editor.undo();
      }
      expect(_lines(editor), start);
    }
  });
}
