import 'dart:async';

import 'package:database/services/collections/collections_service.dart';
import 'package:database/services/files/phone_files.dart';
import 'package:database/services/files/sync/models/file.dart';
import 'package:database/services/info_file_service.dart';
import 'package:database/ui/components/file_preview_icon.dart';
import 'package:database/ui/components/list_row.dart';
import 'package:database/ui/tools/tool_file.dart';
import 'package:database/utils/error_sheet.dart';
import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:vault_pure_utils/vault_pure_utils.dart';
import 'package:vault_ui/utils/toast_util.dart';

/// Asks which files a tool should work on: from the app, or from elsewhere on the phone.
Future<List<ToolFile>> pickToolFiles(
  BuildContext context, {
  required String title,
  required Set<String> kinds,
  required String kindName,
  bool many = false,
}) async =>
    await Navigator.of(context).push<List<ToolFile>>(
      MaterialPageRoute(
        builder: (_) => FilePickerPage(
          title: title,
          kinds: kinds,
          kindName: kindName,
          many: many,
        ),
      ),
    ) ??
    const [];

const pdfKinds = {'.pdf'};
const imageKinds = {
  '.jpg',
  '.jpeg',
  '.png',
  '.webp',
  '.heic',
  '.heif',
  '.bmp',
  '.gif',
};

class FilePickerPage extends StatefulWidget {
  const FilePickerPage({
    super.key,
    required this.title,
    required this.kinds,
    required this.kindName,
    required this.many,
  });

  final String title;

  /// What their names end with. Anything if it is empty.
  final Set<String> kinds;

  /// What the files are called, as in "No PDF files yet".
  final String kindName;
  final bool many;

  @override
  State<FilePickerPage> createState() => _FilePickerPageState();
}

class _FilePickerPageState extends State<FilePickerPage> {
  List<DatabaseFile>? _files;
  final _chosen = <DatabaseFile>[];
  bool _failed = false;
  bool _picking = false;
  bool _leaving = false;
  String _words = '';
  final _names = <DatabaseFile, String>{};
  List<DatabaseFile>? _matches;

  void _filter() {
    final query = _search.text.trim().toLowerCase();
    if (_words == query) return;
    setState(() {
      _words = query;
      _matches = query.isEmpty
          ? _files
          : _files?.where((f) => _names[f]!.contains(query)).toList();
    });
  }

  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_failed) setState(() => _failed = false);
    List<DatabaseFile> files;
    try {
      files = await CollectionService.instance.pickerFiles();
    } on Object {
      // The phone picker is independent of vault availability.
      if (mounted) setState(() => _failed = true);
      return;
    }
    if (!mounted) return;
    final fitting = files
        .where(
          (file) =>
              _fits(file.displayName) &&
              !InfoFileService.instance.isInfoFile(file) &&
              file.pubMagicMetadata.page == null,
        )
        .toList();
    fitting.sort((a, b) => (b.changedTime ?? 0).compareTo(a.changedTime ?? 0));
    for (final file in fitting) {
      _names[file] = file.displayName.toLowerCase();
    }
    setState(() => _matches = _files = fitting);
  }

  bool _fits(String name) =>
      widget.kinds.isEmpty ||
      widget.kinds.contains(p.extension(name).toLowerCase());

  Future<void> _pickFromPhone() async {
    if (_picking || _leaving) return;
    _picking = true;
    FocusScope.of(context).unfocus();
    try {
      final all = await PhoneFiles.instance.pick();
      final matching = all.where((file) => _fits(file.path));
      final files = (widget.many ? matching : matching.take(1)).toList();
      final selected = files.toSet();
      for (final file in all) {
        if (!selected.contains(file)) {
          await PhoneFiles.instance.discard(file);
        }
      }
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) {
        for (final file in files) {
          await PhoneFiles.instance.discard(file);
        }
        return;
      }
      if (all.isEmpty) return;
      if (files.isEmpty) {
        showToast(context, 'Only ${widget.kindName} can be used here');
        return;
      }
      _leaving = true;
      Navigator.of(context).pop([
        for (final file in _chosen) ToolFile.stored(file),
        for (final file in widget.many ? files : files.take(1))
          ToolFile.phone(file),
      ]);
    } catch (e) {
      if (mounted) await showDatabaseErrorSheet(context, e);
    } finally {
      _picking = false;
    }
  }

  void _tap(DatabaseFile file) {
    if (_picking || _leaving) return;
    if (!widget.many) {
      _leaving = true;
      Navigator.of(context).pop([ToolFile.stored(file)]);
      return;
    }
    setState(() => _chosen.remove(file) || _add(file));
  }

  bool _add(DatabaseFile file) {
    _chosen.add(file);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final files = _matches;
    return Scaffold(
      backgroundColor: colors.backgroundBase,
      appBar: PlainBarComponent(title: widget.title),
      body: PageGlow(
        child: Stack(
          children: [
            CustomScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  sliver: SliverList.list(
                    children: [
                      MenuGroupComponent(
                        items: [
                          SettingsItem(
                            icon: HugeIcons.strokeRoundedSmartPhone01,
                            tint: colors.primary,
                            title: 'From this phone',
                            subtitle: 'Downloads, WhatsApp, Drive and others',
                            onTap: _pickFromPhone,
                          ),
                        ],
                      ),
                      const SizedBox(height: 22),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Text(
                          'In Database',
                          style: TextStyles.h2.copyWith(color: colors.textBase),
                        ),
                      ),
                      const SizedBox(height: 10),
                      if ((_files?.length ?? 0) > 8) ...[
                        TextInputComponent(
                          controller: _search,
                          hintText: 'Search',
                          isClearable: true,
                          onChanged: (_) => _filter(),
                        ),
                        const SizedBox(height: 12),
                      ],
                    ],
                  ),
                ),
                if (files == null)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Center(
                        child: _failed
                            ? Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'Couldn’t load files in Database',
                                    style: TextStyles.body.copyWith(
                                      color: colors.textBase,
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: _load,
                                    child: const Text('Retry'),
                                  ),
                                ],
                              )
                            : const CircularProgressIndicator.adaptive(),
                      ),
                    ),
                  )
                else if (files.isEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        _words.isEmpty
                            ? 'No ${widget.kindName} in Database yet'
                            : 'Nothing found',
                        textAlign: TextAlign.center,
                        style: TextStyles.body.copyWith(
                          color: colors.textLight,
                        ),
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    sliver: DecoratedSliver(
                      decoration: ListRow.card(colors),
                      sliver: SliverList.builder(
                        itemCount: files.length,
                        itemBuilder: (context, i) => _row(files, i),
                      ),
                    ),
                  ),
                SliverToBoxAdapter(
                  child: SizedBox(
                    height:
                        (widget.many ? 110 : 24) +
                        MediaQuery.viewPaddingOf(context).bottom,
                  ),
                ),
              ],
            ),
            if (_chosen.isNotEmpty)
              Positioned(
                left: 16,
                right: 16,
                bottom: 16 + MediaQuery.viewPaddingOf(context).bottom,
                child: ButtonComponent(
                  label: _chosen.length == 1
                      ? 'Use 1 file'
                      : 'Use ${_chosen.length} files',
                  shouldSurfaceExecutionStates: false,
                  onTap: () {
                    if (_picking || _leaving) return;
                    _leaving = true;
                    Navigator.of(
                      context,
                    ).pop([for (final file in _chosen) ToolFile.stored(file)]);
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _row(List<DatabaseFile> files, int i) {
    final colors = context.componentColors;
    final file = files[i];
    final place = _chosen.indexOf(file);
    return ListRow(
      leading: FilePreviewIcon.of(file, size: 46),
      title: file.displayName,
      details: Text(
        formatBytes(file.fileSize ?? 0),
        style: TextStyles.mini.copyWith(color: colors.textLight),
      ),
      // In which order they were chosen, as it is the order in the result.
      trailing: place < 0
          ? null
          : Container(
              width: 24,
              height: 24,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: colors.primary,
              ),
              child: Text(
                '${place + 1}',
                style: TextStyles.tiny.copyWith(color: colors.onPrimary),
              ),
            ),
      place: (isFirst: i == 0, isLast: i == files.length - 1),
      isSelecting: false,
      isSelected: place >= 0,
      onTap: () => _tap(file),
    );
  }
}
