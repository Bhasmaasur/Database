import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:database/pages/model/styled_text.dart';

final _random = Random.secure();

/// Unique, for blocks, pages and what else needs a name of its own.
String newID([int length = 12]) {
  const letters = 'abcdefghijklmnopqrstuvwxyz0123456789';
  return String.fromCharCodes([
    for (var i = 0; i < length; i++)
      letters.codeUnitAt(_random.nextInt(letters.length)),
  ]);
}

enum BlockType {
  text('Text'),
  heading1('Heading 1'),
  heading2('Heading 2'),
  heading3('Heading 3'),
  todo('To-do list'),
  bullet('Bulleted list'),
  number('Numbered list'),
  toggle('Toggle list'),
  quote('Quote'),
  callout('Callout'),
  code('Code'),
  divider('Divider'),
  image('Image'),
  file('File'),
  bookmark('Web bookmark'),
  table('Simple table'),
  contents('Table of contents'),
  page('Page');

  const BlockType(this.label);

  final String label;

  /// Whether it is something to type into.
  bool get hasText => switch (this) {
    divider || image || file || bookmark || table || contents || page => false,
    _ => true,
  };

  bool get isHeading =>
      this == heading1 || this == heading2 || this == heading3;

  int get headingLevel => switch (this) {
    heading1 => 1,
    heading2 => 2,
    heading3 => 3,
    _ => 0,
  };

  /// Whether pressing Enter makes another one of its kind.
  bool get goesOn => switch (this) {
    todo || bullet || number || toggle => true,
    _ => false,
  };

  /// Whether line breaks are part of its text.
  bool get hasLines => this == code;
}

/// One piece of a page. Never changes; every change is a new one with the same [id].
@immutable
class Block {
  Block({
    String? id,
    this.type = BlockType.text,
    this.text = StyledText.empty,
    this.depth = 0,
    this.isChecked = false,
    this.isClosed = false,
    this.color,
    this.ground,
    this.data = const {},
  }) : id = id ?? newID();

  const Block._({
    required this.id,
    required this.type,
    required this.text,
    required this.depth,
    required this.isChecked,
    required this.isClosed,
    required this.color,
    required this.ground,
    required this.data,
  });

  static const maxDepth = 7;

  final String id;
  final BlockType type;
  final StyledText text;

  /// How far it is moved in. It belongs to the block above it that is moved in less.
  final int depth;

  /// Of a to-do.
  final bool isChecked;

  /// Of a toggle, whose blocks are not shown.
  final bool isClosed;
  final String? color;
  final String? ground;

  /// What only some blocks have: `icon` of a callout, `language` of code, `file`, `name` and `size`
  /// of an image or a file, `url` and `title` of a bookmark, `rows` and `header` of a table, `page`
  /// of a link to a page.
  final Map<String, Object?> data;

  Block copyWith({
    String? id,
    BlockType? type,
    StyledText? text,
    int? depth,
    bool? isChecked,
    bool? isClosed,
    String? Function()? color,
    String? Function()? ground,
    Map<String, Object?>? data,
  }) => Block._(
    id: id ?? this.id,
    type: type ?? this.type,
    text: text ?? this.text,
    depth: (depth ?? this.depth).clamp(0, maxDepth),
    isChecked: isChecked ?? this.isChecked,
    isClosed: isClosed ?? this.isClosed,
    color: color == null ? this.color : color(),
    ground: ground == null ? this.ground : ground(),
    data: data ?? this.data,
  );

  /// The same with other [data] for some keys. Null takes a key away.
  Block withData(Map<String, Object?> changes) => copyWith(
    data: {...data, ...changes}..removeWhere((_, value) => value == null),
  );

  String? word(String key) => data[key] is String ? data[key]! as String : null;

  int? count(String key) => data[key] is int ? data[key]! as int : null;

  /// The cells of a simple table.
  List<List<StyledText>> get rows => [
    if (data['rows'] case final List<Object?> rows)
      for (final row in rows)
        if (row is List) [for (final cell in row) StyledText.fromJson(cell)],
  ];

  Block withRows(List<List<StyledText>> rows) => withData({
    'rows': [
      for (final row in rows) [for (final cell in row) cell.toJson()],
    ],
  });

  static Block newTable({int rows = 3, int columns = 3}) =>
      Block(type: BlockType.table, data: const {'header': true}).withRows([
        for (var y = 0; y < rows; y++)
          [for (var x = 0; x < columns; x++) StyledText.empty],
      ]);

  Map<String, Object> toJson() => {
    'id': id,
    'type': type.name,
    if (text.isNotEmpty) 'text': text.toJson(),
    if (depth > 0) 'depth': depth,
    if (isChecked) 'checked': true,
    if (isClosed) 'closed': true,
    'color': ?color,
    'ground': ?ground,
    if (data.isNotEmpty) 'data': data,
  };

  /// Kinds that a newer version of the app made are shown as text.
  factory Block.fromJson(Map<String, dynamic> json) => Block(
    id: json['id'] is String ? json['id'] as String : null,
    type: BlockType.values.asNameMap()[json['type']] ?? BlockType.text,
    text: StyledText.fromJson(json['text']),
    depth: json['depth'] is int ? (json['depth'] as int).clamp(0, maxDepth) : 0,
    isChecked: json['checked'] == true,
    isClosed: json['closed'] == true,
    color: json['color'] as String?,
    ground: json['ground'] as String?,
    data: json['data'] is Map
        ? Map<String, Object?>.from(json['data'] as Map)
        : const {},
  );
}

/// The place behind the last block that belongs to the one at [index].
int endOfBranch(List<Block> blocks, int index) {
  var end = index + 1;
  while (end < blocks.length && blocks[end].depth > blocks[index].depth) {
    end++;
  }
  return end;
}

/// The blocks that can be seen, by their place: all but those in closed toggles.
List<int> shownBlocks(List<Block> blocks) {
  final shown = <int>[];
  var i = 0;
  while (i < blocks.length) {
    shown.add(i);
    i = blocks[i].type == BlockType.toggle && blocks[i].isClosed
        ? endOfBranch(blocks, i)
        : i + 1;
  }
  return shown;
}

/// Which number a numbered block has.
int numberOf(List<Block> blocks, int index) {
  final depth = blocks[index].depth;
  var number = 1;
  for (var i = index - 1; i >= 0; i--) {
    if (blocks[i].depth > depth) continue;
    if (blocks[i].depth < depth || blocks[i].type != BlockType.number) break;
    number++;
  }
  return number;
}
