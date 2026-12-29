import 'dart:async';
import 'dart:io';

import "package:dbui_components/dbui_components.dart";
import 'package:dbui_components/hugeicons.dart';
import 'package:vault_strings/vault_strings.dart';
import 'package:vault_ui/utils/toast_util.dart';
import 'package:database/pages/ui/new_page_sheet.dart';
import 'package:database/services/collections/models/collection.dart';
import 'package:database/ui/pages/account_credentials_page.dart';
import 'package:database/ui/pages/personal_note_page.dart';
import 'package:database/ui/pages/physical_records_page.dart';
import 'package:database/ui/pages/scanner/scanner_capture_page.dart';
import 'package:material_ui/material_ui.dart';

enum SaveOptionType {
  scanDocument,
  file,
  page,
  note,
  physicalRecord,
  credentials,
}

class SaveOption {
  const SaveOption({
    required this.type,
    required this.icon,
    required this.title,
    required this.description,
    required this.tint,
  });

  final SaveOptionType type;
  final List<List<dynamic>> icon;
  final String title;
  final String description;
  final Color tint;

  /// As a row of a list.
  Widget row({required VoidCallback onTap}) => SettingsItem(
    icon: icon,
    tint: tint,
    title: title,
    subtitle: description,
    subtitleMaxLines: 2,
    onTap: onTap,
  );
}

List<SaveOption> saveOptions(
  BuildContext context, {
  bool includeScanner = true,
}) {
  final l10n = context.strings;
  final colors = context.componentColors;
  return [
    if (includeScanner)
      SaveOption(
        type: SaveOptionType.scanDocument,
        icon: HugeIcons.strokeRoundedFileScan,
        title: l10n.scanDocumentTitle,
        description: l10n.scanDocumentDescription,
        tint: colors.green,
      ),
    SaveOption(
      type: SaveOptionType.file,
      icon: HugeIcons.strokeRoundedFile01,
      title: l10n.saveFileTitle,
      description: l10n.saveFileDescription,
      tint: colors.primary,
    ),
    SaveOption(
      type: SaveOptionType.page,
      icon: HugeIcons.strokeRoundedNoteEdit,
      title: 'Page',
      description: 'Write with lists, pictures, tables and boards.',
      tint: colors.accentPink,
    ),
    SaveOption(
      type: SaveOptionType.note,
      icon: HugeIcons.strokeRoundedNote,
      title: l10n.personalNote,
      description: l10n.personalNoteDescription,
      tint: colors.caution,
    ),
    SaveOption(
      type: SaveOptionType.physicalRecord,
      icon: HugeIcons.strokeRoundedBriefcase04,
      title: l10n.physicalRecords,
      description: l10n.physicalRecordsDescription,
      tint: colors.purple,
    ),
    SaveOption(
      type: SaveOptionType.credentials,
      icon: HugeIcons.strokeRoundedSquareLock01,
      title: l10n.accountCredentials,
      description: l10n.accountCredentialsDescription,
      tint: colors.accentTeal,
    ),
  ];
}

void handleSaveOption(
  BuildContext context,
  SaveOptionType type, {
  required Future<bool> Function() onUploadDocument,
  required Future<bool> Function(List<File> files) onUploadFiles,
  Collection? folder,
}) {
  switch (type) {
    case SaveOptionType.scanDocument:
      if (!Platform.isAndroid && !Platform.isIOS) {
        showShortToast(context, context.strings.scannerNotSupportedOnDevice);
        return;
      }
      unawaited(
        Navigator.of(context).push<bool>(
          MaterialPageRoute(
            builder: (context) =>
                ScannerCapturePage(onUploadFiles: onUploadFiles),
          ),
        ),
      );
      return;
    case SaveOptionType.file:
      unawaited(onUploadDocument());
      return;
    case SaveOptionType.page:
      unawaited(showNewPageSheet(context, folder: folder));
      return;
    case SaveOptionType.note:
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => PersonalNotePage(folder: folder),
        ),
      );
      break;
    case SaveOptionType.physicalRecord:
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => PhysicalRecordsPage(folder: folder),
        ),
      );
      break;
    case SaveOptionType.credentials:
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => AccountCredentialsPage(folder: folder),
        ),
      );
      break;
  }
}

Future<void> showSaveBottomSheet(
  BuildContext context, {
  required Future<bool> Function() onUploadDocument,
  required Future<bool> Function(List<File> files) onUploadFiles,
  bool includeScanner = true,
  Collection? folder,
  String? folderName,
  VoidCallback? onNewFolder,
}) {
  final reduce = MediaQuery.disableAnimationsOf(context);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    elevation: 0,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: .26),
    sheetAnimationStyle: reduce
        ? AnimationStyle.noAnimation
        : const AnimationStyle(
            duration: Duration(milliseconds: 165),
            reverseDuration: Duration(milliseconds: 125),
          ),
    builder: (_) => SaveBottomSheet(
      rootContext: context,
      onUploadDocument: onUploadDocument,
      onUploadFiles: onUploadFiles,
      includeScanner: includeScanner,
      folder: folder,
      folderName: folderName,
      onNewFolder: onNewFolder,
    ),
  );
}

class SaveBottomSheet extends StatelessWidget {
  const SaveBottomSheet({
    super.key,
    required this.rootContext,
    required this.onUploadDocument,
    required this.onUploadFiles,
    this.includeScanner = true,
    this.folder,
    this.folderName,
    this.onNewFolder,
  });

  final BuildContext rootContext;
  final Future<bool> Function() onUploadDocument;
  final Future<bool> Function(List<File> files) onUploadFiles;
  final bool includeScanner;

  /// Where everything is saved, unless the user chooses something else.
  final Collection? folder;
  final String? folderName;

  /// Offered first, if there can be folders in [folder].
  final VoidCallback? onNewFolder;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    void close(VoidCallback next) {
      final route = ModalRoute.of(context);
      Navigator.of(context).pop();
      // Push the form route after the sheet has dismissed to avoid UI jank.
      if (route != null) {
        unawaited(
          route.completed.then((_) {
            if (rootContext.mounted) next();
          }),
        );
      } else if (rootContext.mounted) {
        next();
      }
    }

    final options = saveOptions(context, includeScanner: includeScanner);
    // An opaque surface and a single composited layer keep the entrance
    // independent of the list, images and glass navigation bar behind it.
    return RepaintBoundary(
      child: Material(
        color: colors.backgroundBase,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * .84,
            ),
            // Small, fixed menu. Avoid shrink-wrapped sliver layout and
            // per-row layers while retaining scroll on short screens.
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: colors.strokeDark,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(6, 8, 0, 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            folderName ?? context.strings.saveToDatabase,
                            style: TextStyles.h2.copyWith(
                              color: colors.textBase,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Close',
                          onPressed: () => Navigator.pop(context),
                          icon: HugeIcon(
                            icon: HugeIcons.strokeRoundedCancel01,
                            size: 20,
                            color: colors.textBase,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (includeScanner)
                    Row(
                      children: [
                        for (final item in options.take(2))
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              child: Material(
                                color: item.tint.withValues(alpha: .13),
                                borderRadius: BorderRadius.circular(18),
                                clipBehavior: Clip.antiAlias,
                                child: InkWell(
                                  onTap: () => close(
                                    () => handleSaveOption(
                                      rootContext,
                                      item.type,
                                      onUploadDocument: onUploadDocument,
                                      onUploadFiles: onUploadFiles,
                                      folder: folder,
                                    ),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 16,
                                      horizontal: 5,
                                    ),
                                    child: Column(
                                      children: [
                                        HugeIcon(
                                          icon: item.icon,
                                          color: item.tint,
                                          size: 28,
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          item.title,
                                          style: TextStyles.bodyBold.copyWith(
                                            color: colors.textBase,
                                          ),
                                          textAlign: TextAlign.center,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  const SizedBox(height: 12),
                  Material(
                    color: colors.fillLight,
                    clipBehavior: Clip.antiAlias,
                    borderRadius: BorderRadius.circular(20),
                    child: Column(
                      children: [
                        if (onNewFolder case final create?)
                          _row(
                            context,
                            HugeIcons.strokeRoundedFolderAdd,
                            colors.primary,
                            context.strings.newFolder,
                            context.strings.newFolderDetails,
                            () => close(create),
                          ),
                        for (final item in options.skip(includeScanner ? 2 : 0))
                          _row(
                            context,
                            item.icon,
                            item.tint,
                            item.title,
                            item.description,
                            () => close(
                              () => handleSaveOption(
                                rootContext,
                                item.type,
                                onUploadDocument: onUploadDocument,
                                onUploadFiles: onUploadFiles,
                                folder: folder,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(
    BuildContext context,
    List<List<dynamic>> icon,
    Color tint,
    String title,
    String description,
    VoidCallback tap,
  ) {
    final c = context.componentColors;
    return InkWell(
      onTap: tap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: tint.withValues(alpha: .13),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Center(
                child: HugeIcon(icon: icon, color: tint, size: 21),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyles.bodyBold.copyWith(color: c.textBase),
                  ),
                  Text(
                    description,
                    style: TextStyles.mini.copyWith(color: c.textLight),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
