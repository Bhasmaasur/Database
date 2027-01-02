import 'dart:async';
import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoActivityIndicator;
import 'package:database/events/collections_updated_event.dart';
import 'package:database/events/opened_settings_event.dart';
import 'package:database/models/selected_collections.dart';
import 'package:database/models/selected_files.dart';
import 'package:database/pages/page_store.dart';
import 'package:database/services/collections/collections_service.dart';
import 'package:database/services/collections/models/collection.dart';
import 'package:database/services/configuration.dart';
import 'package:database/services/documents/preview_service.dart';
import 'package:database/services/files/phone_files.dart';
import 'package:database/services/files/sync/models/file.dart';
import "package:database/states/user_details_state.dart";
import 'package:database/ui/components/app_update_dialog.dart';
import "package:database/ui/components/database_progress_dialog.dart";
import "package:database/ui/components/empty_state_widget.dart";
import 'package:database/ui/components/item_list_view.dart';
import "package:database/ui/components/save_to_database_empty_state_widget.dart";
import 'package:database/ui/components/search_result_view.dart';
import 'package:database/ui/components/selection_bar.dart';
import 'package:database/ui/mixins/search_mixin.dart';
import 'package:database/ui/pages/archive_page.dart';
import 'package:database/ui/pages/save_page.dart';
import 'package:database/ui/pages/uploader_page.dart';
import 'package:database/ui/settings/settings_tab.dart';
import 'package:database/ui/tools/tools_tab.dart';
import 'package:database/ui/viewer/actions/collection_selection_overlay_bar.dart';
import "package:database/ui/viewer/actions/file_selection_overlay_bar.dart";
import "package:database/utils/bottom_sheet_illustration.dart";
import 'package:database/utils/collection_actions.dart';
import 'package:database/utils/collection_sort_util.dart';
import 'package:database/utils/error_sheet.dart';
import 'package:database/utils/folder_tree.dart';
import 'package:database/utils/refresh_queue.dart';
import 'package:database/vault/ui/backup_page.dart';
import 'package:database/vault/vault.dart';
import "package:dbui_components/dbui_components.dart";
import "package:dbui_components/hugeicons.dart";
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_events/event_bus.dart';
import "package:vault_events/models/trigger_logout_event.dart";
import 'package:vault_lock_screen/local_authentication_service.dart';
import 'package:vault_lock_screen/lock_screen_settings.dart';
import 'package:vault_strings/vault_strings.dart';

class HomePage extends UploaderPage {
  final String? initialSearchQuery;

  const HomePage({super.key, this.initialSearchQuery});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends UploaderPageState<HomePage>
    with TickerProviderStateMixin, SearchMixin {
  Timer? _checkTimer;
  AppLifecycleListener? _updatesLifecycle;

  bool _current = false;
  bool _checkDue = true;

  void _onForeground() {
    _checkDue = true;
    _scheduleCheck();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!Platform.isAndroid) return;
    final current = ModalRoute.isCurrentOf(context) == true;
    if (_current == current) return;
    _current = current;
    _scheduleCheck();
  }

  void _scheduleCheck() {
    _checkTimer?.cancel();
    if (!_current || updateScreenLocked.value) return;
    _checkTimer = Timer(const Duration(milliseconds: 350), () {
      if (!mounted || !_current || updateScreenLocked.value) return;
      if (!_checkDue && !appUpdates.hasPending && !updateRunning.value) return;
      _checkDue = false;
      unawaited(checkForUpdates(context).whenComplete(() {
        if (mounted && _current && updateRunning.value &&
            WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
          _checkTimer?.cancel();
          _checkTimer = Timer(const Duration(seconds: 3), _scheduleCheck);
        }
      }));
    });
  }

  final _selectedFiles = SelectedFiles();
  final _selectedCollections = SelectedCollections();

  /// The search field moves to the top when it is used, with what is in it.
  final _searchFieldKey = GlobalKey();
  _MainPage _page = _MainPage.home;
  final _scrollController = ScrollController();
  final _searchScrollController = ScrollController();
  final _keyboardFocusNode = FocusNode();
  bool _isLoading = true;
  bool _hasCompletedInitialLoad = false;
  bool get _isSyncing => !_hasCompletedInitialLoad || _isLoading;
  bool get _isHomeEmptyState =>
      _error == null && _recentFiles.isEmpty && _folders.isEmpty;

  List<Collection> _collections = [];
  List<Collection> _filteredCollections = [];
  FolderTree _tree = FolderTree(const []);

  /// The folders that somebody made, without those that are in another one.
  List<Collection> _folders = const [];
  List<DatabaseFile> _recentFiles = [];

  /// Those that are in no folder.
  List<DatabaseFile> _looseFiles = [];
  List<DatabaseFile> _filteredFiles = [];

  String? _error;
  final _logger = Logger('HomePage');
  StreamSubscription<TriggerLogoutEvent>? _triggerLogoutSubscription;
  StreamSubscription<CollectionsUpdatedEvent>? _collectionsUpdatedSubscription;

  @override
  void onFileUploadComplete() {
    _loadCollections();
  }

  @override
  List<Collection> get allCollections => _collections;

  @override
  List<DatabaseFile> get allFiles => _recentFiles;

  @override
  void onSearchResultsChanged(
    List<Collection> collections,
    List<DatabaseFile> files,
  ) {
    if (mounted) {
      setState(() {
        _filteredCollections = _filterOutUncategorized(collections);
        _filteredFiles = files;
      });
      _selectedFiles.retainSelection(files);
      _selectedCollections.retainSelection(collections);
    }
  }

  @override
  void onSearchStateChanged(bool isActive) {
    onSearchFilterChanged();
    if (!isActive && mounted) {
      setState(() {
        _filteredCollections = _filterOutUncategorized(_collections);
        _filteredFiles = _recentFiles;
      });
    }
  }

  @override
  void onSearchFilterChanged() {
    if (_selectedFiles.hasSelections) _selectedFiles.clearAll();
    _selectedCollections.clearAll();
  }

  void _startSearchSelection(SearchScope scope) {
    searchFocusNode.unfocus();
    updateSearchScope(scope);
  }

  List<Collection> _filterOutUncategorized(List<Collection> collections) {
    return CollectionSortUtil.filterAndSortCollections(
      collections,
      Configuration.instance.getUserID()!,
    );
  }

  void _handleMissingRecoveryKey() {
    final config = Configuration.instance;
    if (!config.hasConfiguredAccount()) {
      return;
    }
    final keyAttributes = config.getKeyAttributes();
    if (keyAttributes == null) {
      return;
    }
    if (keyAttributes.recoveryKeyEncryptedWithMasterKey.isEmpty ||
        keyAttributes.recoveryKeyDecryptionNonce.isEmpty) {
      Bus.instance.fire(TriggerLogoutEvent());
    }
  }

  @override
  void initState() {
    super.initState();
    if (Platform.isAndroid) {
      updateRunning.addListener(_onForeground);
      updateScreenLocked.addListener(_scheduleCheck);
      _updatesLifecycle = AppLifecycleListener(
        onResume: _onForeground,
        onPause: () => _checkTimer?.cancel(),
      );
      _scheduleCheck();
    }

    _loadCollections();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        Future.delayed(const Duration(milliseconds: 1000), () {
          if (mounted) {
            initializeSharing();
          }
        });
      }
    });

    if (widget.initialSearchQuery != null &&
        widget.initialSearchQuery!.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Future.delayed(const Duration(milliseconds: 100), () {
          if (mounted) {
            activateSearchWithQuery(widget.initialSearchQuery!);
          }
        });
      });
    }

    _collectionsUpdatedSubscription = Bus.instance
        .on<CollectionsUpdatedEvent>()
        .listen((event) async {
          await _loadCollections();
        });

    _triggerLogoutSubscription = Bus.instance.on<TriggerLogoutEvent>().listen((
      event,
    ) async {
      await _autoLogoutAlert();
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _handleMissingRecoveryKey();
      }
    });
  }

  @override
  void dispose() {
    _checkTimer?.cancel();
    updateRunning.removeListener(_onForeground);
    updateScreenLocked.removeListener(_scheduleCheck);
    _updatesLifecycle?.dispose();
    _keyboardFocusNode.dispose();
    _scrollController.dispose();
    _searchScrollController.dispose();
    _selectedFiles.dispose();
    _selectedCollections.dispose();
    _triggerLogoutSubscription?.cancel();
    _collectionsUpdatedSubscription?.cancel();
    disposeSharing();
    super.dispose();
  }

  Future<void> _autoLogoutAlert() async {
    if (!mounted) return;

    final navigator = Navigator.of(context);
    final l10n = context.strings;

    await showBottomSheetComponent(
      context: context,
      isDismissible: false,
      enableDrag: false,
      builder: (_) => BottomSheetComponent(
        title: l10n.sessionExpired,
        message: l10n.pleaseLoginAgain,
        illustration: DatabaseBottomSheetIllustration.notice(),
        actions: [
          ButtonComponent(
            label: context.strings.ok,
            onTap: () async {
              navigator.pop();
              final dialog = await showDatabaseProgressDialog(
                context,
                l10n.pleaseWait,
              );
              try {
                await Configuration.instance.logout();
              } catch (_) {
                if (mounted) {
                  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                    const SnackBar(content: Text('Sign-out paused. Back up your changes first.')),
                  );
                }
                return;
              } finally {
                await dialog.hide();
              }
              navigator.popUntil((route) => route.isFirst);
            },
          ),
        ],
        showCloseButton: false,
      ),
    );
  }

  /// Other apps can share files with this one, also before it is open.
  void initializeSharing() {
    PhoneFiles.instance.listen(() => unawaited(_uploadSharedFiles()));
    unawaited(_uploadSharedFiles());
  }

  Future<void> _uploadSharedFiles() async {
    try {
      final files = await PhoneFiles.instance.takeShared();
      if (!mounted) {
        for (final file in files) {
          await PhoneFiles.instance.discard(file);
        }
        return;
      }
      if (files.isNotEmpty) await uploadFiles(files);
    } catch (e, s) {
      _logger.severe('Could not take shared files', e, s);
      if (mounted) await showDatabaseErrorSheet(context, e);
    }
  }

  void disposeSharing() => PhoneFiles.instance.stopListening();

  final _reads = RefreshQueue();
  Future<void> _loadCollections() => _reads.run(_readHome);

  Future<void> _readHome() async {
    if (!mounted) return;
    final shouldShowLoading =
        _collections.isEmpty && _recentFiles.isEmpty && !_isLoading;

    try {
      if (mounted && (shouldShowLoading || _error != null)) {
        setState(() {
          if (shouldShowLoading) {
            _isLoading = true;
          }
          _error = null;
        });
      }

      var collections = await CollectionService.instance.getCollections();

      // Create defaults if initialization ran before the master key was ready.
      final hasCompletedFirstSync = CollectionService.instance
          .hasCompletedFirstSync();
      if (collections.isEmpty && hasCompletedFirstSync) {
        _logger.info("No collections found after sync, setting up defaults");
        await CollectionService.instance.ensureDefaultCollections();
        collections = await CollectionService.instance.getCollections();
      }

      if (!mounted) return;
      final fullTree = FolderTree(collections);
      final tree = fullTree.active;
      collections = collections.where((f) => tree[f.id] != null).toList();
      final hidden = await CollectionService.instance.filesInArchivedFolders(
        fullTree,
      );
      final (recent, loose) = await _loadRecentFiles(collections, hidden);
      if (!mounted) return;
      final sortedCollections = CollectionSortUtil.getSortedCollections(
        collections,
      );
      final folders = [
        for (final folder in tree.childrenOf(null))
          if (folder.type.canNest) folder,
      ];

      if (mounted) {
        setState(() {
          _recentFiles = recent;
          _looseFiles = loose;
          _collections = sortedCollections;
          _tree = tree;
          _folders = folders;
          if (!isSearchActive) {
            _filteredCollections = _filterOutUncategorized(sortedCollections);
            _filteredFiles = _recentFiles;
          }
          _isLoading = false;
          _hasCompletedInitialLoad = hasCompletedFirstSync;
        });
        unawaited(PreviewService.instance.fillIn(recent));
        if (isSearchActive) {
          refreshSearch();
        } else {
          _selectedFiles.retainSelection(loose);
          _selectedCollections.retainSelection(folders);
        }
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = context.strings.failedToLoadFolders;
          _isLoading = false;
          _hasCompletedInitialLoad = CollectionService.instance
              .hasCompletedFirstSync();
        });
      }
    }
  }

  Future<(List<DatabaseFile>, List<DatabaseFile>)> _loadRecentFiles(
    List<Collection> collections,
    Set<int> hidden,
  ) async {
    final allFiles = <DatabaseFile>[];
    final inFolders = <int?>{};

    final groups = CollectionService.instance.homeGroups(collections);
    await for (final (collection, files) in groups) {
      if (!mounted) return (<DatabaseFile>[], <DatabaseFile>[]);
      allFiles.addAll(
        files.where(
          (file) =>
              !file.isArchived &&
              (collection.type.canNest ||
                  !hidden.contains(file.uploadedFileID)),
        ),
      );
      if (collection.type.canNest) {
        inFolders.addAll(files.map((file) => file.uploadedFileID));
      }
    }

    // For the search. Pictures in pages are found with their page.
    final recent = _newestFirst(allFiles.where((file) => !file.isPagePart));
    final loose = _newestFirst(
      PageStore.instance
          .withoutInner(allFiles)
          .where((file) => !inFolders.contains(file.uploadedFileID)),
    );
    return (recent, loose);
  }

  /// Without those that are there more than once.
  static List<DatabaseFile> _newestFirst(Iterable<DatabaseFile> allFiles) {
    final uniqueFiles = <DatabaseFile>[];
    final seenHashes = <String>{};
    final seenIds = <int>{};

    for (final file in allFiles) {
      bool isDuplicate = false;

      if (file.hash != null && seenHashes.contains(file.hash)) {
        isDuplicate = true;
      } else if (file.uploadedFileID != null &&
          seenIds.contains(file.uploadedFileID)) {
        isDuplicate = true;
      }

      if (!isDuplicate) {
        uniqueFiles.add(file);
        if (file.hash != null) seenHashes.add(file.hash!);
        if (file.uploadedFileID != null) seenIds.add(file.uploadedFileID!);
      }
    }

    uniqueFiles.sort((a, b) {
      final timeA = a.changedTime ?? a.modificationTime ?? 0;
      final timeB = b.changedTime ?? b.modificationTime ?? 0;
      return timeB.compareTo(timeA);
    });

    return uniqueFiles;
  }

  void _handleSearchChange(String query) {
    updateSearchQuery(query);
  }

  void _handleClearSearch() {
    searchController.clear();
    searchFocusNode.unfocus();

    dismissSearch();
  }

  final _visited = {_MainPage.home};
  late final _tools = ToolsTab(onUploadFiles: uploadFiles);

  Widget _tab(_MainPage page, Widget child) => TickerMode(
    enabled: page == _page,
    child: _visited.contains(page) ? child : const SizedBox.shrink(),
  );

  void _open(_MainPage page) {
    if (page == _page) return;
    FocusScope.of(context).unfocus();
    dismissSearch();
    onSearchFilterChanged();
    _visited.add(page);
    setState(() => _page = page);
    if (page == _MainPage.settings) Bus.instance.fire(OpenedSettingsEvent());
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return UserDetailsStateWidget(
      child: ListenableBuilder(
        listenable: Listenable.merge([_selectedFiles, _selectedCollections]),
        builder: (context, _) {
          final hasSelection =
              _selectedFiles.hasSelections ||
              _selectedCollections.hasSelections;
          return PopScope(
            canPop: !isSearchActive && !hasSelection && _page == _MainPage.home,
            onPopInvokedWithResult: (didPop, _) {
              if (didPop) return;
              if (hasSelection) {
                onSearchFilterChanged();
              } else if (_page != _MainPage.home) {
                _open(_MainPage.home);
              } else {
                _handleClearSearch();
              }
            },
            child: KeyboardListener(
              focusNode: _keyboardFocusNode,
              onKeyEvent: handleKeyEvent,
              child: Scaffold(
                backgroundColor: colors.backgroundBase,
                // The bar stays where it is when a sheet over it is typed in.
                resizeToAvoidBottomInset: isSearchActive,
                body: Stack(
                  children: [
                    IndexedStack(
                      index: _page.index,
                      sizing: StackFit.expand,
                      children: [
                        _tab(
                          _MainPage.home,
                          isSearchActive ? _searchPage() : _homePage(),
                        ),
                        _tab(_MainPage.tools, _tools),
                        _tab(_MainPage.settings, const SettingsTab()),
                      ],
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: RepaintBoundary(
                        child: _bar(isShown: !hasSelection && !isSearchActive),
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: CollectionSelectionOverlayBar(
                        selectedCollections: _selectedCollections,
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: FileSelectionOverlayBar(
                        selectedFiles: _selectedFiles,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _bar({required bool isShown}) {
    return IgnorePointer(
      ignoring: !isShown,
      child: AnimatedSlide(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOutCubic,
        offset: isShown ? Offset.zero : const Offset(0, 1.1),
        child: DatabaseNavigationBar(
          selected: _page.index,
          onSelected: (index) => _open(_MainPage.values[index]),
          onAdd: _openSavePage,
        ),
      ),
    );
  }

  bool _openingArchive = false;

  Future<void> _openArchive() async {
    if (_openingArchive) return;
    _openingArchive = true;
    try {
      if (LockScreenSettings.instance.archiveLocked) {
        final verified = await LocalAuthenticationService.instance
            .requestLocalAuthentication(context, 'Unlock Archive', deviceOnly: true);
        if (!verified || !mounted || ModalRoute.isCurrentOf(context) != true ||
            updateScreenLocked.value) {
          return;
        }
      }
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const ArchivePage()),
      );
    } finally {
      _openingArchive = false;
    }
  }

  Widget _homePage() => AppBarComponent(
    title: "Database",
    isMainPage: true,
    controller: _scrollController,
    selection: _selectionTitle(),
    actions: [
      RoundButtonComponent(
        tooltip: 'Archive',
        icon: const HugeIcon(icon: HugeIcons.strokeRoundedArchive01),
        onTap: _openArchive,
      ),
      _backupButton(),
    ],
    slivers: [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
          child: _searchField(),
        ),
      ),
      ..._homeContent(),
      SliverToBoxAdapter(
        child: SizedBox(height: FloatingBarComponent.spaceFor(context) + 8),
      ),
    ],
  );

  List<Widget> _homeContent() {
    if (_error case final error?) {
      return [
        SliverToBoxAdapter(
          child: EmptyStateWidget(
            icon: HugeIcons.strokeRoundedAlert02,
            title: context.strings.somethingWentWrong,
            subtitle: error,
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 40),
          sliver: SliverToBoxAdapter(
            child: ButtonComponent(
              label: context.strings.retry,
              onTap: _loadCollections,
            ),
          ),
        ),
      ];
    }
    if (_isHomeEmptyState) {
      return [
        if (_isSyncing)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: Center(child: CupertinoActivityIndicator(radius: 14)),
          )
        else
          SliverToBoxAdapter(
            child: SaveToDatabaseEmptyStateWidget(
              onUploadDocument: addFile,
              onUploadFiles: uploadFiles,
            ),
          ),
      ];
    }
    return [
      if (_folders.isEmpty)
        const SliverToBoxAdapter(child: SizedBox(height: Spacing.lg)),
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
        sliver: ItemListView(
          collections: _folders,
          files: _looseFiles,
          folderTree: _tree,
          showSectionHeaders: _folders.isNotEmpty,
          selectedCollections: _selectedCollections,
          selectedFiles: _selectedFiles,
          onCollectionSelectionStarted: _selectedFiles.clearAll,
          onFileSelectionStarted: _selectedCollections.clearAll,
        ),
      ),
    ];
  }

  Widget _backupButton() => ValueListenableBuilder(
    valueListenable: Vault.instance.status,
    builder: (context, status, _) => RoundButtonComponent(
      tooltip: _isSyncing
          ? context.strings.syncing
          : backupStateText(context, status),
      onTap: () => Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => const BackupPage())),
      icon: _isSyncing
          ? const CupertinoActivityIndicator(radius: 9)
          : const BackupStatusIcon(),
    ),
  );

  SelectionTitle? _selectionTitle() => selectionTitle(
    context,
    selectedFiles: _selectedFiles,
    files: isSearchActive ? _filteredFiles : _looseFiles,
    selectedFolders: _selectedCollections,
    folders: isSearchActive ? _filteredCollections : _folders,
  );

  Widget _searchPage() => PageGlow(
    child: Column(
      children: [
        SafeArea(
          bottom: false,
          child: _selectionTitle() is SelectionTitle
              ? SelectionTitleBar(_selectionTitle()!)
              : Padding(
                  padding: const EdgeInsets.fromLTRB(Spacing.lg, 8, 6, 8),
                  child: Row(
                    children: [
                      Expanded(child: _searchField()),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: RoundButtonComponent(
                          tooltip: context.strings.cancel,
                          onTap: _handleClearSearch,
                          icon: const HugeIcon(
                            icon: HugeIcons.strokeRoundedCancel01,
                            strokeWidth: 2.2,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
        ),
        Expanded(
          child: CustomScrollView(
            controller: _searchScrollController,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              SearchResultView(
                collections: _filteredCollections,
                files: _filteredFiles,
                searchQuery: searchQuery,
                isHomePage: true,
                selectedFiles: _selectedFiles,
                selectedCollections: _selectedCollections,
                onFileSelectionStarted: () =>
                    _startSearchSelection(SearchScope.items),
                onCollectionSelectionStarted: () =>
                    _startSearchSelection(SearchScope.collections),
                searchScope: searchScope,
                onScopeChanged: updateSearchScope,
                folderTree: _tree,
              ),
              SliverToBoxAdapter(
                child: SizedBox(height: FloatingBarComponent.spaceFor(context)),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _searchField() {
    final colors = context.componentColors;
    final hasText = searchController.text.trim().isNotEmpty;
    return Listener(
      key: _searchFieldKey,
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) {
        if (!isSearchActive) activateSearchWithQuery('');
      },
      child: GlassSurface(
        stationary: true,
        hasShadow: false,
        child: TextInputComponent(
          controller: searchController,
          focusNode: searchFocusNode,
          hintText: context.strings.documentSearchHint,
          onChanged: _handleSearchChange,
          autocorrect: false,
          enableSuggestions: false,
          shouldUnfocusOnClearOrSubmit: true,
          fillColor: Colors.transparent,
          radius: 22,
          height: 44,
          prefix: HugeIcon(
            icon: HugeIcons.strokeRoundedSearch01,
            color: colors.textLight,
            size: 20,
            strokeWidth: 2,
          ),
          suffix: hasText
              ? Icon(Icons.cancel, color: colors.textLighter, size: 20)
              : null,
          onSuffixTap: hasText ? searchController.clear : null,
        ),
      ),
    );
  }

  void _openSavePage() {
    showSaveBottomSheet(
      context,
      onUploadDocument: addFile,
      onUploadFiles: uploadFiles,
      onNewFolder: () => CollectionActions.createCollection(context),
    );
  }
}

enum _MainPage { home, tools, settings }

/// Keep navigation within reach on wide tablet screens.
class DatabaseNavigationBar extends StatelessWidget {
  const DatabaseNavigationBar({
    super.key,
    required this.selected,
    required this.onSelected,
    required this.onAdd,
  });
  final int selected;
  final ValueChanged<int> onSelected;
  final VoidCallback onAdd;
  @override
  Widget build(BuildContext context) {
    final l10n = context.strings;
    return Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 396),
        child: FloatingBarComponent(
          selected: selected,
          onSelected: onSelected,
          items: [
            FloatingBarItem(
              icon: HugeIcons.strokeRoundedHome09,
              label: l10n.homeScreen,
            ),
            const FloatingBarItem(
              icon: HugeIcons.strokeRoundedTools,
              label: 'Tools',
            ),
            FloatingBarItem(
              icon: HugeIcons.strokeRoundedSettings01,
              label: l10n.settings,
            ),
          ],
          action: RoundButtonComponent(
            size: FloatingBarComponent.height,
            isFilled: true,
            tooltip: l10n.addItem(count: 1),
            icon: HugeIcon(
              icon: HugeIcons.strokeRoundedPlusSign,
              color: context.componentColors.onPrimary,
              size: 28,
              strokeWidth: 2.1,
            ),
            onTap: onAdd,
          ),
        ),
      ),
    );
  }
}
