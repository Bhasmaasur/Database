import "dart:io";

import "package:dbui_components/dbui_components.dart";
import "package:vault_strings/vault_strings.dart";
import "package:vault_ui/utils/toast_util.dart";
import "package:vault_utils/email_util.dart";
import "package:database/models/info/info_item.dart";
import "package:database/pages/page_export.dart";
import "package:database/pages/page_store.dart";
import "package:database/pages/ui/page_screen.dart";
import "package:database/services/collections/collections_service.dart";
import "package:database/services/configuration.dart";
import "package:database/services/documents/document.dart";
import "package:database/services/documents/document_kind.dart";
import "package:database/services/files/download/file_downloader.dart"
    as file_downloader;
import "package:database/services/files/phone_files.dart";
import "package:database/services/files/sync/models/file.dart";
import "package:database/services/files/working_copies.dart";
import "package:database/services/info_file_service.dart";
import "package:database/services/trash/models/trash_file.dart";
import 'package:database/ui/components/database_progress_dialog.dart';
import "package:database/ui/pages/account_credentials_page.dart";
import "package:database/ui/pages/base_info_page.dart";
import "package:database/ui/pages/emergency_contact_page.dart";
import "package:database/ui/pages/image_viewer_page.dart";
import "package:database/ui/pages/media_viewer_page.dart";
import "package:database/ui/pages/pdf_viewer_page.dart";
import "package:database/ui/pages/personal_note_page.dart";
import "package:database/ui/pages/physical_records_page.dart";
import "package:database/ui/pages/text_editor_page.dart";
import "package:database/ui/pages/text_viewer_page.dart";
import "package:database/ui/tools/file_studio.dart";
import "package:database/ui/tools/tool_file.dart";
import "package:database/ui/tools/tools_tab.dart";
import "package:database/ui/viewer/viewer_toolbar.dart";
import "package:database/utils/bottom_sheet_illustration.dart";
import "package:database/utils/error_sheet.dart";
import "package:database/utils/file_actions.dart";
import "package:database/utils/file_opener.dart";
import "package:logging/logging.dart";
import "package:material_ui/material_ui.dart";
import "package:path/path.dart" as p;

class FileUtil {
  static final Logger _logger = Logger("FileUtil");

  static Future<void> openFile(BuildContext context, DatabaseFile file) async {
    final l10n = context.strings;

    if (InfoFileService.instance.isInfoFile(file)) {
      return _openInfoFile(context, file);
    }

    if (file.uploadedFileID == null) {
      await showDatabaseErrorSheet(context, Exception(l10n.errorOpeningFile));
      return;
    }

    if (file.isPage) {
      if (file is TrashFile) return openTrashedPage(context, file);
      if (PageStore.instance.pageOf(file) == null) {
        await PageStore.instance.refresh();
      }
      if (context.mounted) await openPageScreen(context, file.pageID!);
      return;
    }

    if (DocumentKind.of(file.displayName) != DocumentKind.other) {
      return _view(context, StoredDocument(file));
    }
    return fileStudio(
      context,
      ToolFile.stored(file),
      external: () => _openInAnotherApp(context, file),
    );
  }

  /// Shows a document at once, while its content is still arriving. Nothing is saved.
  static Future<void> _view(
    BuildContext context,
    StoredDocument document,
  ) async {
    final file = document.file;
    final canShare =
        file is! TrashFile &&
        file.ownerID == Configuration.instance.getUserID();
    final actions = ViewerActions(
      openExternally: (viewerContext) => _openInAnotherApp(viewerContext, file),
      download: (viewerContext) => downloadFile(viewerContext, file),
      share: canShare
          ? (viewerContext) => FileActions.shareFile(viewerContext, file)
          : null,
      edit: canShare && _canEdit(document.kind)
          ? (viewerContext) => _edit(viewerContext, document)
          : null,
    );
    try {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => switch (document.kind) {
            DocumentKind.image => ImageViewerPage(
              document: document,
              actions: actions,
            ),
            DocumentKind.pdf => PdfViewerPage(
              document: document,
              actions: actions,
            ),
            DocumentKind.video || DocumentKind.audio => MediaViewerPage(
              document: document,
              actions: actions,
            ),
            DocumentKind.text || DocumentKind.other => TextViewerPage(
              document: document,
              actions: actions,
            ),
          },
        ),
      );
    } finally {
      document.close();
    }
  }

  static bool _canEdit(DocumentKind kind) => kind != DocumentKind.other;

  /// Changes the document that is being looked at, and shows it as it is then.
  static Future<void> _edit(
    BuildContext context,
    StoredDocument document,
  ) async {
    final file = document.file;
    final before = file.fileDecryptionHeader;
    if (document.kind == DocumentKind.pdf) {
      await showPdfTools(context, file);
    } else if (document.kind != DocumentKind.text) {
      await fileStudio(context, ToolFile.stored(file));
    } else {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => TextEditorPage(file: file)),
      );
    }
    if (file.fileDecryptionHeader == before || !context.mounted) return;
    final navigator = Navigator.of(context);
    final below = navigator.context;
    navigator.pop();
    if (below.mounted) await openFile(below, file);
  }

  /// Other apps can only read a file, so it has to be there for a moment.
  static Future<void> _openInAnotherApp(
    BuildContext context,
    DatabaseFile file,
  ) async {
    final l10n = context.strings;
    DatabaseProgressDialog? dialog;
    try {
      dialog = await showDatabaseProgressDialog(context, l10n.openingFile);
      final decryptedFile = await file_downloader.openFile(
        file,
        await CollectionService.instance.getFileKey(file),
        progressCallback: (received, total) {
          if (total <= 0) return;
          dialog?.update(
            message: l10n.openingFileProgress(
              percentage: (received * 100 / total).clamp(0, 100).round(),
            ),
          );
        },
      );
      await dialog.hide();
      if (decryptedFile != null) {
        await _openExternally(
          context.mounted ? context : null,
          decryptedFile,
          file,
        );
      } else if (context.mounted) {
        await showBottomSheetComponent(
          context: context,
          builder: (_) => BottomSheetComponent(
            title: l10n.errorOpeningFile,
            message: l10n.failedToDownloadOrDecrypt,
            illustration: DatabaseBottomSheetIllustration.notice(),
            actions: [
              ButtonComponent(
                label: l10n.exportLogs,
                onTap: () async {
                  await sendLogs(context);
                },
              ),
            ],
          ),
        );
      }
    } catch (e) {
      await dialog?.hide();
      if (context.mounted) await showDatabaseErrorSheet(context, e);
    }
  }

  static Future<bool> downloadFile(BuildContext context, DatabaseFile file) {
    return _downloadFiles(context, [file]);
  }

  static Future<bool> downloadFiles(
    BuildContext context,
    List<DatabaseFile> files,
  ) {
    return _downloadFiles(context, files);
  }

  static Future<bool> _downloadFiles(
    BuildContext context,
    List<DatabaseFile> files,
  ) async {
    if (files.isEmpty) {
      return false;
    }

    final total = files.length;
    final l10n = context.strings;
    final dialog = await showDatabaseProgressDialog(
      context,
      "${l10n.downloading} 0/$total",
    );

    var index = 0;
    final savedNames = <String>[];
    var hasShownInfoSkipToast = false;

    try {
      for (final file in files) {
        index += 1;
        if (context.mounted) {
          dialog.update(
            message: '${l10n.downloading} ${file.displayName} ($index/$total)',
          );
        }

        // Skip info items for now; they are meant to be viewed in-app.
        if (InfoFileService.instance.isInfoFile(file)) {
          _logger.fine(
            'Skipping info file download (ID: ${file.uploadedFileID})',
          );
          if (!hasShownInfoSkipToast && context.mounted) {
            hasShownInfoSkipToast = true;
            showToast(
              context,
              'Some items were skipped as they cannot be downloaded yet',
            );
          }
          continue;
        }

        if (file.isPage) {
          final pdf = await PageExport.ofFile(file);
          final name = _sanitizeFileName('${file.displayName}.pdf');
          try {
            if (await PhoneFiles.instance.save(pdf, name)) savedNames.add(name);
          } finally {
            await deleteWorkingCopy(pdf);
          }
          continue;
        }

        final sanitizedName = _sanitizeFileName(file.displayName);
        final baseName = _baseNameWithoutExtension(sanitizedName);
        final fileExtension = _extensionWithoutDot(file.displayName);

        final isSaved = await _saveRegularFile(
          file: file,
          targetFileName: fileExtension.isEmpty
              ? baseName
              : "$baseName.$fileExtension",
          onProgress: (percentage) {
            if (context.mounted) {
              dialog.update(
                message:
                    '${l10n.downloadingProgress(percentage: percentage)} ($index/$total)',
              );
            }
          },
        );

        if (isSaved) savedNames.add(file.displayName);
      }

      if (savedNames.isNotEmpty) {
        final message = savedNames.length == 1
            ? '${savedNames.first} saved'
            : '${savedNames.length} files saved';
        if (context.mounted) {
          showToast(context, message);
        }
      }

      return true;
    } catch (e, s) {
      _logger.severe('Failed to save files', e, s);
      if (context.mounted) {
        if (e is UnsupportedError) {
          showToast(context, 'This file type is not supported for download');
        } else {
          showToast(context, l10n.failedToDownloadOrDecrypt);
        }
      }
      return false;
    } finally {
      try {
        await dialog.hide();
      } catch (e) {
        _logger.warning('Failed to hide progress dialog: $e');
      }
    }
  }

  /// Returns false when the user did not choose where to save it.
  static Future<bool> _saveRegularFile({
    required DatabaseFile file,
    required String targetFileName,
    required ValueChanged<int> onProgress,
  }) async {
    final fileKey = await CollectionService.instance.getFileKey(file);

    final decryptedFile = await file_downloader.openFile(
      file,
      fileKey,
      useTemporaryDecryptedFile: true,
      progressCallback: (downloaded, total) {
        if (total > 0 && downloaded >= 0) {
          final percentage = ((downloaded / total) * 100).clamp(0, 100).round();
          onProgress(percentage);
        }
      },
    );

    if (decryptedFile == null) {
      throw Exception('Failed to download file (ID: ${file.uploadedFileID})');
    }

    try {
      onProgress(100);
      return await PhoneFiles.instance.save(decryptedFile, targetFileName);
    } finally {
      try {
        await decryptedFile.delete();
      } catch (e) {
        _logger.fine(
          'Unable to delete temporary file ${decryptedFile.path}: $e',
        );
      }
    }
  }

  static String _sanitizeFileName(String name) {
    final sanitized = name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
    return sanitized.isEmpty ? "file" : sanitized;
  }

  static String _baseNameWithoutExtension(String name) {
    final base = p.basenameWithoutExtension(name).trim();
    return base.isEmpty ? "file" : base;
  }

  static String _extensionWithoutDot(String name) {
    final ext = p.extension(name);
    if (ext.isEmpty) {
      return '';
    }
    return ext.replaceAll('.', '').replaceAll(RegExp(r'[\\/:*?"<>|]'), '');
  }

  static Future<void> _openInfoFile(BuildContext context, DatabaseFile file) async {
    try {
      final infoItem = InfoFileService.instance.extractInfoFromFile(file);
      if (infoItem == null) {
        await showBottomSheetComponent(
          context: context,
          builder: (_) => BottomSheetComponent(
            title: context.strings.errorOpeningFile,
            message: context.strings.unableToExtractFileInformation,
            illustration: DatabaseBottomSheetIllustration.notice(),
            actions: [
              ButtonComponent(
                label: context.strings.exportLogs,
                onTap: () async {
                  await sendLogs(context);
                },
              ),
            ],
          ),
        );
        return;
      }

      Widget page;
      switch (infoItem.type) {
        case InfoType.note:
          page = PersonalNotePage(mode: InfoPageMode.view, existingFile: file);
          break;
        case InfoType.accountCredential:
          page = AccountCredentialsPage(
            mode: InfoPageMode.view,
            existingFile: file,
          );
          break;
        case InfoType.physicalRecord:
          page = PhysicalRecordsPage(
            mode: InfoPageMode.view,
            existingFile: file,
          );
          break;
        case InfoType.emergencyContact:
          page = EmergencyContactPage(
            mode: InfoPageMode.view,
            existingFile: file,
          );
          break;
      }

      await Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (context) => page));
    } catch (e) {
      if (context.mounted) {
        await showDatabaseErrorSheet(context, e);
      }
    }
  }

  static Future<void> _openExternally(
    BuildContext? context,
    File localFile,
    DatabaseFile file,
  ) {
    return _launchFile(
      localFile,
      displayName: file.displayName,
      vaultFile: file,
      showError: ({required error, resultType}) async {
        if (context == null || !context.mounted) {
          return;
        }
        await _showOpenFileError(
          context,
          error: error,
          resultType: resultType,
          vaultFile: file,
        );
      },
    );
  }

  static Future<void> _launchFile(
    File file, {
    String? displayName,
    DatabaseFile? vaultFile,
    bool keepOriginal = false,
    required Future<void> Function({
      required String error,
      FileOpenerResultType? resultType,
    })
    showError,
  }) async {
    File fileToOpen = file;

    try {
      fileToOpen = await _prepareOpenFile(
        file,
        keepOriginal: keepOriginal,
        displayName: displayName,
        vaultFile: vaultFile,
      );

      if (!await fileToOpen.exists() || await fileToOpen.length() == 0) {
        throw Exception("File is missing or empty");
      }

      final result = await DatabaseFileOpener.open(fileToOpen.path);
      deleteHandedOverCopiesLater();
      if (result.type != FileOpenerResultType.done) {
        await showError(
          error: result.message ?? "Could not open file",
          resultType: result.type,
        );
      }
    } catch (e) {
      await showError(error: e.toString());
    }
  }

  static Future<File> _prepareOpenFile(
    File file, {
    bool keepOriginal = true,
    required String? displayName,
    required DatabaseFile? vaultFile,
  }) async {
    final contentExtension = getPreferredFileExtension(
      vaultFile,
      fallbackPath: file.path,
      fallbackName: displayName,
    );

    final launchName = _openHandoffFileName(
      displayName: displayName,
      vaultFile: vaultFile,
      contentExtension: contentExtension,
    );
    final fileDirectoryName =
        vaultFile?.uploadedFileID?.toString() ??
        file.path.hashCode.toUnsigned(32).toRadixString(16);
    final launchDir = Directory(
      p.join(
        getOpenHandoffDirectoryPath(),
        fileDirectoryName,
        DateTime.now().microsecondsSinceEpoch.toString(),
      ),
    );

    try {
      await launchDir.create(recursive: true);
      final launchPath = p.join(launchDir.path, launchName);
      if (keepOriginal) return await file.copy(launchPath);
      final moved = await file.rename(launchPath);
      // From now on it counts how long the other app has had it.
      await moved.setLastModified(DateTime.now());
      return moved;
    } catch (_) {
      throw Exception("Failed to prepare file for opening");
    }
  }

  @visibleForTesting
  static Future<File> prepareOpenFileForTest(
    File file, {
    required String? displayName,
    required DatabaseFile? vaultFile,
  }) {
    return _prepareOpenFile(
      file,
      displayName: displayName,
      vaultFile: vaultFile,
    );
  }

  static String _openHandoffFileName({
    required String? displayName,
    required DatabaseFile? vaultFile,
    required String contentExtension,
  }) {
    final rawName = displayName != null && displayName.trim().isNotEmpty
        ? displayName
        : vaultFile?.uploadedFileID != null
        ? "file-${vaultFile!.uploadedFileID}"
        : "file";
    final sanitizedName = _sanitizeFileName(p.basename(rawName));
    final sanitizedExtension = p.extension(sanitizedName);
    if (contentExtension.isEmpty ||
        sanitizedExtension.toLowerCase() == contentExtension.toLowerCase()) {
      return sanitizedName;
    }
    return "${_baseNameWithoutExtension(sanitizedName)}$contentExtension";
  }

  static Future<void> _showOpenFileError(
    BuildContext context, {
    required String error,
    FileOpenerResultType? resultType,
    DatabaseFile? vaultFile,
  }) async {
    await showBottomSheetComponent(
      context: context,
      builder: (_) => BottomSheetComponent(
        title: context.strings.oops,
        message: _openFileErrorMessage(context, error, resultType: resultType),
        illustration: DatabaseBottomSheetIllustration.notice(),
        actions: [
          ButtonComponent(
            label: context.strings.download,
            onTap: () async {
              Navigator.of(context).pop();
              await downloadFile(context, vaultFile!);
            },
          ),
        ],
      ),
    );
  }

  static String _openFileErrorMessage(
    BuildContext context,
    String error, {
    FileOpenerResultType? resultType,
  }) {
    if (resultType == FileOpenerResultType.noAppToOpen) {
      return context.strings.noAppToOpenFileDownloadInstead;
    }

    final cleaned = error
        .replaceFirst(RegExp(r"^Exception:\s*"), "")
        .replaceAll("。", ".")
        .trim();
    return context.strings.couldNotOpenFile(
      error: cleaned.isEmpty
          ? context.strings.noAppToOpenFileDownloadInstead
          : cleaned,
    );
  }
}
