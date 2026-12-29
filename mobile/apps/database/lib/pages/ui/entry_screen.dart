import 'dart:async';

import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:flutter/services.dart';
import 'package:database/pages/model/block.dart';
import 'package:database/pages/model/page_content.dart';
import 'package:database/pages/model/smart_table.dart';
import 'package:database/pages/page_editor.dart';
import 'package:database/pages/page_export.dart';
import 'package:database/pages/ui/block_view.dart';
import 'package:database/pages/ui/editor_session.dart';
import 'package:database/pages/ui/editor_tools.dart';
import 'package:database/pages/ui/icon_picker.dart';
import 'package:database/pages/ui/media_blocks.dart';
import 'package:database/pages/ui/page_host.dart';
import 'package:database/pages/ui/page_style.dart';
import 'package:database/pages/ui/table_settings.dart';
import 'package:database/pages/ui/table_values.dart';
import 'package:database/ui/tools/file_picker_page.dart';
import 'package:database/ui/tools/result_page.dart';
import 'package:database/ui/tools/tool_file.dart';
import 'package:database/ui/tools/tool_page.dart';
import 'package:material_ui/material_ui.dart';

/// Opens an entry of a smart table: its values, and a page to write on.
Future<void> openEntry(
  BuildContext context,
  TableHandle handle,
  String id, {
  bool isLocked = false,
  bool isNew = false,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) =>
        EntryScreen(handle: handle, id: id, isLocked: isLocked, isNew: isNew),
  ),
);

/// What can be done with an entry without opening it.
Future<void> showEntryMenu(
  BuildContext context,
  TableHandle handle,
  String id, {
  VoidCallback? onDeleted,
}) async {
  final entry = handle.table.entry(id);
  if (entry == null) return;
  final colors = context.componentColors;
  final action = await showBottomSheetComponent<String>(
    context: context,
    builder: (context) => BottomSheetComponent(
      title: entry.name.isEmpty ? 'Untitled' : entry.name,
      content: MenuGroupComponent(
        items: [
          for (final (id, label, icon, tint) in [
            ('icon', 'Icon', HugeIcons.strokeRoundedSmile, colors.accentOrange),
            ('cover', 'Cover', HugeIcons.strokeRoundedImage02, colors.green),
            (
              'copy',
              'Duplicate',
              HugeIcons.strokeRoundedCopy01,
              colors.accentTeal,
            ),
            (
              'pdf',
              'Share as PDF',
              HugeIcons.strokeRoundedShare03,
              colors.blue,
            ),
            (
              'delete',
              'Delete',
              HugeIcons.strokeRoundedDelete02,
              colors.warning,
            ),
          ])
            SettingsItem(
              icon: icon,
              tint: tint,
              title: label,
              isDestructive: id == 'delete',
              showChevron: false,
              onTap: () => Navigator.of(context).pop(id),
            ),
        ],
      ),
    ),
  );
  if (action == null || !context.mounted) return;
  switch (action) {
    case 'icon':
      final icon = await pickIcon(context, canRemove: entry.icon.isNotEmpty);
      final latest = handle.table.entry(id);
      if (icon != null && latest != null) {
        handle.save(latest.copyWith(icon: icon));
      }
    case 'cover':
      var cover = await pickCover(context, hasCover: entry.cover.isNotEmpty);
      if (cover == 'picture' && context.mounted) {
        cover = null;
        final picked = await pickToolFiles(
          context,
          title: 'Cover',
          kinds: imageKinds,
          kindName: 'images',
        );
        if (picked.isEmpty || !context.mounted) return;
        final file = await StoreHost(handle.page).store(context, picked.single);
        if (file != null) cover = 'file:${file.uploadedFileID}';
      }
      final latest = handle.table.entry(id);
      if (cover != null && latest != null) {
        handle.save(latest.copyWith(cover: cover));
      }
    case 'copy':
      final now = DateTime.now().millisecondsSinceEpoch;
      final entries = [...handle.table.entries];
      final index = entries.indexWhere((other) => other.id == id);
      if (index < 0) return;
      entries.insert(
        index + 1,
        entries[index].copyWith(
          id: newID(),
          created: now,
          edited: now,
          blocks: [
            for (final block in entries[index].blocks)
              block.copyWith(id: newID()),
          ],
        ),
      );
      handle.table = handle.table.copyWith(entries: entries);
    case 'pdf':
      final file = await runJob(
        context,
        'Working…',
        (_) => PageExport.writeEntry(handle.table, handle.table.entry(id)!),
      );
      if (file == null || !context.mounted) return;
      await showResults(context, [
        ToolResult(file, '${entry.name.isEmpty ? 'Untitled' : entry.name}.pdf'),
      ]);
    case 'delete':
      final isSure = await showBottomSheetComponent<bool>(
        context: context,
        builder: (context) => BottomSheetComponent(
          title: 'Delete this entry?',
          message:
              'Its values and what is written on its page are gone then. Entries do not go to '
              'the trash.',
          actions: [
            ButtonComponent(
              label: 'Delete',
              variant: ButtonComponentVariant.critical,
              shouldSurfaceExecutionStates: false,
              onTap: () => Navigator.of(context).pop(true),
            ),
          ],
        ),
      );
      if (isSure != true) return;
      onDeleted?.call();
      handle.table = handle.table.withoutEntries({id});
  }
}

class EntryScreen extends StatefulWidget {
  const EntryScreen({
    super.key,
    required this.handle,
    required this.id,
    required this.isLocked,
    required this.isNew,
  });

  final TableHandle handle;
  final String id;
  final bool isLocked;
  final bool isNew;

  @override
  State<EntryScreen> createState() => _EntryScreenState();
}

class _EntryScreenState extends State<EntryScreen> with WidgetsBindingObserver {
  late final EditorSession _session;
  late final TextEditingController _name;
  final _nameFocus = FocusNode();
  final _scroll = ScrollController();
  double _keyboard = 0;
  bool _isGone = false;

  TableHandle get _handle => widget.handle;

  Entry? get _entry => _handle.table.entry(widget.id);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final entry = _entry!;
    _name = TextEditingController(text: entry.name);
    _session = EditorSession(
      editor: PageEditor(entry.blocks)..addListener(_onEditor),
      style: const PageStyle(colors: ColorTokens.light, isDark: false),
      host: StoreHost(_handle.page),
      isLocked: widget.isLocked,
    )..pageContext = context;
    _handle.addListener(_onTable);
    if (widget.isNew) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _nameFocus.requestFocus(),
      );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _handle.removeListener(_onTable);
    // A new entry that nothing was written in is not kept.
    final entry = _entry;
    if (widget.isNew &&
        !_isGone &&
        entry != null &&
        entry.name.trim().isEmpty &&
        entry.icon.isEmpty &&
        entry.edited == entry.created) {
      final handle = _handle;
      final id = widget.id;
      scheduleMicrotask(() => handle.table = handle.table.withoutEntries({id}));
    }
    _session.editor.dispose();
    _session.dispose();
    _name.dispose();
    _nameFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didChangeMetrics() {
    final keyboard = View.of(context).viewInsets.bottom;
    if (keyboard == 0 &&
        _keyboard > 0 &&
        (ModalRoute.of(context)?.isCurrent ?? false)) {
      _session.stopTyping();
      _nameFocus.unfocus();
    }
    _keyboard = keyboard;
  }

  void _onTable() {
    if (mounted) setState(() {});
  }

  void _onEditor() {
    final entry = _entry;
    final blocks = _session.editor.blocks;
    if (entry == null || identical(entry.blocks, blocks)) return;
    // One empty line is nothing.
    final isNothing =
        blocks.length == 1 &&
        blocks.single.type == BlockType.text &&
        blocks.single.text.isEmpty;
    if (isNothing && entry.blocks.isEmpty) return;
    _handle.save(entry.copyWith(blocks: isNothing ? const [] : blocks));
  }

  @override
  Widget build(BuildContext context) {
    final entry = _entry;
    final colors = context.componentColors;
    if (entry == null) return Scaffold(backgroundColor: colors.backgroundBase);
    final style = PageStyle.of(context, PageContent());
    _session
      ..style = style
      ..pageContext = context;
    final top = MediaQuery.paddingOf(context).top;
    return Scaffold(
      backgroundColor: colors.backgroundBase,
      body: PageGlow(
        strength: entry.cover.isEmpty ? .6 : 0,
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomScrollView(
                controller: _scroll,
                slivers: [
                  SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (entry.cover.isNotEmpty)
                          SizedBox(
                            height: 150 + top,
                            width: double.infinity,
                            child: CoverView(cover: entry.cover),
                          )
                        else
                          SizedBox(height: top + 66),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            pageMargin,
                            8,
                            pageMargin,
                            0,
                          ),
                          child: _title(entry, style),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 14, 12, 0),
                          child: _values(entry),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            pageMargin,
                            14,
                            pageMargin,
                            12,
                          ),
                          child: Container(
                            height: 1,
                            color: colors.textBase.withValues(alpha: .10),
                          ),
                        ),
                      ],
                    ),
                  ),
                  BlockList(session: _session),
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: widget.isLocked
                          ? null
                          : _session.editor.writeAtEnd,
                      child: SizedBox(
                        height: MediaQuery.sizeOf(context).height * .4,
                        width: double.infinity,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              top: top + 6,
              left: 16,
              right: 16,
              child: Row(
                children: [
                  const BackButtonComponent(),
                  const Spacer(),
                  if (!widget.isLocked)
                    RoundButtonComponent(
                      tooltip: 'More',
                      icon: const HugeIcon(
                        icon: HugeIcons.strokeRoundedMoreHorizontal,
                        strokeWidth: 2.2,
                      ),
                      onTap: () => showEntryMenu(
                        context,
                        _handle,
                        widget.id,
                        onDeleted: () {
                          _isGone = true;
                          Navigator.of(this.context).pop();
                        },
                      ),
                    ),
                ],
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: MediaQuery.viewInsetsOf(context).bottom > 0
                  ? 0
                  : MediaQuery.viewPaddingOf(context).bottom,
              child: EditorTools(session: _session),
            ),
          ],
        ),
      ),
    );
  }

  Widget _title(Entry entry, PageStyle style) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (entry.icon.isNotEmpty)
        GestureDetector(
          onTap: widget.isLocked
              ? null
              : () async {
                  final icon = await pickIcon(context);
                  final latest = _entry;
                  if (icon != null && latest != null) {
                    _handle.save(latest.copyWith(icon: icon));
                  }
                },
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: IconView(icon: entry.icon, size: 50),
          ),
        ),
      TextField(
        // The keyboard stays while tools or other blocks are tapped.
        onTapOutside: (_) {},
        controller: _name,
        focusNode: _nameFocus,
        readOnly: widget.isLocked,
        maxLines: null,
        keyboardType: TextInputType.text,
        textInputAction: TextInputAction.done,
        textCapitalization: TextCapitalization.sentences,
        style: style.title.copyWith(fontSize: 27),
        cursorColor: style.colors.primary,
        contextMenuBuilder: (_, state) => GlassTextMenu(state: state),
        inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
        decoration: InputDecoration.collapsed(
          hintText: 'Name',
          hintStyle: style.title.copyWith(
            fontSize: 27,
            color: style.colors.textLighter,
          ),
        ),
        onChanged: (name) => _handle.save(_entry!.copyWith(name: name)),
      ),
    ],
  );

  Widget _values(Entry entry) {
    final colors = context.componentColors;
    final table = _handle.table;
    return Column(
      children: [
        for (final field in table.fields)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.isLocked
                    ? null
                    : () => editField(
                        context,
                        _handle,
                        table.layouts.first.id,
                        field.id,
                      ),
                child: Container(
                  width: 132,
                  constraints: const BoxConstraints(minHeight: 42),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Row(
                    children: [
                      HugeIcon(
                        icon: iconOfField(field.type),
                        size: 17,
                        color: colors.textLight,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          field.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyles.body.copyWith(
                            fontSize: 15,
                            color: colors.textLight,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.isLocked || field.type.isAutomatic
                      ? null
                      : () {
                          _session.stopTyping();
                          _nameFocus.unfocus();
                          unawaited(
                            editValue(context, _handle, widget.id, field.id),
                          );
                        },
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 42),
                    alignment: AlignmentDirectional.centerStart,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    child:
                        valueView(
                          context,
                          field,
                          entry,
                          size: 15.5,
                          wraps: true,
                        ) ??
                        Text(
                          'Empty',
                          style: TextStyles.body.copyWith(
                            fontSize: 15.5,
                            color: colors.textLighter,
                          ),
                        ),
                  ),
                ),
              ),
            ],
          ),
        if (!widget.isLocked)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => addField(context, _handle),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 10, 20, 10),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    HugeIcon(
                      icon: HugeIcons.strokeRoundedPlusSign,
                      size: 16,
                      color: colors.textLighter,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'New field',
                      style: TextStyles.body.copyWith(
                        fontSize: 15,
                        color: colors.textLighter,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
