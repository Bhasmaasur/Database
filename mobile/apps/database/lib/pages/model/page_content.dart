import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:database/pages/model/block.dart';
import 'package:database/pages/model/smart_table.dart';
import 'package:database/pages/ui/page_symbol.dart';

enum PageFont {
  modern('Default'),
  serif('Serif'),
  mono('Mono');

  const PageFont(this.label);

  final String label;
}

/// All that is in a page. Never changes; every change is a new one.
@immutable
class PageContent {
  PageContent({
    String? id,
    this.title = '',
    this.icon = '',
    this.cover = '',
    this.blocks = const [],
    this.table,
    this.font = PageFont.modern,
    this.isSmall = false,
    this.isLocked = false,
  }) : id = id ?? newID();

  /// Stays the same forever. Links to the page use it.
  final String id;
  final String title;

  /// An emoji
  final String icon;

  /// The name of one of the app's covers, or the ID of a picture as `file:<id>`.
  final String cover;
  final List<Block> blocks;

  /// Null if it is an ordinary page.
  final SmartTable? table;
  final PageFont font;
  final bool isSmall;

  /// Protected from changes by mistake.
  final bool isLocked;

  bool get isEmpty =>
      title.trim().isEmpty &&
      icon.isEmpty &&
      cover.isEmpty &&
      (table?.entries.isEmpty ?? true) &&
      blocks.every(
        (block) =>
            block.type == BlockType.text && block.text.text.trim().isEmpty,
      );

  PageContent copyWith({
    String? id,
    String? title,
    String? icon,
    String? cover,
    List<Block>? blocks,
    SmartTable? table,
    PageFont? font,
    bool? isSmall,
    bool? isLocked,
  }) => PageContent(
    id: id ?? this.id,
    title: title ?? this.title,
    icon: icon ?? this.icon,
    cover: cover ?? this.cover,
    blocks: blocks ?? this.blocks,
    table: table ?? this.table,
    font: font ?? this.font,
    isSmall: isSmall ?? this.isSmall,
    isLocked: isLocked ?? this.isLocked,
  );

  /// The blocks of the page and of all entries of its table.
  Iterable<Block> get allBlocks sync* {
    yield* blocks;
    for (final entry in table?.entries ?? const <Entry>[]) {
      yield* entry.blocks;
    }
  }

  /// The pictures and files of the vault that are used here.
  Set<int> get files => {
    for (final block in allBlocks) ?block.count('file'),
    for (final cover in [
      cover,
      for (final entry in table?.entries ?? const <Entry>[]) entry.cover,
    ])
      if (cover.startsWith('file:')) ?int.tryParse(cover.substring(5)),
  };

  /// The words in it, for lists and the search.
  String words([int longest = 4000]) {
    final words = StringBuffer();
    void add(String text) {
      final line = text.trim().replaceAll(RegExp(r'\s+'), ' ');
      if (line.isEmpty) return;
      if (words.isNotEmpty) words.write('\n');
      words.write(line);
    }

    void addBlock(Block block) {
      add(block.text.text);
      if (block.type == BlockType.table) {
        for (final row in block.rows) {
          add(row.map((cell) => cell.text).join(' '));
        }
      }
      add(block.word('title') ?? block.word('name') ?? '');
    }

    for (final block in blocks) {
      if (words.length > longest) break;
      addBlock(block);
    }
    if (table case final table?) {
      for (final entry in table.entries) {
        if (words.length > longest) break;
        add(entry.name);
        for (final field in table.fields) {
          if (field.type.isWords) add(SmartTable.plainValue(field, entry));
        }
        entry.blocks.forEach(addBlock);
      }
    }
    final text = '$words';
    return text.length <= longest ? text : text.substring(0, longest);
  }

  /// With new IDs for everything in it.
  PageContent duplicate() => copyWith(
    id: newID(),
    title: title.isEmpty ? '' : '$title copy',
    isLocked: false,
    blocks: [for (final block in blocks) block.copyWith(id: newID())],
  );

  Uint8List encode() => utf8.encode(jsonEncode(toJson()));

  static PageContent decode(List<int> bytes) => PageContent.fromJson(
    jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>,
  );

  Map<String, Object> toJson() => {
    'version': 1,
    'id': id,
    'title': title,
    if (icon.isNotEmpty) 'icon': icon,
    if (cover.isNotEmpty) 'cover': cover,
    if (font != PageFont.modern) 'font': font.name,
    if (isSmall) 'small': true,
    if (isLocked) 'locked': true,
    'blocks': [for (final block in blocks) block.toJson()],
    'table': ?table?.toJson(),
  };

  factory PageContent.fromJson(Map<String, dynamic> json) => PageContent(
    id: json['id'] as String?,
    title: json['title'] as String? ?? '',
    icon: PageSymbol.upgrade(
      json['icon'] as String? ?? '',
      json['title'] as String? ?? '',
    ),
    cover: json['cover'] as String? ?? '',
    font: PageFont.values.asNameMap()[json['font']] ?? PageFont.modern,
    isSmall: json['small'] == true,
    isLocked: json['locked'] == true,
    blocks: [
      for (final block in json['blocks'] as List? ?? const [])
        Block.fromJson(Map<String, dynamic>.from(block as Map)),
    ],
    table: json['table'] is Map
        ? SmartTable.fromJson(Map<String, dynamic>.from(json['table'] as Map))
        : null,
  );
}
