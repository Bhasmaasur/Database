import 'package:dbui_components/dbui_components.dart';
import 'package:vault_strings/vault_strings.dart';
import 'package:database/models/selected_collections.dart';
import 'package:database/models/selected_files.dart';
import 'package:database/services/collections/models/collection.dart';
import 'package:database/services/files/sync/models/file.dart';
import 'package:database/ui/components/item_list_view.dart';
import 'package:database/ui/mixins/search_mixin.dart';
import 'package:database/utils/folder_tree.dart';
import 'package:material_ui/material_ui.dart';

class SearchResultView extends StatelessWidget {
  final List<Collection> collections;
  final List<DatabaseFile> files;
  final String searchQuery;
  final bool isHomePage;
  final VoidCallback? onSearchEverywhere;
  final SelectedFiles selectedFiles;
  final SelectedCollections? selectedCollections;
  final VoidCallback? onFileSelectionStarted;
  final VoidCallback? onCollectionSelectionStarted;
  final bool selectionEnabled;
  final SearchScope searchScope;
  final ValueChanged<SearchScope>? onScopeChanged;
  final FolderTree? folderTree;

  const SearchResultView({
    super.key,
    required this.collections,
    required this.files,
    this.searchQuery = '',
    this.isHomePage = false,
    this.onSearchEverywhere,
    required this.selectedFiles,
    this.selectedCollections,
    this.onFileSelectionStarted,
    this.onCollectionSelectionStarted,
    this.selectionEnabled = true,
    this.searchScope = SearchScope.all,
    this.onScopeChanged,
    this.folderTree,
  });

  @override
  Widget build(BuildContext context) => SliverPadding(
    padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
    sliver: SliverMainAxisGroup(
      slivers: [
        if (onScopeChanged case final onScopeChanged?)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: _scopes(context, onScopeChanged),
            ),
          ),
        ItemListView(
          files: files,
          collections: collections,
          selectedFiles: selectedFiles,
          selectedCollections: selectedCollections,
          onFileSelectionStarted: onFileSelectionStarted,
          onCollectionSelectionStarted: onCollectionSelectionStarted,
          selectionEnabled: selectionEnabled,
          filesFirst: true,
          showSectionHeaders: isHomePage,
          foldersAsTiles: false,
          folderTree: folderTree,
          showPlaces: true,
          emptyStateWidget: searchQuery.isNotEmpty
              ? FileListViewHelpers.createSearchEmptyState(
                  context: context,
                  searchQuery: searchQuery,
                )
              : null,
        ),
        if (!isHomePage && onSearchEverywhere != null && searchQuery.isNotEmpty)
          SliverToBoxAdapter(
            child: FileListViewHelpers.createSearchEverywhereFooter(
              context: context,
              searchQuery: searchQuery,
              onTap: onSearchEverywhere!,
            ),
          ),
      ],
    ),
  );

  Widget _scopes(BuildContext context, ValueChanged<SearchScope> onChanged) {
    return SizedBox(
      width: double.infinity,
      child: SegmentedComponent(
        selected: searchScope,
        onChanged: onChanged,
        segments: [
          (SearchScope.all, context.strings.all),
          (SearchScope.items, context.strings.itemsLabel),
          (SearchScope.collections, context.strings.folders),
        ],
      ),
    );
  }
}
