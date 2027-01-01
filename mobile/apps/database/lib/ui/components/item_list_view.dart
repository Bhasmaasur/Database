import 'package:database/models/selected_collections.dart';
import 'package:database/models/selected_files.dart';
import 'package:database/services/collections/models/collection.dart';
import 'package:database/services/files/sync/models/file.dart';
import "package:database/ui/components/collection_list_widget.dart";
import "package:database/ui/components/empty_state_widget.dart";
import "package:database/ui/components/file_list_widget.dart";
import "package:database/ui/components/list_row.dart";
import 'package:database/ui/pages/folder_page.dart';
import 'package:database/utils/collection_sort_util.dart';
import 'package:database/utils/folder_tree.dart';
import "package:dbui_components/dbui_components.dart";
import "package:dbui_components/hugeicons.dart";
import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";
import 'package:vault_pure_utils/vault_pure_utils.dart';
import "package:vault_strings/vault_strings.dart";
import "package:vault_ui/utils/toast_util.dart";

/// Folders and files. It is a sliver, so that only what is on the screen has to be drawn.
class ItemListView extends StatefulWidget {
  final void Function(Collection)? onOpenFolder;
  final List<DatabaseFile> files;
  final List<Collection> collections;

  /// Shown if there is nothing else.
  final Widget? emptyStateWidget;
  final SelectedCollections? selectedCollections;
  final SelectedFiles? selectedFiles;
  final bool selectionEnabled;
  final bool filesFirst;

  /// Always, or only where there are folders and files.
  final bool showSectionHeaders;
  final bool foldersAsTiles;
  final VoidCallback? onFileSelectionStarted;
  final VoidCallback? onCollectionSelectionStarted;

  /// Which folder is in which. For telling how much is in a folder.
  final FolderTree? folderTree;

  /// Tells which folders a folder is in, where that is not clear.
  final bool showPlaces;

  const ItemListView({
    super.key,
    this.onOpenFolder,
    this.files = const [],
    this.collections = const [],
    this.emptyStateWidget,
    this.selectedCollections,
    this.selectedFiles,
    this.selectionEnabled = true,
    this.filesFirst = false,
    this.showSectionHeaders = false,
    this.foldersAsTiles = true,
    this.onFileSelectionStarted,
    this.onCollectionSelectionStarted,
    this.folderTree,
    this.showPlaces = false,
  });

  @override
  State<ItemListView> createState() => _ItemListViewState();
}

class _ItemListViewState extends State<ItemListView> {
  List<Collection> _folders = const [];

  @override
  void initState() {
    super.initState();
    _sortFolders();
  }

  @override
  void didUpdateWidget(ItemListView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.collections != oldWidget.collections) _sortFolders();
  }

  void _sortFolders() =>
      _folders = CollectionSortUtil.getSortedCollections(widget.collections);

  Future<void> _navigateToCollectionPage(Collection collection) async {
    if (widget.selectedFiles?.hasSelections ?? false) {
      widget.selectedFiles!.clearAll();
    }
    if (widget.onOpenFolder case final open?) {
      open(collection);
      return;
    }
    await routeToPage(context, FolderPage(collection: collection));
  }

  void _toggleCollectionSelection(Collection collection) {
    HapticFeedback.lightImpact();
    widget.onCollectionSelectionStarted?.call();
    widget.selectedCollections!.toggleSelection(collection);
  }

  void _toggleFileSelection(DatabaseFile file) {
    if (!widget.selectionEnabled) {
      showToast(context, "Multi-select for shared files coming soon");
      return;
    }
    HapticFeedback.lightImpact();
    widget.onFileSelectionStarted?.call();
    widget.selectedFiles!.toggleSelection(file);
  }

  @override
  Widget build(BuildContext context) {
    final files = widget.files;
    if (_folders.isEmpty && files.isEmpty) {
      return SliverToBoxAdapter(
        child:
            widget.emptyStateWidget ??
            EmptyStateWidget(
              icon: HugeIcons.strokeRoundedFolder01,
              title: context.strings.noFilesFound,
            ),
      );
    }
    final hasHeaders =
        widget.showSectionHeaders || (_folders.isNotEmpty && files.isNotEmpty);
    final sections = [
      if (_folders.isNotEmpty) ...[
        if (hasHeaders) _header(context.strings.folders, _folders.length),
        if (widget.foldersAsTiles) _tiles() else _folderRows(),
      ],
      if (files.isNotEmpty) ...[
        if (hasHeaders) _header(context.strings.itemsLabel, files.length),
        _fileRows(),
      ],
    ];
    final folderSections = _folders.isEmpty ? 0 : (hasHeaders ? 2 : 1);
    return SliverMainAxisGroup(
      slivers: widget.filesFirst
          ? [...sections.skip(folderSections), ...sections.take(folderSections)]
          : sections,
    );
  }

  Widget _header(String title, int count) => SliverToBoxAdapter(
    child: Semantics(
      container: true,
      header: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 18, 4, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(
              child: Text(
                title,
                style: TextStyles.display3.copyWith(
                  color: context.componentColors.textBase,
                ),
              ),
            ),
            Text(
              '$count',
              style: TextStyles.body.copyWith(
                color: context.componentColors.textLight,
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _tiles() {
    final scale = MediaQuery.textScalerOf(context).scale(10) / 10;
    return SliverGrid.builder(
      gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 240,
        mainAxisExtent: 86 + 40 * scale,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
      ),
      itemCount: _folders.length,
      itemBuilder: (context, index) => _folder(_folders[index], null),
    );
  }

  Widget _folderRows() =>
      _card(_folders.length, (index, place) => _folder(_folders[index], place));

  Widget _fileRows() => _card(
    widget.files.length,
    (index, place) => _file(widget.files[index], place),
  );

  Widget _card(int count, Widget Function(int index, RowPlace place) row) =>
      DecoratedSliver(
        decoration: ListRow.card(context.componentColors),
        sliver: SliverList.builder(
          itemCount: count,
          itemBuilder: (context, index) =>
              row(index, (isFirst: index == 0, isLast: index == count - 1)),
        ),
      );

  Widget _folder(Collection folder, RowPlace? place) {
    CollectionListWidget build({
      required void Function(Collection) onTap,
      void Function(Collection)? onLongPress,
    }) => CollectionListWidget(
      collection: folder,
      place: place,
      folderTree: widget.folderTree,
      showPlace: widget.showPlaces,
      selectedCollections: widget.selectedCollections,
      onTapCallback: onTap,
      onLongPressCallback: onLongPress,
    );
    final selected = widget.selectedCollections;
    if (selected == null) return build(onTap: _navigateToCollectionPage);
    return ListenableBuilder(
      listenable: selected,
      builder: (context, _) => selected.hasSelections
          ? build(
              onTap: _toggleCollectionSelection,
              onLongPress: _navigateToCollectionPage,
            )
          : build(
              onTap: _navigateToCollectionPage,
              onLongPress: _toggleCollectionSelection,
            ),
    );
  }

  Widget _file(DatabaseFile file, RowPlace place) {
    final selected = widget.selectedFiles;
    if (selected == null) return FileListWidget(file: file, place: place);
    return ListenableBuilder(
      listenable: selected,
      builder: (context, _) => FileListWidget(
        file: file,
        place: place,
        selectedFiles: selected,
        onTapCallback: selected.hasSelections ? _toggleFileSelection : null,
        onLongPressCallback: selected.hasSelections
            ? null
            : _toggleFileSelection,
      ),
    );
  }
}

class FileListViewHelpers {
  static Widget createSearchEmptyState({
    required BuildContext context,
    required String searchQuery,
    String? message,
  }) {
    return Center(
      child: EmptyStateWidget(
        icon: HugeIcons.strokeRoundedSearch01,
        title: context.strings.searchEmptyTitle,
        subtitle: context.strings.searchEmptyDescription,
      ),
    );
  }

  static Widget createSearchEverywhereFooter({
    required BuildContext context,
    required String searchQuery,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Spacing.lg),
      child: SettingsItem(
        icon: HugeIcons.strokeRoundedSearch01,
        title: context.strings.searchEverywhereTitle(query: searchQuery),
        subtitle: context.strings.searchEverywhereSubtitle,
        onTap: onTap,
      ),
    );
  }
}
