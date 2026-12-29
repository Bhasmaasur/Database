import "package:dbui_components/dbui_components.dart";
import "package:dbui_components/hugeicons.dart";
import "package:vault_strings/vault_strings.dart";
import "package:database/extensions/collection_extension.dart";
import "package:database/models/selected_collections.dart";
import "package:database/services/collections/collections_service.dart";
import "package:database/services/collections/models/collection.dart";
import "package:database/ui/components/folder_glyph.dart";
import "package:database/ui/components/list_row.dart";
import "package:database/ui/pages/folder_page.dart";
import "package:database/utils/folder_tree.dart";
import "package:material_ui/material_ui.dart";

/// A folder, as a tile or as a row of a list.
class CollectionListWidget extends StatelessWidget {
  final Collection collection;
  final FolderTree? folderTree;

  /// Whether to tell which folders it is in.
  final bool showPlace;

  /// A tile if it is null.
  final RowPlace? place;
  final SelectedCollections? selectedCollections;
  final void Function(Collection)? onTapCallback;
  final void Function(Collection)? onLongPressCallback;

  const CollectionListWidget({
    super.key,
    required this.collection,
    this.folderTree,
    this.showPlace = false,
    this.place,
    this.selectedCollections,
    this.onTapCallback,
    this.onLongPressCallback,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final isSelecting = selectedCollections?.hasSelections ?? false;
    final isSelected =
        selectedCollections?.isCollectionSelected(collection) ?? false;
    final name = collection.displayName ?? context.strings.unnamedFolder;
    void onTap() {
      if (onTapCallback case final onTap?) {
        onTap(collection);
      } else {
        _openCollection(context);
      }
    }

    final onLongPress = onLongPressCallback == null
        ? null
        : () => onLongPressCallback!(collection);
    final details = FutureBuilder<int>(
      future: CollectionService.instance.getFileCount(collection),
      builder: (context, snapshot) => Text(
        _details(context, snapshot.data ?? 0),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyles.mini.copyWith(color: colors.textLight),
      ),
    );

    if (place case final place?) {
      return ListRow(
        leading: FolderGlyph(type: collection.type, width: 42),
        title: name,
        details: details,
        trailing: isSelecting
            ? null
            : HugeIcon(
                icon: HugeIcons.strokeRoundedArrowRight01,
                size: 20,
                strokeWidth: 2,
                color: colors.textLighter.withValues(alpha: .8),
              ),
        place: place,
        isSelecting: isSelecting,
        isSelected: isSelected,
        onTap: onTap,
        onLongPress: onLongPress,
      );
    }
    return _FolderTile(
      collection: collection,
      name: name,
      details: details,
      isSelecting: isSelecting,
      isSelected: isSelected,
      onTap: onTap,
      onLongPress: onLongPress,
    );
  }

  String _details(BuildContext context, int items) {
    final folders = folderTree?.childrenOf(collection).length ?? 0;
    return [
      if (showPlace) ?folderTree?.placeOf(collection),
      if (folders > 0) context.strings.folderCount(count: folders),
      if (items > 0 || folders == 0) context.strings.itemCount(count: items),
    ].join(' · ');
  }

  void _openCollection(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => FolderPage(collection: collection),
      ),
    );
  }
}

class _FolderTile extends StatefulWidget {
  const _FolderTile({
    required this.collection,
    required this.name,
    required this.details,
    required this.isSelecting,
    required this.isSelected,
    required this.onTap,
    required this.onLongPress,
  });

  final Collection collection;
  final String name;
  final Widget details;
  final bool isSelecting;
  final bool isSelected;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  State<_FolderTile> createState() => _FolderTileState();
}

class _FolderTileState extends State<_FolderTile> {
  bool _isPressed = false;

  void _press(bool value) => setState(() => _isPressed = value);

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return Semantics(
      button: true,
      selected: widget.isSelected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        onTapDown: (_) => _press(true),
        onTapUp: (_) => _press(false),
        onTapCancel: () => _press(false),
        child: AnimatedScale(
          scale: _isPressed ? .97 : 1,
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            decoration: BoxDecoration(
              color: colors.fillLight,
              borderRadius: BorderRadius.circular(Radii.button),
              border: Border.all(
                color: colors.primary.withValues(
                  alpha: widget.isSelected ? 1 : 0,
                ),
                width: 2,
              ),
            ),
            padding: const EdgeInsets.fromLTRB(14, 14, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FolderGlyph(type: widget.collection.type),
                    const Spacer(),
                    if (widget.isSelecting)
                      SelectionMark(isSelected: widget.isSelected),
                  ],
                ),
                const Spacer(),
                Text(
                  widget.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyles.bodyBold.copyWith(color: colors.textBase),
                ),
                widget.details,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
