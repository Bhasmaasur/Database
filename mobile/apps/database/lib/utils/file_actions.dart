import "dart:io";

import "package:vault_strings/vault_strings.dart";
import "package:vault_ui/utils/toast_util.dart";
import "package:database/models/info/info_item.dart";
import "package:database/pages/page_store.dart";
import "package:database/pages/ui/page_menu.dart";
import "package:database/services/collections/collections_service.dart";
import "package:database/services/favorites_service.dart";
import "package:database/services/files/download/file_downloader.dart";
import "package:database/services/files/sync/metadata_updater_service.dart";
import "package:database/services/files/sync/models/file.dart";
import "package:database/services/files/working_copies.dart";
import "package:database/services/info_file_service.dart";
import "package:database/services/trash/models/trash_file.dart";
import "package:database/services/trash/trash_service.dart";
import "package:database/ui/components/delete_confirmation_sheet.dart";
import "package:database/ui/components/file_edit_sheet.dart";
import "package:database/ui/components/database_progress_dialog.dart";
import "package:database/ui/pages/account_credentials_page.dart";
import "package:database/ui/pages/base_info_page.dart";
import "package:database/ui/pages/emergency_contact_page.dart";
import "package:database/ui/pages/personal_note_page.dart";
import "package:database/ui/pages/physical_records_page.dart";
import "package:database/ui/tools/tool_page.dart";
import "package:database/utils/bottom_sheet_illustration.dart";
import "package:database/utils/error_sheet.dart";
import "package:database/utils/info_item_utils.dart";
import "package:logging/logging.dart";
import "package:material_ui/material_ui.dart";
import "package:path/path.dart" as p;
import "package:share_plus/share_plus.dart";

class FileActions {
  static final _logger = Logger("FileActions");

  static Future<void> editFile(
    BuildContext context,
    DatabaseFile file, {
    VoidCallback? onSuccess,
  }) async {
    if (file is TrashFile) {
      _logger.warning(
        'Ignoring edit request for trashed file ${file.uploadedFileID}',
      );
      return;
    }

    if (InfoFileService.instance.isInfoFile(file)) {
      await _editInfoFile(context, file);
      return;
    }

    _logger.info('Opening edit dialog for file ${file.uploadedFileID}');

    final editableCollections = await CollectionService.instance
        .getCollectionsForUI();

    final currentCollections = await CollectionService.instance
        .getCollectionsForFile(file);

    final favoriteCollection = await CollectionService.instance
        .getOrCreateImportantCollection();

    final currentCollectionIds = currentCollections.map((c) => c.id).toSet();

    if (!context.mounted) return;
    final result = await showFileEditSheet(
      context,
      file: file,
      collections: editableCollections,
    );

    if (result == null) {
      return;
    }

    // Fetch collections in case new ones were created during file edit dialog
    final updatedAllCollections = await CollectionService.instance
        .getCollections();

    final dialog = context.mounted
        ? await showDatabaseProgressDialog(context, context.strings.pleaseWait)
        : null;

    try {
      final currentTitle = file.displayName;
      final hasMetadataChanged = result.title != currentTitle;

      if (hasMetadataChanged) {
        _logger.info('Updating file metadata: title changed');
        final metadataUpdateSuccess = await MetadataUpdaterService.instance
            .editFileName(file, result.title);

        if (!metadataUpdateSuccess) {
          await dialog?.hide();
          if (!context.mounted) {
            return;
          }
          showToast(
            context,
            context.strings.failedToUpdateFile(error: 'Metadata update failed'),
          );
          return;
        }
      }
      final selectedCollectionIds = result.selectedCollections
          .map((c) => c.id)
          .toSet();

      final wasFavorite = currentCollectionIds.contains(favoriteCollection.id);
      final isFavoriteNow = selectedCollectionIds.contains(
        favoriteCollection.id,
      );

      if (wasFavorite && !isFavoriteNow) {
        await FavoritesService.instance.removeFromFavorites(file);
      } else if (!wasFavorite && isFavoriteNow) {
        await FavoritesService.instance.addToFavorites(file);
      }

      final regularCurrentIds = currentCollectionIds
          .where((id) => id != favoriteCollection.id)
          .toSet();
      final regularSelectedIds = selectedCollectionIds
          .where((id) => id != favoriteCollection.id)
          .toSet();

      final collectionsToRemove = regularCurrentIds.difference(
        regularSelectedIds,
      );

      final collectionsToAdd = regularSelectedIds.difference(regularCurrentIds);

      if (regularSelectedIds.isEmpty && collectionsToRemove.isNotEmpty) {
        _logger.info('All collections deselected, moving to uncategorized');

        for (final collectionId in collectionsToRemove) {
          try {
            final collection = updatedAllCollections.firstWhere(
              (c) => c.id == collectionId,
            );
            await CollectionService.instance.moveFilesFromCurrentCollection(
              context.mounted ? context : null,
              collection,
              [file],
            );
          } catch (e) {
            final collection = updatedAllCollections.firstWhere(
              (c) => c.id == collectionId,
            );
            _logger.severe(
              'Failed to remove file from collection (ID: ${collection.id}): $e',
            );
          }
        }
      } else {
        for (final collectionId in collectionsToAdd) {
          final collection = updatedAllCollections.firstWhere(
            (c) => c.id == collectionId,
          );

          try {
            await CollectionService.instance.addToCollection(
              collection,
              file,
              runSync: false,
            );
          } catch (e) {
            _logger.severe(
              'Failed to move file to collection (ID: ${collection.id}): $e',
            );
          }
        }

        for (final collectionId in collectionsToRemove) {
          final collection = updatedAllCollections.firstWhere(
            (c) => c.id == collectionId,
          );
          await CollectionService.instance.moveFilesFromCurrentCollection(
            context.mounted ? context : null,
            collection,
            [file],
          );
        }
      }

      await CollectionService.instance.sync();
      await dialog?.hide();
      onSuccess?.call();

      if (!context.mounted) {
        return;
      }

      showToast(context, context.strings.fileUpdatedSuccessfully);
    } catch (e) {
      await dialog?.hide();
      _logger.severe('Failed to update file collections: $e');

      if (!context.mounted) {
        return;
      }
      await showDatabaseErrorSheet(context, e);
    }
  }

  static Future<void> _editInfoFile(BuildContext context, DatabaseFile file) async {
    Widget page;
    final infoItem = InfoFileService.instance.extractInfoFromFile(file);

    if (infoItem == null) {
      _logger.warning(
        'File ${file.uploadedFileID} marked as info file but no info payload found',
      );
      return;
    }

    switch (infoItem.type) {
      case InfoType.note:
        page = PersonalNotePage(mode: InfoPageMode.edit, existingFile: file);
        break;
      case InfoType.accountCredential:
        page = AccountCredentialsPage(
          mode: InfoPageMode.edit,
          existingFile: file,
        );
        break;
      case InfoType.physicalRecord:
        page = PhysicalRecordsPage(mode: InfoPageMode.edit, existingFile: file);
        break;
      case InfoType.emergencyContact:
        page = EmergencyContactPage(
          mode: InfoPageMode.edit,
          existingFile: file,
        );
        break;
    }

    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (context) => page));
  }

  /// Hands a decrypted copy to another app, and deletes it when that app had time to read it.
  static Future<void> shareFile(BuildContext context, DatabaseFile file) async {
    final info = InfoFileService.instance.extractInfoFromFile(file);
    if (info != null) {
      await SharePlus.instance.share(
        ShareParams(
          text: infoItemAsText(context, info),
          subject: file.displayName,
        ),
      );
      return;
    }

    if (file.isPage) {
      final content = await runJob(
        context,
        'Opening…',
        (_) => file is TrashFile || file.pageID == null
            ? PageStore.openFile(file)
            : PageStore.instance.open(file.pageID!),
      );
      if (content != null && context.mounted) {
        await exportPage(context, content);
      }
      return;
    }

    DatabaseProgressDialog? dialog;
    // The document is open, and stays open after sharing.
    final isShown = await File(getCachedDecryptedFilePath(file)).exists();
    if (!context.mounted) return;
    try {
      dialog = await showDatabaseProgressDialog(
        context,
        context.strings.downloading,
      );
      final decrypted = await downloadAndDecrypt(
        file,
        await CollectionService.instance.getFileKey(file),
        progressCallback: (done, total) {
          if (total <= 0 || !context.mounted) return;
          dialog?.update(
            message: context.strings.downloadingProgress(
              percentage: (done * 100 / total).clamp(0, 100).round(),
            ),
          );
        },
        shouldUseCache: true,
      );
      if (decrypted == null) throw Exception("Could not decrypt the file");
      final folder = Directory(getShareDirectoryPath());
      if (await folder.exists()) await folder.delete(recursive: true);
      await folder.create(recursive: true);
      final name = file.displayName.replaceAll(RegExp(r'[\\/:*?"<>|]'), "_");
      final path = p.join(folder.path, name);
      final copy = isShown
          ? await decrypted.copy(path)
          : await decrypted.rename(path);
      await dialog.hide();
      try {
        await SharePlus.instance.share(ShareParams(files: [XFile(copy.path)]));
      } finally {
        // The other app reads a copy that the share plugin made.
        await deleteWorkingCopy(copy);
        deleteHandedOverCopiesLater();
      }
    } catch (e, s) {
      _logger.severe("Failed to share file", e, s);
      await dialog?.hide();
      if (context.mounted) await showDatabaseErrorSheet(context, e);
    }
  }

  static Future<void> deleteFile(
    BuildContext context,
    DatabaseFile file, {
    VoidCallback? onSuccess,
  }) async {
    final confirmation = await showDeleteConfirmationSheet(
      context,
      driveChoice: TrashService.instance.usesDrive,
      title: context.strings.moveToTrashQuestion,
      body: context.strings.itemsWillBeMovedToTrash(count: 1),
      deleteButtonLabel: context.strings.deleteItemCount(count: 1),
      illustration: DatabaseBottomSheetIllustration.delete(),
    );

    if (confirmation == null) {
      return;
    }

    final dialog = context.mounted
        ? await showDatabaseProgressDialog(context, context.strings.deletingFile)
        : null;

    try {
      final collections = await CollectionService.instance
          .getCollectionsForFile(file);
      final moved = <DatabaseFile>[];
      if (file.pageID case final page?) {
        moved.addAll(await PageStore.instance.trash(page));
      } else if (collections.isNotEmpty) {
        await CollectionService.instance.trashFile(file, collections.first);
        moved.add(file);
      }
      final synced =
          !confirmation.permanent ||
          moved.isEmpty ||
          await TrashService.instance.deleteFromTrash(moved);
      await dialog?.hide();
      if (context.mounted) {
        showToast(
          context,
          synced
              ? context.strings.fileDeletedSuccessfully
              : TrashService.pendingMessage,
        );
      }

      onSuccess?.call();
    } catch (e) {
      await dialog?.hide();

      if (context.mounted) {
        await showDatabaseErrorSheet(context, e);
      }
    }
  }

  static bool isImportant(DatabaseFile file) {
    return FavoritesService.instance.isFavoriteCache(file);
  }

  static Future<void> markImportant(
    BuildContext context,
    DatabaseFile file, {
    VoidCallback? onSuccess,
  }) async {
    final isCurrentlyImportant = isImportant(file);
    final dialog = await showDatabaseProgressDialog(
      context,
      isCurrentlyImportant
          ? context.strings.removingFromImportant
          : context.strings.markingAsImportant,
    );

    try {
      if (isCurrentlyImportant) {
        await FavoritesService.instance.removeFromFavorites(file);
      } else {
        await FavoritesService.instance.addToFavorites(file);
      }

      await dialog.hide();

      if (context.mounted) {
        showToast(
          context,
          !isCurrentlyImportant
              ? context.strings.fileMarkedAsImportant
              : context.strings.fileRemovedFromImportant,
        );
      }

      onSuccess?.call();
    } catch (e, stackTrace) {
      _logger.severe("Failed to toggle important status: $e", e, stackTrace);
      await dialog.hide();

      if (context.mounted) {
        await showDatabaseErrorSheet(context, e);
      }
    }
  }

  static Future<void> markMultipleImportant(
    BuildContext context,
    List<DatabaseFile> files, {
    VoidCallback? onSuccess,
  }) async {
    final dialog = await showDatabaseProgressDialog(
      context,
      context.strings.markingAsImportant,
    );

    try {
      final filesToMark = files
          .where((file) => !FavoritesService.instance.isFavoriteCache(file))
          .toList();

      if (filesToMark.isEmpty) {
        await dialog.hide();
        if (context.mounted) {
          showToast(context, context.strings.allFilesAlreadyMarkedAsImportant);
        }
        return;
      }

      await FavoritesService.instance.updateFavorites(filesToMark, true);

      await dialog.hide();

      if (context.mounted) {
        showToast(
          context,
          context.strings.filesMarkedAsImportant(count: filesToMark.length),
        );
      }

      onSuccess?.call();
    } catch (e, stackTrace) {
      _logger.severe(
        "Failed to mark multiple files as important: $e",
        e,
        stackTrace,
      );
      await dialog.hide();

      if (context.mounted) {
        await showDatabaseErrorSheet(context, e);
      }
    }
  }
}
