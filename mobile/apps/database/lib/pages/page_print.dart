import 'dart:ui' as ui;

import 'package:database/pages/model/block.dart';
import 'package:database/pages/model/page_content.dart';
import 'package:database/pages/model/smart_table.dart';
import 'package:database/pages/model/styled_text.dart';
import 'package:database/pages/ui/page_symbol.dart';
import 'package:material_ui/material_ui.dart';

/// Lays a page out for paper, as a list of things that TextPdf.kt writes to a PDF.
///
/// Emoji and symbols go with it as small pictures, whose names are in [icons]. As letters, a single
/// emoji would put all of the phone's emoji, about 7 MB, into the PDF.
class PagePrint {
  PagePrint({
    required this.pageTitle,
    required this.picture,
    this.isSmall = false,
  });

  final String Function(String id) pageTitle;

  /// The file with a stored picture, if there is one.
  final String? Function(int file) picture;
  final bool isSmall;

  final Set<String> icons = {};

  static const _ink = 0xFF1D1D1F;
  static const _grey = 0xFF77777C;

  double get _size => isSmall ? 10 : 11.5;

  List<Map<String, Object?>> page(PageContent page) => [
    ..._head(page.icon, page.title),
    if (page.table case final table?) ...[
      _table(table),
      for (final entry in table.entries)
        if (entry.blocks.isNotEmpty) ...[
          _heading([..._icon(entry.icon), ..._words(_nameOf(entry))], 15),
          ...blocks(entry.blocks),
        ],
    ],
    ...blocks(page.blocks),
  ];

  /// One entry of a table, with its values.
  List<Map<String, Object?>> entry(SmartTable table, Entry entry) {
    final values = [
      for (final field in table.fields)
        if (SmartTable.plainValue(field, entry).isNotEmpty)
          [
            [
              for (final run in _words(field.name)) {...run, 'color': _grey},
            ],
            _value(field, entry),
          ],
    ];
    return [
      ..._head(entry.icon, _nameOf(entry)),
      if (values.isNotEmpty) {'kind': 'table', 'rows': values, 'size': 10.8},
      ...blocks(entry.blocks),
    ];
  }

  /// Text without any styles, one paragraph for each line.
  static List<Map<String, Object?>> plain(
    PagePrint print,
    String title,
    String text,
    double size,
  ) => [
    if (title.isNotEmpty)
      {
        'kind': 'text',
        'runs': print._words(title),
        'size': size * 1.7,
        'weight': 700,
        'line': 1.22,
        'after': size * .9,
        'keeps': true,
      },
    for (final line in text.split('\n'))
      line.trim().isEmpty
          ? {'kind': 'space', 'size': size * 1.5}
          : {
              'kind': 'text',
              'runs': print._words(line),
              'size': size,
              'line': 1.5,
            },
  ];

  static String _nameOf(Entry entry) =>
      entry.name.isEmpty ? 'Untitled' : entry.name;

  List<Map<String, Object?>> _head(String icon, String title) => [
    if (icon.isNotEmpty)
      {
        'kind': 'text',
        'runs': _icon(icon),
        'size': 34,
        'line': 1.3,
        'after': 4,
        'keeps': true,
      },
    {
      'kind': 'text',
      'runs': _words(title.isEmpty ? 'Untitled' : title),
      'size': isSmall ? 22 : 25,
      'weight': 700,
      'line': 1.2,
      'after': 12,
      'keeps': true,
    },
  ];

  List<Map<String, Object?>> _icon(String icon) {
    if (icon.isEmpty) return const [];
    icons.add(icon);
    return [
      {'icon': icon},
    ];
  }

  Map<String, Object?> _heading(
    List<Map<String, Object?>> runs,
    double size, {
    Map<String, Object?> more = const {},
  }) => {
    'kind': 'text',
    'runs': runs,
    'size': isSmall ? size * .9 : size,
    'weight': 700,
    'line': 1.28,
    'before': size * .8,
    'after': 3,
    'keeps': true,
    ...more,
  };

  static final _emoji = RegExp(
    r'\p{Regional_Indicator}{2}|[0-9#*]\uFE0F\u20E3|'
    r'(?:\p{Emoji_Presentation}|\p{Extended_Pictographic}\uFE0F)\p{Emoji_Modifier}?'
    r'(?:\u200D\p{Extended_Pictographic}\uFE0F?\p{Emoji_Modifier}?)*',
    unicode: true,
  );

  List<Map<String, Object?>> _words(
    String text, [
    Map<String, Object?> look = const {},
  ]) {
    final runs = <Map<String, Object?>>[];
    void add(String part) {
      if (part.isNotEmpty) runs.add({'text': part, ...look});
    }

    var from = 0;
    for (final match in _emoji.allMatches(text)) {
      add(text.substring(from, match.start));
      runs.addAll(_icon(match[0]!));
      from = match.end;
    }
    add(text.substring(from));
    return runs;
  }

  List<Map<String, Object?>> _styled(StyledText text) => [
    for (final run in text.runs)
      ..._words(run.text, () {
        final ink = run.ink;
        final link = switch (ink.link) {
          final link? when !link.startsWith('page:') => link,
          _ => null,
        };
        final color = PageColor.of(ink.color);
        final ground = PageColor.of(ink.ground);
        return <String, Object?>{
          if (ink.bold) 'bold': true,
          if (ink.italic) 'italic': true,
          if (ink.underline || link != null) 'underline': true,
          if (ink.strike) 'strike': true,
          if (ink.code) 'code': true,
          'link': ?link,
          if (color != null)
            'color': color.ink
          else if (ink.code)
            'color': 0xFFC7254E
          else if (link != null)
            'color': 0xFF0A66D6,
          if (ground != null)
            'ground': ground.ground
          else if (ink.code)
            'ground': 0xFFF1F1F4,
        };
      }()),
  ];

  List<Map<String, Object?>> blocks(List<Block> blocks) => [
    for (final (i, block) in blocks.indexed) ..._block(blocks, i, block),
  ];

  List<Map<String, Object?>> _block(List<Block> blocks, int i, Block block) {
    final color = PageColor.of(block.color);
    final ground = PageColor.of(block.ground);
    final place = <String, Object?>{
      if (block.depth > 0) 'indent': block.depth * 20,
      'ground': ?ground?.ground,
      'color': ?color?.ink,
    };
    final text = _styled(block.text);
    Map<String, Object?> lines(Map<String, Object?> more) => {
      'kind': 'text',
      'runs': text,
      'size': _size,
      'line': 1.5,
      'before': 2,
      'after': 2,
      ...place,
      ...more,
    };
    Map<String, Object?> item(String sign) =>
        lines({'sign': sign, 'before': 1, 'after': 1});
    Map<String, Object?> card(String icon, List<Map<String, Object?>> runs) {
      icons.add(icon);
      return lines({
        'runs': runs,
        'box': 'card',
        'icon': icon,
        'before': 5,
        'after': 5,
      });
    }

    return [
      switch (block.type) {
        BlockType.text => lines(const {}),
        BlockType.heading1 => _heading(text, 18, more: place),
        BlockType.heading2 => _heading(text, 15, more: place),
        BlockType.heading3 => _heading(text, 12.5, more: place),
        BlockType.todo when block.isChecked => lines({
          'runs': [
            for (final run in text) {'color': _grey, ...run, 'strike': true},
          ],
          'sign': 'ticked',
          'before': 1,
          'after': 1,
        }),
        BlockType.todo => item('box'),
        BlockType.bullet => item('bullet'),
        BlockType.number => item('${numberOf(blocks, i)}.'),
        BlockType.toggle => item('toggle'),
        BlockType.quote => lines({'box': 'quote', 'before': 6, 'after': 6}),
        BlockType.callout => () {
          final icon = PageSymbol.ofNote(block.word('icon'));
          icons.add(icon);
          return lines({
            'box': 'callout',
            'icon': icon,
            'signSize': _size * 1.45,
            'before': 5,
            'after': 5,
          });
        }(),
        BlockType.code => lines({
          'runs': _words(block.text.text),
          'box': 'code',
          'font': 'mono',
          'size': _size * .84,
          'before': 5,
          'after': 5,
        }),
        BlockType.divider => {'kind': 'rule'},
        BlockType.image => switch (picture(block.count('file') ?? -1)) {
          final path? => {'kind': 'image', 'path': path, ...place},
          null => card(
            PrintIcon.picture,
            _words(block.word('name') ?? 'Image'),
          ),
        },
        BlockType.file => card(
          PrintIcon.clip,
          _words(block.word('name') ?? 'File'),
        ),
        BlockType.bookmark => () {
          final url = block.word('url') ?? '';
          final title = block.word('title') ?? '';
          return lines({
            'runs': [
              ..._words(title.isEmpty ? url : title, {
                'link': url,
                'bold': true,
                'color': _ink,
              }),
              if (title.isNotEmpty) ...[
                {'text': '\n'},
                {'text': url, 'link': url, 'color': _grey},
              ],
            ],
            'box': 'card',
            'before': 5,
            'after': 5,
          });
        }(),
        BlockType.table => {
          'kind': 'table',
          'rows': [
            for (final row in block.rows)
              [for (final cell in row) _styled(cell)],
          ],
          'header': block.data['header'] == true,
          'size': _size * .94,
        },
        BlockType.contents => {'kind': 'space', 'size': 0},
        BlockType.page => card(
          PrintIcon.sheet,
          _words(pageTitle(block.word('page') ?? '')),
        ),
      },
      if (block.type == BlockType.contents)
        for (final other in blocks)
          if (other.type.isHeading)
            {
              'kind': 'text',
              'runs': _words(other.text.text),
              'size': _size,
              'line': 1.6,
              'color': _grey,
              'indent': block.depth * 20 + (other.type.headingLevel - 1) * 14,
            },
    ];
  }

  List<Map<String, Object?>> _value(Field field, Entry entry) =>
      field.type.hasOptions
      ? [
          for (final (i, option) in SmartTable.optionsOf(
            field,
            entry,
          ).indexed) ...[
            if (i > 0) {'text': ' '},
            {
              'text': option.name,
              'chip': (PageColor.of(option.color) ?? PageColor.grey).ground,
            },
          ],
        ]
      : _words(SmartTable.plainValue(field, entry));

  Map<String, Object?> _table(SmartTable table) => {
    'kind': 'table',
    'header': true,
    'size': 10.8,
    'rows': [
      [_words('Name'), for (final field in table.fields) _words(field.name)],
      for (final entry in table.entries)
        [
          [
            if (entry.icon.isNotEmpty) ...[
              ..._icon(entry.icon),
              {'text': ' '},
            ],
            ..._words(_nameOf(entry)),
          ],
          for (final field in table.fields) _value(field, entry),
        ],
    ],
  };
}

/// Makes the small pictures that a [PagePrint] asks for.
class PrintIcon {
  const PrintIcon._();

  static const sheet = 'print:sheet';
  static const clip = 'print:clip';
  static const picture = 'print:picture';

  static const _side = 160.0;

  static Future<Map<String, List<int>>> drawAll(Set<String> icons) async => {
    for (final icon in icons) icon: await _draw(icon),
  };

  /// [icon] as a PNG.
  static Future<List<int>> _draw(String icon) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    if (PageSymbol.of(icon) case final symbol?) {
      SymbolTilePainter(symbol).paint(canvas, const Size.square(_side));
    } else if (icon.startsWith('print:')) {
      _outline(canvas, icon);
    } else {
      final painter = TextPainter(
        text: TextSpan(
          text: icon,
          style: const TextStyle(fontSize: 120, color: Color(0xFF1D1D1F)),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final scale = _side / painter.size.longestSide;
      canvas
        ..scale(scale)
        ..translate(
          (painter.size.longestSide - painter.width) / 2,
          (painter.size.longestSide - painter.height) / 2,
        );
      painter
        ..paint(canvas, Offset.zero)
        ..dispose();
    }
    final picture = recorder.endRecording();
    final image = await picture.toImage(_side.toInt(), _side.toInt());
    picture.dispose();
    try {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      return bytes!.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }

  /// In lines, on a square of 16 by 16.
  static void _outline(Canvas canvas, String icon) {
    canvas.scale(_side / 16);
    final path = Path();
    void line(List<double> points) {
      path.moveTo(points[0], points[1]);
      for (var i = 2; i < points.length; i += 2) {
        path.lineTo(points[i], points[i + 1]);
      }
    }

    switch (icon) {
      case sheet:
        line([9.2, 1.8, 4, 1.8, 4, 14.2, 12.5, 14.2, 12.5, 5, 9.2, 1.8]);
        line([9.2, 1.8, 9.2, 5, 12.5, 5]);
        line([6, 8.2, 10.4, 8.2]);
        line([6, 10.8, 10.4, 10.8]);
      case picture:
        path
          ..addRRect(RRect.fromLTRBR(2, 3, 14, 13, const Radius.circular(1.8)))
          ..addOval(
            Rect.fromCircle(center: const Offset(10.6, 6.2), radius: 1.1),
          );
        line([2.4, 11.2, 5.6, 7.7, 9, 11.2, 11, 9.2, 13.6, 11.8]);
      default:
        path
          ..moveTo(12.6, 7.4)
          ..lineTo(8, 12)
          ..arcToPoint(
            const Offset(3.9, 7.9),
            radius: const Radius.circular(2.9),
          )
          ..lineTo(8.9, 2.9)
          ..arcToPoint(
            const Offset(11.6, 5.6),
            radius: const Radius.circular(1.9),
          )
          ..lineTo(6.7, 10.5)
          ..arcToPoint(
            const Offset(5.4, 9.2),
            radius: const Radius.circular(.92),
          )
          ..lineTo(9.8, 4.8);
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0xFF6E6E73),
    );
  }
}
