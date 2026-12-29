import 'dart:async';
import 'dart:io';

import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:vault_pure_utils/vault_pure_utils.dart';
import 'package:vault_ui/utils/toast_util.dart';
import 'package:database/extensions/collection_extension.dart';
import 'package:database/services/collections/collections_service.dart';
import 'package:database/services/collections/models/collection.dart';
import 'package:database/services/documents/document_kind.dart';
import 'package:database/services/files/phone_files.dart';
import 'package:database/services/files/sync/models/file.dart';
import 'package:database/services/files/upload/file_upload_service.dart';
import 'package:database/services/files/working_copies.dart';
import 'package:database/services/pdf/pdf_engine.dart';
import 'package:database/ui/components/text_input_sheet.dart';
import 'package:database/ui/pages/folder_browser_page.dart';
import 'package:database/ui/tools/page_images.dart';
import 'package:database/ui/tools/tool_file.dart';
import 'package:database/ui/tools/tool_page.dart';
import 'package:database/utils/file_icon_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';

/// Shows what a tool made, and saves it where the user wants. [closesPage] also closes the page
/// behind it once something is saved.
Future<bool> showResults(
  BuildContext context,
  List<ToolResult> results, {
  DatabaseFile? original,
  bool canReplace = false,
  String? note,
  bool closesPage = false,
}) async {
  if (results.isEmpty) {
    showToolMessage(context, 'No files were produced.');
    return false;
  }
  bool? isSaved;
  try {
    // Check the outputs before navigation. Rebuilding a widget must never
    // read file metadata while the closing route is releasing its files.
    int total = 0;
    for (final result in results) {
      final stat = await result.file.stat();
      if (stat.type != FileSystemEntityType.file) {
        if (context.mounted) {
          showToolMessage(
            context,
            'The result is unavailable. Please run the tool again.',
          );
        }
        return false;
      }
      total += stat.size;
    }
    if (!context.mounted) return false;
    final route = MaterialPageRoute<bool>(
      builder: (_) => ResultPage(
        results: results,
        totalBytes: total,
        original: original,
        canReplace: canReplace && original != null && results.length == 1,
        note: note,
      ),
    );
    isSaved = await Navigator.of(context).push<bool>(route);
    await route.completed;
  } finally {
    for (final result in results) {
      unawaited(result.delete());
    }
  }
  if (isSaved == true && closesPage && context.mounted) {
    Navigator.of(context).pop(true);
  }
  return isSaved ?? false;
}

class ResultPage extends StatefulWidget {
  const ResultPage({
    super.key,
    required this.results,
    required this.totalBytes,
    required this.original,
    required this.canReplace,
    required this.note,
  });

  final List<ToolResult> results;
  final int totalBytes;
  final DatabaseFile? original;
  final bool canReplace;
  final String? note;

  @override
  State<ResultPage> createState() => _ResultPageState();
}

class _ResultPageState extends State<ResultPage> {
  late String _name = widget.results.first.name;
  Collection? _folder;
  bool _replaces = false;
  bool _folderUnavailable = false;
  OpenPdf? _document;
  PageImages? _images;

  bool get _isOne => widget.results.length == 1;

  File get _file => widget.results.first.file;

  @override
  void initState() {
    super.initState();
    unawaited(_findFolder());
    unawaited(_openPreview());
  }

  @override
  void dispose() {
    _images?.close();
    unawaited(_document?.close());
    super.dispose();
  }

  /// New files go where the original is.
  Future<void> _findFolder() async {
    try {
      final service = CollectionService.instance;
      final original = widget.original;
      final folder = original == null
          ? null
          : (await service.getCollectionsForFile(original))
                .where((folder) => folder.type != CollectionType.favorites)
                .firstOrNull;
      final destination =
          folder ?? await service.getOrCreateUncategorizedCollection();
      if (mounted) setState(() => _folder = destination);
    } on Object {
      // A vault lookup must never prevent saving to the phone.
      if (mounted) setState(() => _folderUnavailable = true);
    }
  }

  Future<void> _openPreview() async {
    if (!_isOne || DocumentKind.of(_name) != DocumentKind.pdf) return;
    try {
      final document = await PdfEngine.instance.open(_file);
      if (!mounted || document.pages.isEmpty) {
        return unawaited(document.close());
      }
      setState(() {
        _document = document;
        _images = PageImages(document);
      });
    } on Exception catch (_) {
      // With a password for example, which only shows what kind of file it is.
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final size = widget.totalBytes;
    final pages = _document?.pages.length;
    return Scaffold(
      backgroundColor: colors.backgroundBase,
      appBar: PlainBarComponent(
        title: 'Ready',
        actions: [
          RoundButtonComponent(
            icon: const HugeIcon(
              icon: HugeIcons.strokeRoundedShare03,
              strokeWidth: 1.9,
            ),
            tooltip: 'Share',
            onTap: _share,
          ),
        ],
      ),
      body: PageGlow(
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            16,
            12,
            16,
            24 + MediaQuery.viewPaddingOf(context).bottom,
          ),
          children: [
            SizedBox(height: 250, child: _preview()),
            const SizedBox(height: 14),
            Text(
              [
                ?widget.note,
                if (!_isOne) '${widget.results.length} files',
                if (pages != null) pages == 1 ? '1 page' : '$pages pages',
                formatBytes(size),
              ].join(' · '),
              textAlign: TextAlign.center,
              style: TextStyles.mini.copyWith(color: colors.textLight),
            ),
            const SizedBox(height: 18),
            MenuGroupComponent(
              items: [
                if (_isOne && !_replaces)
                  SettingsItem(
                    icon: HugeIcons.strokeRoundedEdit02,
                    tint: colors.primary,
                    title: _name,
                    subtitle: 'Name',
                    titleMaxLines: 1,
                    onTap: _rename,
                  ),
                if (!_replaces)
                  SettingsItem(
                    icon: HugeIcons.strokeRoundedFolder01,
                    tint: colors.blue,
                    title: _folderName,
                    subtitle: 'Folder',
                    titleMaxLines: 1,
                    onTap: _pickFolder,
                  ),
                if (widget.canReplace)
                  SettingsItem(
                    icon: HugeIcons.strokeRoundedFileSync,
                    tint: colors.accentOrange,
                    title: 'Replace the original',
                    subtitle: _replaces
                        ? 'The old version will be gone for good'
                        : 'Off: the original stays as it is',
                    subtitleMaxLines: 2,
                    showChevron: false,
                    trailing: GlassSwitch(
                      value: _replaces,
                      onChanged: (value) => setState(() => _replaces = value),
                    ),
                    onTap: () => setState(() => _replaces = !_replaces),
                  ),
              ],
            ),
            const SizedBox(height: 22),
            ButtonComponent(
              label: _replaces
                  ? 'Replace'
                  : _isOne
                  ? 'Save'
                  : 'Save all',
              shouldSurfaceExecutionStates: false,
              isDisabled: _folder == null,
              onTap: _save,
            ),
            const SizedBox(height: 10),
            ButtonComponent(
              label: 'Save to this phone',
              variant: ButtonComponentVariant.secondary,
              shouldSurfaceExecutionStates: false,
              onTap: _saveToPhone,
            ),
          ],
        ),
      ),
    );
  }

  String get _folderName {
    final folder = _folder;
    if (folder == null) {
      return _folderUnavailable ? 'Choose a Database folder' : '…';
    }
    return folder.type == CollectionType.uncategorized
        ? 'Home'
        : folder.displayName ?? '';
  }

  Widget _preview() {
    if (_images case final images?) {
      final size = images.document.pages.first;
      return Center(
        child: AspectRatio(
          aspectRatio: size.width / size.height,
          child: PageSheet(
            radius: 12,
            child: PagePicture(images: images, page: 0),
          ),
        ),
      );
    }
    final pictures = widget.results
        .where((result) => DocumentKind.of(result.name) == DocumentKind.image)
        .toList();
    if (pictures.isEmpty) {
      return Center(
        child: SizedBox.square(
          dimension: 92,
          child: FittedBox(child: FileIconUtils.getFileIcon(context, _name)),
        ),
      );
    }
    return ListView.separated(
      scrollDirection: Axis.horizontal,
      itemCount: pictures.length,
      separatorBuilder: (_, _) => const SizedBox(width: 12),
      itemBuilder: (_, i) => ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Image.file(
          pictures[i].file,
          cacheHeight: 700,
          fit: BoxFit.contain,
          errorBuilder: (ctx, error, stack) =>
              FileIconUtils.getFileIcon(ctx, pictures[i].name),
        ),
      ),
    );
  }

  Future<void> _rename() async {
    final kind = p.extension(_name);
    await showTextInputSheet(
      context,
      title: 'Name',
      hintText: 'Name',
      submitButtonLabel: 'Done',
      initialValue: p.basenameWithoutExtension(_name),
      selectInitialValue: true,
      textCapitalization: TextCapitalization.sentences,
      onSubmit: (value) async {
        if (mounted) setState(() => _name = '$value$kind');
      },
    );
  }

  Future<void> _pickFolder() async {
    final folder = await browseFoldersForFiles(
      context,
      about: _isOne
          ? 'Saving “$_name”'
          : 'Saving ${widget.results.length} files',
      actionLabel: 'Save here',
      start: _folder,
    );
    if (folder != null && mounted) setState(() => _folder = folder);
  }

  String _nameOf(ToolResult result) => _isOne ? _name : result.name;

  Future<void> _save() async {
    final folder = _folder!;
    final done = await runJob(context, 'Saving…', (progress) async {
      if (_replaces) {
        await FileUploader.instance.replace(widget.original!, _file);
      } else {
        for (final (i, result) in widget.results.indexed) {
          // The upload deletes what it is given.
          final copy = File(newUploadPath(_safe(_nameOf(result))));
          await copy.parent.create(recursive: true);
          await result.file.copy(copy.path);
          await FileUploader.instance.upload(
            copy,
            folder,
            fileName: _nameOf(result),
          );
          progress(i + 1, widget.results.length);
        }
      }
      await CollectionService.instance.sync();
      return true;
    });
    if (done == null || !mounted) return;
    showToast(
      context,
      _replaces
          ? '${widget.original!.displayName} was replaced'
          : 'Saved in $_folderName',
    );
    Navigator.of(context).pop(true);
  }

  static String _safe(String name) =>
      name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');

  Future<void> _share() async {
    final folder = Directory(getShareDirectoryPath());
    if (await folder.exists()) await folder.delete(recursive: true);
    await folder.create(recursive: true);
    final files = [
      for (final result in widget.results)
        XFile(
          (await result.file.copy(
            p.join(folder.path, _safe(_nameOf(result))),
          )).path,
        ),
    ];
    await SharePlus.instance.share(ShareParams(files: files));
    deleteHandedOverCopiesLater();
  }

  Future<void> _saveToPhone() async {
    if (!_isOne) {
      final folder = _safe(
        p
            .basenameWithoutExtension(
              widget.original?.displayName ?? widget.results.first.name,
            )
            .replaceFirst(RegExp(r' 1$'), ''),
      );
      final isSaved = await runJob(
        context,
        'Saving…',
        (_) => PhoneFiles.instance.saveAll({
          for (final result in widget.results) result.file: _safe(result.name),
        }, folder: folder),
      );
      if (!mounted || isSaved == null) return;
      if (isSaved) return showToast(context, 'Saved in Downloads/$folder');
    }
    var count = 0;
    for (final result in widget.results) {
      try {
        if (!await PhoneFiles.instance.save(
          result.file,
          _safe(_nameOf(result)),
        )) {
          break;
        }
      } on Exception {
        if (mounted) {
          showToolMessage(
            context,
            'Could not save this copy. Check free space or choose another folder.',
          );
        }
        return;
      }
      count++;
    }
    if (count > 0 && mounted) {
      showToast(
        context,
        count == 1 ? 'Saved to this phone' : '$count files saved',
      );
    }
  }
}
