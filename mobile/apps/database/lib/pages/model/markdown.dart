import 'package:database/pages/model/block.dart';
import 'package:database/pages/model/page_content.dart';
import 'package:database/pages/model/smart_table.dart';
import 'package:database/pages/model/styled_text.dart';
import 'package:database/pages/ui/page_symbol.dart';

/// Reads and writes Markdown, which other apps for notes understand.
class Markdown {
  const Markdown._();

  static final _numbered = RegExp(r'^(\d{1,9})[.)]\s+(.*)$');
  static final _todo = RegExp(r'^[-*+]\s+\[( |x|X)?\]\s*(.*)$');
  static final _bullet = RegExp(r'^[-*+•]\s+(.*)$');
  static final _emptyItem = RegExp(r'^([-*+•]|\d{1,3}[.)])\s+$');
  static final _heading = RegExp(r'^(#{1,6})\s+(.*?)(\s+#+)?$');
  static final _divider = RegExp(r'^(-{3,}|\*{3,}|_{3,})$');
  static final _separator = RegExp(r'^\|?\s*:?-+:?\s*(\|\s*:?-+:?\s*)*\|?$');

  static List<Block> read(String text) {
    final lines = text
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .replaceAll('\t', '    ')
        .split('\n');
    final blocks = <Block>[];
    // How far lines are moved in, for each depth of a list
    final indents = <int>[];
    var i = 0;
    while (i < lines.length) {
      final line = lines[i];
      final content = line.trimLeft();
      final indent = line.length - content.length;
      if (content.trim().isEmpty) {
        i++;
        continue;
      }
      if (content.startsWith('```') || content.startsWith('~~~')) {
        final fence = content.substring(0, 3);
        final code = <String>[];
        i++;
        while (i < lines.length && !lines[i].trimLeft().startsWith(fence)) {
          code.add(lines[i++]);
        }
        i++;
        blocks.add(
          Block(
            type: BlockType.code,
            text: StyledText.plain(code.join('\n')),
            data: {
              if (content.length > 3) 'language': content.substring(3).trim(),
            },
          ),
        );
        continue;
      }
      if (content.contains('|') &&
          i + 1 < lines.length &&
          _separator.hasMatch(lines[i + 1].trim()) &&
          lines[i + 1].contains('-')) {
        final rows = [_cells(content)];
        i += 2;
        while (i < lines.length && lines[i].contains('|')) {
          rows.add(_cells(lines[i++]));
        }
        final width = rows.first.length;
        blocks.add(
          Block(type: BlockType.table, data: const {'header': true}).withRows([
            for (final row in rows)
              [
                for (var x = 0; x < width; x++)
                  x < row.length ? inline(row[x]) : StyledText.empty,
              ],
          ]),
        );
        continue;
      }

      Block? item;
      final trimmed = content.trimRight();
      if (_todo.firstMatch(trimmed) case final match?) {
        item = Block(
          type: BlockType.todo,
          text: inline(match[2]!),
          isChecked: match[1]?.toLowerCase() == 'x',
        );
      } else if (_divider.hasMatch(trimmed)) {
        blocks.add(Block(type: BlockType.divider));
        i++;
        continue;
      } else if (_bullet.firstMatch(trimmed) case final match?) {
        item = Block(type: BlockType.bullet, text: inline(match[1]!));
      } else if (_numbered.firstMatch(trimmed) case final match?) {
        item = Block(type: BlockType.number, text: inline(match[2]!));
      } else if (_emptyItem.hasMatch(content)) {
        item = Block(
          type: '-*+•'.contains(trimmed) ? BlockType.bullet : BlockType.number,
        );
      }
      if (item != null) {
        while (indents.isNotEmpty && indents.last > indent) {
          indents.removeLast();
        }
        if (indents.isEmpty || indents.last < indent) indents.add(indent);
        blocks.add(item.copyWith(depth: indents.length - 1));
        i++;
        continue;
      }
      indents.clear();

      if (_heading.firstMatch(trimmed) case final match?) {
        blocks.add(
          Block(
            type: switch (match[1]!.length) {
              1 => BlockType.heading1,
              2 => BlockType.heading2,
              _ => BlockType.heading3,
            },
            text: inline(match[2]!),
          ),
        );
      } else if (trimmed.startsWith('>')) {
        final quote = <String>[];
        while (i < lines.length && lines[i].trimLeft().startsWith('>')) {
          quote.add(lines[i++].trimLeft().substring(1).trim());
        }
        blocks.add(
          Block(type: BlockType.quote, text: inline(quote.join(' ').trim())),
        );
        continue;
      } else {
        blocks.add(Block(text: inline(trimmed)));
      }
      i++;
    }
    return blocks;
  }

  static List<String> _cells(String line) {
    var text = line.trim();
    if (text.startsWith('|')) text = text.substring(1);
    if (text.endsWith('|') && !text.endsWith(r'\|')) {
      text = text.substring(0, text.length - 1);
    }
    return [
      for (final cell in text.split(RegExp(r'(?<!\\)\|')))
        cell.replaceAll(r'\|', '|').trim(),
    ];
  }

  static final _inline = RegExp(
    r'\\([\\`*_~\[\]()#+\-.!|>])' // 1: an escaped sign
    r'|`([^`\n]+)`' // 2: code
    r'|\[([^\]\n]+)\]\(([^)\s]+)\)' // 3, 4: link
    r'|\*\*\*(?=\S)(.+?)(?<=\S)\*\*\*' // 5: bold and italic
    r'|\*\*(?=\S)(.+?)(?<=\S)\*\*' // 6: bold
    r'|(?<![\w])__(?=\S)(.+?)(?<=\S)__(?![\w])' // 7: bold
    r'|~~(?=\S)(.+?)(?<=\S)~~' // 8: struck
    r'|\*(?=\S)([^*\n]+?)(?<=\S)\*' // 9: italic
    r'|(?<![\w])_(?=\S)([^_\n]+?)(?<=\S)_(?![\w])' // 10: italic
    r'|<u>(.+?)</u>' // 11: underlined
    r'|(https?://[^\s<>]+[^\s<>.,;:!?)\]])', // 12: an address
    caseSensitive: false,
  );

  /// The styles inside of a line.
  static StyledText inline(String text, [Look look = Look.plain]) {
    final runs = <Run>[];
    var at = 0;
    for (final match in _inline.allMatches(text)) {
      if (match.start < at) continue;
      if (match.start > at) {
        runs.add(Run(text.substring(at, match.start), look));
      }
      List<Run> inner(int group, Look look) => inline(match[group]!, look).runs;
      if (match[1] != null) {
        runs.add(Run(match[1]!, look));
      } else if (match[2] != null) {
        runs.add(Run(match[2]!, look.set(Mark.code, true)));
      } else if (match[3] != null) {
        runs.addAll(inner(3, look.withLink(match[4])));
      } else if (match[5] != null) {
        runs.addAll(inner(5, look.set(Mark.bold, true).set(Mark.italic, true)));
      } else if (match[6] != null) {
        runs.addAll(inner(6, look.set(Mark.bold, true)));
      } else if (match[7] != null) {
        runs.addAll(inner(7, look.set(Mark.bold, true)));
      } else if (match[8] != null) {
        runs.addAll(inner(8, look.set(Mark.strike, true)));
      } else if (match[9] != null) {
        runs.addAll(inner(9, look.set(Mark.italic, true)));
      } else if (match[10] != null) {
        runs.addAll(inner(10, look.set(Mark.italic, true)));
      } else if (match[11] != null) {
        runs.addAll(inner(11, look.set(Mark.underline, true)));
      } else {
        runs.add(Run(match[0]!, look.withLink(look.link ?? match[0])));
      }
      at = match.end;
    }
    if (at < text.length) runs.add(Run(text.substring(at), look));
    return StyledText(runs);
  }

  static final _special = RegExp(r'([\\`*_\[\]])');

  static String writeText(StyledText text, {bool isCode = false}) {
    if (isCode) return text.text;
    final out = StringBuffer();
    for (final run in text.runs) {
      final ink = run.ink;
      if (ink.code) {
        out.write('`${run.text}`');
        continue;
      }
      // Marks may not have spaces inside.
      final start = run.text.length - run.text.trimLeft().length;
      final core = run.text.trim();
      if (core.isEmpty) {
        out.write(run.text);
        continue;
      }
      var words = ink.link == run.text
          ? core
          : core.replaceAllMapped(_special, (match) => '\\${match[1]}');
      if (ink.underline) words = '<u>$words</u>';
      if (ink.strike) words = '~~$words~~';
      if (ink.italic) words = '*$words*';
      if (ink.bold) words = '**$words**';
      if (ink.link case final link?
          when link != run.text && !link.startsWith('page:')) {
        words = '[$words]($link)';
      }
      out
        ..write(run.text.substring(0, start))
        ..write(words)
        ..write(run.text.substring(start + core.length));
    }
    return '$out';
  }

  /// [pageTitle] gives the names of pages that are linked to.
  static String write(
    PageContent page, {
    String Function(String id)? pageTitle,
  }) {
    final out = StringBuffer();
    final icon = page.icon.isEmpty ? '' : '${PageSymbol.asText(page.icon)} ';
    out.writeln('# $icon${page.title.isEmpty ? 'Untitled' : page.title}');
    if (page.table case final table?) {
      out
        ..writeln()
        ..write(writeTable(table));
      for (final entry in table.entries) {
        if (entry.blocks.isEmpty) continue;
        out
          ..writeln()
          ..writeln('## ${entry.name.isEmpty ? 'Untitled' : entry.name}')
          ..write(writeBlocks(entry.blocks, pageTitle: pageTitle));
      }
    }
    out.write(writeBlocks(page.blocks, pageTitle: pageTitle));
    return '$out';
  }

  static bool _isListItem(BlockType type) => type.goesOn;

  static String writeBlocks(
    List<Block> blocks, {
    String Function(String id)? pageTitle,
  }) {
    final out = StringBuffer();
    for (final (i, block) in blocks.indexed) {
      final text = writeText(block.text, isCode: block.type == BlockType.code);
      final isTight =
          i > 0 && _isListItem(block.type) && _isListItem(blocks[i - 1].type);
      if (!isTight) out.writeln();
      final indent = '    ' * block.depth;
      void line(String text) => out.writeln('$indent$text');
      switch (block.type) {
        case BlockType.text:
          line(text);
        case BlockType.heading1:
          line('# $text');
        case BlockType.heading2:
          line('## $text');
        case BlockType.heading3:
          line('### $text');
        case BlockType.todo:
          line('- [${block.isChecked ? 'x' : ' '}] $text');
        case BlockType.bullet || BlockType.toggle:
          line('- $text');
        case BlockType.number:
          line('${numberOf(blocks, i)}. $text');
        case BlockType.quote:
          line('> $text');
        case BlockType.callout:
          line(
            '> ${PageSymbol.asText(block.word('icon') ?? PageSymbol.idea.id)} $text',
          );
        case BlockType.code:
          line('```${block.word('language') ?? ''}');
          text.split('\n').forEach(line);
          line('```');
        case BlockType.divider:
          line('---');
        case BlockType.image:
          line('![${block.word('name') ?? 'Image'}]()');
        case BlockType.file:
          line('📎 ${block.word('name') ?? 'File'}');
        case BlockType.bookmark:
          final url = block.word('url') ?? '';
          line('[${block.word('title') ?? url}]($url)');
        case BlockType.table:
          final rows = block.rows;
          for (final (y, row) in rows.indexed) {
            final cells = row
                .map((cell) => writeText(cell).replaceAll('|', r'\|'))
                .join(' | ');
            line('| $cells |');
            if (y == 0) line('|${' --- |' * row.length}');
          }
        case BlockType.contents:
          break;
        case BlockType.page:
          final id = block.word('page') ?? '';
          line('📄 ${pageTitle?.call(id) ?? 'Page'}');
      }
    }
    return '$out';
  }

  static String writeTable(SmartTable table) {
    final out = StringBuffer();
    String cell(String text) =>
        text.replaceAll('|', r'\|').replaceAll('\n', ' ');
    out
      ..writeln(
        '| Name | ${table.fields.map((f) => cell(f.name)).join(' | ')} |',
      )
      ..writeln('|${' --- |' * (table.fields.length + 1)}');
    for (final entry in table.entries) {
      out.writeln(
        '| ${[cell(entry.name), for (final field in table.fields) cell(SmartTable.plainValue(field, entry))].join(' | ')} |',
      );
    }
    return '$out';
  }
}

/// Reads and writes tables for Excel and the like.
class Csv {
  const Csv._();

  static List<List<String>> read(String text) {
    final source = text.startsWith('\uFEFF') ? text.substring(1) : text;
    final firstLine = source.split('\n').first;
    // Excel in many countries separates with semicolons.
    final separator = [',', ';', '\t'].reduce(
      (a, b) => b.allMatches(firstLine).length > a.allMatches(firstLine).length
          ? b
          : a,
    );
    final rows = <List<String>>[];
    var row = <String>[];
    var cell = StringBuffer();
    var isQuoted = false;
    void endCell() {
      row.add('$cell');
      cell = StringBuffer();
    }

    void endRow() {
      endCell();
      if (row.any((cell) => cell.trim().isNotEmpty)) rows.add(row);
      row = [];
    }

    for (var i = 0; i < source.length; i++) {
      final sign = source[i];
      if (isQuoted) {
        if (sign != '"') {
          cell.write(sign);
        } else if (i + 1 < source.length && source[i + 1] == '"') {
          cell.write('"');
          i++;
        } else {
          isQuoted = false;
        }
      } else if (sign == '"' && cell.isEmpty) {
        isQuoted = true;
      } else if (sign == separator) {
        endCell();
      } else if (sign == '\n') {
        endRow();
      } else if (sign != '\r') {
        cell.write(sign);
      }
    }
    if (cell.isNotEmpty || row.isNotEmpty) endRow();
    return rows;
  }

  static String write(SmartTable table) {
    String cell(String text) => text.contains(RegExp(r'[",;\n\r]'))
        ? '"${text.replaceAll('"', '""')}"'
        : text;
    return [
      ['Name', for (final field in table.fields) field.name],
      for (final entry in table.entries)
        [
          entry.name,
          for (final field in table.fields) SmartTable.plainValue(field, entry),
        ],
    ].map((row) => row.map(cell).join(',')).join('\r\n');
  }

  /// A smart table with the columns of [text], whose types are guessed from what is in them.
  static SmartTable? toTable(String text) {
    final rows = read(text);
    if (rows.isEmpty) return null;
    final names = rows.removeAt(0);
    final now = DateTime.now().millisecondsSinceEpoch;
    var table = SmartTable(
      fields: [
        for (final (x, name) in names.indexed.skip(1))
          Field(
            name: name.trim().isEmpty ? 'Column ${x + 1}' : name.trim(),
            type: _typeOf([
              for (final row in rows)
                if (x < row.length && row[x].trim().isNotEmpty) row[x].trim(),
            ]),
          ),
      ],
      layouts: [TableLayout(name: ViewType.table.label)],
    );
    final fields = [...table.fields];
    final entries = [
      for (final (i, row) in rows.indexed)
        () {
          var entry = Entry(name: row.first.trim(), created: now + i);
          for (var x = 1; x < row.length && x < names.length; x++) {
            final (field, value) = SmartTable.readValue(fields[x - 1], row[x]);
            fields[x - 1] = field;
            entry = entry.withValue(field.id, value);
          }
          return entry;
        }(),
    ];
    return table = table.copyWith(fields: fields, entries: entries);
  }

  static FieldType _typeOf(List<String> values) {
    if (values.isEmpty) return FieldType.text;
    if (values.every((v) => RegExp(r'^-?[\d,]*\.?\d+$').hasMatch(v))) {
      // Long numbers are phone numbers and the like.
      return values.any(
            (v) =>
                v.length > 12 ||
                v.startsWith('0') && v.length > 1 && !v.contains('.'),
          )
          ? FieldType.text
          : FieldType.number;
    }
    if (values.every((v) => SmartTable.readDate(v) != null)) {
      return FieldType.date;
    }
    const answers = {'yes', 'no', 'true', 'false'};
    if (values.every((v) => answers.contains(v.toLowerCase()))) {
      return FieldType.checkbox;
    }
    if (values.every((v) => v.startsWith(RegExp('https?://')))) {
      return FieldType.url;
    }
    final kinds = {for (final value in values) value.toLowerCase()};
    if (values.length >= 4 &&
        kinds.length <= 8 &&
        kinds.length * 2 <= values.length &&
        values.every((v) => v.length <= 30)) {
      return FieldType.select;
    }
    return FieldType.text;
  }
}
