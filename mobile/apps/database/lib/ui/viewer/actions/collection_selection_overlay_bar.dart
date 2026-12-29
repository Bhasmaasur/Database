import "package:dbui_components/hugeicons.dart";
import "package:vault_strings/vault_strings.dart";
import "package:database/models/selected_collections.dart";
import "package:database/ui/components/selection_bar.dart";
import "package:database/utils/collection_actions.dart";
import "package:database/utils/error_sheet.dart";
import "package:logging/logging.dart";
import "package:material_ui/material_ui.dart";

class CollectionSelectionOverlayBar extends StatefulWidget {
  final SelectedCollections selectedCollections;

  const CollectionSelectionOverlayBar({
    required this.selectedCollections,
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
      );
    },
  );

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
