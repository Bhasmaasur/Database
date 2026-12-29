import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:database/pages/model/block.dart';
import 'package:database/pages/model/markdown.dart';
import 'package:database/pages/model/page_content.dart';
import 'package:database/pages/model/smart_table.dart';
import 'package:database/pages/model/styled_text.dart';
import 'package:database/pages/page_print.dart';
import 'package:database/pages/templates.dart';
import 'package:database/pages/ui/page_symbol.dart';

const _bold = Look(bold: true);

void main() {
  group('styled text', () {
    final text = StyledText(const [
      Run('Hello '),
      Run('big', _bold),
      Run(' world'),
    ]);

    test('joins what looks the same', () {
      expect(StyledText(const [Run('a'), Run(''), Run('b')]).runs, const [
        Run('ab'),
      ]);
      expect(StyledText(const [Run('')]), StyledText.empty);
    });

    test('slices and puts together', () {
      expect(text.slice(4, 8).runs, const [Run('o '), Run('bi', _bold)]);
      expect(text.slice(0, 7) + text.slice(7), text);
      expect(
        text.replace(6, 9, StyledText.plain('small')).text,
        'Hello small world',
      );
    });

    test('goes on in the style that is typed in', () {
      expect(text.edited('Hello bigg world').runs[1], const Run('bigg', _bold));
      expect(text.edited('Hello bi world').runs[1], const Run('bi', _bold));
      expect(text.edited('Hello big world!').runs.last, const Run(' world!'));
      // A letter in front of the bold ones is not bold.
      expect(text.edited('Hello xbig world').runs[0], const Run('Hello x'));
    });

    test('the caret says which of the same letters is new', () {
      final double = StyledText(const [Run('a', _bold), Run('a')]);
      expect(double.edited('aaa', caret: 1).runs, const [
        Run('a'),
        Run('a', _bold),
        Run('a'),
      ]);
      expect(double.edited('aaa', caret: 2).runs, const [
        Run('aa', _bold),
        Run('a'),
      ]);
      expect(double.edited('aaa', caret: 3).runs, const [
        Run('a', _bold),
        Run('aa'),
      ]);
    });

    test('links end where they end', () {
      final link = StyledText(const [Run('site', Look(link: 'https://a.b'))]);
      expect(link.edited('site x').runs.last, const Run(' x'));
      expect(link.edited('siite').runs, const [
        Run('siite', Look(link: 'https://a.b')),
      ]);
    });

    test('is saved and read', () {
      final rich = StyledText(const [
        Run('a'),
        Run(
          'b',
          Look(
            bold: true,
            italic: true,
            underline: true,
            strike: true,
            code: true,
          ),
        ),
        Run('c', Look(color: 'red', ground: 'blue', link: 'page:x')),
      ]);
      expect(StyledText.fromJson(jsonDecode(jsonEncode(rich.toJson()))), rich);
      expect(StyledText.fromJson(null), StyledText.empty);
      expect(
        StyledText.fromJson(const [
          1,
          ['x'],
          'ok',
        ]).text,
        'ok',
      );
    });

    test('says whether all is bold', () {
      expect(text.isAll(6, 9, Mark.bold), isTrue);
      expect(text.isAll(5, 9, Mark.bold), isFalse);
      expect(text.isAll(3, 3, Mark.bold), isFalse);
    });
  });

  group('Markdown', () {
    const source = '''
# Trip to Goa

Some *nice* and **bold** words with `code`, ~~old~~ and [a link](https://example.com).

- First
    - Inside
        - Deeper
- Second

1. One
2. Two

- [ ] Pack
- [x] Book

> Quoted text

```dart
void main() {}

print(1);
```

---

| Day | Place |
| --- | --- |
| 1 | **Panaji** |
| 2 | Anjuna |
''';

    test('is read', () {
      final blocks = Markdown.read(source);
      expect(blocks.map((b) => (b.type, b.depth)).toList(), [
        (BlockType.heading1, 0),
        (BlockType.text, 0),
        (BlockType.bullet, 0),
        (BlockType.bullet, 1),
        (BlockType.bullet, 2),
        (BlockType.bullet, 0),
        (BlockType.number, 0),
        (BlockType.number, 0),
        (BlockType.todo, 0),
        (BlockType.todo, 0),
        (BlockType.quote, 0),
        (BlockType.code, 0),
        (BlockType.divider, 0),
        (BlockType.table, 0),
      ]);
      expect(blocks[1].text.runs, const [
        Run('Some '),
        Run('nice', Look(italic: true)),
        Run(' and '),
        Run('bold', _bold),
        Run(' words with '),
        Run('code', Look(code: true)),
        Run(', '),
        Run('old', Look(strike: true)),
        Run(' and '),
        Run('a link', Look(link: 'https://example.com')),
        Run('.'),
      ]);
      expect(blocks[9].isChecked, isTrue);
      expect(blocks[11].text.text, 'void main() {}\n\nprint(1);');
      expect(blocks[11].word('language'), 'dart');
      expect(blocks.last.rows[1][1].runs, const [Run('Panaji', _bold)]);
    });

    test('is the same after writing and reading it', () {
      final blocks = Markdown.read(source);
      final again = Markdown.read(Markdown.writeBlocks(blocks));
      expect(
        again.map((b) => (b.type, b.depth, b.text, b.isChecked)).toList(),
        blocks.map((b) => (b.type, b.depth, b.text, b.isChecked)).toList(),
      );
      expect(again.last.rows, blocks.last.rows);
    });

    test('leaves signs that mean nothing alone', () {
      for (final text in [
        '2 * 3 * 4',
        'snake_case_name',
        'a_b',
        '5 - 3',
        '#tag',
        'x**2',
        '* ',
      ]) {
        expect(Markdown.inline(text).runs, [Run(text)], reason: text);
      }
      final signs = StyledText.plain('a*b*c [x] `y` _z_');
      expect(Markdown.inline(Markdown.writeText(signs)), signs);
    });

    test('addresses become links', () {
      expect(Markdown.inline('see https://a.org/x?y=1.').runs, const [
        Run('see '),
        Run('https://a.org/x?y=1', Look(link: 'https://a.org/x?y=1')),
        Run('.'),
      ]);
    });
  });

  group('smart table', () {
    final status = Field.status(id: 'st');
    final price = Field(
      id: 'pr',
      name: 'Price',
      type: FieldType.number,
      numbers: NumberLook.rupee,
    );
    final date = Field(id: 'da', name: 'Date', type: FieldType.date);
    final done = Field(id: 'ok', name: 'Paid', type: FieldType.checkbox);
    Entry entry(String name, Map<String, Object?> values, [int created = 0]) =>
        Entry(id: name, name: name, values: values, created: created);
    final table = SmartTable(
      fields: [status, price, date, done],
      layouts: [TableLayout(id: 'v', name: 'All')],
      entries: [
        entry('Rent', {
          'st': status.options[2].id,
          'pr': 15000,
          'da': {'start': '2026-12-01'},
          'ok': true,
        }),
        entry('Food', {
          'st': status.options[1].id,
          'pr': 420.5,
          'da': {'start': '2026-12-20', 'end': '2026-12-28'},
        }),
        entry('Train', {
          'pr': 99,
          'da': {'start': '2027-01-04T09:30'},
        }),
        entry('Nothing', {}),
      ],
    );
    final now = DateTime(2026, 12, 26);
    List<String> names(TableLayout layout, {String search = ''}) => table
        .shown(layout, now: now, search: search)
        .map((e) => e.name)
        .toList();
    TableLayout layout({
      List<Filter> filters = const [],
      List<Sorting> sortings = const [],
    }) => TableLayout(name: 'x', filters: filters, sortings: sortings);

    test('sorts, with empty ones last', () {
      expect(names(layout(sortings: const [Sorting('pr')])), [
        'Train',
        'Food',
        'Rent',
        'Nothing',
      ]);
      expect(
        names(layout(sortings: const [Sorting('pr', isDescending: true)])),
        ['Rent', 'Food', 'Train', 'Nothing'],
      );
      expect(names(layout(sortings: const [Sorting('st')])), [
        'Food',
        'Rent',
        'Train',
        'Nothing',
      ]);
      expect(
        names(layout(sortings: const [Sorting('da', isDescending: true)])),
        ['Train', 'Food', 'Rent', 'Nothing'],
      );
      expect(names(layout(sortings: const [Sorting(nameField)])), [
        'Food',
        'Nothing',
        'Rent',
        'Train',
      ]);
      expect(
        names(
          layout(
            sortings: const [
              Sorting('ok', isDescending: true),
              Sorting(nameField),
            ],
          ),
        ),
        ['Rent', 'Food', 'Nothing', 'Train'],
      );
    });

    test('filters', () {
      expect(
        names(layout(filters: const [Filter('pr', FilterTest.above, 100)])),
        ['Rent', 'Food'],
      );
      expect(
        names(
          layout(
            filters: [Filter('st', FilterTest.equals, status.options[2].id)],
          ),
        ),
        ['Rent'],
      );
      expect(
        names(
          layout(
            filters: [Filter('st', FilterTest.equalsNot, status.options[2].id)],
          ),
        ),
        ['Food', 'Train', 'Nothing'],
      );
      expect(names(layout(filters: const [Filter('da', FilterTest.today)])), [
        'Food',
      ]);
      expect(
        names(layout(filters: const [Filter('da', FilterTest.thisWeek)])),
        ['Food'],
      );
      expect(
        names(layout(filters: const [Filter('da', FilterTest.thisMonth)])),
        ['Rent', 'Food'],
      );
      expect(
        names(
          layout(filters: const [Filter('da', FilterTest.after, '2026-12-28')]),
        ),
        ['Train'],
      );
      expect(
        names(
          layout(
            filters: const [Filter('da', FilterTest.equals, '2026-12-24')],
          ),
        ),
        ['Food'],
      );
      expect(
        names(layout(filters: const [Filter('ok', FilterTest.unchecked)])),
        ['Food', 'Train', 'Nothing'],
      );
      expect(names(layout(filters: const [Filter('pr', FilterTest.empty)])), [
        'Nothing',
      ]);
      expect(
        names(
          layout(filters: const [Filter(nameField, FilterTest.contains, 'oo')]),
        ),
        ['Food'],
      );
      // One without a value does nothing yet.
      expect(
        names(layout(filters: const [Filter('pr', FilterTest.above)])).length,
        4,
      );
      expect(names(layout(), search: 'progress'), ['Food']);
    });

    test('sums', () {
      String sum(Sum sum, Field? field) =>
          SmartTable.summary(sum, field, table.entries);
      expect(sum(Sum.sum, price), '₹15,519.5');
      expect(sum(Sum.average, price), '₹5,173.17');
      expect(sum(Sum.lowest, price), '₹99');
      expect(sum(Sum.count, null), '4');
      expect(sum(Sum.percentChecked, done), '25 %');
      expect(sum(Sum.earliest, date), DateValue(DateTime(2026, 12)).show());
      expect(sum(Sum.empty, status), '2');
    });

    test('shows numbers', () {
      expect(NumberLook.rupee.show(1234567), '₹12,34,567');
      expect(NumberLook.plain.show(3.0), '3');
      expect(NumberLook.plain.show(0.25), '0.25');
      expect(NumberLook.dollar.show(1234.5), r'$1,234.5');
    });

    test('keeps values when the type of a field changes', () {
      final text = table.withField(price.copyWith(type: FieldType.text));
      expect(text.entry('Rent')!.values['pr'], '₹15,000');
      final back = text.withField(price);
      expect(back.entry('Rent')!.values['pr'], 15000);
      final select = table.withField(date.copyWith(type: FieldType.select));
      expect(
        SmartTable.plainValue(select.field('da'), select.entry('Train')!),
        contains('4 Jan'),
      );
      final tags = table.withField(status.copyWith(type: FieldType.tags));
      expect(tags.entry('Rent')!.values['st'], [status.options[2].id]);
    });

    test('forgets a field everywhere', () {
      final after = table
          .withLayout(
            TableLayout(
              id: 'v',
              name: 'All',
              groupBy: 'st',
              filters: const [Filter('st', FilterTest.filled)],
              sums: const {'st': Sum.count},
            ),
          )
          .withoutField('st');
      expect(after.fields.length, 3);
      expect(after.layouts.single.groupBy, isNull);
      expect(after.layouts.single.filters, isEmpty);
      expect(after.layouts.single.sums, isEmpty);
      expect(after.entry('Rent')!.values.containsKey('st'), isFalse);
    });

    test('a new entry fits the filters of its view', () {
      final view = layout(
        filters: [
          Filter('st', FilterTest.equals, status.options[1].id),
          const Filter('ok', FilterTest.checked),
        ],
      );
      final values = table.valuesFor(view);
      final after = table.withEntry(
        Entry(name: 'New', values: values, created: 1),
      );
      expect(after.shown(view).map((e) => e.name), contains('New'));
    });

    test('is saved and read', () {
      final view = TableLayout(
        id: 'v',
        name: 'All',
        type: ViewType.board,
        groupBy: 'st',
        dateBy: 'da',
        hidden: const {'ok'},
        sortings: const [Sorting('pr', isDescending: true)],
        filters: const [Filter('pr', FilterTest.above, 5)],
        sums: const {'pr': Sum.sum},
        widths: const {'pr': 120},
      );
      final page = PageContent(
        title: 'Money',
        icon: '💰',
        cover: 'dawn',
        font: PageFont.serif,
        isSmall: true,
        isLocked: true,
        blocks: Markdown.read(
          '# Hi\n- [x] done\n\n| a | b |\n|---|---|\n| 1 | 2 |',
        ),
        table: table.withLayout(view),
      );
      final again = PageContent.decode(page.encode());
      expect(jsonEncode(again.toJson()), jsonEncode(page.toJson()));
      expect(again.table!.layouts.single.sums, {'pr': Sum.sum});
      expect(again.words(), contains('Rent'));
    });

    test('reads CSV and guesses the types', () {
      final table = Csv.toTable(
        '\uFEFFName;Amount;When;Kind;Phone\r\n'
        '"Tea, green";12.5;2026-01-02;Food;0987654321\r\n'
        'Bus;3;2026-01-03;Travel;0987654322\r\n'
        '"The ""big"" one";1,200;2026-01-04;Food;0987654323\r\n'
        'Rice;40;2026-01-05;Food;0987654324\r\n',
      )!;
      expect(table.fields.map((f) => f.type), [
        FieldType.number,
        FieldType.date,
        FieldType.select,
        FieldType.text,
      ]);
      expect(table.entries[0].name, 'Tea, green');
      expect(table.entries[2].name, 'The "big" one');
      expect(table.entries[2].values[table.fields[0].id], 1200);
      expect(table.fields[2].options.map((o) => o.name), ['Food', 'Travel']);
      final again = Csv.read(Csv.write(table));
      expect(again[1].first, 'Tea, green');
      expect(again[3].first, 'The "big" one');
      expect(again.length, 5);
    });
  });

  test('for paper, everything of a page is there', () {
    final print = PagePrint(
      pageTitle: (_) => 'Other page',
      picture: (id) => id == 1 ? '/one.jpg' : null,
    );
    final items = print.page(
      PageContent(
        icon: PageSymbol.board.id,
        title: 'Plan 🎉',
        blocks: [
          Block(
            type: BlockType.todo,
            text: StyledText.plain('Done'),
            isChecked: true,
          ),
          for (final type in BlockType.values)
            Block(
              type: type,
              text: StyledText(const [
                Run('one ', Look(bold: true)),
                Run('two 👩🏽‍🚀 ☎', Look(link: 'https://x.y')),
              ]),
              data: const {'page': 'p', 'name': 'Name', 'file': 1},
            ),
          Block(type: BlockType.image, data: const {'file': 2, 'name': 'Lost'}),
        ],
        table: SmartTable.fresh(),
      ),
    );
    final kinds = items.map((item) => item['kind']).toSet();
    expect(kinds, {'text', 'table', 'rule', 'image', 'space'});
    final words = [
      for (final item in items)
        for (final run in (item['runs'] as List? ?? const []).cast<Map>())
          run['text'] ?? '',
    ].join();
    expect(words, contains('Plan '));
    expect(words, contains('Other page'));
    expect(words, contains('Lost'));
    // Emoji are pictures. As letters, all of the phone's emoji would come along.
    expect(words, isNot(contains('🎉')));
    expect(words, contains('☎'));
    expect(
      print.icons,
      containsAll(['🎉', '👩🏽‍🚀', PageSymbol.board.id, PageSymbol.idea.id]),
    );
    final linked = items
        .expand((item) => (item['runs'] as List? ?? const []).cast<Map>())
        .where((run) => run['link'] == 'https://x.y');
    expect(linked, isNotEmpty);
    // It can all be sent to Kotlin.
    const StandardMessageCodec().encodeMessage(items);
  });

  test('symbols are emoji for other apps', () {
    final page = PageContent(icon: PageSymbol.travel.id, title: 'Goa');
    expect(Markdown.write(page), startsWith('# ✈️ Goa'));
    for (final template in pageTemplates) {
      expect(PageSymbol.of(template.make().icon), isNotNull);
    }
    expect(PageSymbol.of('🎉'), isNull);

    // Pages from the templates of 1.4.0 get the new symbol, but nobody loses an own choice.
    PageContent read(String icon, String title) =>
        PageContent.fromJson({'icon': icon, 'title': title});
    expect(read('📋', 'Tasks').icon, PageSymbol.board.id);
    expect(read('📋', 'Mine').icon, '📋');
    expect(read('🎉', 'Tasks').icon, '🎉');
  });
}
