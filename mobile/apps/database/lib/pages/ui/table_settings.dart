import 'dart:async';

import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:database/pages/model/smart_table.dart';
import 'package:database/pages/ui/table_values.dart';
import 'package:database/ui/components/text_input_sheet.dart';
import 'package:material_ui/material_ui.dart';

String fieldName(SmartTable table, String id) =>
    id == nameField ? 'Name' : table.field(id)?.name ?? '';

/// A sheet that shows what is in [handle] as it is now, also after changes made in it.
Future<void> _showLiveSheet(
  BuildContext context,
  TableHandle handle,
  Widget? Function(BuildContext context, SmartTable table) builder,
) => showBottomSheetComponent<void>(
  context: context,
  builder: (_) => ListenableBuilder(
    listenable: handle,
    builder: (context, _) =>
        builder(context, handle.table) ?? const SizedBox.shrink(),
  ),
);

Widget _scrolling(BuildContext context, Widget child) => ConstrainedBox(
  constraints: BoxConstraints(
    maxHeight: MediaQuery.sizeOf(context).height * .56,
  ),
  child: SingleChildScrollView(child: child),
);

Future<void> _rename(
  BuildContext context, {
  required String name,
  required ValueChanged<String> onDone,
}) => showTextInputSheet(
  context,
  title: 'Name',
  hintText: 'Name',
  submitButtonLabel: 'Done',
  initialValue: name,
  selectInitialValue: true,
  textCapitalization: TextCapitalization.sentences,
  onSubmit: (text) async => onDone(text),
);

/// Asks for one of some choices, in a sheet with a row for each.
Future<T?> choose<T extends Object>(
  BuildContext context, {
  required String title,
  required List<(T, String, List<List<dynamic>>?)> choices,
  T? selected,
}) => showBottomSheetComponent<T>(
  context: context,
  builder: (context) {
    final colors = context.componentColors;
    return BottomSheetComponent(
      title: title,
      content: _scrolling(
        context,
        MenuGroupComponent(
          dividerPadding: EdgeInsetsDirectional.only(
            start: choices.any((choice) => choice.$3 != null) ? 62 : 16,
          ),
          items: [
            for (final (value, label, icon) in choices)
              SettingsItem(
                title: label,
                icon: icon,
                tint: icon == null ? null : colors.primary,
                showChevron: false,
                trailing: value == selected
                    ? Icon(Icons.check_rounded, color: colors.primary)
                    : null,
                onTap: () => Navigator.of(context).pop(value),
              ),
          ],
        ),
      ),
    );
  },
);

Future<String?> chooseField(
  BuildContext context,
  SmartTable table, {
  required String title,
  bool withName = true,
  bool Function(Field field)? only,
}) => choose<String>(
  context,
  title: title,
  choices: [
    if (withName) (nameField, 'Name', iconOfField(null)),
    for (final field in table.fields)
      if (only?.call(field) ?? true)
        (field.id, field.name, iconOfField(field.type)),
  ],
);

/// Adds a field, after asking for its type and its name.
Future<Field?> addField(BuildContext context, TableHandle handle) async {
  final type = await choose<FieldType>(
    context,
    title: 'New field',
    choices: [
      for (final type in FieldType.values)
        (type, type.label, iconOfField(type)),
    ],
  );
  if (type == null || !context.mounted) return null;
  Field? added;
  await _rename(
    context,
    name: type.label,
    onDone: (name) {
      added = type == FieldType.status
          ? Field.status(name: name)
          : Field(name: name, type: type);
      handle.table = handle.table.withField(added!);
    },
  );
  return added;
}

/// Everything that can be changed about a field.
Future<void> editField(
  BuildContext context,
  TableHandle handle,
  String layoutID,
  String id,
) => _showLiveSheet(context, handle, (context, table) {
  final colors = context.componentColors;
  final field = table.field(id);
  if (field == null && id != nameField) return null;
  final layout = table.layout(layoutID);
  final sum = layout.sums[id] ?? Sum.none;
  void sort({required bool isDescending}) {
    handle.table = table.withLayout(
      layout.copyWith(sortings: [Sorting(id, isDescending: isDescending)]),
    );
    Navigator.of(context).pop();
  }

  return BottomSheetComponent(
    title: fieldName(table, id),
    content: _scrolling(
      context,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (field != null) ...[
            MenuGroupComponent(
              items: [
                SettingsItem(
                  icon: HugeIcons.strokeRoundedEdit02,
                  tint: colors.primary,
                  title: 'Name',
                  trailing: _value(context, field.name),
                  onTap: () => _rename(
                    context,
                    name: field.name,
                    onDone: (name) => handle.table = handle.table.withField(
                      field.copyWith(name: name),
                    ),
                  ),
                ),
                SettingsItem(
                  icon: iconOfField(field.type),
                  tint: colors.purple,
                  title: 'Type',
                  trailing: _value(context, field.type.label),
                  onTap: () async {
                    final type = await choose<FieldType>(
                      context,
                      title: 'Type',
                      selected: field.type,
                      choices: [
                        for (final type in FieldType.values)
                          (type, type.label, iconOfField(type)),
                      ],
                    );
                    if (type == null || type == field.type) return;
                    handle.table = handle.table.withField(
                      field.copyWith(
                        type: type,
                        options:
                            type == FieldType.status && field.options.isEmpty
                            ? Field.status().options
                            : null,
                      ),
                    );
                  },
                ),
                if (field.type == FieldType.number)
                  SettingsItem(
                    icon: HugeIcons.strokeRoundedMoney01,
                    tint: colors.green,
                    title: 'Looks like',
                    trailing: _value(context, field.numbers.example),
                    onTap: () async {
                      final look = await choose<NumberLook>(
                        context,
                        title: 'Looks like',
                        selected: field.numbers,
                        choices: [
                          for (final look in NumberLook.values)
                            (look, '${look.label}   ${look.example}', null),
                        ],
                      );
                      if (look == null) return;
                      handle.table = handle.table.withField(
                        field.copyWith(numbers: look),
                      );
                    },
                  ),
              ],
            ),
            if (field.type.hasOptions) ...[
              const SizedBox(height: 12),
              MenuGroupComponent(
                dividerPadding: const EdgeInsetsDirectional.only(start: 16),
                items: [
                  for (final option in field.options)
                    MenuComponent(
                      title: option.name,
                      leading: OptionChip(
                        option: option.copyWith(name: ' '),
                        hasDot: field.type == FieldType.status,
                      ),
                      trailing: HugeIcon(
                        icon: HugeIcons.strokeRoundedMoreHorizontal,
                        size: 20,
                        color: colors.textLight,
                      ),
                      onTap: () =>
                          editOption(context, handle, field.id, option.id),
                    ),
                  SettingsItem(
                    icon: HugeIcons.strokeRoundedPlusSign,
                    tint: colors.primary,
                    title: 'New option',
                    showChevron: false,
                    onTap: () => _rename(
                      context,
                      name: '',
                      onDone: (name) {
                        final (changed, _) = SmartTable.readValue(
                          field.copyWith(type: FieldType.select),
                          name.replaceAll(',', ' '),
                        );
                        handle.table = handle.table.withField(
                          changed.copyWith(type: field.type),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 12),
          ],
          MenuGroupComponent(
            items: [
              SettingsItem(
                icon: HugeIcons.strokeRoundedArrowUp01,
                tint: colors.blue,
                title: switch (field?.type) {
                  FieldType.number => 'Smallest first',
                  final type? when type.isTime => 'Oldest first',
                  _ => 'Sort A to Z',
                },
                showChevron: false,
                onTap: () => sort(isDescending: false),
              ),
              SettingsItem(
                icon: HugeIcons.strokeRoundedArrowDown01,
                tint: colors.blue,
                title: switch (field?.type) {
                  FieldType.number => 'Largest first',
                  final type? when type.isTime => 'Newest first',
                  _ => 'Sort Z to A',
                },
                showChevron: false,
                onTap: () => sort(isDescending: true),
              ),
              SettingsItem(
                icon: HugeIcons.strokeRoundedFilterHorizontal,
                tint: colors.accentOrange,
                title: 'Filter',
                onTap: () {
                  Navigator.of(context).pop();
                  unawaited(addFilter(context, handle, layoutID, id));
                },
              ),
              if (layout.type == ViewType.table)
                SettingsItem(
                  icon: HugeIcons.strokeRoundedCalculator,
                  tint: colors.accentTeal,
                  title: 'Calculate',
                  trailing: _value(context, sum.label),
                  onTap: () => editSum(context, handle, layoutID, id),
                ),
            ],
          ),
          if (field != null) ...[
            const SizedBox(height: 12),
            MenuGroupComponent(
              items: [
                for (final (label, icon, by) in [
                  ('Move left', HugeIcons.strokeRoundedArrowLeft01, -1),
                  ('Move right', HugeIcons.strokeRoundedArrowRight01, 1),
                ])
                  SettingsItem(
                    icon: icon,
                    tint: colors.blue,
                    title: label,
                    showChevron: false,
                    onTap: () => moveField(handle, id, by),
                  ),
                SettingsItem(
                  icon: HugeIcons.strokeRoundedViewOff,
                  tint: colors.textLight,
                  title: 'Hide in this view',
                  showChevron: false,
                  onTap: () {
                    Navigator.of(context).pop();
                    handle.table = table.withLayout(
                      layout.copyWith(hidden: {...layout.hidden, id}),
                    );
                  },
                ),
                SettingsItem(
                  icon: HugeIcons.strokeRoundedDelete02,
                  tint: colors.warning,
                  title: 'Delete field',
                  isDestructive: true,
                  showChevron: false,
                  onTap: () async {
                    final isSure = await _confirm(
                      context,
                      title: 'Delete “${field.name}”?',
                      message:
                          'Its values are taken out of all ${table.entries.length} entries.',
                    );
                    if (!isSure || !context.mounted) return;
                    Navigator.of(context).pop();
                    handle.table = handle.table.withoutField(id);
                  },
                ),
              ],
            ),
          ],
        ],
      ),
    ),
  );
});

void moveField(TableHandle handle, String id, int by) {
  final fields = [...handle.table.fields];
  final index = fields.indexWhere((field) => field.id == id);
  final target = index + by;
  if (index < 0 || target < 0 || target >= fields.length) return;
  fields.insert(target, fields.removeAt(index));
  handle.table = handle.table.copyWith(fields: fields);
}

Widget _value(BuildContext context, String text) => ConstrainedBox(
  constraints: const BoxConstraints(maxWidth: 170),
  child: Text(
    text,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    textAlign: TextAlign.end,
    style: TextStyles.body.copyWith(color: context.componentColors.textLight),
  ),
);

Future<bool> _confirm(
  BuildContext context, {
  required String title,
  required String message,
}) async =>
    await showBottomSheetComponent<bool>(
      context: context,
      builder: (context) => BottomSheetComponent(
        title: title,
        message: message,
        actions: [
          ButtonComponent(
            label: 'Delete',
            variant: ButtonComponentVariant.critical,
            shouldSurfaceExecutionStates: false,
            onTap: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    ) ??
    false;

/// What stands under a column.
Future<void> editSum(
  BuildContext context,
  TableHandle handle,
  String layoutID,
  String id,
) async {
  final layout = handle.table.layout(layoutID);
  final sum = await choose<Sum>(
    context,
    title: 'Calculate',
    selected: layout.sums[id] ?? Sum.none,
    choices: [
      for (final sum in Sum.forType(handle.table.field(id)?.type))
        (sum, sum.label, null),
    ],
  );
  if (sum == null) return;
  final latest = handle.table.layout(layoutID);
  handle.table = handle.table.withLayout(
    latest.copyWith(
      sums: {...latest.sums, id: sum}..removeWhere((_, sum) => sum == Sum.none),
    ),
  );
}

/// A filter in words, like "Status is Done".
String describeFilter(SmartTable table, Filter filter) {
  final field = table.field(filter.field);
  final value = switch (filter.value) {
    null => '',
    final String id when field != null && field.type.hasOptions =>
      field.option(id)?.name ?? '',
    final String day when field != null && field.type.isTime =>
      switch (DateTime.tryParse(day)) {
        final day? => DateValue(day).show(),
        null => '',
      },
    final num number => NumberLook.plain.show(number),
    final other => '$other',
  };
  return [
    fieldName(table, filter.field),
    filter.test.label,
    if (filter.test.needsValue) value.isEmpty ? '…' : value,
  ].join(' ');
}

Future<void> showFilters(
  BuildContext context,
  TableHandle handle,
  String layoutID,
) => _showLiveSheet(context, handle, (context, table) {
  final colors = context.componentColors;
  final layout = table.layout(layoutID);
  void set(List<Filter> filters) => handle.table = handle.table.withLayout(
    handle.table.layout(layoutID).copyWith(filters: filters),
  );
  return BottomSheetComponent(
    title: 'Filters',
    message: layout.filters.isEmpty
        ? 'Only show what you need, like tasks that are not done.'
        : null,
    content: layout.filters.isEmpty
        ? null
        : _scrolling(
            context,
            MenuGroupComponent(
              items: [
                for (final (i, filter) in layout.filters.indexed)
                  SettingsItem(
                    icon: iconOfField(table.field(filter.field)?.type),
                    tint: colors.accentOrange,
                    title: describeFilter(table, filter),
                    trailing: _Remove(
                      onTap: () => set([...layout.filters]..removeAt(i)),
                    ),
                    onTap: () async {
                      final changed = await _askForFilter(
                        context,
                        table,
                        filter.field,
                      );
                      if (changed != null) {
                        set([...layout.filters]..[i] = changed);
                      }
                    },
                  ),
              ],
            ),
          ),
    actions: [
      ButtonComponent(
        label: 'Add a filter',
        shouldSurfaceExecutionStates: false,
        onTap: () async {
          final field = await chooseField(context, table, title: 'Filter by');
          if (field != null && context.mounted) {
            await addFilter(context, handle, layoutID, field);
          }
        },
      ),
    ],
  );
});

class _Remove extends StatelessWidget {
  const _Remove({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Remove',
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: HugeIcon(
          icon: HugeIcons.strokeRoundedCancel01,
          size: 19,
          color: context.componentColors.textLight,
        ),
      ),
    ),
  );
}

Future<void> addFilter(
  BuildContext context,
  TableHandle handle,
  String layoutID,
  String field,
) async {
  final filter = await _askForFilter(context, handle.table, field);
  if (filter == null) return;
  final layout = handle.table.layout(layoutID);
  handle.table = handle.table.withLayout(
    layout.copyWith(filters: [...layout.filters, filter]),
  );
}

Future<Filter?> _askForFilter(
  BuildContext context,
  SmartTable table,
  String id,
) async {
  final field = table.field(id);
  final name = fieldName(table, id);
  final test = await choose<FilterTest>(
    context,
    title: name,
    choices: [
      for (final test in FilterTest.forType(field?.type))
        (test, test.label, null),
    ],
  );
  if (test == null) return null;
  if (!test.needsValue) return Filter(id, test);
  if (!context.mounted) return null;
  final title = '$name ${test.label}';
  if (field != null && field.type.hasOptions) {
    final option = await choose<String>(
      context,
      title: title,
      choices: [
        for (final option in field.options) (option.id, option.name, null),
      ],
    );
    return option == null ? null : Filter(id, test, option);
  }
  if (field != null && field.type.isTime) {
    final day = await pickDate(context, title: title, onlyDay: true);
    return day?.value == null
        ? null
        : Filter(id, test, dayCode(day!.value!.start));
  }
  Filter? filter;
  await showTextInputSheet(
    context,
    title: title,
    hintText: field?.type == FieldType.number ? 'Number' : 'Text',
    submitButtonLabel: 'Done',
    textCapitalization: TextCapitalization.none,
    validator: field?.type == FieldType.number
        ? (text) => num.tryParse(text.replaceAll(',', '')) == null
              ? 'This is not a number'
              : null
        : null,
    onSubmit: (text) async => filter = Filter(
      id,
      test,
      field?.type == FieldType.number
          ? num.parse(text.replaceAll(',', ''))
          : text,
    ),
  );
  return filter;
}

Future<void> showSortings(
  BuildContext context,
  TableHandle handle,
  String layoutID,
) => _showLiveSheet(context, handle, (context, table) {
  final colors = context.componentColors;
  final layout = table.layout(layoutID);
  void set(List<Sorting> sortings) => handle.table = handle.table.withLayout(
    handle.table.layout(layoutID).copyWith(sortings: sortings),
  );
  return BottomSheetComponent(
    title: 'Sorting',
    message: layout.sortings.isEmpty
        ? 'New entries come last until you choose something to sort by.'
        : null,
    content: layout.sortings.isEmpty
        ? null
        : MenuGroupComponent(
            items: [
              for (final (i, sorting) in layout.sortings.indexed)
                SettingsItem(
                  icon: iconOfField(table.field(sorting.field)?.type),
                  tint: colors.blue,
                  title: fieldName(table, sorting.field),
                  subtitle: sorting.isDescending ? 'Downwards' : 'Upwards',
                  trailing: _Remove(
                    onTap: () => set([...layout.sortings]..removeAt(i)),
                  ),
                  onTap: () => set(
                    [...layout.sortings]
                      ..[i] = Sorting(
                        sorting.field,
                        isDescending: !sorting.isDescending,
                      ),
                  ),
                ),
            ],
          ),
    actions: [
      ButtonComponent(
        label: layout.sortings.isEmpty ? 'Sort by' : 'Then sort by',
        shouldSurfaceExecutionStates: false,
        onTap: () async {
          final field = await chooseField(context, table, title: 'Sort by');
          if (field == null) return;
          set([
            for (final sorting in handle.table.layout(layoutID).sortings)
              if (sorting.field != field) sorting,
            Sorting(field),
          ]);
        },
      ),
    ],
  );
});

/// Which fields a view shows, and in which order.
Future<void> showFields(
  BuildContext context,
  TableHandle handle,
  String layoutID,
) => _showLiveSheet(context, handle, (context, table) {
  final colors = context.componentColors;
  final layout = table.layout(layoutID);
  return BottomSheetComponent(
    title: 'Fields',
    content: _scrolling(
      context,
      MenuGroupComponent(
        items: [
          for (final field in table.fields)
            SettingsItem(
              icon: iconOfField(field.type),
              tint: layout.hidden.contains(field.id)
                  ? colors.textLighter
                  : colors.primary,
              title: field.name,
              subtitle: field.type.label,
              trailing: GlassSwitch(
                value: !layout.hidden.contains(field.id),
                onChanged: (isShown) => handle.table = table.withLayout(
                  layout.copyWith(
                    hidden: isShown
                        ? ({...layout.hidden}..remove(field.id))
                        : {...layout.hidden, field.id},
                  ),
                ),
              ),
              onTap: () => editField(context, handle, layoutID, field.id),
            ),
        ],
      ),
    ),
    actions: [
      ButtonComponent(
        label: 'New field',
        shouldSurfaceExecutionStates: false,
        onTap: () => addField(context, handle),
      ),
    ],
  );
});

/// Adds a view and returns it.
Future<TableLayout?> addLayout(BuildContext context, TableHandle handle) async {
  final type = await choose<ViewType>(
    context,
    title: 'New view',
    choices: [
      for (final type in ViewType.values) (type, type.label, iconOfView(type)),
    ],
  );
  if (type == null) return null;
  final layout = TableLayout(name: type.label, type: type);
  handle.table = _ready(handle.table.withLayout(layout), type);
  return layout;
}

/// Adds the field that a board or a calendar cannot be without.
SmartTable _ready(SmartTable table, ViewType type) {
  if (type == ViewType.board && table.groupField(table.layouts.last) == null) {
    return table.withField(Field.status());
  }
  if (type == ViewType.calendar &&
      table.dateField(table.layouts.last) == null) {
    return table.withField(Field(name: 'Date', type: FieldType.date));
  }
  return table;
}

/// What can be changed about a view. Returns the ID of the view to show then, if it is another one.
Future<String?> editLayout(
  BuildContext context,
  TableHandle handle,
  String layoutID,
) async {
  String? next;
  await _showLiveSheet(context, handle, (context, table) {
    final colors = context.componentColors;
    final layout = table.layout(layoutID);
    void set(TableLayout layout) =>
        handle.table = _ready(handle.table.withLayout(layout), layout.type);
    final group = table.groupField(layout);
    final date = table.dateField(layout);
    return BottomSheetComponent(
      title: layout.name,
      content: _scrolling(
        context,
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MenuGroupComponent(
              items: [
                SettingsItem(
                  icon: HugeIcons.strokeRoundedEdit02,
                  tint: colors.primary,
                  title: 'Name',
                  trailing: _value(context, layout.name),
                  onTap: () => _rename(
                    context,
                    name: layout.name,
                    onDone: (name) => set(layout.copyWith(name: name)),
                  ),
                ),
                SettingsItem(
                  icon: iconOfView(layout.type),
                  tint: colors.purple,
                  title: 'Looks like',
                  trailing: _value(context, layout.type.label),
                  onTap: () async {
                    final type = await choose<ViewType>(
                      context,
                      title: 'Looks like',
                      selected: layout.type,
                      choices: [
                        for (final type in ViewType.values)
                          (type, type.label, iconOfView(type)),
                      ],
                    );
                    if (type == null || type == layout.type) return;
                    set(
                      layout.copyWith(
                        type: type,
                        name: layout.name == layout.type.label
                            ? type.label
                            : null,
                      ),
                    );
                  },
                ),
                if (layout.type == ViewType.board)
                  SettingsItem(
                    icon: HugeIcons.strokeRoundedKanban,
                    tint: colors.accentTeal,
                    title: 'Columns by',
                    trailing: _value(context, group?.name ?? '–'),
                    onTap: () async {
                      final field = await chooseField(
                        context,
                        table,
                        title: 'Columns by',
                        withName: false,
                        only: (field) =>
                            field.type == FieldType.status ||
                            field.type == FieldType.select,
                      );
                      if (field != null) set(layout.copyWith(groupBy: field));
                    },
                  ),
                if (layout.type == ViewType.calendar)
                  SettingsItem(
                    icon: HugeIcons.strokeRoundedCalendar03,
                    tint: colors.warning,
                    title: 'Day by',
                    trailing: _value(context, date?.name ?? '–'),
                    onTap: () async {
                      final field = await chooseField(
                        context,
                        table,
                        title: 'Day by',
                        withName: false,
                        only: (field) => field.type.isTime,
                      );
                      if (field != null) set(layout.copyWith(dateBy: field));
                    },
                  ),
              ],
            ),
            const SizedBox(height: 12),
            MenuGroupComponent(
              items: [
                SettingsItem(
                  icon: HugeIcons.strokeRoundedLeftToRightListDash,
                  tint: colors.blue,
                  title: 'Fields',
                  trailing: _value(
                    context,
                    '${table.fields.where((field) => !layout.hidden.contains(field.id)).length} shown',
                  ),
                  onTap: () => showFields(context, handle, layoutID),
                ),
                SettingsItem(
                  icon: HugeIcons.strokeRoundedFilterHorizontal,
                  tint: colors.accentOrange,
                  title: 'Filters',
                  trailing: _value(
                    context,
                    layout.filters.isEmpty
                        ? 'None'
                        : '${layout.filters.length}',
                  ),
                  onTap: () => showFilters(context, handle, layoutID),
                ),
                SettingsItem(
                  icon: HugeIcons.strokeRoundedSorting05,
                  tint: colors.green,
                  title: 'Sorting',
                  trailing: _value(
                    context,
                    layout.sortings.isEmpty
                        ? 'None'
                        : layout.sortings
                              .map((sorting) => fieldName(table, sorting.field))
                              .join(', '),
                  ),
                  onTap: () => showSortings(context, handle, layoutID),
                ),
              ],
            ),
            const SizedBox(height: 12),
            MenuGroupComponent(
              items: [
                SettingsItem(
                  icon: HugeIcons.strokeRoundedCopy01,
                  tint: colors.accentTeal,
                  title: 'Duplicate view',
                  showChevron: false,
                  onTap: () {
                    final copy = TableLayout.fromJson({
                      ...layout.toJson(),
                      'id': TableLayout(name: '').id,
                      'name': '${layout.name} copy',
                    });
                    next = copy.id;
                    Navigator.of(context).pop();
                    handle.table = table.withLayout(copy);
                  },
                ),
                if (table.layouts.length > 1)
                  SettingsItem(
                    icon: HugeIcons.strokeRoundedDelete02,
                    tint: colors.warning,
                    title: 'Delete view',
                    subtitle: 'The entries stay',
                    isDestructive: true,
                    showChevron: false,
                    onTap: () {
                      Navigator.of(context).pop();
                      final layouts = [
                        for (final other in table.layouts)
                          if (other.id != layoutID) other,
                      ];
                      next = layouts.first.id;
                      handle.table = table.copyWith(layouts: layouts);
                    },
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  });
  return next;
}
