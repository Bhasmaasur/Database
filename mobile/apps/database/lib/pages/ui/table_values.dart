import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart'
    show
        CupertinoDatePicker,
        CupertinoDatePickerMode,
        CupertinoTextThemeData,
        CupertinoTheme,
        CupertinoThemeData;
import 'package:database/pages/model/smart_table.dart';
import 'package:database/pages/model/styled_text.dart';
import 'package:database/pages/ui/page_style.dart';
import 'package:database/services/web_policy.dart';
import 'package:database/ui/components/text_input_sheet.dart';
import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:vault_ui/utils/toast_util.dart';

/// The smart table of an open page. All views of it and the pages of its entries change it here.
class TableHandle extends ChangeNotifier {
  TableHandle(this._table, {required this.page, required this.onChanged});

  SmartTable _table;

  /// The ID of the page that it is in.
  final String page;
  final ValueChanged<SmartTable> onChanged;

  bool _isDisposed = false;

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }

  SmartTable get table => _table;

  set table(SmartTable table) {
    if (_isDisposed) return;
    _table = table;
    onChanged(table);
    notifyListeners();
  }

  void setValue(String entry, String field, Object? value) {
    final current = _table.entry(entry);
    if (current != null) save(current.withValue(field, value));
  }

  /// Takes over a changed entry, and notes the time.
  void save(Entry entry) => table = _table.withEntry(
    entry.copyWith(edited: DateTime.now().millisecondsSinceEpoch),
  );

  Entry add(TableLayout layout, {Map<String, Object?> values = const {}}) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final entry = Entry(
      values: {..._table.valuesFor(layout), ...values},
      created: now,
    );
    table = _table.withEntry(entry);
    return entry;
  }
}

List<List<dynamic>> iconOfField(FieldType? type) => switch (type) {
  null => HugeIcons.strokeRoundedText,
  FieldType.text => HugeIcons.strokeRoundedTextSquare,
  FieldType.number => HugeIcons.strokeRoundedCalculator,
  FieldType.select => HugeIcons.strokeRoundedCheckmarkCircle02,
  FieldType.tags => HugeIcons.strokeRoundedTags,
  FieldType.status => HugeIcons.strokeRoundedProgress02,
  FieldType.date => HugeIcons.strokeRoundedCalendar03,
  FieldType.checkbox => HugeIcons.strokeRoundedCheckmarkSquare01,
  FieldType.url => HugeIcons.strokeRoundedLink01,
  FieldType.email => HugeIcons.strokeRoundedMail01,
  FieldType.phone => HugeIcons.strokeRoundedCall02,
  FieldType.created => HugeIcons.strokeRoundedClock01,
  FieldType.edited => HugeIcons.strokeRoundedClock03,
};

List<List<dynamic>> iconOfView(ViewType type) => switch (type) {
  ViewType.table => HugeIcons.strokeRoundedGridTable,
  ViewType.board => HugeIcons.strokeRoundedKanban,
  ViewType.list => HugeIcons.strokeRoundedLeftToRightListDash,
  ViewType.calendar => HugeIcons.strokeRoundedCalendar03,
  ViewType.gallery => HugeIcons.strokeRoundedGridView,
};

/// The name of an option on its colour.
class OptionChip extends StatelessWidget {
  const OptionChip({
    super.key,
    required this.option,
    this.hasDot = false,
    this.isLarge = false,
  });

  final Option option;

  /// For a status
  final bool hasDot;
  final bool isLarge;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final style = PageStyle(
      colors: colors,
      isDark: Theme.of(context).brightness == Brightness.dark,
    );
    final color = PageColor.of(option.color) ?? PageColor.grey;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: style.ground(color),
        borderRadius: BorderRadius.circular(hasDot ? 20 : 7),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: isLarge ? 10 : 7,
          vertical: isLarge ? 4 : 2,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (hasDot) ...[
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: style.ink(color),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 5),
            ],
            Flexible(
              child: Text(
                option.name.isEmpty ? '–' : option.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyles.mini.copyWith(
                  fontSize: isLarge ? 14.5 : 12.5,
                  fontWeight: FontWeight.w500,
                  color: Color.lerp(style.ink(color), colors.textBase, .45),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The value of a field on one line. Null if there is none.
Widget? valueView(
  BuildContext context,
  Field field,
  Entry entry, {
  double size = 14,
  bool wraps = false,
}) {
  final colors = context.componentColors;
  if (field.type == FieldType.checkbox) {
    final isOn = entry.values[field.id] == true;
    return CheckMark(isOn: isOn);
  }
  if (field.type.hasOptions) {
    final options = SmartTable.optionsOf(field, entry);
    if (options.isEmpty) return null;
    final chips = [
      for (final option in options)
        OptionChip(option: option, hasDot: field.type == FieldType.status),
    ];
    if (wraps) return Wrap(spacing: 5, runSpacing: 5, children: chips);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const NeverScrollableScrollPhysics(),
      child: Row(
        children: [
          for (final chip in chips) ...[chip, const SizedBox(width: 4)],
        ],
      ),
    );
  }
  final text = SmartTable.plainValue(field, entry);
  if (text.isEmpty) return null;
  final isLink =
      field.type == FieldType.url ||
      field.type == FieldType.email ||
      field.type == FieldType.phone;
  return Text(
    field.type == FieldType.url
        ? text.replaceFirst(RegExp('^https?://(www[.])?'), '')
        : text,
    maxLines: wraps ? 6 : 1,
    overflow: TextOverflow.ellipsis,
    style: TextStyles.body.copyWith(
      fontSize: size,
      color: colors.textBase,
      decoration: isLink ? TextDecoration.underline : null,
      decorationColor: colors.textBase.withValues(alpha: .25),
      fontFeatures: field.type == FieldType.number
          ? const [FontFeature.tabularFigures()]
          : null,
    ),
  );
}

class CheckMark extends StatelessWidget {
  const CheckMark({super.key, required this.isOn, this.size = 20});

  final bool isOn;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: isOn ? colors.primary : Colors.transparent,
        borderRadius: BorderRadius.circular(size * .32),
        border: Border.all(
          color: isOn ? colors.primary : colors.textLighter,
          width: 1.6,
        ),
      ),
      child: isOn
          ? Icon(Icons.check_rounded, size: size * .76, color: colors.onPrimary)
          : null,
    );
  }
}

/// Changes the value of a field, with what fits to its type.
Future<void> editValue(
  BuildContext context,
  TableHandle handle,
  String entry,
  String fieldID,
) async {
  final field = handle.table.field(fieldID);
  final current = handle.table.entry(entry);
  if (field == null || current == null) return;
  switch (field.type) {
    case FieldType.created || FieldType.edited:
      return;
    case FieldType.checkbox:
      handle.setValue(entry, fieldID, current.values[fieldID] != true);
    case FieldType.select || FieldType.status || FieldType.tags:
      await showBottomSheetComponent<void>(
        context: context,
        builder: (_) =>
            _OptionSheet(handle: handle, entry: entry, field: fieldID),
      );
    case FieldType.date:
      final chosen = await pickDate(
        context,
        title: field.name,
        value: DateValue.of(current.values[fieldID]),
      );
      if (chosen != null) {
        handle.setValue(entry, fieldID, chosen.value?.toJson());
      }
    case FieldType.text ||
        FieldType.number ||
        FieldType.url ||
        FieldType.email ||
        FieldType.phone:
      await showBottomSheetComponent<void>(
        context: context,
        builder: (_) => _WordsSheet(
          field: field,
          value: current.values[fieldID],
          onChanged: (value) => handle.setValue(entry, fieldID, value),
        ),
      );
  }
}

class _WordsSheet extends StatefulWidget {
  const _WordsSheet({
    required this.field,
    required this.value,
    required this.onChanged,
  });

  final Field field;
  final Object? value;
  final ValueChanged<Object?> onChanged;

  @override
  State<_WordsSheet> createState() => _WordsSheetState();
}

class _WordsSheetState extends State<_WordsSheet> {
  late final _text = TextEditingController(
    text: switch (widget.value) {
      final num number => NumberLook.plain.show(number),
      final String text => text,
      _ => '',
    },
  );

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  num? get _number => num.tryParse(_text.text.trim().replaceAll(',', ''));

  bool get _isWrong =>
      widget.field.type == FieldType.number &&
      _text.text.trim().isNotEmpty &&
      _number == null;

  void _done() {
    if (_isWrong) return;
    final text = _text.text.trim();
    widget.onChanged(
      widget.field.type == FieldType.number
          ? _number
          : text.isEmpty
          ? null
          : widget.field.type == FieldType.url && !text.contains(':')
          ? 'https://$text'
          : text,
    );
    Navigator.of(context).pop();
  }

  Uri? get _address {
    final text = _text.text.trim();
    if (text.isEmpty) return null;
    return switch (widget.field.type) {
      FieldType.url => Uri.tryParse(
        text.contains(':') ? text : 'https://$text',
      ),
      FieldType.email => Uri(scheme: 'mailto', path: text),
      FieldType.phone => Uri(scheme: 'tel', path: text),
      _ => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    final type = widget.field.type;
    final address = _address;
    return BottomSheetComponent(
      title: widget.field.name,
      isKeyboardAware: true,
      content: TextInputComponent(
        controller: _text,
        autofocus: true,
        isClearable: true,
        hintText: type.label,
        minLines: 1,
        maxLines: type == FieldType.text ? 6 : 1,
        keyboardType: switch (type) {
          FieldType.number => const TextInputType.numberWithOptions(
            decimal: true,
            signed: true,
          ),
          FieldType.url => TextInputType.url,
          FieldType.email => TextInputType.emailAddress,
          FieldType.phone => TextInputType.phone,
          _ => TextInputType.multiline,
        },
        textCapitalization: type == FieldType.text
            ? TextCapitalization.sentences
            : TextCapitalization.none,
        textInputAction: type == FieldType.text
            ? TextInputAction.newline
            : TextInputAction.done,
        message: _isWrong ? 'This is not a number' : null,
        messageType: _isWrong
            ? TextInputComponentMessageType.error
            : TextInputComponentMessageType.helper,
        onChanged: (_) => setState(() {}),
        onSubmit: type == FieldType.text ? null : (_) => _done(),
      ),
      actions: [
        ButtonComponent(
          label: 'Done',
          isDisabled: _isWrong,
          shouldSurfaceExecutionStates: false,
          onTap: _done,
        ),
        if (address != null)
          ButtonComponent(
            label: switch (type) {
              FieldType.email => 'Write an e-mail',
              FieldType.phone => 'Call',
              _ => 'Open',
            },
            variant: ButtonComponentVariant.secondary,
            shouldSurfaceExecutionStates: false,
            onTap: () {
              if (type == FieldType.url && !safeWebLink(address)) {
                showToast(context, insecureNotice);
                return;
              }
              unawaited(
                launchUrl(
                  address,
                  mode: LaunchMode.externalApplication,
                ).catchError((_) => false),
              );
            },
          ),
      ],
    );
  }
}

class _OptionSheet extends StatefulWidget {
  const _OptionSheet({
    required this.handle,
    required this.entry,
    required this.field,
  });

  final TableHandle handle;
  final String entry;
  final String field;

  @override
  State<_OptionSheet> createState() => _OptionSheetState();
}

class _OptionSheetState extends State<_OptionSheet> {
  final _words = TextEditingController();

  @override
  void dispose() {
    _words.dispose();
    super.dispose();
  }

  Field get _field => widget.handle.table.field(widget.field)!;

  Entry get _entry => widget.handle.table.entry(widget.entry)!;

  bool get _isMany => _field.type == FieldType.tags;

  void _choose(Option option) {
    final value = _entry.values[_field.id];
    if (_isMany) {
      final ids = value is List ? [...value] : <Object?>[];
      ids.contains(option.id) ? ids.remove(option.id) : ids.add(option.id);
      widget.handle.setValue(_entry.id, _field.id, ids);
      _words.clear();
      setState(() {});
      return;
    }
    widget.handle.setValue(
      _entry.id,
      _field.id,
      value == option.id ? null : option.id,
    );
    Navigator.of(context).pop();
  }

  void _create() {
    final (field, value) = SmartTable.readValue(
      _field.copyWith(type: FieldType.select),
      _words.text.replaceAll(',', ' '),
    );
    if (value == null) return;
    widget.handle.table = widget.handle.table.withField(
      field.copyWith(type: _field.type),
    );
    _choose(_field.option(value)!);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final words = _words.text.trim().toLowerCase();
    final chosen = {
      for (final option in SmartTable.optionsOf(_field, _entry)) option.id,
    };
    final options = [
      for (final option in _field.options)
        if (option.name.toLowerCase().contains(words)) option,
    ];
    final canCreate = words.isNotEmpty && _field.named(words) == null;
    return BottomSheetComponent(
      title: _field.name,
      isKeyboardAware: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextInputComponent(
            controller: _words,
            hintText: _field.options.isEmpty
                ? 'Name of the first option'
                : 'Search, or a new option',
            isClearable: true,
            textInputAction: TextInputAction.done,
            onChanged: (_) => setState(() {}),
            onSubmit: (_) {
              if (canCreate) {
                _create();
              } else if (options.length == 1) {
                _choose(options.single);
              }
            },
          ),
          const SizedBox(height: 12),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * .4,
            ),
            child: SingleChildScrollView(
              child: MenuGroupComponent(
                dividerPadding: const EdgeInsetsDirectional.only(start: 16),
                items: [
                  if (canCreate)
                    SettingsItem(
                      icon: HugeIcons.strokeRoundedPlusSign,
                      tint: colors.primary,
                      title: 'Create “${_words.text.trim()}”',
                      showChevron: false,
                      onTap: _create,
                    ),
                  for (final option in options)
                    _OptionRow(
                      option: option,
                      hasDot: _field.type == FieldType.status,
                      isChosen: chosen.contains(option.id),
                      onTap: () => _choose(option),
                      onEdit: () async {
                        await editOption(
                          context,
                          widget.handle,
                          _field.id,
                          option.id,
                        );
                        if (mounted) setState(() {});
                      },
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
      actions: [
        if (_isMany)
          ButtonComponent(
            label: 'Done',
            shouldSurfaceExecutionStates: false,
            onTap: () => Navigator.of(context).pop(),
          ),
      ],
    );
  }
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.option,
    required this.hasDot,
    required this.isChosen,
    required this.onTap,
    required this.onEdit,
  });

  final Option option;
  final bool hasDot;
  final bool isChosen;
  final VoidCallback onTap;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return Semantics(
      button: true,
      selected: isChosen,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          height: 50,
          child: Row(
            children: [
              const SizedBox(width: 16),
              Expanded(
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: OptionChip(
                    option: option,
                    hasDot: hasDot,
                    isLarge: true,
                  ),
                ),
              ),
              if (isChosen) Icon(Icons.check_rounded, color: colors.primary),
              Semantics(
                button: true,
                label: 'Change ${option.name}',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onEdit,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: HugeIcon(
                      icon: HugeIcons.strokeRoundedMoreHorizontal,
                      size: 20,
                      color: colors.textLight,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The name, the colour and the place of an option.
Future<void> editOption(
  BuildContext context,
  TableHandle handle,
  String fieldID,
  String optionID,
) async {
  void change(Option? Function(Option option) edit) {
    final field = handle.table.field(fieldID);
    if (field == null) return;
    handle.table = handle.table.withField(
      field.copyWith(
        options: [
          for (final option in field.options)
            if (option.id == optionID) ?edit(option) else option,
        ],
      ),
    );
  }

  void move(int by) {
    final field = handle.table.field(fieldID);
    if (field == null) return;
    final options = [...field.options];
    final index = options.indexWhere((option) => option.id == optionID);
    final target = index + by;
    if (index < 0 || target < 0 || target >= options.length) return;
    options.insert(target, options.removeAt(index));
    handle.table = handle.table.withField(field.copyWith(options: options));
  }

  await showBottomSheetComponent<void>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        final field = handle.table.field(fieldID);
        final option = field?.option(optionID);
        if (field == null || option == null) return const SizedBox.shrink();
        final colors = context.componentColors;
        final style = PageStyle(
          colors: colors,
          isDark: Theme.of(context).brightness == Brightness.dark,
        );
        return BottomSheetComponent(
          title: option.name,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (final color in PageColor.values)
                    Semantics(
                      button: true,
                      label: color.label,
                      selected: color.name == option.color,
                      child: LiquidPress(
                        onTap: () {
                          change(
                            (option) => option.copyWith(color: color.name),
                          );
                          setState(() {});
                        },
                        child: Container(
                          width: 31,
                          height: 31,
                          decoration: BoxDecoration(
                            color: style.ground(color),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: style
                                  .ink(color)
                                  .withValues(
                                    alpha: color.name == option.color ? 1 : .25,
                                  ),
                              width: color.name == option.color ? 2.4 : 1,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              MenuGroupComponent(
                items: [
                  SettingsItem(
                    icon: HugeIcons.strokeRoundedEdit02,
                    tint: colors.primary,
                    title: 'Rename',
                    onTap: () async {
                      await showTextInputSheet(
                        context,
                        title: 'Rename',
                        hintText: 'Name',
                        submitButtonLabel: 'Done',
                        initialValue: option.name,
                        selectInitialValue: true,
                        textCapitalization: TextCapitalization.sentences,
                        onSubmit: (name) async =>
                            change((option) => option.copyWith(name: name)),
                      );
                      if (context.mounted) setState(() {});
                    },
                  ),
                  SettingsItem(
                    icon: HugeIcons.strokeRoundedArrowUp01,
                    tint: colors.blue,
                    title: 'Move up',
                    showChevron: false,
                    onTap: () => move(-1),
                  ),
                  SettingsItem(
                    icon: HugeIcons.strokeRoundedArrowDown01,
                    tint: colors.blue,
                    title: 'Move down',
                    showChevron: false,
                    onTap: () => move(1),
                  ),
                  SettingsItem(
                    icon: HugeIcons.strokeRoundedDelete02,
                    tint: colors.warning,
                    title: 'Delete',
                    isDestructive: true,
                    showChevron: false,
                    onTap: () {
                      Navigator.of(context).pop();
                      change((_) => null);
                    },
                  ),
                ],
              ),
            ],
          ),
        );
      },
    ),
  );
}

/// Asks for a day, a time, or a span. Null if nothing was chosen; a null value takes it away.
Future<({DateValue? value})?> pickDate(
  BuildContext context, {
  required String title,
  DateValue? value,
  bool onlyDay = false,
}) => showBottomSheetComponent<({DateValue? value})>(
  context: context,
  builder: (_) => _DateSheet(title: title, value: value, onlyDay: onlyDay),
);

class _DateSheet extends StatefulWidget {
  const _DateSheet({
    required this.title,
    required this.value,
    required this.onlyDay,
  });

  final String title;
  final DateValue? value;
  final bool onlyDay;

  @override
  State<_DateSheet> createState() => _DateSheetState();
}

class _DateSheetState extends State<_DateSheet> {
  late DateTime? _start = widget.value?.start;
  late DateTime? _end = widget.value?.end;
  late bool _hasTime = widget.value?.hasTime ?? false;
  late bool _hasEnd = widget.value?.end != null;
  late DateTime _month = DateTime(
    (_start ?? DateTime.now()).year,
    (_start ?? DateTime.now()).month,
  );

  void _pickDay(DateTime day) {
    if (widget.onlyDay) {
      return Navigator.of(context).pop((value: DateValue(day)));
    }
    DateTime at(DateTime? time, int hour) => DateTime(
      day.year,
      day.month,
      day.day,
      time?.hour ?? hour,
      time?.minute ?? 0,
    );
    setState(() {
      final start = _start;
      if (_hasEnd &&
          start != null &&
          _end == null &&
          !day.isBefore(DateValue.dayOf(start))) {
        _end = at(start, 10);
        return;
      }
      _start = at(start, 9);
      _end = null;
    });
  }

  Future<void> _pickTime({required bool isEnd}) async {
    final time = (isEnd ? _end : _start) ?? DateTime.now();
    final chosen = await _pickClock(context, time);
    if (chosen == null || !mounted) return;
    DateTime set(DateTime day) =>
        DateTime(day.year, day.month, day.day, chosen.hour, chosen.minute);
    setState(() {
      if (isEnd) {
        _end = set(_end!);
      } else {
        _start = set(_start!);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final start = _start;
    final end = _end;
    return BottomSheetComponent(
      title: widget.title,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          MonthView(
            month: _month,
            onMonth: (month) => setState(() => _month = month),
            dayBuilder: (context, day, isOutside) {
              final isStart = start != null && DateValue.dayOf(start) == day;
              final isEnd = end != null && DateValue.dayOf(end) == day;
              final isInside =
                  start != null &&
                  end != null &&
                  day.isAfter(start) &&
                  day.isBefore(DateValue.dayOf(end));
              final isToday = DateValue.dayOf(DateTime.now()) == day;
              return Semantics(
                button: true,
                selected: isStart || isEnd,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _pickDay(day),
                  child: SizedBox(
                    height: 42,
                    child: Center(
                      child: Container(
                        width: 38,
                        height: 38,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isStart || isEnd
                              ? colors.primary
                              : isInside
                              ? colors.primary.withValues(alpha: .14)
                              : null,
                        ),
                        child: Text(
                          '${day.day}',
                          style: TextStyles.body.copyWith(
                            fontWeight: isToday || isStart
                                ? FontWeight.w700
                                : null,
                            color: isStart || isEnd
                                ? colors.onPrimary
                                : isToday
                                ? colors.primary
                                : isOutside
                                ? colors.textLighter
                                : colors.textBase,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          if (!widget.onlyDay) ...[
            const SizedBox(height: 12),
            MenuGroupComponent(
              dividerPadding: const EdgeInsetsDirectional.only(start: 16),
              items: [
                SettingsItem(
                  title: 'Until another day',
                  showChevron: false,
                  trailing: GlassSwitch(
                    value: _hasEnd,
                    onChanged: (value) => setState(() {
                      _hasEnd = value;
                      if (!value) _end = null;
                    }),
                  ),
                  onTap: () => setState(() {
                    _hasEnd = !_hasEnd;
                    if (!_hasEnd) _end = null;
                  }),
                ),
                SettingsItem(
                  title: 'With a time',
                  showChevron: false,
                  trailing: GlassSwitch(
                    value: _hasTime,
                    onChanged: (value) => setState(() => _hasTime = value),
                  ),
                  onTap: () => setState(() => _hasTime = !_hasTime),
                ),
                if (_hasTime && start != null)
                  SettingsItem(
                    title: end == null ? 'Time' : 'From',
                    trailing: Text(
                      clock(start),
                      style: TextStyles.bodyBold.copyWith(
                        color: colors.primary,
                      ),
                    ),
                    onTap: () => _pickTime(isEnd: false),
                  ),
                if (_hasTime && end != null)
                  SettingsItem(
                    title: 'Until',
                    trailing: Text(
                      clock(end),
                      style: TextStyles.bodyBold.copyWith(
                        color: colors.primary,
                      ),
                    ),
                    onTap: () => _pickTime(isEnd: true),
                  ),
              ],
            ),
          ],
        ],
      ),
      actions: [
        if (!widget.onlyDay)
          ButtonComponent(
            label: start == null
                ? 'Choose a day'
                : DateValue(start, end: end, hasTime: _hasTime).show(),
            isDisabled: start == null,
            shouldSurfaceExecutionStates: false,
            onTap: () => Navigator.of(
              context,
            ).pop((value: DateValue(start!, end: end, hasTime: _hasTime))),
          ),
        if (widget.value != null)
          ButtonComponent(
            label: 'No date',
            variant: ButtonComponentVariant.secondary,
            shouldSurfaceExecutionStates: false,
            onTap: () => Navigator.of(context).pop((value: null)),
          ),
      ],
    );
  }
}

/// Asks for a time of the day, with wheels.
Future<DateTime?> _pickClock(BuildContext context, DateTime time) {
  var chosen = time;
  return showBottomSheetComponent<DateTime>(
    context: context,
    builder: (context) => BottomSheetComponent(
      title: 'Time',
      content: SizedBox(
        height: 190,
        child: CupertinoTheme(
          data: CupertinoThemeData(
            brightness: Theme.of(context).brightness,
            textTheme: CupertinoTextThemeData(
              dateTimePickerTextStyle: TextStyles.h1.copyWith(
                fontWeight: FontWeight.w400,
                color: context.componentColors.textBase,
              ),
            ),
          ),
          child: CupertinoDatePicker(
            mode: CupertinoDatePickerMode.time,
            use24hFormat: true,
            initialDateTime: time,
            onDateTimeChanged: (time) => chosen = time,
          ),
        ),
      ),
      actions: [
        ButtonComponent(
          label: 'Done',
          shouldSurfaceExecutionStates: false,
          onTap: () => Navigator.of(context).pop(chosen),
        ),
      ],
    ),
  );
}

/// A month with its weeks, starting on Monday.
class MonthView extends StatelessWidget {
  const MonthView({
    super.key,
    required this.month,
    required this.onMonth,
    required this.dayBuilder,
  });

  /// Its first day
  final DateTime month;
  final ValueChanged<DateTime> onMonth;
  final Widget Function(BuildContext context, DateTime day, bool isOutside)
  dayBuilder;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final first = DateTime(month.year, month.month, 2 - month.weekday);
    final last = DateTime(month.year, month.month + 1, 0);
    final weeks = ((last.difference(first).inHours / 24).round() + 1 + 6) ~/ 7;
    Widget turn(String label, List<List<dynamic>> icon, int by) => Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onMonth(DateTime(month.year, month.month + by)),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: HugeIcon(
            icon: icon,
            size: 21,
            strokeWidth: 2.1,
            color: colors.primary,
          ),
        ),
      ),
    );
    return GestureDetector(
      onHorizontalDragEnd: (details) {
        final speed = details.primaryVelocity ?? 0;
        if (speed.abs() < 250) return;
        onMonth(DateTime(month.year, month.month + (speed > 0 ? -1 : 1)));
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const SizedBox(width: 8),
              Expanded(
                child: GestureDetector(
                  onTap: () {
                    final now = DateTime.now();
                    onMonth(DateTime(now.year, now.month));
                  },
                  child: Text(
                    '${months[month.month - 1]} ${month.year}',
                    style: TextStyles.large.copyWith(color: colors.textBase),
                  ),
                ),
              ),
              turn('Previous month', HugeIcons.strokeRoundedArrowLeft01, -1),
              turn('Next month', HugeIcons.strokeRoundedArrowRight01, 1),
            ],
          ),
          Row(
            children: [
              for (final day in const [
                'Mo',
                'Tu',
                'We',
                'Th',
                'Fr',
                'Sa',
                'Su',
              ])
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      day,
                      textAlign: TextAlign.center,
                      style: TextStyles.tiny.copyWith(color: colors.textLight),
                    ),
                  ),
                ),
            ],
          ),
          for (var week = 0; week < weeks; week++)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: Builder(
                      builder: (context) {
                        final day = DateTime(
                          first.year,
                          first.month,
                          first.day + week * 7 + i,
                        );
                        return dayBuilder(
                          context,
                          day,
                          day.month != month.month,
                        );
                      },
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
