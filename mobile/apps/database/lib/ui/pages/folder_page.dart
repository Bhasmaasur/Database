import "dart:async";

import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:vault_events/event_bus.dart';
import 'package:vault_strings/vault_strings.dart';
import 'package:database/events/collections_updated_event.dart';
import "package:database/extensions/collection_extension.dart";
import 'package:database/models/selected_collections.dart';
import 'package:database/models/selected_files.dart';
import 'package:database/pages/page_store.dart';
import 'package:database/services/collections/collections_service.dart';
import 'package:database/services/collections/models/collection.dart';
import "package:database/services/collections/models/collection_view_type.dart";
import "package:database/services/configuration.dart";
import 'package:database/services/files/sync/models/file.dart';
import "package:database/ui/components/collection_popup_menu_widget.dart";
import "package:database/ui/components/empty_state_widget.dart";
import 'package:database/ui/components/item_list_view.dart';
import 'package:database/ui/components/search_result_view.dart';
import 'package:database/ui/components/selection_bar.dart';
import 'package:database/ui/mixins/search_mixin.dart';
import 'package:database/ui/pages/home_page.dart';
import 'package:database/ui/pages/save_page.dart';
import 'package:database/ui/pages/uploader_page.dart';
import "package:database/ui/viewer/actions/collection_selection_overlay_bar.dart";
import "package:database/ui/viewer/actions/file_selection_overlay_bar.dart";
import "package:database/utils/collection_actions.dart";
import "package:database/utils/folder_tree.dart";
import 'package:database/utils/refresh_queue.dart';
import "package:logging/logging.dart";
import 'package:material_ui/material_ui.dart';

/// What is in a folder: other folders, and files.
class FolderPage extends UploaderPage {
  final Collection collection;

  const FolderPage({super.key, required this.collection});

  @override
  State<FolderPage> createState() => _FolderPageState();
}

class _FolderPageState extends UploaderPageState<FolderPage> with SearchMixin {
  final _logger = Logger("FolderPage");
  late StreamSubscription<CollectionsUpdatedEvent>
  _collectionUpdateSubscription;

  late Collection _collection;
  FolderTree? _tree;
  List<Collection> _folders = const [];
  bool _isLeaving = false;
  List<DatabaseFile> _files = [];
  List<DatabaseFile> _filteredFiles = [];
  late CollectionViewType collectionViewType;
  bool isQuickLink = false;

  final _selectedFiles = SelectedFiles();
  final _selectedFolders = SelectedCollections();
  final _scrollController = ScrollController();
  final _keyboardFocusNode = FocusNode();

  @override
  void onFileUploadComplete() {
    _logger.info(
      "File upload completed from FolderPage (${widget.collection.id}), refreshing collection data",
    );
    unawaited(_refresh());
  }

  @override
  List<Collection> get allCollections => [];

  @override
  List<DatabaseFile> get allFiles => _files;

  @override
  Collection get selectedCollection => _collection;

  @override
  void onSearchResultsChanged(
    List<Collection> collections,
    List<DatabaseFile> files,
  ) {
    setState(() {
      _filteredFiles = files;
    });
    _selectedFiles.retainSelection(files);
  }

  @override
  void onSearchStateChanged(bool isActive) {
    onSearchFilterChanged();
    if (!isActive) {
      setState(() {
        _filteredFiles = _files;
      });
    }
  }

  @override
  void onSearchFilterChanged() {
    if (_selectedFiles.hasSelections) _selectedFiles.clearAll();
  }

  @override
  void dispose() {
    _collectionUpdateSubscription.cancel();
    _keyboardFocusNode.dispose();
    _scrollController.dispose();
    _selectedFiles.dispose();
    _selectedFolders.dispose();
    super.dispose();
  }

  List<DatabaseFile> get _displayedFiles =>
      isSearchActive ? _filteredFiles : _files;

  bool get _isSelectionEnabled =>
      collectionViewType != CollectionViewType.quickLink;

  @override
  void initState() {
    super.initState();
    _collection = widget.collection;
    unawaited(_refresh());
    _collectionUpdateSubscription = Bus.instance
        .on<CollectionsUpdatedEvent>()
        .listen((event) async {
          _logger.info(
            "CollectionsUpdatedEvent received on FolderPage (${widget.collection.id}): ${event.source}",
          );
          await _refresh();
        });

    collectionViewType = getCollectionViewType(
      _collection,
      Configuration.instance.getUserID()!,
    );
    isQuickLink = collectionViewType == CollectionViewType.quickLink;
  }

  final _reads = RefreshQueue();
  bool _loadFailed = false;
  Future<void> _refresh() => _reads.run(_readFolder);
  Future<void> _readFolder() async {
    if (!mounted || _isLeaving) return;
    if (_loadFailed) setState(() => _loadFailed = false);
    try {
      final tree = await CollectionService.instance.getFolderTree();
      if (!mounted) return;
      final current = tree[widget.collection.id];
      if (current != null) {
        await _initializeData(current, tree);
      } else if (mounted) {
        _leave();
      }
    } catch (e, s) {
      _logger.severe('Error updating folder', e, s);
      if (mounted && _tree == null) setState(() => _loadFailed = true);
    }
  }

  /// The folder was deleted. There may be a dialog above this page, which stays.
  void _leave() {
    if (_isLeaving) return;
    _isLeaving = true;
    final navigator = Navigator.of(context);
    final route = ModalRoute.of(context);
    if (route == null || route.isCurrent) {
      navigator.pop();
    } else {
      navigator.removeRoute(route);
    }
  }

  Future<void> _initializeData(Collection collection, FolderTree tree) async {
    final files = PageStore.instance.withoutInner(
      await CollectionService.instance.getFilesInCollection(collection),
    );
    if (!mounted) return;
    _files = files;
    _collection = collection;
    _selectedFiles.retainSelection(files);
    _tree = tree;
    _folders = tree.childrenOf(collection);
    _selectedFolders.retainSelection(_folders);
    if (isSearchActive) {
      refreshSearch();
    } else {
      setState(() => _filteredFiles = _files);
    }
  }

  String get _title => _collection.displayName ?? context.strings.unnamedFolder;

  String get _summary => [
    if (_folders.isNotEmpty)
      context.strings.folderCount(count: _folders.length),
    if (_displayedFiles.isNotEmpty || _folders.isEmpty)
      context.strings.itemCount(count: _displayedFiles.length),
  ].join(' · ');

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_selectedFiles, _selectedFolders]),
      builder: (context, _) {
        final hasSelection =
            _selectedFiles.hasSelections || _selectedFolders.hasSelections;
        return PopScope(
          canPop: !hasSelection || _isLeaving,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            _selectedFiles.clearAll();
            _selectedFolders.clearAll();
          },
          child: _page(context, hasSelection: hasSelection),
        );
      },
    );
  }

  Widget _page(BuildContext context, {required bool hasSelection}) {
    final colors = context.componentColors;

    return KeyboardListener(
      focusNode: _keyboardFocusNode,
      onKeyEvent: handleKeyEvent,
      child: Scaffold(
        backgroundColor: colors.backgroundBase,
        resizeToAvoidBottomInset: false,
        body: Stack(
          children: [
            AppBarComponent(
              eyebrow: _tree?.placeOf(_collection),
              title: _title,
              subtitle: _summary,
              selection: selectionTitle(
                context,
                selectedFiles: _selectedFiles,
                files: _displayedFiles,
                selectedFolders: _selectedFolders,
                folders: _folders,
              ),
              actions: _buildActions(),
              controller: _scrollController,
              slivers: [
                ..._buildSlivers(context),
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: FloatingBarComponent.spaceFor(context) + 8,
                  ),
                ),
              ],
            ),
            PositionedDirectional(
              end: 20,
              bottom:
                  FloatingBarComponent.margin +
                  MediaQuery.viewPaddingOf(context).bottom,
              child: _addButton(isShown: !isSearchActive && !hasSelection),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: CollectionSelectionOverlayBar(
                selectedCollections: _selectedFolders,
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: FileSelectionOverlayBar(
                selectedFiles: _selectedFiles,
                collectionViewType: collectionViewType,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _addButton({required bool isShown}) => IgnorePointer(
    ignoring: !isShown,
    child: AnimatedScale(
      scale: isShown ? 1 : 0,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      child: RoundButtonComponent(
        size: FloatingBarComponent.height,
        isFilled: true,
        tooltip: context.strings.addItem(count: 1),
        onTap: _openSaveSheet,
        icon: HugeIcon(
          icon: HugeIcons.strokeRoundedPlusSign,
          color: context.componentColors.onPrimary,
          size: 28,
          strokeWidth: 2.1,
        ),
      ),
    ),
  );

  List<Widget> _buildActions() {
    if (!_collection.type.canEdit) {
      return const [];
    }

    return [CollectionPopupMenuWidget(collection: _collection)];
  }

  List<Widget> _buildSlivers(BuildContext context) {
    if (_tree == null) {
      return [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Center(
              child: _loadFailed
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(context.strings.failedToLoadFolders),
                        const SizedBox(height: 12),
                        ButtonComponent(
                          label: context.strings.retry,
                          onTap: _refresh,
                        ),
                      ],
                    )
                  : const CircularProgressIndicator.adaptive(),
            ),
          ),
        ),
      ];
    }
    if (isSearchActive) {
      return [
        SearchResultView(
          collections: const [],
          files: _filteredFiles,
          searchQuery: searchQuery,
          isHomePage: false,
          selectedFiles: _selectedFiles,
          selectionEnabled: _isSelectionEnabled,
          onSearchEverywhere: _searchEverywhere,
        ),
      ];
    }

    if (_displayedFiles.isEmpty && _folders.isEmpty) {
      return [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: 60),
            child: EmptyStateWidget(
              icon: _collection.type.canNest
                  ? HugeIcons.strokeRoundedFolder01
                  : HugeIcons.strokeRoundedStar,
              title: context.strings.folderIsEmpty,
              subtitle: _collection.type.canNest
                  ? context.strings.folderIsEmptyDetails
                  : null,
            ),
          ),
        ),
      ];
    }

    return [
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
        sliver: ItemListView(
          files: _displayedFiles,
          collections: _folders,
          folderTree: _tree,
          selectedFiles: _selectedFiles,
          selectedCollections: _selectedFolders,
          onFileSelectionStarted: _selectedFolders.clearAll,
          onCollectionSelectionStarted: _selectedFiles.clearAll,
          selectionEnabled: _isSelectionEnabled,
        ),
      ),
    ];
  }

  void _openSaveSheet() {
    showSaveBottomSheet(
      context,
      onUploadDocument: addFile,
      onUploadFiles: uploadFiles,
      folder: _collection,
      folderName: _title,
      onNewFolder: _collection.type.canNest
          ? () =>
                CollectionActions.createCollection(context, parent: _collection)
          : null,
    );
  }

  void _searchEverywhere() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (context) => HomePage(initialSearchQuery: searchQuery),
      ),
      (route) => false,
    );
  }
}
