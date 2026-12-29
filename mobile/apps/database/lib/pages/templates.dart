import 'package:database/pages/model/block.dart';
import 'package:database/pages/model/markdown.dart';
import 'package:database/pages/model/page_content.dart';
import 'package:database/pages/model/smart_table.dart';
import 'package:database/pages/model/styled_text.dart';
import 'package:database/pages/ui/page_symbol.dart';

/// Pages to start with.
class PageTemplate {
  const PageTemplate(this.name, this.symbol, this.about, this._make);

  final String name;
  final PageSymbol symbol;
  final String about;
  final PageContent Function() _make;

  bool get isTable => make().table != null;

  String get icon => symbol.id;

  PageContent make() => _make().copyWith(title: name, icon: icon);
}

String _today() {
  final now = DateTime.now();
  return '${now.day} ${months[now.month - 1]} ${now.year}';
}

Block _callout(PageSymbol symbol, String text, [String? ground]) => Block(
  type: BlockType.callout,
  text: StyledText.plain(text),
  data: {'icon': symbol.id},
  ground: ground,
);

PageContent _text(
  String cover,
  String markdown, {
  List<Block> above = const [],
}) => PageContent(cover: cover, blocks: [...above, ..._roomy(markdown)]);

/// With an empty line below headings that have nothing below them yet.
List<Block> _roomy(String markdown) {
  final blocks = Markdown.read(markdown);
  return [
    for (final (i, block) in blocks.indexed) ...[
      block,
      if (block.type.isHeading &&
          (i + 1 == blocks.length || blocks[i + 1].type.isHeading))
        Block(),
    ],
  ];
}

Field _select(String name, List<(String, String)> options) => Field(
  name: name,
  type: FieldType.select,
  options: [
    for (final (name, color) in options) Option(name: name, color: color),
  ],
);

PageContent _table(
  List<Field> fields,
  List<TableLayout> layouts, {
  List<(String, String, Map<int, Object?>)> entries = const [],
}) {
  final now = DateTime.now().millisecondsSinceEpoch;
  return PageContent(
    table: SmartTable(
      fields: fields,
      layouts: layouts,
      entries: [
        for (final (i, (icon, name, values)) in entries.indexed)
          Entry(
            name: name,
            icon: icon,
            created: now + i,
            values: {
              for (final MapEntry(:key, :value) in values.entries)
                fields[key].id: value is int && fields[key].type.hasOptions
                    ? fields[key].options[value].id
                    : value,
            },
          ),
      ],
    ),
  );
}

Map<String, Object> _day(int fromToday) {
  final now = DateTime.now();
  return DateValue(DateTime(now.year, now.month, now.day + fromToday)).toJson();
}

final pageTemplates = <PageTemplate>[
  PageTemplate(
    'To-do list',
    PageSymbol.todo,
    'Today, this week and later',
    () => _text('meadow', '''
## Today
- [ ] 
- [ ] 

## This week
- [ ] 

## Later
- [ ] 
'''),
  ),
  PageTemplate(
    'Journal',
    PageSymbol.journal,
    'A few questions for every day',
    () => _text(
      'dawn',
      '''
## How was today?


## Three good things
1. 
2. 
3. 

## For tomorrow
- [ ] 
''',
      above: [_callout(PageSymbol.calendar, _today(), 'yellow')],
    ),
  ),
  PageTemplate(
    'Meeting notes',
    PageSymbol.meeting,
    'Who, what, and what comes next',
    () => _text('mist', '''
**Date:** ${_today()}

**With:** 

## Topics
- 

## Decided
- 

## Next steps
- [ ] 
'''),
  ),
  PageTemplate(
    'Class notes',
    PageSymbol.lesson,
    'Topics, summary and questions',
    () => _text(
      'sea',
      '''
## Topic


## Important words
- 

## Summary


## Questions
- [ ] 
''',
      above: [_callout(PageSymbol.idea, 'The main idea in one sentence')],
    ),
  ),
  PageTemplate(
    'Travel plan',
    PageSymbol.travel,
    'Days, bookings and packing',
    () => _text('sand', '''
| When | Where | Booking |
| --- | --- | --- |
|  |  |  |
|  |  |  |

## Day 1
- 

## Day 2
- 

## Packing
- [ ] Passport and tickets
- [ ] Charger
- [ ] Medicine
- [ ] Clothes
'''),
  ),
  PageTemplate(
    'Recipe',
    PageSymbol.recipe,
    'Ingredients and steps',
    () => _text(
      'berry',
      '''
## Ingredients
- [ ] 
- [ ] 

## Steps
1. 
2. 
''',
      above: [_callout(PageSymbol.clock, 'Time:     Serves: ')],
    ),
  ),
  PageTemplate(
    'Tasks',
    PageSymbol.board,
    'A board, a table and a calendar',
    () {
      final status = Field.status();
      final date = Field(name: 'Due', type: FieldType.date);
      final priority = _select('Priority', const [
        ('High', 'red'),
        ('Medium', 'yellow'),
        ('Low', 'grey'),
      ]);
      return _table(
        [status, date, priority],
        [
          TableLayout(name: 'Board', type: ViewType.board, groupBy: status.id),
          TableLayout(name: 'All', sortings: [Sorting(date.id)]),
          TableLayout(
            name: 'Calendar',
            type: ViewType.calendar,
            dateBy: date.id,
          ),
        ],
        entries: [
          ('', 'Tap me to open the task', {0: 0, 1: _day(1), 2: 1}),
          ('', 'Hold a card to move it', {0: 1, 1: _day(0), 2: 0}),
        ],
      );
    },
  ),
  PageTemplate('Expenses', PageSymbol.money, 'What was paid, with sums', () {
    final amount = Field(
      name: 'Amount',
      type: FieldType.number,
      numbers: NumberLook.grouped,
    );
    final kind = _select('Kind', const [
      ('Food', 'orange'),
      ('Home', 'blue'),
      ('Travel', 'green'),
      ('Fun', 'pink'),
      ('Health', 'red'),
      ('Other', 'grey'),
    ]);
    final date = Field(name: 'Date', type: FieldType.date);
    return _table(
      [amount, kind, date],
      [
        TableLayout(
          name: 'All',
          sums: {amount.id: Sum.sum},
          sortings: [Sorting(date.id, isDescending: true)],
        ),
        TableLayout(
          name: 'This month',
          sums: {amount.id: Sum.sum},
          filters: [Filter(date.id, FilterTest.thisMonth)],
        ),
        TableLayout(name: 'By kind', type: ViewType.board, groupBy: kind.id),
      ],
    );
  }),
  PageTemplate('Habits', PageSymbol.habit, 'Tick off every day', () {
    final days = [
      for (final day in ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'])
        Field(name: day, type: FieldType.checkbox),
    ];
    return _table(
      days,
      [
        TableLayout(
          name: 'This week',
          sums: {for (final day in days) day.id: Sum.checked},
          widths: {for (final day in days) day.id: 74, nameField: 150},
        ),
      ],
      entries: const [
        ('💧', 'Drink water', {}),
        ('🏃', 'Move', {}),
        ('📖', 'Read', {}),
        ('😴', 'Sleep early', {}),
      ],
    );
  }),
  PageTemplate('Reading list', PageSymbol.reading, 'Books as cards', () {
    final status = Field(
      name: 'Status',
      type: FieldType.status,
      options: [
        Option(name: 'Want to read', color: 'grey'),
        Option(name: 'Reading', color: 'blue', step: 1),
        Option(name: 'Finished', color: 'green', step: 2),
      ],
    );
    return _table(
      [
        Field(name: 'Author', type: FieldType.text),
        status,
        _select('Rating', const [
          ('★★★★★', 'yellow'),
          ('★★★★', 'yellow'),
          ('★★★', 'yellow'),
          ('★★', 'grey'),
          ('★', 'grey'),
        ]),
        Field(name: 'Finished on', type: FieldType.date),
      ],
      [
        TableLayout(name: 'Cards', type: ViewType.gallery),
        TableLayout(name: 'Shelves', type: ViewType.board, groupBy: status.id),
        TableLayout(name: 'Table'),
      ],
    );
  }),
  PageTemplate(
    'Contacts',
    PageSymbol.people,
    'People with phone and e-mail',
    () => _table(
      [
        Field(name: 'Phone', type: FieldType.phone),
        Field(name: 'E-mail', type: FieldType.email),
        Field(name: 'Birthday', type: FieldType.date),
        Field(name: 'Tags', type: FieldType.tags),
      ],
      [
        TableLayout(
          name: 'All',
          type: ViewType.list,
          sortings: const [Sorting(nameField)],
        ),
        TableLayout(name: 'Table'),
      ],
    ),
  ),
];
