import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:database/pages/model/styled_text.dart';
import 'package:database/pages/ui/page_style.dart';
import 'package:material_ui/material_ui.dart';

/// A sign in front of the text, too small to be seen. Phones only say that Backspace was pressed if
/// there is something to take away. A space, so that the keyboard still starts with a capital.
const _guard = ' ';

/// The text of one block while it is edited, with its styles.
class StyledController extends TextEditingController {
  StyledController(
    StyledText text, {
    required this.style,
    this.hasGuard = true,
    this.onEdited,
    this.onEnter,
    this.onEraseAtStart,
    this.onPaste,
    this.onLink,
  }) : _styled = text,
       super(text: '${hasGuard ? _guard : ''}${text.text}');

  PageStyle style;

  /// Whether Backspace at the start means something.
  final bool hasGuard;
  final VoidCallback? onEdited;

  /// With the places of the marked letters. Null if Enter is part of the text.
  final void Function(int start, int end)? onEnter;
  final VoidCallback? onEraseAtStart;

  /// Text with several lines, instead of the letters from start to end.
  final void Function(int start, int end, String text)? onPaste;
  final void Function(String link, int start, int end)? onLink;

  StyledText _styled;

  /// What the next letter looks like, if that was chosen.
  Look? _typing;
  final List<GestureRecognizer> _taps = [];

  int get _shift => hasGuard ? 1 : 0;

  StyledText get styled => _styled;

  /// The marked letters, without the guard.
  TextRange get marked {
    final selection = value.selection;
    if (!selection.isValid) {
      return TextRange.collapsed(_styled.length);
    }
    final length = _styled.length;
    return TextRange(
      start: (selection.start - _shift).clamp(0, length),
      end: (selection.end - _shift).clamp(0, length),
    );
  }

  /// How the marked letters look, or the next one.
  Look get look {
    final marked = this.marked;
    if (!marked.isCollapsed) return _styled.inkAt(marked.start);
    return _typing ?? _styled.inkForTyping(marked.start);
  }

  bool has(Mark mark) {
    final marked = this.marked;
    return marked.isCollapsed
        ? look.has(mark)
        : _styled.isAll(marked.start, marked.end, mark);
  }

  void toggle(Mark mark) {
    final isOn = !has(mark);
    paint((look) => look.set(mark, isOn));
  }

  /// Changes the marked letters, or how the next one will look.
  void paint(Look Function(Look look) change) {
    final marked = this.marked;
    if (marked.isCollapsed) {
      _typing = change(look);
      notifyListeners();
      return;
    }
    _styled = _styled.paint(marked.start, marked.end, change);
    notifyListeners();
    onEdited?.call();
  }

  /// Puts [text] here instead of the letters from [start] to [end], as if it had been typed.
  void insert(int start, int end, StyledText text) {
    show(_styled.replace(start, end, text), caret: start + text.length);
    onEdited?.call();
  }

  /// Takes over a text from outside.
  void show(StyledText text, {int? caret}) {
    final isSame = text.text == _styled.text;
    _styled = text;
    final TextSelection selection;
    if (caret != null) {
      selection = TextSelection.collapsed(
        offset: caret.clamp(0, text.length) + _shift,
      );
    } else if (isSame) {
      selection = value.selection;
    } else {
      final offset = value.selection.isValid ? value.selection.end : 0;
      selection = TextSelection.collapsed(
        offset: offset.clamp(_shift, text.length + _shift),
      );
    }
    super.value = TextEditingValue(
      text: '${hasGuard ? _guard : ''}${text.text}',
      selection: selection,
    );
    if (isSame) notifyListeners();
  }

  @override
  set value(TextEditingValue next) {
    var after = next;
    if (hasGuard && after.selection.isValid && after.selection.start < 1) {
      // The guard cannot be marked, and nothing can be written in front of it.
      after = after.copyWith(
        selection: after.selection.copyWith(
          baseOffset: after.selection.baseOffset < 1
              ? 1.clamp(0, after.text.length)
              : null,
          extentOffset: after.selection.extentOffset < 1
              ? 1.clamp(0, after.text.length)
              : null,
        ),
      );
    }
    if (after.text != value.text) {
      final text = after.text.substring(_shift.clamp(0, after.text.length));
      _styled = _styled.edited(
        text,
        caret: after.selection.isCollapsed && after.selection.isValid
            ? after.selection.end - _shift
            : null,
        ink: _typing,
      );
      _typing = null;
    } else if (after.selection != value.selection) {
      _typing = null;
    }
    super.value = after;
  }

  /// Finds out about Enter, Backspace at the start and pasted lines before they are in the text.
  late final TextInputFormatter keys = TextInputFormatter.withFunction((
    before,
    after,
  ) {
    if (hasGuard && !after.text.startsWith(_guard)) {
      final rest = before.text.substring(1);
      if (after.text == rest || before.selection.isCollapsed) {
        scheduleMicrotask(() => onEraseAtStart?.call());
        return before;
      }
      // Everything was marked and typed over.
      return after.copyWith(
        text: '$_guard${after.text}',
        selection: after.selection.isValid
            ? after.selection.copyWith(
                baseOffset: after.selection.baseOffset + 1,
                extentOffset: after.selection.extentOffset + 1,
              )
            : after.selection,
        composing: TextRange.empty,
      );
    }
    final onEnter = this.onEnter;
    if (onEnter == null || !after.text.contains('\n')) return after;

    // Where the new letters are
    final old = before.text;
    final now = after.text;
    var end = 0;
    final caret = after.selection.isValid ? after.selection.end : now.length;
    final longest = (now.length - caret).clamp(0, old.length);
    while (end < longest &&
        old.codeUnitAt(old.length - 1 - end) ==
            now.codeUnitAt(now.length - 1 - end)) {
      end++;
    }
    var start = 0;
    final most = (old.length < now.length ? old.length : now.length) - end;
    while (start < most && old.codeUnitAt(start) == now.codeUnitAt(start)) {
      start++;
    }
    final typed = now.substring(start, now.length - end);
    final from = start - _shift;
    final to = old.length - end - _shift;
    if (typed == '\n') {
      scheduleMicrotask(() => onEnter(from, to));
    } else if (typed.endsWith('\n') && !typed.trimRight().contains('\n')) {
      // Some keyboards finish a word together with Enter.
      final word = typed.substring(0, typed.length - 1);
      scheduleMicrotask(() {
        insert(from, to, StyledText([Run(word, _styled.inkForTyping(from))]));
        onEnter(from + word.length, from + word.length);
      });
    } else {
      scheduleMicrotask(() => onPaste?.call(from, to, typed));
    }
    return before;
  });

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

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final base = style ?? const TextStyle();
    final composing = withComposing && value.isComposingRangeValid
        ? value.composing
        : TextRange.empty;
    return TextSpan(
      style: base,
      children: [
        if (hasGuard)
          const TextSpan(
            text: _guard,
            style: TextStyle(fontSize: .01, letterSpacing: 0, wordSpacing: 0),
          ),
        ...styledSpans(
          _styled,
          base,
          this.style,
          composing: composing.isValid
              ? TextRange(
                  start: composing.start - _shift,
                  end: composing.end - _shift,
                )
              : TextRange.empty,
        ),
      ],
    );
  }
}

/// [text] as it looks on a page. Links can be tapped if there is a [tapOn] for them.
List<TextSpan> styledSpans(
  StyledText text,
  TextStyle base,
  PageStyle style, {
  TextRange composing = TextRange.empty,
  GestureRecognizer? Function(String link)? tapOn,
}) {
  final spans = <TextSpan>[];
  var at = 0;
  for (final run in text.runs) {
    final look = run.ink.isPlain ? null : style.span(run.ink, base);
    final tap = run.ink.link == null ? null : tapOn?.call(run.ink.link!);
    void add(String part, {bool isComposing = false}) {
      if (part.isEmpty) return;
      spans.add(
        TextSpan(
          text: part,
          recognizer: tap,
          style: isComposing
              ? (look ?? const TextStyle()).merge(
                  TextStyle(
                    decoration: TextDecoration.combine([
                      ?look?.decoration,
                      ?base.decoration,
                      TextDecoration.underline,
                    ]),
                  ),
                )
              : look,
        ),
      );
    }

    if (composing.isValid && !composing.isCollapsed) {
      final from = (composing.start - at).clamp(0, run.text.length);
      final to = (composing.end - at).clamp(0, run.text.length);
      add(run.text.substring(0, from));
      add(run.text.substring(from, to), isComposing: true);
      add(run.text.substring(to));
    } else {
      add(run.text);
    }
    at += run.text.length;
  }
  return spans;
}
