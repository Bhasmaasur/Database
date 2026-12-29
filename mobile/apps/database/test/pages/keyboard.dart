import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Types like the keyboard of a phone: letter by letter, where the caret is, and only knowing what
/// the app told it.
class TestKeyboard {
  TestKeyboard(this.tester, {this.pause = const Duration(milliseconds: 20)});

  final WidgetTester tester;
  final Duration pause;
  Object? _told;
  TextEditingValue _value = TextEditingValue.empty;

  TextEditingValue get value {
    final told = tester.testTextInput.editingState;
    if (told != null && !identical(told, _told)) {
      _told = told;
      _value = TextEditingValue.fromJSON(told);
    }
    return _value;
  }

  void _send(TextEditingValue next) {
    value;
    _value = next;
    tester.testTextInput.updateEditingValue(next);
  }

  /// What is marked is written over, and the caret is behind it then.
  void _put(TextRange where, String text) => _send(
    TextEditingValue(
      text: value.text.replaceRange(where.start, where.end, text),
      selection: TextSelection.collapsed(offset: where.start + text.length),
    ),
  );

  Future<void> write(String text) async {
    for (final letter in text.characters) {
      _put(value.selection, letter);
      await tester.pump(letter == '\n' ? pause * 4 : pause);
      await tester.pump(pause);
    }
  }

  Future<void> erase([int times = 1]) async {
    for (var i = 0; i < times; i++) {
      final marked = value.selection;
      _put(
        marked.isCollapsed
            ? TextRange(start: marked.start - 1, end: marked.start)
            : marked,
        '',
      );
      await tester.pump(pause * 4);
      await tester.pump(pause);
    }
  }

  /// Text that is put in at once, like from the clipboard.
  Future<void> paste(String text) async {
    _put(value.selection, text);
    await tester.pump(pause * 4);
    await tester.pump(pause);
  }

  /// Letters of the block that is typed in. There is one more sign in front of them.
  Future<void> mark(int start, int end) async {
    _send(
      value.copyWith(
        selection: TextSelection(baseOffset: start + 1, extentOffset: end + 1),
      ),
    );
    await tester.pump(pause);
  }
}
