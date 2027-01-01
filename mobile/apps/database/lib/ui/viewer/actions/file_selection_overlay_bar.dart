import "package:database/events/collections_updated_event.dart";
import "package:database/models/selected_files.dart";
import "package:database/pages/page_store.dart";
import "package:database/services/collections/collections_service.dart";
import "package:database/services/collections/models/collection_view_type.dart";
import "package:database/services/configuration.dart";
import "package:database/services/favorites_service.dart";
import "package:database/services/files/sync/metadata_updater_service.dart";
import "package:database/services/files/sync/models/file.dart";
import "package:database/services/trash/trash_service.dart";
import "package:database/ui/components/database_progress_dialog.dart";
import "package:database/ui/components/delete_confirmation_sheet.dart";
import "package:database/ui/components/selection_bar.dart";
import "package:database/ui/pages/folder_browser_page.dart";
import "package:database/utils/bottom_sheet_illustration.dart";
import "package:database/utils/error_sheet.dart";
import "package:database/utils/file_actions.dart";
import "package:database/utils/file_util.dart";
import "package:database/utils/move_actions.dart";
import "package:dbui_components/hugeicons.dart";
import "package:logging/logging.dart";
import "package:material_ui/material_ui.dart";
import "package:vault_events/event_bus.dart";
import "package:vault_strings/vault_strings.dart";
import "package:vault_ui/utils/toast_util.dart";

class FileSelectionOverlayBar extends StatefulWidget {
  final SelectedFiles selectedFiles;
  final CollectionViewType? collectionViewType;
  final bool isTrashMode;
  final bool isArchiveMode;

  const FileSelectionOverlayBar({
    required this.selectedFiles,
    this.collectionViewType,
    this.isTrashMode = false,
    this.isArchiveMode = false,
    super.key,
  });

  @override
  State<FileSelectionOverlayBar> createState() =>
      _FileSelectionOverlayBarState();
}

class _FileSelectionOverlayBarState extends State<FileSelectionOverlayBar> {
  static final Logger _logger = Logger("FileSelectionOverlayBar");

  List<DatabaseFile> _getOwnedFiles(List<DatabaseFile> files) {
    final currentUserID = Configuration.instance.getUserID();
    final ownedFiles = files
        .where((file) => file.ownerID == currentUserID)
        .toList();

    final sharedCount = files.length - ownedFiles.length;
    if (sharedCount > 0 && mounted) {
      showToast(
        context,
        context.strings.actionNotSupportedForSharedFiles(count: sharedCount),
      );
    }

    return ownedFiles;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.selectedFiles,
    builder: (context, _) {
      final selected = widget.selectedFiles.files;
      return SelectionBar(
        actions: selected.isEmpty
            ? const []
            : widget.isTrashMode
            ? _trashActions(selected.toList())
            : _actions(selected.toList()),
      );
    },
  );

  List<SelectionAction> _trashActions(List<DatabaseFile> files) => [
    SelectionAction(
      icon: HugeIcons.strokeRoundedArrowTurnBackward,
      label: context.strings.restore,
      onTap: () => _restoreFiles(context, files),
    ),
    SelectionAction(
      icon: HugeIcons.strokeRoundedDelete02,
      label: context.strings.delete,
      onTap: () => _deleteFromTrash(context, files),
      isDestructive: true,
    ),
  ];

  List<SelectionAction> _actions(List<DatabaseFile> files) {
    final l10n = context.strings;
    final only = files.length == 1 ? files.first : null;
    if (widget.isArchiveMode) {
      return [
        SelectionAction(
          icon: HugeIcons.strokeRoundedArchiveArrowUp,
          label: 'Unarchive',
          onTap: () => _changeArchive(files, archived: false),
        ),
        SelectionAction(
          icon: HugeIcons.strokeRoundedDownload01,
          label: l10n.download,
          onTap: () => only != null
              ? _downloadFile(context, only)
              : _downloadMultipleFiles(context, files),
        ),
      ];
    }
    final viewType = widget.collectionViewType;
    final isImportant =
        only != null && FavoritesService.instance.isFavoriteCache(only);
    return [
      if (only != null && (viewType?.showShareOption ?? true))
        SelectionAction(
          icon: HugeIcons.strokeRoundedShare03,
          label: l10n.share,
          onTap: () => _shareFile(context, only),
        ),
      if (files.every((file) => file.canArchive && !file.isArchived))
        SelectionAction(
          icon: HugeIcons.strokeRoundedArchiveArrowDown,
          label: 'Archive',
          onTap: () => _changeArchive(files, archived: true),
        ),
      if (viewType?.showAddToCollectionOption ?? true)
        SelectionAction(
          icon: HugeIcons.strokeRoundedFolderMoveTo,
          label: l10n.moveItems,
          onTap: () => _moveToFolder(context, files),
        ),
      SelectionAction(
        icon: HugeIcons.strokeRoundedDownload01,
        label: l10n.download,
        onTap: () => only != null
            ? _downloadFile(context, only)
            : _downloadMultipleFiles(context, files),
      ),
      if (only != null && (viewType?.showEditOption ?? true))
        SelectionAction(
          icon: HugeIcons.strokeRoundedPencilEdit02,
          label: l10n.edit,
          onTap: () => _editFile(context, only),
        ),
      if (viewType?.showMarkImportantOption ?? true)
        SelectionAction(
          icon: isImportant
              ? HugeIcons.strokeRoundedStarOff
              : HugeIcons.strokeRoundedStar,
          label: isImportant ? l10n.unimportant : l10n.important,
          onTap: () => only != null
              ? _markImportant(context, only)
              : _markMultipleImportant(context, files),
        ),
      if (viewType?.showDeleteOption ?? true)
        SelectionAction(
          icon: HugeIcons.strokeRoundedDelete02,
          label: l10n.delete,
          onTap: () => only != null
              ? _deleteFile(context, only)
              : _deleteMultipleFiles(context, files),
          isDestructive: true,
        ),
    ];
  }

  bool _archiving = false;

  Future<void> _changeArchive(
    List<DatabaseFile> files, {
    required bool archived,
  }) async {
    if (_archiving || _getOwnedFiles(files).length != files.length) return;
    _archiving = true;
    try {
      final dialog = await showDatabaseProgressDialog(
        context,
        archived ? 'Archiving…' : 'Restoring…',
      );
      try {
        await MetadataUpdaterService.instance.setArchived(
          files,
          archived: archived,
        );
      } finally {
        await dialog.hide();
      }
      if (!mounted) return;
      widget.selectedFiles.clearAll();
      showToast(
        context,
        archived ? 'Moved to Archive' : 'Removed from Archive',
      );
    } catch (error) {
      if (mounted) await showDatabaseErrorSheet(context, error);
    } finally {
      _archiving = false;
    }
  }

  Future<void> _downloadFile(BuildContext context, DatabaseFile file) async {
    try {
      final success = await FileUtil.downloadFile(context, file);
      if (success && mounted) {
        widget.selectedFiles.clearAll();
      }
    } catch (e, stackTrace) {
      _logger.severe("Failed to download file: $e", e, stackTrace);
      if (context.mounted) {
        await showDatabaseErrorSheet(context, e);
      }
    }
  }

  Future<void> _downloadMultipleFiles(
    BuildContext context,
    List<DatabaseFile> files,
  ) async {
    if (files.isEmpty) {
      return;
    }

    try {
      final success = await FileUtil.downloadFiles(context, files);
      if (success && mounted) {
        widget.selectedFiles.clearAll();
      }
    } catch (e, stackTrace) {
      _logger.severe("Failed to download files: $e", e, stackTrace);
      if (context.mounted) {
        await showDatabaseErrorSheet(context, e);
      }
    }
  }

  Future<void> _shareFile(BuildContext context, DatabaseFile file) async {
    final currentUserID = Configuration.instance.getUserID();
    if (file.ownerID != currentUserID) {
      showToast(context, context.strings.shareNotSupportedForSharedFiles);
      return;
    }
    await FileActions.shareFile(context, file);
    if (mounted) {
      widget.selectedFiles.clearAll();
    }
  }

  Future<void> _editFile(BuildContext context, DatabaseFile file) async {
    final currentUserID = Configuration.instance.getUserID();
    if (file.ownerID != currentUserID) {
      showToast(context, context.strings.editNotSupportedForSharedFiles);
      return;
    }
    await FileActions.editFile(context, file);
    if (mounted) {
      widget.selectedFiles.clearAll();
    }
  }

  Future<void> _moveToFolder(
    BuildContext context,
    List<DatabaseFile> files,
  ) async {
    final ownedFiles = _getOwnedFiles(files);
    if (ownedFiles.isEmpty) return;
    final isMoved = await MoveActions.moveFiles(context, ownedFiles);
    if (isMoved && mounted) widget.selectedFiles.clearAll();
  }

  Future<void> _deleteFile(BuildContext context, DatabaseFile file) async {
    final currentUserID = Configuration.instance.getUserID();
    if (file.ownerID != currentUserID) {
      showToast(context, context.strings.deleteNotSupportedForSharedFiles);
      return;
    }
    await FileActions.deleteFile(
      context,
      file,
      onSuccess: () {
        if (mounted) {
          widget.selectedFiles.clearAll();
        }
        Bus.instance.fire(CollectionsUpdatedEvent('file_deleted'));
      },
    );
  }

  Future<void> _deleteMultipleFiles(
    BuildContext context,
    List<DatabaseFile> files,
  ) async {
    final ownedFiles = _getOwnedFiles(files);
    if (ownedFiles.isEmpty) {
      return;
    }

    final confirmation = await showDeleteConfirmationSheet(
      context,
      driveChoice: TrashService.instance.usesDrive,
      title: context.strings.moveToTrashQuestion,
      body: context.strings.itemsWillBeMovedToTrash(count: ownedFiles.length),
      deleteButtonLabel: context.strings.deleteItemCount(
        count: ownedFiles.length,
      ),
      illustration: DatabaseBottomSheetIllustration.delete(),
    );

    if (confirmation == null) {
      return;
    }

    final dialog = context.mounted
        ? await showDatabaseProgressDialog(
            context,
            context.strings.deletingFile,
          )
        : null;

    try {
      final moved = <DatabaseFile>[];
      for (final file in ownedFiles) {
        final collections = await CollectionService.instance
            .getCollectionsForFile(file);

        if (file.pageID case final page?) {
          moved.addAll(await PageStore.instance.trash(page));
        } else if (collections.isNotEmpty) {
          await CollectionService.instance.trashFile(file, collections.first);
          moved.add(file);
        }
      }
      final synced =
          !confirmation.permanent ||
          moved.isEmpty ||
          await TrashService.instance.deleteFromTrash(moved);
      await dialog?.hide();

      if (mounted) {
        widget.selectedFiles.clearAll();
      }
      if (context.mounted) {
        showToast(
          context,
          synced
              ? context.strings.fileDeletedSuccessfully
              : TrashService.pendingMessage,
        );
      }
    } catch (e, stackTrace) {
      await dialog?.hide();

      _logger.severe(
        'Failed to delete files via selection bar: $e',
        e,
        stackTrace,
      );
      if (!context.mounted) {
        return;
      }
      await showDatabaseErrorSheet(context, e);
    }
  }

  Future<void> _markImportant(BuildContext context, DatabaseFile file) async {
    final currentUserID = Configuration.instance.getUserID();
    if (file.ownerID != currentUserID) {
      showToast(context, context.strings.importantNotSupportedForSharedFiles);
      return;
    }
    await FileActions.markImportant(
      context,
      file,
      onSuccess: () {
        if (mounted) {
          widget.selectedFiles.clearAll();
        }
        Bus.instance.fire(CollectionsUpdatedEvent('file_important_toggled'));
      },
    );
  }

  Future<void> _markMultipleImportant(
    BuildContext context,
    List<DatabaseFile> files,
  ) async {
    final ownedFiles = _getOwnedFiles(files);
    if (ownedFiles.isEmpty) {
      return;
    }

    await FileActions.markMultipleImportant(
      context,
      ownedFiles,
      onSuccess: () {
        if (mounted) {
          widget.selectedFiles.clearAll();
        }
        Bus.instance.fire(CollectionsUpdatedEvent('files_marked_important'));
      },
    );
  }

  Future<void> _restoreFiles(
    BuildContext context,
    List<DatabaseFile> files,
  ) async {
    _logger.info('Opening restore dialog for ${files.length} file(s)');

    final targetCollection = await browseFoldersForFiles(
      context,
      about: files.length == 1
          ? 'Restoring “${files.single.displayName}”'
          : 'Restoring ${files.length} items',
      actionLabel: context.strings.restore,
    );
    if (targetCollection == null) return;

    final dialog = context.mounted
        ? await showDatabaseProgressDialog(
            context,
            context.strings.restoringItems,
          )
        : null;

    try {
      await TrashService.instance.restore(files, targetCollection);

      await dialog?.hide();

      if (mounted) {
        widget.selectedFiles.clearAll();
      }

      if (context.mounted) {
        showToast(
          context,
          context.strings.filesRestoredSuccessfully(count: files.length),
        );
      }
    } catch (e, stackTrace) {
      await dialog?.hide();
      _logger.severe('Failed to restore files: $e', e, stackTrace);

      if (context.mounted) {
        await showDatabaseErrorSheet(context, e);
      }
    }
  }

  Future<void> _deleteFromTrash(
    BuildContext context,
    List<DatabaseFile> files,
  ) async {
    final confirmation = await showDeleteConfirmationSheet(
      context,
      title: context.strings.permanentlyDelete,
      body: context.strings.permanentlyDeleteFilesBody(count: files.length),
      deleteButtonLabel: context.strings.yesDelete,
      illustration: DatabaseBottomSheetIllustration.delete(),
    );

    if (confirmation == null) {
      return;
    }

    final dialog = context.mounted
        ? await showDatabaseProgressDialog(
            context,
            context.strings.deletingFiles,
          )
        : null;

    try {
      final synced = await TrashService.instance.deleteFromTrash(files);

      Bus.instance.fire(CollectionsUpdatedEvent('files_deleted_from_trash'));

      await dialog?.hide();

      if (mounted) {
        widget.selectedFiles.clearAll();
      }

      if (context.mounted) {
        showToast(
          context,
          synced
              ? context.strings.filesDeletedPermanently(count: files.length)
              : TrashService.pendingMessage,
        );
      }
    } catch (e, stackTrace) {
      await dialog?.hide();
      _logger.severe('Failed to delete files from trash: $e', e, stackTrace);

      if (context.mounted) {
        await showDatabaseErrorSheet(context, e);
      }
    }
  }
}
