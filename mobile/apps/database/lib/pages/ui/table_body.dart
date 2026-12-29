import 'dart:async';
import 'dart:math' as math;

import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:flutter/services.dart';
import 'package:database/pages/model/page_content.dart';
import 'package:database/pages/model/smart_table.dart';
import 'package:database/pages/ui/entry_screen.dart';
import 'package:database/pages/ui/icon_picker.dart';
import 'package:database/pages/ui/media_blocks.dart';
import 'package:database/pages/ui/table_settings.dart';
import 'package:database/pages/ui/table_values.dart';
import 'package:material_ui/material_ui.dart';

/// A page that is a smart table: its header, its views, and the entries as the chosen view shows
/// them.
class TableBody extends StatefulWidget {
  const TableBody({
    super.key,
    required this.page,
    required this.isLocked,
    required this.header,
    required this.onChanged,
    required this.controller,
  });

  final PageContent page;
  final bool isLocked;
  final Widget header;
  final ValueChanged<SmartTable> onChanged;
  final ScrollController controller;

  @override
  State<TableBody> createState() => _TableBodyState();
}

class _TableBodyState extends State<TableBody> {
  late final _handle = TableHandle(
    widget.page.table!,
    page: widget.page.id,
    onChanged: widget.onChanged,
  )..addListener(() => setState(() {}));

  /// Remembered as long as the app runs.
  static final Map<String, String> _lastLayouts = {};

  late String _layoutID = widget.page.table!
      .layout(_lastLayouts[widget.page.id])
      .id;
  final _search = TextEditingController();
  bool _isSearching = false;
  late DateTime _month = () {
    final now = DateTime.now();
    return DateTime(now.year, now.month);
  }();
  final _sideways = ScrollController();

  @override
  void dispose() {
    _handle.dispose();
    _search.dispose();
    _sideways.dispose();
    super.dispose();
  }

  SmartTable get _table => _handle.table;

  TableLayout get _layout => _table.layout(_layoutID);

  void _showLayout(String id) {
    _lastLayouts[widget.page.id] = id;
    setState(() => _layoutID = id);
  }

  Future<void> _open(Entry entry, {bool isNew = false}) => openEntry(
    context,
    _handle,
    entry.id,
    isLocked: widget.isLocked,
    isNew: isNew,
  );

  Future<void> _add({Map<String, Object?> values = const {}}) async {
    final entry = _handle.add(_layout, values: values);
    await _open(entry, isNew: true);
  }

  List<Field> _fieldsOf(TableLayout layout) => [
    for (final field in _table.fields)
      if (!layout.hidden.contains(field.id)) field,
  ];

  @override
  Widget build(BuildContext context) {
    final layout = _layout;
    final entries = _table.shown(layout, search: _search.text);
    final bottom = MediaQuery.viewPaddingOf(context).bottom;
    final body = switch (layout.type) {
      ViewType.table => _tableSlivers(layout, entries),
      ViewType.board => [
        SliverToBoxAdapter(
          child: _Board(
            handle: _handle,
            layout: layout,
            entries: entries,
            fields: _fieldsOf(layout),
            isLocked: widget.isLocked,
            onOpen: _open,
            onAdd: (values) => _add(values: values),
          ),
        ),
      ],
      ViewType.list => [_list(layout, entries)],
      ViewType.gallery => [_gallery(layout, entries)],
      ViewType.calendar => [
        SliverToBoxAdapter(child: _calendar(layout, entries)),
      ],
    };
    final page = CustomScrollView(
      controller: widget.controller,
      slivers: [
        SliverToBoxAdapter(child: widget.header),
        SliverToBoxAdapter(child: _views(layout)),
        ...body,
        if (entries.isEmpty && layout.type != ViewType.calendar)
          SliverToBoxAdapter(child: _nothing(layout)),
        SliverToBoxAdapter(child: SizedBox(height: 110 + bottom)),
      ],
    );
    return Stack(
      children: [
        Positioned.fill(
          child: layout.type == ViewType.table
              ? _Sideways(
                  controller: _sideways,
                  width:
                      _columns(
                        layout,
                      ).fold<double>(0, (sum, c) => sum + c.width) +
                      _addWidth,
                  child: page,
                )
              : page,
        ),
        if (!widget.isLocked)
          Positioned(
            right: 20,
            bottom: 18 + bottom,
            child: RoundButtonComponent(
              size: 60,
              isFilled: true,
              tooltip: 'New entry',
              icon: HugeIcon(
                icon: HugeIcons.strokeRoundedPlusSign,
                size: 27,
                strokeWidth: 2.1,
                color: context.componentColors.onPrimary,
              ),
              onTap: _add,
            ),
          ),
      ],
    );
  }

  Widget _nothing(TableLayout layout) {
    final isFiltered = _search.text.isNotEmpty || layout.filters.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(40, 34, 40, 0),
      child: Text(
        isFiltered && _table.entries.isNotEmpty
            ? 'Nothing fits. The filters of this view hide ${_table.entries.length} entries.'
            : 'Tap + to add the first entry. Each one is a page of its own.',
        textAlign: TextAlign.center,
        style: TextStyles.body.copyWith(
          color: context.componentColors.textLight,
        ),
      ),
    );
  }

  // The views, and what can be done with them

  Widget _views(TableLayout layout) {
    final colors = context.componentColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 48,
          child: Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
                  child: Row(
                    children: [
                      for (final other in _table.layouts)
                        _Chip(
                          key: ValueKey(other.id),
                          icon: iconOfView(other.type),
                          label: other.name,
                          isChosen: other.id == layout.id,
                          onTap: () => other.id == layout.id && !widget.isLocked
                              ? unawaited(_editLayout())
                              : _showLayout(other.id),
                          onLongPress: widget.isLocked
                              ? null
                              : () {
                                  _showLayout(other.id);
                                  unawaited(_editLayout());
                                },
                        ),
                      if (!widget.isLocked)
                        _Chip(
                          icon: HugeIcons.strokeRoundedPlusSign,
                          label: null,
                          isChosen: false,
                          onTap: () async {
                            final added = await addLayout(context, _handle);
                            if (added != null && mounted) _showLayout(added.id);
                          },
                        ),
                    ],
                  ),
                ),
              ),
              _SmallTool(
                icon: HugeIcons.strokeRoundedSearch01,
                label: 'Search',
                isOn: _isSearching,
                onTap: () => setState(() {
                  _isSearching = !_isSearching;
                  if (!_isSearching) _search.clear();
                }),
              ),
              if (!widget.isLocked)
                _SmallTool(
                  icon: HugeIcons.strokeRoundedSettings02,
                  label: 'View',
                  isOn: layout.filters.isNotEmpty || layout.sortings.isNotEmpty,
                  onTap: _editLayout,
                ),
              const SizedBox(width: 12),
            ],
          ),
        ),
        if (_isSearching)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
            child: TextInputComponent(
              controller: _search,
              hintText: 'Search in this table',
              autofocus: true,
              autocorrect: false,
              isClearable: true,
              onChanged: (_) => setState(() {}),
            ),
          ),
        if (layout.filters.isNotEmpty || layout.sortings.isNotEmpty)
          SizedBox(
            height: 38,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              children: [
                for (final sorting in layout.sortings)
                  _Note(
                    text:
                        '${sorting.isDescending ? '↓' : '↑'} ${fieldName(_table, sorting.field)}',
                    color: colors.blue,
                    onTap: widget.isLocked
                        ? null
                        : () => showSortings(context, _handle, layout.id),
                  ),
                for (final filter in layout.filters)
                  _Note(
                    text: describeFilter(_table, filter),
                    color: colors.accentOrange,
                    onTap: widget.isLocked
                        ? null
                        : () => showFilters(context, _handle, layout.id),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 6),
      ],
    );
  }

  Future<void> _editLayout() async {
    final next = await editLayout(context, _handle, _layoutID);
    if (next != null && mounted) _showLayout(next);
  }

  // Table

  static const _rowHeight = 46.0;
  static const _addWidth = 52.0;

  List<({Field? field, double width})> _columns(TableLayout layout) => [
    (field: null, width: layout.widths[nameField] ?? 178),
    for (final field in _fieldsOf(layout))
      (
        field: field,
        width:
            layout.widths[field.id] ??
            switch (field.type) {
              FieldType.checkbox => 92,
              FieldType.number => 116,
              FieldType.date || FieldType.status || FieldType.select => 138,
              _ => 156,
            },
      ),
  ];

  List<Widget> _tableSlivers(TableLayout layout, List<Entry> entries) {
    final colors = context.componentColors;
    final columns = _columns(layout);
    final line = BorderSide(color: colors.textBase.withValues(alpha: .09));
    Widget cell(
      double width, {
      required Widget? child,
      required VoidCallback? onTap,
      bool isLast = false,
      VoidCallback? onLongPress,
    }) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        width: width,
        height: _rowHeight,
        alignment: AlignmentDirectional.centerStart,
        padding: const EdgeInsets.symmetric(horizontal: 11),
        decoration: BoxDecoration(
          border: BorderDirectional(
            bottom: line,
            end: isLast ? BorderSide.none : line,
          ),
        ),
        child: child,
      ),
    );

    Widget heading(({Field? field, double width}) column) {
      final id = column.field?.id ?? nameField;
      return Stack(
        children: [
          cell(
            column.width,
            onTap: widget.isLocked
                ? null
                : () => editField(context, _handle, layout.id, id),
            child: Row(
              children: [
                HugeIcon(
                  icon: iconOfField(column.field?.type),
                  size: 15,
                  color: colors.textLight,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    column.field?.name ?? 'Name',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyles.miniBold.copyWith(
                      color: colors.textLight,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (!widget.isLocked)
            // The right edge can be dragged
            PositionedDirectional(
              end: 0,
              top: 0,
              bottom: 0,
              child: _Widen(
                onWiden: (by) {
                  final layout = _layout;
                  final width = (column.width + by).clamp(72.0, 480.0);
                  _handle.table = _table.withLayout(
                    layout.copyWith(widths: {...layout.widths, id: width}),
                  );
                },
              ),
            ),
        ],
      );
    }

    return [
      SliverToBoxAdapter(
        child: _WideRow(
          controller: _sideways,
          height: _rowHeight,
          first: heading(columns.first),
          rest: [
            for (final column in columns.skip(1)) heading(column),
            if (!widget.isLocked)
              cell(
                _addWidth,
                isLast: true,
                onTap: () => addField(context, _handle),
                child: HugeIcon(
                  icon: HugeIcons.strokeRoundedPlusSign,
                  size: 19,
                  color: colors.textLight,
                ),
              ),
          ],
        ),
      ),
      SliverFixedExtentList.builder(
        itemExtent: _rowHeight,
        itemCount: entries.length,
        itemBuilder: (context, i) {
          final entry = entries[i];
          return _WideRow(
            key: ValueKey(entry.id),
            controller: _sideways,
            height: _rowHeight,
            first: cell(
              columns.first.width,
              onTap: () => _open(entry),
              onLongPress: widget.isLocked ? null : () => _entryMenu(entry),
              child: Row(
                children: [
                  if (entry.icon.isNotEmpty) ...[
                    IconView(icon: entry.icon, size: 19),
                    const SizedBox(width: 6),
                  ],
                  Expanded(
                    child: Text(
                      entry.name.isEmpty ? 'Untitled' : entry.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyles.bodyBold.copyWith(
                        fontSize: 15,
                        color: entry.name.isEmpty
                            ? colors.textLighter
                            : colors.textBase,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            rest: [
              for (final (field: field, :width) in columns.skip(1))
                cell(
                  width,
                  onTap: widget.isLocked || field!.type.isAutomatic
                      ? null
                      : () => editValue(context, _handle, entry.id, field.id),
                  child: valueView(context, field!, entry),
                ),
            ],
          );
        },
      ),
      if (entries.isNotEmpty)
        SliverToBoxAdapter(
          child: _WideRow(
            controller: _sideways,
            height: _rowHeight,
            first: _sumCell(layout, columns.first, entries),
            rest: [
              for (final column in columns.skip(1))
                _sumCell(layout, column, entries),
            ],
          ),
        ),
    ];
  }

  Widget _sumCell(
    TableLayout layout,
    ({Field? field, double width}) column,
    List<Entry> entries,
  ) {
    final colors = context.componentColors;
    final id = column.field?.id ?? nameField;
    final sum = layout.sums[id] ?? Sum.none;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.isLocked
          ? null
          : () => editSum(context, _handle, layout.id, id),
      child: Container(
        width: column.width,
        height: _rowHeight,
        alignment: AlignmentDirectional.centerEnd,
        padding: const EdgeInsets.symmetric(horizontal: 11),
        child: sum == Sum.none
            ? widget.isLocked
                  ? null
                  : Text(
                      'Calculate',
                      style: TextStyles.tiny.copyWith(
                        color: colors.textLighter,
                      ),
                    )
            : Text.rich(
                TextSpan(
                  children: [
                    // The number is what counts if there is no room for both.
                    if (column.width >= 112)
                      TextSpan(
                        text: '${sum.label}  ',
                        style: TextStyles.tiny.copyWith(
                          color: colors.textLight,
                        ),
                      ),
                    TextSpan(
                      text: SmartTable.summary(sum, column.field, entries),
                    ),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyles.miniBold.copyWith(
                  fontSize: 14,
                  color: colors.textBase,
                ),
              ),
      ),
    );
  }

  Future<void> _entryMenu(Entry entry) async {
    unawaited(HapticFeedback.mediumImpact());
    await showEntryMenu(context, _handle, entry.id);
  }

  // List and gallery

  Widget _list(TableLayout layout, List<Entry> entries) {
    final colors = context.componentColors;
    final fields = _fieldsOf(layout);
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverList.builder(
        itemCount: entries.length,
        itemBuilder: (context, i) {
          final entry = entries[i];
          final values = [
            for (final field in fields)
              if (field.type != FieldType.checkbox)
                ?valueView(context, field, entry, size: 13),
          ];
          return GestureDetector(
            key: ValueKey(entry.id),
            behavior: HitTestBehavior.opaque,
            onTap: () => _open(entry),
            onLongPress: widget.isLocked ? null : () => _entryMenu(entry),
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              decoration: BoxDecoration(
                color: colors.fillLight,
                borderRadius: BorderRadius.vertical(
                  top: Radius.circular(i == 0 ? Radii.button : 0),
                  bottom: Radius.circular(
                    i == entries.length - 1 ? Radii.button : 0,
                  ),
                ),
                border: i == entries.length - 1
                    ? null
                    : Border(
                        bottom: BorderSide(
                          color: colors.textBase.withValues(alpha: .07),
                        ),
                      ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PageIcon(icon: entry.icon, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          entry.name.isEmpty ? 'Untitled' : entry.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyles.bodyBold.copyWith(
                            color: entry.name.isEmpty
                                ? colors.textLighter
                                : colors.textBase,
                          ),
                        ),
                        if (values.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 5),
                            child: Wrap(
                              spacing: 9,
                              runSpacing: 5,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: values,
                            ),
                          ),
                      ],
                    ),
                  ),
                  for (final field in fields)
                    if (field.type == FieldType.checkbox)
                      Padding(
                        padding: const EdgeInsets.only(left: 10, top: 2),
                        child: GestureDetector(
                          onTap: widget.isLocked
                              ? null
                              : () => editValue(
                                  context,
                                  _handle,
                                  entry.id,
                                  field.id,
                                ),
                          child: valueView(context, field, entry),
                        ),
                      ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _gallery(TableLayout layout, List<Entry> entries) => SliverPadding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    sliver: SliverGrid.builder(
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 210,
        mainAxisExtent: 196,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
      ),
      itemCount: entries.length,
      itemBuilder: (context, i) {
        final colors = context.componentColors;
        final entry = entries[i];
        return LiquidPress(
          key: ValueKey(entry.id),
          onTap: () => _open(entry),
          growth: 3,
          child: GestureDetector(
            onLongPress: widget.isLocked ? null : () => _entryMenu(entry),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: colors.fillLight,
                borderRadius: BorderRadius.circular(20),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: 92,
                      width: double.infinity,
                      child: entry.cover.isNotEmpty
                          ? CoverView(cover: entry.cover)
                          : ColoredBox(
                              color: colors.primary.withValues(alpha: .08),
                              child: Center(
                                child: PageIcon(icon: entry.icon, size: 38),
                              ),
                            ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                      child: Text.rich(
                        namedSpan(
                          entry.cover.isEmpty ? '' : entry.icon,
                          entry.name,
                          size: 14,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyles.miniBold.copyWith(
                          fontSize: 14,
                          color: colors.textBase,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 5, 12, 8),
                        child: ClipRect(
                          child: Wrap(
                            spacing: 7,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              for (final field in _fieldsOf(layout))
                                if (field.type != FieldType.checkbox)
                                  ?valueView(context, field, entry, size: 12.5),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    ),
  );

  // Calendar

  Widget _calendar(TableLayout layout, List<Entry> entries) {
    final colors = context.componentColors;
    final field = _table.dateField(layout);
    if (field == null) {
      return _nothing(layout);
    }
    final today = DateValue.dayOf(DateTime.now());
    final times = [
      for (final entry in entries)
        if (SmartTable.timeOf(field, entry) case final time?) (entry, time),
    ];
    final loose = entries.length - times.length;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Column(
        children: [
          MonthView(
            month: _month,
            onMonth: (month) => setState(() => _month = month),
            dayBuilder: (context, day, isOutside) {
              final here = [
                for (final (entry, time) in times)
                  if (time.covers(day)) entry,
              ];
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _openDay(field, day),
                child: Container(
                  height: 82,
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(
                        color: colors.textBase.withValues(alpha: .08),
                      ),
                    ),
                  ),
                  padding: const EdgeInsets.fromLTRB(1.5, 3, 1.5, 0),
                  child: Column(
                    children: [
                      Container(
                        width: 23,
                        height: 23,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: day == today ? colors.primary : null,
                        ),
                        child: Text(
                          '${day.day}',
                          style: TextStyles.mini.copyWith(
                            fontWeight: day == today ? FontWeight.w700 : null,
                            color: day == today
                                ? colors.onPrimary
                                : isOutside
                                ? colors.textLighter
                                : colors.textBase,
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      for (final entry in here.take(here.length > 3 ? 2 : 3))
                        Container(
                          height: 14,
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 1.5),
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          alignment: AlignmentDirectional.centerStart,
                          decoration: BoxDecoration(
                            color: colors.primary.withValues(alpha: .15),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            entry.name.isEmpty ? 'Untitled' : entry.name,
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.clip,
                            textScaler: TextScaler.noScaling,
                            style: TextStyles.tiny.copyWith(
                              fontSize: 9.5,
                              color: colors.textBase,
                            ),
                          ),
                        ),
                      if (here.length > 3)
                        Text(
                          '+${here.length - 2}',
                          textScaler: TextScaler.noScaling,
                          style: TextStyles.tiny.copyWith(
                            fontSize: 9.5,
                            color: colors.textLight,
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
          if (loose > 0)
            Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                loose == 1
                    ? '1 entry has no date'
                    : '$loose entries have no date',
                style: TextStyles.mini.copyWith(color: colors.textLight),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _openDay(Field field, DateTime day) async {
    final layout = _layout;
    final here = [
      for (final entry in _table.shown(layout, search: _search.text))
        if (SmartTable.timeOf(field, entry)?.covers(day) ?? false) entry,
    ];
    final canAdd = !widget.isLocked && field.type == FieldType.date;
    final values = {field.id: DateValue(day).toJson()};
    if (here.isEmpty) {
      if (canAdd) await _add(values: values);
      return;
    }
    final chosen = await showBottomSheetComponent<String>(
      context: context,
      builder: (context) => BottomSheetComponent(
        title: DateValue(day).show(),
        content: MenuGroupComponent(
          items: [
            for (final entry in here)
              MenuComponent(
                title: entry.name.isEmpty ? 'Untitled' : entry.name,
                leading: PageIcon(icon: entry.icon, size: 22),
                onTap: () => Navigator.of(context).pop(entry.id),
              ),
          ],
        ),
        actions: [
          if (canAdd)
            ButtonComponent(
              label: 'New entry on this day',
              shouldSurfaceExecutionStates: false,
              onTap: () => Navigator.of(context).pop(''),
            ),
        ],
      ),
    );
    if (chosen == null || !mounted) return;
    if (chosen.isEmpty) return _add(values: values);
    if (_table.entry(chosen) case final entry?) await _open(entry);
  }
}

class _Chip extends StatefulWidget {
  const _Chip({
    super.key,
    required this.icon,
    required this.label,
    required this.isChosen,
    required this.onTap,
    this.onLongPress,
  });

  final List<List<dynamic>> icon;
  final String? label;
  final bool isChosen;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  State<_Chip> createState() => _ChipState();
}

class _ChipState extends State<_Chip> {
  @override
  void initState() {
    super.initState();
    if (widget.isChosen) _comeIntoSight();
  }

  @override
  void didUpdateWidget(_Chip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isChosen && !oldWidget.isChosen) _comeIntoSight();
  }

  void _comeIntoSight() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted) return;
    // Only sideways: the page itself stays where it is.
    unawaited(
      Scrollable.of(context).position.ensureVisible(
        context.findRenderObject()!,
        alignment: .5,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      ),
    );
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final color = widget.isChosen ? colors.textBase : colors.textLight;
    return Semantics(
      button: true,
      selected: widget.isChosen,
      label: widget.label ?? 'New view',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        child: Container(
          alignment: Alignment.center,
          margin: const EdgeInsets.only(right: 4),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: widget.isChosen ? colors.fillLight : null,
            borderRadius: BorderRadius.circular(20),
            boxShadow: widget.isChosen
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: .07),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Row(
            children: [
              HugeIcon(
                icon: widget.icon,
                size: 17,
                color: color,
                strokeWidth: 1.9,
              ),
              if (widget.label case final label?) ...[
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyles.miniBold.copyWith(
                    fontSize: 14,
                    color: color,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SmallTool extends StatelessWidget {
  const _SmallTool({
    required this.icon,
    required this.label,
    required this.isOn,
    required this.onTap,
  });

  final List<List<dynamic>> icon;
  final String label;
  final bool isOn;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: HugeIcon(
          icon: icon,
          size: 20,
          strokeWidth: 1.9,
          color: isOn
              ? context.componentColors.primary
              : context.componentColors.textLight,
        ),
      ),
    ),
  );
}

class _Note extends StatelessWidget {
  const _Note({required this.text, required this.color, required this.onTap});

  final String text;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      alignment: Alignment.center,
      margin: const EdgeInsets.only(right: 6),
      padding: const EdgeInsets.symmetric(horizontal: 11),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .13),
        borderRadius: BorderRadius.circular(15),
      ),
      child: Text(
        text,
        style: TextStyles.mini.copyWith(
          color: Color.lerp(color, context.componentColors.textBase, .35),
        ),
      ),
    ),
  );
}

/// Lets a page that scrolls down also scroll sideways, for [_WideRow]s in it.
class _Sideways extends StatelessWidget {
  const _Sideways({
    required this.controller,
    required this.width,
    required this.child,
  });

  final ScrollController controller;
  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => Scrollable(
      axisDirection: AxisDirection.right,
      controller: controller,
      physics: const ClampingScrollPhysics(),
      excludeFromSemantics: true,
      viewportBuilder: (context, offset) {
        offset
          ..applyViewportDimension(box.maxWidth)
          ..applyContentDimensions(0, math.max(0, width - box.maxWidth));
        return child;
      },
    ),
  );
}

/// A row that is wider than the screen. Its first cell stays where it is.
class _WideRow extends StatelessWidget {
  const _WideRow({
    super.key,
    required this.controller,
    required this.height,
    required this.first,
    required this.rest,
  });

  final ScrollController controller;
  final double height;
  final Widget first;
  final List<Widget> rest;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return SizedBox(
      height: height,
      child: ClipRect(
        child: Row(
          children: [
            ListenableBuilder(
              listenable: controller,
              builder: (context, child) => DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.backgroundBase,
                  boxShadow: controller.hasClients && controller.offset > 1
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: .10),
                            blurRadius: 8,
                          ),
                        ]
                      : null,
                ),
                child: child,
              ),
              child: first,
            ),
            Expanded(
              child: ClipRect(
                child: OverflowBox(
                  alignment: AlignmentDirectional.centerStart,
                  minWidth: 0,
                  maxWidth: double.infinity,
                  child: ListenableBuilder(
                    listenable: controller,
                    builder: (context, child) => Transform.translate(
                      offset: Offset(
                        controller.hasClients ? -controller.offset : 0,
                        0,
                      ),
                      child: child,
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: rest),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Widen extends StatefulWidget {
  const _Widen({required this.onWiden});

  final ValueChanged<double> onWiden;

  @override
  State<_Widen> createState() => _WidenState();
}

class _WidenState extends State<_Widen> {
  bool _isHeld = false;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onHorizontalDragStart: (_) => setState(() => _isHeld = true),
    onHorizontalDragUpdate: (details) => widget.onWiden(details.delta.dx),
    onHorizontalDragEnd: (_) => setState(() => _isHeld = false),
    onHorizontalDragCancel: () => setState(() => _isHeld = false),
    child: SizedBox(
      width: 16,
      child: Align(
        alignment: AlignmentDirectional.centerEnd,
        child: Container(
          width: _isHeld ? 3 : 0,
          color: context.componentColors.primary,
        ),
      ),
    ),
  );
}

/// A column for every option, with the entries as cards that can be dragged from one to another.
class _Board extends StatefulWidget {
  const _Board({
    required this.handle,
    required this.layout,
    required this.entries,
    required this.fields,
    required this.isLocked,
    required this.onOpen,
    required this.onAdd,
  });

  final TableHandle handle;
  final TableLayout layout;
  final List<Entry> entries;
  final List<Field> fields;
  final bool isLocked;
  final void Function(Entry entry) onOpen;
  final void Function(Map<String, Object?> values) onAdd;

  @override
  State<_Board> createState() => _BoardState();
}

class _BoardState extends State<_Board> {
  final _scroll = ScrollController();
  Timer? _edge;
  double _speed = 0;

  @override
  void dispose() {
    _edge?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  /// Scrolls on while a card is held at the side of the screen.
  void _onDrag(DragUpdateDetails details) {
    final width = MediaQuery.sizeOf(context).width;
    final x = details.globalPosition.dx;
    _speed = x > width - 46
        ? 9
        : x < 46
        ? -9
        : 0;
    if (_speed == 0) return _stop();
    _edge ??= Timer.periodic(const Duration(milliseconds: 16), (_) {
      if (!_scroll.hasClients) return;
      _scroll.jumpTo(
        (_scroll.offset + _speed).clamp(0, _scroll.position.maxScrollExtent),
      );
    });
  }

  void _stop() {
    _edge?.cancel();
    _edge = null;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final group = widget.handle.table.groupField(widget.layout);
    if (group == null) return const SizedBox.shrink();
    final columns = <(Option?, List<Entry>)>[
      for (final option in group.options)
        (
          option,
          [
            for (final entry in widget.entries)
              if (entry.values[group.id] == option.id) entry,
          ],
        ),
    ];
    final loose = [
      for (final entry in widget.entries)
        if (group.option(entry.values[group.id]) == null) entry,
    ];
    if (loose.isNotEmpty) columns.insert(0, (null, loose));
    return SingleChildScrollView(
      controller: _scroll,
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (option, entries) in columns)
            DragTarget<String>(
              onWillAcceptWithDetails: (details) =>
                  !entries.any((entry) => entry.id == details.data),
              onAcceptWithDetails: (details) =>
                  widget.handle.setValue(details.data, group.id, option?.id),
              builder: (context, incoming, _) => AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 256,
                margin: const EdgeInsets.symmetric(horizontal: 5),
                padding: const EdgeInsets.fromLTRB(9, 10, 9, 9),
                decoration: BoxDecoration(
                  color: incoming.isEmpty
                      ? colors.textBase.withValues(alpha: .045)
                      : colors.primary.withValues(alpha: .13),
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(3, 0, 3, 9),
                      child: Row(
                        children: [
                          Flexible(
                            child: OptionChip(
                              option:
                                  option ??
                                  Option(
                                    name: 'No ${group.name.toLowerCase()}',
                                    color: 'grey',
                                  ),
                              hasDot: group.type == FieldType.status,
                              isLarge: true,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${entries.length}',
                            style: TextStyles.mini.copyWith(
                              color: colors.textLight,
                            ),
                          ),
                        ],
                      ),
                    ),
                    for (final entry in entries) _card(entry, group),
                    if (!widget.isLocked)
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => widget.onAdd({group.id: ?option?.id}),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(6, 7, 6, 5),
                          child: Row(
                            children: [
                              HugeIcon(
                                icon: HugeIcons.strokeRoundedPlusSign,
                                size: 17,
                                color: colors.textLight,
                              ),
                              const SizedBox(width: 7),
                              Text(
                                'New',
                                style: TextStyles.body.copyWith(
                                  fontSize: 15,
                                  color: colors.textLight,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _card(Entry entry, Field group) {
    final colors = context.componentColors;
    final values = [
      for (final field in widget.fields)
        if (field.id != group.id &&
            (field.type != FieldType.checkbox ||
                entry.values[field.id] == true))
          ?valueView(context, field, entry, size: 13),
    ];
    final card = Container(
      width: 238,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
      decoration: BoxDecoration(
        color: colors.fillLight,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .05),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            namedSpan(entry.icon, entry.name, size: 15),
            style: TextStyles.bodyBold.copyWith(
              fontSize: 15,
              color: entry.name.isEmpty ? colors.textLighter : colors.textBase,
            ),
          ),
          if (values.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 7),
              child: Wrap(
                spacing: 7,
                runSpacing: 5,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: values,
              ),
            ),
        ],
      ),
    );
    final tappable = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => widget.onOpen(entry),
      child: card,
    );
    if (widget.isLocked) return tappable;
    return LongPressDraggable<String>(
      key: ValueKey(entry.id),
      data: entry.id,
      hapticFeedbackOnStart: true,
      onDragUpdate: _onDrag,
      onDragEnd: (_) => _stop(),
      onDraggableCanceled: (_, _) => _stop(),
      feedback: Transform.rotate(
        angle: .035,
        child: Material(
          type: MaterialType.transparency,
          child: InheritedTheme.captureAll(context, card),
        ),
      ),
      childWhenDragging: Opacity(opacity: .3, child: card),
      child: tappable,
    );
  }
}
