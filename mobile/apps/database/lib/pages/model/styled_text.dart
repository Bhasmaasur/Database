import 'package:flutter/foundation.dart';

/// How some letters look. [link] is an address, or `page:<id>` for another page.
@immutable
class Look {
  const Look({
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.strike = false,
    this.code = false,
    this.color,
    this.ground,
    this.link,
  });

  static const plain = Look();

  final bool bold;
  final bool italic;
  final bool underline;
  final bool strike;
  final bool code;

  /// Names from [PageColor].
  final String? color;
  final String? ground;
  final String? link;

  bool has(Mark mark) => switch (mark) {
    Mark.bold => bold,
    Mark.italic => italic,
    Mark.underline => underline,
    Mark.strike => strike,
    Mark.code => code,
  };

  Look set(Mark mark, bool on) => Look(
    bold: mark == Mark.bold ? on : bold,
    italic: mark == Mark.italic ? on : italic,
    underline: mark == Mark.underline ? on : underline,
    strike: mark == Mark.strike ? on : strike,
    code: mark == Mark.code ? on : code,
    color: color,
    ground: ground,
    link: link,
  );

  Look withColor(String? color) => Look(
    bold: bold,
    italic: italic,
    underline: underline,
    strike: strike,
    code: code,
    color: color,
    ground: ground,
    link: link,
  );

  Look withGround(String? ground) => Look(
    bold: bold,
    italic: italic,
    underline: underline,
    strike: strike,
    code: code,
    color: color,
    ground: ground,
    link: link,
  );

  Look withLink(String? link) => Look(
    bold: bold,
    italic: italic,
    underline: underline,
    strike: strike,
    code: code,
    color: color,
    ground: ground,
    link: link,
  );

  bool get isPlain => this == plain;

  Map<String, Object> toJson() => {
    if (bold) 'b': 1,
    if (italic) 'i': 1,
    if (underline) 'u': 1,
    if (strike) 's': 1,
    if (code) 'c': 1,
    'color': ?color,
    'ground': ?ground,
    'link': ?link,
  };

  factory Look.fromJson(Object? json) {
    if (json is! Map) return plain;
    String? text(String key) =>
        json[key] is String ? json[key] as String : null;
    return Look(
      bold: json['b'] == 1,
      italic: json['i'] == 1,
      underline: json['u'] == 1,
      strike: json['s'] == 1,
      code: json['c'] == 1,
      color: text('color'),
      ground: text('ground'),
      link: text('link'),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Look &&
      other.bold == bold &&
      other.italic == italic &&
      other.underline == underline &&
      other.strike == strike &&
      other.code == code &&
      other.color == color &&
      other.ground == ground &&
      other.link == link;

  @override
  int get hashCode =>
      Object.hash(bold, italic, underline, strike, code, color, ground, link);
}

enum Mark { bold, italic, underline, strike, code }

/// Letters that look the same.
@immutable
class Run {
  const Run(this.text, [this.ink = Look.plain]);

  final String text;
  final Look ink;

  @override
  bool operator ==(Object other) =>
      other is Run && other.text == text && other.ink == ink;

  @override
  int get hashCode => Object.hash(text, ink);
}

/// Text with styles. Never changes; every change is a new one.
@immutable
class StyledText {
  /// Neighbours that look the same become one, and empty ones are left out.
  factory StyledText(Iterable<Run> runs) {
    final joined = <Run>[];
    for (final run in runs) {
      if (run.text.isEmpty) continue;
      if (joined.isNotEmpty && joined.last.ink == run.ink) {
        joined.last = Run(joined.last.text + run.text, run.ink);
      } else {
        joined.add(run);
      }
    }
    return joined.isEmpty ? empty : StyledText._(List.unmodifiable(joined));
  }

  factory StyledText.plain(String text) => StyledText([Run(text)]);

  const StyledText._(this.runs);

  static const empty = StyledText._([]);

  final List<Run> runs;

  String get text => runs.length == 1
      ? runs.first.text
      : [for (final run in runs) run.text].join();

  int get length => runs.fold(0, (sum, run) => sum + run.text.length);

  bool get isEmpty => runs.isEmpty;

  bool get isNotEmpty => runs.isNotEmpty;

  StyledText slice(int start, [int? end]) {
    final until = end ?? length;
    final parts = <Run>[];
    var at = 0;
    for (final run in runs) {
      final from = (start - at).clamp(0, run.text.length);
      final to = (until - at).clamp(0, run.text.length);
      if (to > from) parts.add(Run(run.text.substring(from, to), run.ink));
      at += run.text.length;
    }
    return StyledText(parts);
  }

  StyledText operator +(StyledText other) =>
      StyledText([...runs, ...other.runs]);

  StyledText replace(int start, int end, StyledText other) =>
      StyledText([...slice(0, start).runs, ...other.runs, ...slice(end).runs]);

  /// Changes how the letters from [start] to [end] look.
  StyledText paint(int start, int end, Look Function(Look ink) change) =>
      replace(
        start,
        end,
        StyledText([
          for (final run in slice(start, end).runs)
            Run(run.text, change(run.ink)),
        ]),
      );

  /// How the letter at [index] looks.
  Look inkAt(int index) {
    var at = 0;
    for (final run in runs) {
      at += run.text.length;
      if (index < at) return run.ink;
    }
    return runs.isEmpty ? Look.plain : runs.last.ink;
  }

  /// Whether all letters from [start] to [end] have [mark].
  bool isAll(int start, int end, Mark mark) {
    final part = slice(start, end);
    return part.isNotEmpty && part.runs.every((run) => run.ink.has(mark));
  }

  /// How letters look that are typed behind the one before [index]. Links do not go on.
  Look inkForTyping(int index) => index <= 0
      ? Look.plain
      : switch (inkAt(index - 1)) {
          final ink
              when ink.link != null &&
                  index < length &&
                  inkAt(index).link == ink.link =>
            ink,
          final ink => ink.withLink(null),
        };

  /// What this is after its text became [next]. If one letter was typed next to others that are the
  /// same, [caret] tells which one it is.
  StyledText edited(String next, {int? caret, Look? ink}) {
    final before = text;
    if (before == next) return this;
    final shorter = before.length < next.length ? before.length : next.length;
    var end = 0;
    final longestEnd = caret == null || caret < 0 || caret > next.length
        ? shorter
        : (next.length - caret).clamp(0, shorter);
    while (end < longestEnd &&
        before.codeUnitAt(before.length - 1 - end) ==
            next.codeUnitAt(next.length - 1 - end)) {
      end++;
    }
    var start = 0;
    while (start < shorter - end &&
        before.codeUnitAt(start) == next.codeUnitAt(start)) {
      start++;
    }
    final typed = next.substring(start, next.length - end);
    final replaced = before.length - end > start;
    final look = ink ?? (replaced ? inkAt(start) : inkForTyping(start));
    return replace(start, before.length - end, StyledText([Run(typed, look)]));
  }

  List<Object> toJson() => [
    for (final run in runs)
      run.ink.isPlain ? run.text : [run.text, run.ink.toJson()],
  ];

  factory StyledText.fromJson(Object? json) => switch (json) {
    final String text => StyledText.plain(text),
    final List<Object?> runs => StyledText([
      for (final run in runs)
        if (run is String)
          Run(run)
        else if (run case [final String text, final ink])
          Run(text, Look.fromJson(ink)),
    ]),
    _ => empty,
  };

  @override
  bool operator ==(Object other) =>
      other is StyledText && listEquals(other.runs, runs);

  @override
  int get hashCode => Object.hashAll(runs);

  @override
  String toString() => 'StyledText($text)';
}

/// The colours that text and blocks can have. Their names are saved, so that they can look
/// different on light and dark pages.
enum PageColor {
  grey('Grey', 0xFF8A8A8E, 0xFFEDEDF0),
  brown('Brown', 0xFF9C6B4E, 0xFFF3E9E2),
  orange('Orange', 0xFFE8730C, 0xFFFFE9D6),
  yellow('Yellow', 0xFFC99400, 0xFFFFF3C4),
  green('Green', 0xFF2E9E4F, 0xFFDDF3E1),
  blue('Blue', 0xFF1677E8, 0xFFDDEBFD),
  purple('Purple', 0xFF8E44D8, 0xFFEEE2FB),
  pink('Pink', 0xFFD63C8B, 0xFFFBE0EF),
  red('Red', 0xFFE0383E, 0xFFFDE1E1);

  const PageColor(this.label, this.ink, this.ground);

  final String label;

  /// On light pages.
  final int ink;
  final int ground;

  static PageColor? of(String? name) {
    for (final color in values) {
      if (color.name == name) return color;
    }
    return null;
  }
}
