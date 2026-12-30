import 'dart:async';
import 'dart:io';

import "package:dbui_components/dbui_components.dart";
import 'package:dbui_components/hugeicons.dart';
import 'package:vault_strings/vault_strings.dart';
import 'package:vault_ui/utils/toast_util.dart';
import 'package:database/pages/ui/new_page_sheet.dart';
import 'package:database/ui/components/action_glyph.dart';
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
        icon: HugeIcons.strokeRoundedScanImage,
        title: l10n.scanDocumentTitle,
        description: l10n.scanDocumentDescription,
        tint: colors.green,
      ),
    SaveOption(
      type: SaveOptionType.file,
      icon: HugeIcons.strokeRoundedFileImport,
      title: l10n.saveFileTitle,
      description: l10n.saveFileDescription,
      tint: colors.primary,
    ),
    SaveOption(
      type: SaveOptionType.page,
      icon: HugeIcons.strokeRoundedQuillWrite01,
      title: 'Page',
      description: 'Write with lists, pictures, tables and boards.',
      tint: colors.accentPink,
    ),
    SaveOption(
      type: SaveOptionType.note,
      icon: HugeIcons.strokeRoundedNotebook01,
      title: l10n.personalNote,
      description: l10n.personalNoteDescription,
      tint: colors.caution,
    ),
    SaveOption(
      type: SaveOptionType.physicalRecord,
      icon: HugeIcons.strokeRoundedPackage01,
      title: l10n.physicalRecords,
      description: l10n.physicalRecordsDescription,
      tint: colors.purple,
    ),
    SaveOption(
      type: SaveOptionType.credentials,
      icon: HugeIcons.strokeRoundedKey01,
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
    constraints: const BoxConstraints(maxWidth: 540),
    useSafeArea: true,
    elevation: 0,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: .32),
    sheetAnimationStyle: reduce
        ? AnimationStyle.noAnimation
        : const AnimationStyle(
            duration: Duration(milliseconds: 140),
            reverseDuration: Duration(milliseconds: 90),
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
      if (route != null && !route.isCurrent) return;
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
    final dark = Theme.of(context).brightness == Brightness.dark;
    final highContrast = MediaQuery.highContrastOf(context);
    final english = Localizations.localeOf(context).languageCode == 'en';
    final compact =
        MediaQuery.sizeOf(context).width < 370 ||
        MediaQuery.textScalerOf(context).scale(15) > 18;
    final featured = includeScanner && !compact;
    final glass = GlassLook.of(context, GlassKind.sheet);
    final rowFill = colors.fillLight.withValues(
      alpha: highContrast
          ? 1
          : dark
          ? .8
          : .72,
    );
    String title(SaveOption item) => !english
        ? item.title
        : switch (item.type) {
            SaveOptionType.scanDocument => 'Scan document',
            SaveOptionType.file => 'Import file',
            SaveOptionType.physicalRecord => 'Physical record',
            SaveOptionType.credentials => 'Login details',
            _ => item.title,
          };
    void choose(SaveOption option) => close(
      () => handleSaveOption(
        rootContext,
        option.type,
        onUploadDocument: onUploadDocument,
        onUploadFiles: onUploadFiles,
        folder: folder,
      ),
    );

    // One moving surface. Use the app's glass tints, rim and touch response
    // without sampling the underlying document on each animation frame.
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(10, 0, 10, 10),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 520,
          maxHeight: MediaQuery.sizeOf(context).height * .87,
        ),
        child: RepaintBoundary(
          child: GlassSurface(
            kind: GlassKind.sheet,
            borderRadius: BorderRadius.circular(34),
            look: GlassLook(
              blur: 0,
              rim: glass.rim,
              tint: glass.tint.withValues(
                alpha: highContrast ? 1 : (.64 + glass.tint.a * .36),
              ),
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    colors.primary.withValues(alpha: dark ? .26 : .17),
                    Colors.white.withValues(alpha: dark ? .04 : .16),
                    colors.purple.withValues(alpha: dark ? .14 : .08),
                  ],
                  stops: const [0, .53, 1],
                ),
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: colors.textLight.withValues(alpha: .45),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 5, 0, 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: Semantics(
                              header: true,
                              child: Text(
                                folderName ?? context.strings.saveToDatabase,
                                style: TextStyles.h2.copyWith(
                                  color: colors.textBase,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: MaterialLocalizations.of(
                              context,
                            ).closeButtonTooltip,
                            onPressed: () => Navigator.pop(context),
                            icon: DecoratedBox(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: rowFill,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(8),
                                child: ActionGlyph(
                                  HugeIcons.strokeRoundedCancel01,
                                  size: 18,
                                  ink: colors.textBase,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (featured) ...[
                      Row(
                        spacing: 10,
                        children: [
                          for (final item in options.take(2))
                            Expanded(
                              child: _GlassAction(
                                label: title(item),
                                hint: item.description,
                                icon: item.icon,
                                tint: item.tint,
                                fill: rowFill,
                                featured: true,
                                onTap: () => choose(item),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                    ],
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: rowFill,
                        borderRadius: BorderRadius.circular(23),
                        border: Border.all(
                          color: Colors.white.withValues(
                            alpha: dark ? .14 : .73,
                          ),
                        ),
                      ),
                      child: Column(
                        children: [
                          if (onNewFolder case final create?)
                            _GlassAction(
                              label: context.strings.newFolder,
                              hint: context.strings.newFolderDetails,
                              icon: HugeIcons.strokeRoundedFolderAdd,
                              tint: colors.blue,
                              onTap: () => close(create),
                            ),
                          for (final (index, item)
                              in options.skip(featured ? 2 : 0).indexed) ...[
                            if (index > 0 || onNewFolder != null)
                              Padding(
                                padding: const EdgeInsetsDirectional.only(
                                  start: 62,
                                  end: 14,
                                ),
                                child: ColoredBox(
                                  color: colors.textLight.withValues(
                                    alpha: .18,
                                  ),
                                  child: const SizedBox(
                                    height: .7,
                                    width: double.infinity,
                                  ),
                                ),
                              ),
                            _GlassAction(
                              label: title(item),
                              hint: item.description,
                              icon: item.icon,
                              tint: item.tint,
                              onTap: () => choose(item),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GlassAction extends StatelessWidget {
  const _GlassAction({
    required this.label,
    required this.hint,
    required this.icon,
    required this.tint,
    required this.onTap,
    this.featured = false,
    this.fill = Colors.transparent,
  });
  final String label, hint;
  final List<List<dynamic>> icon;
  final Color tint, fill;
  final VoidCallback onTap;
  final bool featured;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final glyph = ActionGlyph(icon, size: featured ? 43 : 35, tint: tint);
    final text = Text(
      label,
      style: TextStyles.bodyBold.copyWith(color: colors.textBase),
      textAlign: featured ? TextAlign.center : TextAlign.start,
    );
    final content = featured
        ? GlassGloss(
            radius: 23,
            isStrong: false,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(23),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color.alphaBlend(tint.withValues(alpha: .19), fill),
                    fill,
                  ],
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 5,
                  vertical: 14,
                ),
                child: Column(
                  children: [glyph, const SizedBox(height: 9), text],
                ),
              ),
            ),
          )
        : Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                glyph,
                const SizedBox(width: 13),
                Expanded(child: text),
                const SizedBox(width: 8),
                Transform.flip(
                  flipX: Directionality.of(context) == TextDirection.rtl,
                  child: ActionGlyph(
                    HugeIcons.strokeRoundedArrowRight01,
                    size: 16,
                    ink: colors.textLight,
                  ),
                ),
              ],
            ),
          );
    return Semantics(
      button: true,
      label: label,
      hint: hint,
      onTap: onTap,
      excludeSemantics: true,
      child: LiquidTouch(
        radius: 22,
        growth: 2,
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          splashFactory: NoSplash.splashFactory,
          onTap: onTap,
          child: content,
        ),
      ),
    );
  }
}
