import "package:dbui_components/dbui_components.dart";
import 'package:vault_strings/vault_strings.dart';
import 'package:database/extensions/collection_extension.dart';
import 'package:database/services/collections/models/collection.dart';
import 'package:database/utils/collection_actions.dart';
import 'package:database/utils/collection_list_util.dart';
import 'package:database/utils/folder_tree.dart';
import 'package:material_ui/material_ui.dart';

class CollectionSelectionWidget extends StatefulWidget {
  final List<Collection> collections;
  final Set<int> selectedCollectionIds;
  final Function(int) onToggleCollection;
  final Function(List<Collection>)? onCollectionsUpdated;
  final double maxHeight;

  final String title;

  /// Where new folders are made. At the top if this is null.
  final Collection? newFolderParent;

  const CollectionSelectionWidget({
    super.key,
    required this.collections,
    required this.selectedCollectionIds,
    required this.onToggleCollection,
    this.onCollectionsUpdated,
    this.maxHeight = 168,
    required this.title,
    this.newFolderParent,
  });

  @override
  State<CollectionSelectionWidget> createState() =>
      _CollectionSelectionWidgetState();
}

class _CollectionSelectionWidgetState extends State<CollectionSelectionWidget> {
  List<Collection> _availableCollections = [];
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _updateCollections();
  }

  @override
  void didUpdateWidget(CollectionSelectionWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.collections != widget.collections) {
      _updateCollections();
    }
  }

  void _updateCollections() {
    _availableCollections = uniqueCollectionsById(widget.collections);
  }

  Future<void> _createNewCollection() async {
    final newCollection = await CollectionActions.createCollection(
      context,
      parent: widget.newFolderParent,
    );

    if (newCollection != null) {
      setState(() {
        _availableCollections.add(newCollection);
      });

      widget.onToggleCollection(newCollection.id);

      widget.onCollectionsUpdated?.call(List.of(_availableCollections));
    }
  }

  void _onCollectionTap(int collectionId) {
    widget.onToggleCollection(collectionId);
  }

  @override
  Widget build(BuildContext context) {
    final chips = <Widget>[];

    chips.add(_buildNewCollectionChip());

    final tree = FolderTree(_availableCollections);
    for (final (collection, _) in tree.list()) {
      chips.add(
        TagChipComponent(
          label: [
            ?tree.placeOf(collection),
            collection.displayName ?? context.strings.unnamedFolder,
          ].join(' / '),
          state: widget.selectedCollectionIds.contains(collection.id)
              ? TagChipComponentState.selected
              : TagChipComponentState.unselected,
          onTap: () => _onCollectionTap(collection.id),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.title.isNotEmpty) ...[
          Text(
            widget.title,
            style: TextStyles.mini.copyWith(
              color: context.componentColors.textLight,
            ),
          ),
          const SizedBox(height: 10),
        ],
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: widget.maxHeight),
            child: SizedBox(
              width: double.infinity,
              child: Scrollbar(
                controller: _scrollController,
                thumbVisibility: true,
                child: SingleChildScrollView(
                  controller: _scrollController,
                  padding: const EdgeInsets.only(right: 12, bottom: 12),
                  child: Wrap(spacing: 8, runSpacing: 8, children: chips),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildNewCollectionChip() {
    return TagChipComponent(
      label: context.strings.folderLabel,
      leading: const Icon(Icons.add_rounded),
      state: TagChipComponentState.unselected,
      onTap: _createNewCollection,
    );
  }

  List<Collection> get availableCollections => _availableCollections;
}
