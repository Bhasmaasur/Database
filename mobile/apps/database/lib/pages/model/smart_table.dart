import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:database/pages/model/block.dart';

enum FieldType {
  text('Text'),
  number('Number'),
  select('Select'),
  tags('Tags'),
  status('Status'),
  date('Date'),
  checkbox('Checkbox'),
  url('Link'),
  email('E-mail'),
  phone('Phone'),
  created('Created'),
  edited('Last edited');

  const FieldType(this.label);

  final String label;

  bool get hasOptions => this == select || this == tags || this == status;

  bool get isWords =>
      this == text || this == url || this == email || this == phone;

  bool get isTime => this == date || this == created || this == edited;

  /// Whether the app fills it in by itself.
  bool get isAutomatic => this == created || this == edited;
}

enum NumberLook {
  plain('Number', '1234.5'),
  grouped('With separators', '1,234.5'),
  percent('Percent', '45 %'),
  rupee('Rupee', '₹1,234'),
  dollar('Dollar', r'$1,234'),
  euro('Euro', '€1,234'),
  pound('Pound', '£1,234');

  const NumberLook(this.label, this.example);

  final String label;
  final String example;

  String show(num value) {
    String grouped() => NumberFormat('#,##0.##', 'en').format(value);
    return switch (this) {
      plain =>
        value == value.roundToDouble() && value.abs() < 1e15
            ? '${value.round()}'
            : NumberFormat('0.######', 'en').format(value),
      NumberLook.grouped => grouped(),
      percent => '${NumberFormat('0.##', 'en').format(value)} %',
      // Lakhs and crores
      rupee => '₹${NumberFormat('#,##,##0.##', 'en_IN').format(value)}',
      dollar => '\$${grouped()}',
      euro => '€${grouped()}',
      pound => '£${grouped()}',
    };
  }
}

@immutable
class Option {
  Option({String? id, required this.name, required this.color, this.step = 0})
    : id = id ?? newID(6);

  final String id;
  final String name;

  /// A name of a PageColor.
  final String color;

  /// Of a status: 0 is to do, 1 is in progress, 2 is done.
  final int step;

  Option copyWith({String? name, String? color, int? step}) => Option(
    id: id,
    name: name ?? this.name,
    color: color ?? this.color,
    step: step ?? this.step,
  );

  Map<String, Object> toJson() => {
    'id': id,
    'name': name,
    'color': color,
    if (step > 0) 'step': step,
  };

  factory Option.fromJson(Map<String, dynamic> json) => Option(
    id: json['id'] as String,
    name: json['name'] as String? ?? '',
    color: json['color'] as String? ?? 'grey',
    step: json['step'] as int? ?? 0,
  );
}

/// A column of a smart table. The names of the entries are not one of them.
@immutable
class Field {
  Field({
    String? id,
    required this.name,
    required this.type,
    this.options = const [],
    this.numbers = NumberLook.plain,
  }) : id = id ?? newID(6);

  factory Field.status({String name = 'Status', String? id}) => Field(
    id: id,
    name: name,
    type: FieldType.status,
    options: [
      Option(name: 'Not started', color: 'grey'),
      Option(name: 'In progress', color: 'blue', step: 1),
      Option(name: 'Done', color: 'green', step: 2),
    ],
  );

  final String id;
  final String name;
  final FieldType type;
  final List<Option> options;
  final NumberLook numbers;

  Option? option(Object? id) {
    for (final option in options) {
      if (option.id == id) return option;
    }
    return null;
  }

  Option? named(String name) {
    for (final option in options) {
      if (option.name.toLowerCase() == name.trim().toLowerCase()) return option;
    }
    return null;
  }

  Field copyWith({
    String? id,
    String? name,
    FieldType? type,
    List<Option>? options,
    NumberLook? numbers,
  }) => Field(
    id: id ?? this.id,
    name: name ?? this.name,
    type: type ?? this.type,
    options: options ?? this.options,
    numbers: numbers ?? this.numbers,
  );

  Map<String, Object> toJson() => {
    'id': id,
    'name': name,
    'type': type.name,
    if (options.isNotEmpty)
      'options': [for (final option in options) option.toJson()],
    if (numbers != NumberLook.plain) 'numbers': numbers.name,
  };

  factory Field.fromJson(Map<String, dynamic> json) => Field(
    id: json['id'] as String,
    name: json['name'] as String? ?? '',
    type: FieldType.values.asNameMap()[json['type']] ?? FieldType.text,
    options: [
      for (final option in json['options'] as List? ?? const [])
        Option.fromJson(Map<String, dynamic>.from(option as Map)),
    ],
    numbers: NumberLook.values.asNameMap()[json['numbers']] ?? NumberLook.plain,
  );
}

const months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

final shortMonths = [for (final month in months) month.substring(0, 3)];

String _two(int number) => '$number'.padLeft(2, '0');

/// Like `2026-12-31`
String dayCode(DateTime day) =>
    '${'${day.year}'.padLeft(4, '0')}-${_two(day.month)}-${_two(day.day)}';

/// Like `09:30`
String clock(DateTime time) => '${_two(time.hour)}:${_two(time.minute)}';

/// A day or a moment, or the time between two of them. Saved as ISO 8601 without a time zone, as
/// the user means the clock on their wall.
@immutable
class DateValue {
  const DateValue(this.start, {this.end, this.hasTime = false});

  final DateTime start;
  final DateTime? end;
  final bool hasTime;

  static DateTime dayOf(DateTime time) =>
      DateTime(time.year, time.month, time.day);

  DateTime get lastDay => dayOf(end ?? start);

  bool covers(DateTime day) =>
      !dayOf(start).isAfter(day) && !lastDay.isBefore(day);

  static DateValue? of(Object? json) {
    if (json is! Map || json['start'] is! String) return null;
    final start = DateTime.tryParse(json['start'] as String);
    if (start == null) return null;
    final end = json['end'] is String
        ? DateTime.tryParse(json['end'] as String)
        : null;
    return DateValue(
      start,
      end: end == null || end.isBefore(start) ? null : end,
      hasTime: (json['start'] as String).contains('T'),
    );
  }

  Map<String, Object> toJson() {
    String text(DateTime time) =>
        hasTime ? '${dayCode(time)}T${clock(time)}' : dayCode(time);
    return {'start': text(start), if (end case final end?) 'end': text(end)};
  }

  String show({DateTime? now}) {
    final today = now ?? DateTime.now();
    String day(DateTime time) =>
        '${time.day} ${shortMonths[time.month - 1]}'
        '${time.year == today.year ? '' : ' ${time.year}'}';
    String moment(DateTime time) =>
        hasTime ? '${day(time)}, ${clock(time)}' : day(time);
    final end = this.end;
    if (end == null) return moment(start);
    if (hasTime && dayOf(end) == dayOf(start)) {
      return '${moment(start)} – ${clock(end)}';
    }
    return '${moment(start)} – ${moment(end)}';
  }
}

/// A row of a smart table, which is a page of its own.
@immutable
class Entry {
  Entry({
    String? id,
    this.name = '',
    this.icon = '',
    this.cover = '',
    this.values = const {},
    this.blocks = const [],
    required this.created,
    int? edited,
  }) : id = id ?? newID(),
       edited = edited ?? created;

  final String id;
  final String name;
  final String icon;
  final String cover;

  /// By the ID of the field: text, a number, the ID of an option or a list of them, a [DateValue]
  /// as JSON, or true.
  final Map<String, Object?> values;
  final List<Block> blocks;

  /// In milliseconds
  final int created;
  final int edited;

  Entry copyWith({
    String? id,
    String? name,
    String? icon,
    String? cover,
    Map<String, Object?>? values,
    List<Block>? blocks,
    int? created,
    int? edited,
  }) => Entry(
    id: id ?? this.id,
    name: name ?? this.name,
    icon: icon ?? this.icon,
    cover: cover ?? this.cover,
    values: values ?? this.values,
    blocks: blocks ?? this.blocks,
    created: created ?? this.created,
    edited: edited ?? this.edited,
  );

  /// Null, empty text and empty lists take the value away.
  Entry withValue(String field, Object? value) => copyWith(
    values: {...values, field: value}
      ..removeWhere(
        (_, value) =>
            value == null ||
            value == '' ||
            value == false ||
            value is List && value.isEmpty,
      ),
  );

  Map<String, Object> toJson() => {
    'id': id,
    'name': name,
    if (icon.isNotEmpty) 'icon': icon,
    if (cover.isNotEmpty) 'cover': cover,
    if (values.isNotEmpty) 'values': values,
    if (blocks.isNotEmpty)
      'blocks': [for (final block in blocks) block.toJson()],
    'created': created,
    'edited': edited,
  };

  factory Entry.fromJson(Map<String, dynamic> json) => Entry(
    id: json['id'] as String?,
    name: json['name'] as String? ?? '',
    icon: json['icon'] as String? ?? '',
    cover: json['cover'] as String? ?? '',
    values: Map<String, Object?>.from(json['values'] as Map? ?? const {}),
    blocks: [
      for (final block in json['blocks'] as List? ?? const [])
        Block.fromJson(Map<String, dynamic>.from(block as Map)),
    ],
    created: json['created'] as int? ?? 0,
    edited: json['edited'] as int?,
  );
}

enum ViewType {
  table('Table'),
  board('Board'),
  list('List'),
  calendar('Calendar'),
  gallery('Gallery');

  const ViewType(this.label);

  final String label;
}

@immutable
class Sorting {
  const Sorting(this.field, {this.isDescending = false});

  /// [nameField] or the ID of a field.
  final String field;
  final bool isDescending;

  Map<String, Object> toJson() => {
    'field': field,
    if (isDescending) 'descending': true,
  };

  factory Sorting.fromJson(Map<String, dynamic> json) => Sorting(
    json['field'] as String,
    isDescending: json['descending'] == true,
  );
}

/// Stands for the names of the entries where the ID of a field is expected.
const nameField = 'name';

enum FilterTest {
  contains('contains'),
  containsNot('does not contain'),
  equals('is'),
  equalsNot('is not'),
  above('is more than'),
  below('is less than'),
  before('is before'),
  after('is after'),
  today('is today'),
  thisWeek('is this week'),
  thisMonth('is this month'),
  checked('is checked'),
  unchecked('is not checked'),
  empty('is empty'),
  filled('is not empty');

  const FilterTest(this.label);

  final String label;

  bool get needsValue => switch (this) {
    today ||
    thisWeek ||
    thisMonth ||
    checked ||
    unchecked ||
    empty ||
    filled => false,
    _ => true,
  };

  /// What a field of [type] can be tested for. Null is the name.
  static List<FilterTest> forType(FieldType? type) => switch (type) {
    null ||
    FieldType.text ||
    FieldType.url ||
    FieldType.email ||
    FieldType.phone => [
      contains,
      containsNot,
      equals,
      equalsNot,
      empty,
      filled,
    ],
    FieldType.number => [equals, equalsNot, above, below, empty, filled],
    FieldType.select || FieldType.status => [equals, equalsNot, empty, filled],
    FieldType.tags => [contains, containsNot, empty, filled],
    FieldType.date => [
      equals,
      before,
      after,
      today,
      thisWeek,
      thisMonth,
      empty,
      filled,
    ],
    FieldType.created ||
    FieldType.edited => [equals, before, after, today, thisWeek, thisMonth],
    FieldType.checkbox => [checked, unchecked],
  };
}

@immutable
class Filter {
  const Filter(this.field, this.test, [this.value]);

  final String field;
  final FilterTest test;

  /// Text, a number, the ID of an option, or a day as `yyyy-MM-dd`.
  final Object? value;

  Map<String, Object> toJson() => {
    'field': field,
    'test': test.name,
    'value': ?value,
  };

  static Filter? fromJson(Map<String, dynamic> json) {
    final test = FilterTest.values.asNameMap()[json['test']];
    if (test == null) return null;
    return Filter(json['field'] as String, test, json['value']);
  }
}

enum Sum {
  none('None'),
  count('Count'),
  filled('Filled'),
  empty('Empty'),
  percentFilled('Percent filled'),
  sum('Sum'),
  average('Average'),
  lowest('Lowest'),
  highest('Highest'),
  checked('Checked'),
  percentChecked('Percent checked'),
  earliest('Earliest'),
  latest('Latest');

  const Sum(this.label);

  final String label;

  static List<Sum> forType(FieldType? type) => [
    none,
    count,
    if (type == FieldType.number) ...[sum, average, lowest, highest],
    if (type == FieldType.checkbox) ...[checked, percentChecked],
    if (type != null && type.isTime) ...[earliest, latest],
    if (type != FieldType.checkbox) ...[filled, empty, percentFilled],
  ];
}

/// One way to look at the entries.
@immutable
class TableLayout {
  TableLayout({
    String? id,
    required this.name,
    this.type = ViewType.table,
    this.groupBy,
    this.dateBy,
    this.hidden = const {},
    this.sortings = const [],
    this.filters = const [],
    this.sums = const {},
    this.widths = const {},
  }) : id = id ?? newID(6);

  final String id;
  final String name;
  final ViewType type;

  /// The field whose options are the columns of a board.
  final String? groupBy;

  /// The field that says where an entry is in the calendar.
  final String? dateBy;
  final Set<String> hidden;
  final List<Sorting> sortings;
  final List<Filter> filters;
  final Map<String, Sum> sums;
  final Map<String, double> widths;

  TableLayout copyWith({
    String? id,
    String? name,
    ViewType? type,
    String? groupBy,
    String? dateBy,
    Set<String>? hidden,
    List<Sorting>? sortings,
    List<Filter>? filters,
    Map<String, Sum>? sums,
    Map<String, double>? widths,
  }) => TableLayout(
    id: id ?? this.id,
    name: name ?? this.name,
    type: type ?? this.type,
    groupBy: groupBy ?? this.groupBy,
    dateBy: dateBy ?? this.dateBy,
    hidden: hidden ?? this.hidden,
    sortings: sortings ?? this.sortings,
    filters: filters ?? this.filters,
    sums: sums ?? this.sums,
    widths: widths ?? this.widths,
  );

  Map<String, Object> toJson() => {
    'id': id,
    'name': name,
    'type': type.name,
    'groupBy': ?groupBy,
    'dateBy': ?dateBy,
    if (hidden.isNotEmpty) 'hidden': hidden.toList(),
    if (sortings.isNotEmpty)
      'sortings': [for (final sorting in sortings) sorting.toJson()],
    if (filters.isNotEmpty)
      'filters': [for (final filter in filters) filter.toJson()],
    if (sums.isNotEmpty)
      'sums': {for (final entry in sums.entries) entry.key: entry.value.name},
    if (widths.isNotEmpty) 'widths': widths,
  };

  factory TableLayout.fromJson(Map<String, dynamic> json) => TableLayout(
    id: json['id'] as String?,
    name: json['name'] as String? ?? '',
    type: ViewType.values.asNameMap()[json['type']] ?? ViewType.table,
    groupBy: json['groupBy'] as String?,
    dateBy: json['dateBy'] as String?,
    hidden: {...?(json['hidden'] as List?)?.cast<String>()},
    sortings: [
      for (final sorting in json['sortings'] as List? ?? const [])
        Sorting.fromJson(Map<String, dynamic>.from(sorting as Map)),
    ],
    filters: [
      for (final filter in json['filters'] as List? ?? const [])
        ?Filter.fromJson(Map<String, dynamic>.from(filter as Map)),
    ],
    sums: {
      for (final entry in (json['sums'] as Map? ?? const {}).entries)
        entry.key as String: Sum.values.asNameMap()[entry.value] ?? Sum.none,
    },
    widths: {
      for (final entry in (json['widths'] as Map? ?? const {}).entries)
        entry.key as String: (entry.value as num).toDouble(),
    },
  );
}

/// Entries with values, which can be looked at as a table, a board, a calendar and more. What
/// Notion calls a database.
@immutable
class SmartTable {
  SmartTable({
    required this.fields,
    required this.layouts,
    this.entries = const [],
  }) : assert(layouts.isNotEmpty);

  /// What a new one starts with.
  factory SmartTable.fresh([ViewType type = ViewType.table]) {
    final status = Field.status();
    final date = Field(name: 'Date', type: FieldType.date);
    return SmartTable(
      fields: [
        status,
        date,
        Field(name: 'Tags', type: FieldType.tags),
      ],
      layouts: [
        TableLayout(
          name: type.label,
          type: type,
          groupBy: status.id,
          dateBy: date.id,
        ),
      ],
    );
  }

  final List<Field> fields;
  final List<TableLayout> layouts;
  final List<Entry> entries;

  Field? field(String? id) {
    for (final field in fields) {
      if (field.id == id) return field;
    }
    return null;
  }

  Entry? entry(String id) {
    for (final entry in entries) {
      if (entry.id == id) return entry;
    }
    return null;
  }

  TableLayout layout(String? id) => layouts.firstWhere(
    (layout) => layout.id == id,
    orElse: () => layouts.first,
  );

  SmartTable copyWith({
    List<Field>? fields,
    List<TableLayout>? layouts,
    List<Entry>? entries,
  }) => SmartTable(
    fields: fields ?? this.fields,
    layouts: layouts ?? this.layouts,
    entries: entries ?? this.entries,
  );

  /// With [entry] instead of the one with its ID, or behind the others if there is none.
  SmartTable withEntry(Entry entry) {
    final index = entries.indexWhere((other) => other.id == entry.id);
    return copyWith(
      entries: index < 0
          ? [...entries, entry]
          : ([...entries]..[index] = entry),
    );
  }

  SmartTable withoutEntries(Set<String> ids) => copyWith(
    entries: [
      for (final entry in entries)
        if (!ids.contains(entry.id)) entry,
    ],
  );

  SmartTable withLayout(TableLayout layout) {
    final index = layouts.indexWhere((other) => other.id == layout.id);
    return copyWith(
      layouts: index < 0
          ? [...layouts, layout]
          : ([...layouts]..[index] = layout),
    );
  }

  /// With [field] instead of the one with its ID, or behind the others. If its type is another one,
  /// the values are changed as far as they can be.
  SmartTable withField(Field field) {
    final index = fields.indexWhere((other) => other.id == field.id);
    if (index < 0) return copyWith(fields: [...fields, field]);
    final before = fields[index];
    if (before.type == field.type) {
      return copyWith(fields: [...fields]..[index] = field);
    }
    var after = field;
    final values = <String, Object?>{};
    for (final entry in entries) {
      final text = plainValue(before, entry);
      if (text.isEmpty) continue;
      final (changed, value) = readValue(after, text);
      after = changed;
      values[entry.id] = value;
    }
    return copyWith(
      fields: [...fields]..[index] = after,
      entries: [
        for (final entry in entries)
          entry.withValue(field.id, values[entry.id]),
      ],
      // Tests and sums of the old type may make no sense any more.
      layouts: [
        for (final layout in layouts)
          layout.copyWith(
            filters: [
              for (final filter in layout.filters)
                if (filter.field != field.id) filter,
            ],
            sums: {...layout.sums}..remove(field.id),
          ),
      ],
    );
  }

  SmartTable withoutField(String id) => copyWith(
    fields: [
      for (final field in fields)
        if (field.id != id) field,
    ],
    entries: [for (final entry in entries) entry.withValue(id, null)],
    layouts: [
      for (final layout in layouts)
        TableLayout(
          id: layout.id,
          name: layout.name,
          type: layout.type,
          groupBy: layout.groupBy == id ? null : layout.groupBy,
          dateBy: layout.dateBy == id ? null : layout.dateBy,
          hidden: {...layout.hidden}..remove(id),
          sortings: [
            for (final sorting in layout.sortings)
              if (sorting.field != id) sorting,
          ],
          filters: [
            for (final filter in layout.filters)
              if (filter.field != id) filter,
          ],
          sums: {...layout.sums}..remove(id),
          widths: {...layout.widths}..remove(id),
        ),
    ],
  );

  /// The field for the columns of a board: the one of [layout], or the first that fits.
  Field? groupField(TableLayout layout) {
    final chosen = field(layout.groupBy);
    if (chosen != null &&
        (chosen.type == FieldType.status || chosen.type == FieldType.select)) {
      return chosen;
    }
    for (final type in [FieldType.status, FieldType.select]) {
      for (final field in fields) {
        if (field.type == type) return field;
      }
    }
    return null;
  }

  Field? dateField(TableLayout layout) {
    final chosen = field(layout.dateBy);
    if (chosen != null && chosen.type.isTime) return chosen;
    for (final field in fields) {
      if (field.type == FieldType.date) return field;
    }
    return null;
  }

  /// The time that [entry] has in [field].
  static DateValue? timeOf(Field field, Entry entry) => switch (field.type) {
    FieldType.date => DateValue.of(entry.values[field.id]),
    FieldType.created => DateValue(
      DateTime.fromMillisecondsSinceEpoch(entry.created),
      hasTime: true,
    ),
    FieldType.edited => DateValue(
      DateTime.fromMillisecondsSinceEpoch(entry.edited),
      hasTime: true,
    ),
    _ => null,
  };

  static List<Option> optionsOf(Field field, Entry entry) {
    final value = entry.values[field.id];
    return [
      if (value is List)
        for (final id in value) ?field.option(id)
      else
        ?field.option(value),
    ];
  }

  /// The value of [field] in words.
  static String plainValue(Field? field, Entry entry) {
    if (field == null) return entry.name;
    final value = entry.values[field.id];
    return switch (field.type) {
      FieldType.number => value is num ? field.numbers.show(value) : '',
      FieldType.select || FieldType.status || FieldType.tags => optionsOf(
        field,
        entry,
      ).map((option) => option.name).join(', '),
      FieldType.date ||
      FieldType.created ||
      FieldType.edited => timeOf(field, entry)?.show() ?? '',
      FieldType.checkbox => value == true ? 'Yes' : '',
      _ => value is String ? value : '',
    };
  }

  /// Makes a value for [field] out of words. Options that are not there yet are added to it.
  static (Field, Object?) readValue(Field field, String words) {
    final text = words.trim();
    if (text.isEmpty) return (field, null);
    (Field, Option) find(Field field, String name) {
      if (field.named(name) case final option?) return (field, option);
      const colors = [
        'blue',
        'green',
        'orange',
        'purple',
        'pink',
        'yellow',
        'red',
        'brown',
        'grey',
      ];
      final option = Option(
        name: name.trim(),
        color: colors[field.options.length % colors.length],
      );
      return (field.copyWith(options: [...field.options, option]), option);
    }

    switch (field.type) {
      case FieldType.number:
        final digits = text.replaceAll(RegExp(r'[^0-9.\-]'), '');
        return (field, num.tryParse(digits));
      case FieldType.checkbox:
        return (
          field,
          const {
            'yes',
            'true',
            '1',
            'x',
            '✓',
            'checked',
            'done',
          }.contains(text.toLowerCase()),
        );
      case FieldType.select || FieldType.status:
        final (changed, option) = find(field, text.split(',').first);
        return (changed, option.id);
      case FieldType.tags:
        var changed = field;
        final ids = <String>[];
        for (final name in text.split(',')) {
          if (name.trim().isEmpty) continue;
          final (next, option) = find(changed, name);
          changed = next;
          if (!ids.contains(option.id)) ids.add(option.id);
        }
        return (changed, ids);
      case FieldType.date:
        return (field, readDate(text)?.toJson());
      case FieldType.created || FieldType.edited:
        return (field, null);
      case FieldType.text ||
          FieldType.url ||
          FieldType.email ||
          FieldType.phone:
        return (field, text);
    }
  }

  static final _numbers = RegExp(r'^(\d{1,2})[/.\-](\d{1,2})[/.\-](\d{2,4})$');
  static final _dayFirst = RegExp(r'^(\d{1,2})\.? ([a-z]{3,9})\.?,?( \d{4})?$');
  static final _monthFirst = RegExp(r'^([a-z]{3,9})\.? (\d{1,2}),?( \d{4})?$');

  /// Reads days as people write them: 2026-12-31, 31/12/2026, 31 Dec 2026, Dec 31, 2026.
  static DateValue? readDate(String text) {
    final words = text.trim().toLowerCase();
    if (DateTime.tryParse(text.trim()) case final time?) {
      return DateValue(time, hasTime: words.contains(RegExp(r'\d[t ]\d')));
    }
    DateValue? make(int day, int month, int year) {
      final full = year < 100 ? year + 2000 : year;
      final time = DateTime(full, month, day);
      return time.day == day && time.month == month ? DateValue(time) : null;
    }

    if (_numbers.firstMatch(words) case final match?) {
      return make(
        int.parse(match[1]!),
        int.parse(match[2]!),
        int.parse(match[3]!),
      );
    }
    final isDayFirst = _dayFirst.firstMatch(words);
    final match = isDayFirst ?? _monthFirst.firstMatch(words);
    if (match == null) return null;
    final name = match[isDayFirst == null ? 1 : 2]!;
    final month = months.indexWhere(
      (month) => month.toLowerCase().startsWith(name),
    );
    if (month < 0) return null;
    return make(
      int.parse(match[isDayFirst == null ? 2 : 1]!),
      month + 1,
      match[3] == null ? DateTime.now().year : int.parse(match[3]!.trim()),
    );
  }

  bool _passes(Filter filter, Entry entry, DateTime today) {
    final field = this.field(filter.field);
    if (field == null && filter.field != nameField) return true;
    final value = filter.value;
    // Not filled in yet
    if (filter.test.needsValue && (value == null || value == '')) return true;

    final own = field == null ? entry.name : entry.values[field.id];
    final time = field != null && field.type.isTime
        ? timeOf(field, entry)
        : null;
    final day = value is String ? DateTime.tryParse(value) : null;
    bool isWithin(DateTime from, DateTime until) =>
        time != null &&
        !time.lastDay.isBefore(from) &&
        DateValue.dayOf(time.start).isBefore(until);
    return switch (filter.test) {
      FilterTest.contains || FilterTest.containsNot =>
        (own is List
                ? own.contains(value)
                : '${own ?? ''}'.toLowerCase().contains(
                    '$value'.toLowerCase(),
                  )) ==
            (filter.test == FilterTest.contains),
      FilterTest.equals || FilterTest.equalsNot =>
        switch (field?.type) {
              FieldType.date || FieldType.created || FieldType.edited =>
                time != null && day != null && time.covers(day),
              FieldType.number ||
              FieldType.select ||
              FieldType.status => own == value,
              _ => '${own ?? ''}'.toLowerCase() == '$value'.toLowerCase(),
            } ==
            (filter.test == FilterTest.equals),
      FilterTest.above => own is num && value is num && own > value,
      FilterTest.below => own is num && value is num && own < value,
      FilterTest.before =>
        time != null &&
            day != null &&
            DateValue.dayOf(time.start).isBefore(day),
      FilterTest.after =>
        time != null && day != null && time.lastDay.isAfter(day),
      FilterTest.today => time != null && time.covers(today),
      FilterTest.thisWeek => () {
        final monday = today.subtract(Duration(days: today.weekday - 1));
        return isWithin(
          monday,
          DateTime(monday.year, monday.month, monday.day + 7),
        );
      }(),
      FilterTest.thisMonth => isWithin(
        DateTime(today.year, today.month),
        DateTime(today.year, today.month + 1),
      ),
      FilterTest.checked => own == true,
      FilterTest.unchecked => own != true,
      FilterTest.empty || FilterTest.filled =>
        plainValue(field, entry).isEmpty == (filter.test == FilterTest.empty),
    };
  }

  int _compare(Field? field, Entry a, Entry b) {
    if (field == null) {
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    }
    final own = a.values[field.id];
    final other = b.values[field.id];
    return switch (field.type) {
      FieldType.number => (own as num).compareTo(other as num),
      FieldType.select || FieldType.status =>
        field.options
            .indexWhere((option) => option.id == own)
            .compareTo(
              field.options.indexWhere((option) => option.id == other),
            ),
      FieldType.date || FieldType.created || FieldType.edited => timeOf(
        field,
        a,
      )!.start.compareTo(timeOf(field, b)!.start),
      _ => plainValue(
        field,
        a,
      ).toLowerCase().compareTo(plainValue(field, b).toLowerCase()),
    };
  }

  /// The entries that [layout] shows, in its order. Those without a value come last.
  List<Entry> shown(TableLayout layout, {String search = '', DateTime? now}) {
    final today = DateValue.dayOf(now ?? DateTime.now());
    final words = search.trim().toLowerCase();
    final list = [
      for (final entry in entries)
        if (layout.filters.every((filter) => _passes(filter, entry, today)) &&
            (words.isEmpty ||
                entry.name.toLowerCase().contains(words) ||
                fields.any(
                  (field) =>
                      plainValue(field, entry).toLowerCase().contains(words),
                )))
          entry,
    ];
    if (layout.sortings.isEmpty) return list;
    final places = {for (final (i, entry) in list.indexed) entry.id: i};
    list.sort((a, b) {
      for (final sorting in layout.sortings) {
        final field = this.field(sorting.field);
        if (field == null && sorting.field != nameField) continue;
        final isEmpty = plainValue(field, a).isEmpty;
        final isOtherEmpty = plainValue(field, b).isEmpty;
        if (field?.type == FieldType.checkbox) {
          if (isEmpty != isOtherEmpty) {
            return isEmpty == sorting.isDescending ? 1 : -1;
          }
          continue;
        }
        if (isEmpty != isOtherEmpty) return isEmpty ? 1 : -1;
        if (isEmpty) continue;
        final order = _compare(field, a, b);
        if (order != 0) return sorting.isDescending ? -order : order;
      }
      return places[a.id]!.compareTo(places[b.id]!);
    });
    return list;
  }

  /// What stands under a column.
  static String summary(Sum sum, Field? field, List<Entry> entries) {
    final values = field?.type == FieldType.number
        ? [
            for (final entry in entries)
              if (entry.values[field!.id] case final num value) value,
          ]
        : const <num>[];
    final filled = entries
        .where((entry) => plainValue(field, entry).isNotEmpty)
        .length;
    String percent(int part) =>
        entries.isEmpty ? '0 %' : '${(part * 100 / entries.length).round()} %';
    String number(num value) => field!.numbers.show(
      // Without the crumbs of sums like 0.1 + 0.2
      num.parse(value.toStringAsFixed(6)),
    );
    String time({required bool isFirst}) {
      final times = [for (final entry in entries) ?timeOf(field!, entry)]
        ..sort((a, b) => a.start.compareTo(b.start));
      if (times.isEmpty) return '–';
      return (isFirst ? times.first : times.last).show();
    }

    return switch (sum) {
      Sum.none => '',
      Sum.count => '${entries.length}',
      Sum.filled || Sum.checked => '$filled',
      Sum.empty => '${entries.length - filled}',
      Sum.percentFilled || Sum.percentChecked => percent(filled),
      Sum.sum => number(values.fold<num>(0, (sum, value) => sum + value)),
      Sum.average =>
        values.isEmpty
            ? '–'
            : number(values.reduce((a, b) => a + b) / values.length),
      Sum.lowest =>
        values.isEmpty ? '–' : number(values.reduce((a, b) => a < b ? a : b)),
      Sum.highest =>
        values.isEmpty ? '–' : number(values.reduce((a, b) => a > b ? a : b)),
      Sum.earliest => time(isFirst: true),
      Sum.latest => time(isFirst: false),
    };
  }

  /// The values that a new entry needs to be seen in [layout]: those that its filters ask for.
  Map<String, Object?> valuesFor(TableLayout layout) => {
    for (final filter in layout.filters)
      if (field(filter.field) case final field?)
        if (filter.test == FilterTest.checked)
          field.id: true
        else if (filter.test == FilterTest.today)
          field.id: DateValue(DateValue.dayOf(DateTime.now())).toJson()
        else if (filter.value case final value?
            when filter.test == FilterTest.equals ||
                filter.test == FilterTest.contains &&
                    field.type == FieldType.tags)
          field.id: switch (field.type) {
            FieldType.tags => [value],
            FieldType.date => {'start': value},
            _ => value,
          },
  };

  Map<String, Object> toJson() => {
    'fields': [for (final field in fields) field.toJson()],
    'layouts': [for (final layout in layouts) layout.toJson()],
    'entries': [for (final entry in entries) entry.toJson()],
  };

  factory SmartTable.fromJson(Map<String, dynamic> json) {
    List<T> all<T>(String key, T Function(Map<String, dynamic>) read) => [
      for (final item in json[key] as List? ?? const [])
        read(Map<String, dynamic>.from(item as Map)),
    ];
    final layouts = all('layouts', TableLayout.fromJson);
    return SmartTable(
      fields: all('fields', Field.fromJson),
      layouts: layouts.isEmpty ? [TableLayout(name: 'Table')] : layouts,
      entries: all('entries', Entry.fromJson),
    );
  }
}
