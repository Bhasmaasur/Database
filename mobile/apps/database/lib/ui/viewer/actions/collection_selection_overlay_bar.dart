import "package:database/models/selected_collections.dart";
import "package:database/services/collections/models/collection.dart";
import "package:database/services/files/sync/metadata_updater_service.dart";
import "package:database/ui/components/database_progress_dialog.dart";
import "package:database/ui/components/selection_bar.dart";
import "package:database/utils/collection_actions.dart";
import "package:database/utils/error_sheet.dart";
import "package:dbui_components/hugeicons.dart";
import "package:logging/logging.dart";
import "package:material_ui/material_ui.dart";
import "package:vault_strings/vault_strings.dart";
import "package:vault_ui/utils/toast_util.dart";

class CollectionSelectionOverlayBar extends StatefulWidget {
  final SelectedCollections selectedCollections;
  final bool isArchiveMode;

  const CollectionSelectionOverlayBar({
    required this.selectedCollections,
    this.isArchiveMode = false,
    super.key,
  });

  @override
  State<CollectionSelectionOverlayBar> createState() =>
      _CollectionSelectionOverlayBarState();
}

class _CollectionSelectionOverlayBarState
    extends State<CollectionSelectionOverlayBar> {
  static final _logger = Logger('CollectionSelectionOverlayBar');

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.selectedCollections,
    builder: (context, _) {
      final l10n = context.strings;
      final folders = widget.selectedCollections.collections.toList();
      return SelectionBar(
        actions: folders.isEmpty
            ? const []
            : [
                if (folders.every((folder) => folder.type.canNest))
                  SelectionAction(
                    icon: widget.isArchiveMode
                        ? HugeIcons.strokeRoundedArchiveArrowUp
                        : HugeIcons.strokeRoundedArchiveArrowDown,
                    label: widget.isArchiveMode ? 'Unarchive' : 'Archive',
                    onTap: () => _archive(folders),
                  ),
                if (!widget.isArchiveMode) ...[
                  if (folders.length == 1)
                    SelectionAction(
                      icon: HugeIcons.strokeRoundedPencilEdit02,
                      label: l10n.rename,
                      onTap: () => _run(
                        CollectionActions.renameCollection(
                          context,
                          folders.single,
                        ),
                      ),
                    ),
                  SelectionAction(
                    icon: HugeIcons.strokeRoundedFolderMoveTo,
                    label: l10n.moveItems,
                    onTap: () async {
                      final isMoved = await CollectionActions.moveCollections(
                        context,
                        folders,
                      );
                      if (isMoved && mounted) {
                        widget.selectedCollections.clearAll();
                      }
                    },
                  ),
                  SelectionAction(
                    icon: HugeIcons.strokeRoundedDelete02,
                    label: l10n.delete,
                    onTap: () => _run(
                      CollectionActions.deleteCollections(context, folders),
                    ),
                    isDestructive: true,
                  ),
                ],
              ],
      );
    },
  );

  bool _busy = false;

  Future<void> _archive(List<Collection> folders) async {
    if (_busy) return;
    _busy = true;
    final archived = !widget.isArchiveMode;
    try {
      final dialog = await showDatabaseProgressDialog(
        context,
        archived ? 'Archiving…' : 'Restoring…',
      );
      try {
        await MetadataUpdaterService.instance.setFoldersArchived(
          folders,
          archived: archived,
        );
      } finally {
        await dialog.hide();
      }
      if (!mounted) return;
      widget.selectedCollections.clearAll();
      showToast(
        context,
        archived ? 'Moved to Archive' : 'Removed from Archive',
      );
    } catch (error) {
      if (mounted) await showDatabaseErrorSheet(context, error);
    } finally {
      _busy = false;
    }
  }

  Future<void> _run(Future<void> action) async {
    try {
      await action;
    } catch (e, s) {
      _logger.severe("Could not change folders", e, s);
      if (mounted) await showDatabaseErrorSheet(context, e);
    }
    if (mounted) widget.selectedCollections.clearAll();
  }
}
