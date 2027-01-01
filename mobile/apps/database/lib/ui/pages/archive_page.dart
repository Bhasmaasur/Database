import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoActivityIndicator;
import 'package:database/events/collections_updated_event.dart';
import 'package:database/extensions/collection_extension.dart';
import 'package:database/models/selected_collections.dart';
import 'package:database/models/selected_files.dart';
import 'package:database/services/collections/collections_service.dart';
import 'package:database/services/collections/models/collection.dart';
import 'package:database/services/files/sync/models/file.dart';
import 'package:database/ui/components/empty_state_widget.dart';
import 'package:database/ui/components/item_list_view.dart';
import 'package:database/ui/components/selection_bar.dart';
import 'package:database/ui/viewer/actions/collection_selection_overlay_bar.dart';
import 'package:database/ui/viewer/actions/file_selection_overlay_bar.dart';
import 'package:database/utils/folder_tree.dart';
import 'package:database/utils/refresh_queue.dart';
import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_events/event_bus.dart';

typedef ArchiveListing = ({FolderTree tree, List<DatabaseFile> files});

Future<ArchiveListing> _loadArchive(Collection? folder) async {
  final service = CollectionService.instance;
  final tree = FolderTree(await service.getCollections());
  final files = folder == null
      ? await service.getAllFiles()
      : tree.archivedIDs.contains(folder.id)
      ? await service.getFilesRightIn(tree[folder.id])
      : <DatabaseFile>[];
  return (tree: tree, files: files);
}

class ArchivePage extends StatefulWidget {
  const ArchivePage({super.key, this.folder, this.load = _loadArchive});

  final Collection? folder;
  final Future<ArchiveListing> Function(Collection?) load;

  @override
  State<ArchivePage> createState() => _ArchivePageState();
}

class _ArchivePageState extends State<ArchivePage> {
  final _selection = SelectedFiles();
  final _folders = SelectedCollections();
  bool get _root => widget.folder == null;
  bool get _selecting => _selection.hasSelections || _folders.hasSelections;
  FolderTree? _tree;
  List<Collection> _directories = const [];
  List<Collection> _filtered = const [];
  bool get _empty => _directories.isEmpty && (_archive?.isEmpty ?? true);
  final _scroll = ScrollController();
  final _search = TextEditingController();
  final _reads = RefreshQueue();
  late final StreamSubscription<CollectionsUpdatedEvent> _updates;
  List<DatabaseFile>? _archive;
  List<DatabaseFile> _matches = const [];
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _updates = Bus.instance.on<CollectionsUpdatedEvent>().listen(
      (_) => _reload(),
    );
    _search.addListener(_filter);
    _reload();
  }

  @override
  void dispose() {
    unawaited(_updates.cancel());
    _folders.dispose();
    _selection.dispose();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _reload() => unawaited(_reads.run(_read));

  Future<void> _read() async {
    if (!mounted) return;
    if (_failed) setState(() => _failed = false);
    try {
      final (:files, :tree) = await widget.load(widget.folder);
      if (!mounted) return;
      _tree = tree;
      if (!_root && !tree.archivedIDs.contains(widget.folder!.id)) {
        _directories = const [];
        _archive = [];
        _filter();
        return;
      }
      _directories = _root
          ? tree.archivedRoots
          : tree
                .childrenOf(widget.folder)
                .where((child) => !child.isArchived())
                .toList();
      _archive =
          files
              .where(
                (file) => _root
                    ? file.isArchived && file.canArchive
                    : !file.isArchived,
              )
              .toList()
            ..sort(
              (a, b) => (b.changedTime ?? 0).compareTo(a.changedTime ?? 0),
            );
      if (_empty) _search.clear();
      _filter();
    } catch (_) {
      if (!mounted) return;
      _selection.clearAll();
      _folders.clearAll();
      setState(() => _failed = true);
    }
  }

  void _filter() {
    final query = _search.text.trim().toLowerCase();
    final files = _archive ?? const <DatabaseFile>[];
    final matches = query.isEmpty
        ? files
        : files
              .where((file) => file.displayName.toLowerCase().contains(query))
              .toList();
    _filtered = _directories
        .where(
          (folder) => (folder.displayName ?? '').toLowerCase().contains(query),
        )
        .toList();
    _folders.retainSelection(_filtered);
    _selection.retainSelection(matches);
    setState(() => _matches = matches);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_selection, _folders]),
    builder: (context, _) => PopScope(
      canPop: !_selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _selection.clearAll();
          _folders.clearAll();
        }
      },
      child: Scaffold(
        backgroundColor: context.componentColors.backgroundBase,
        body: Stack(
          children: [
            AppBarComponent(
              title: _root
                  ? 'Archive'
                  : _tree?[widget.folder!.id]?.displayName ??
                        widget.folder!.displayName ??
                        'Folder',
              eyebrow: _root ? null : 'Archive',
              controller: _scroll,
              selection: selectionTitle(
                context,
                selectedFiles: _selection,
                files: _matches,
                selectedFolders: _folders,
                folders: _filtered,
              ),
              subtitle: _failed || _empty
                  ? null
                  : _root
                  ? 'Tap to open. Touch and hold to unarchive.'
                  : 'Open files here without unarchiving the folder.',
              slivers: [
                if (_failed)
                  SliverToBoxAdapter(
                    child: Center(
                      child: TextButton(
                        onPressed: _reload,
                        child: const Text('Couldn’t load Archive. Try again'),
                      ),
                    ),
                  )
                else if (_archive == null)
                  const SliverToBoxAdapter(
                    child: Center(child: CupertinoActivityIndicator()),
                  )
                else if (_empty && _root)
                  const SliverToBoxAdapter(
                    child: EmptyStateWidget(
                      icon: HugeIcons.strokeRoundedArchive01,
                      title: 'Archive is empty',
                      subtitle:
                          'Touch and hold a file or folder on Home, then choose Archive. You can open it here anytime.',
                    ),
                  )
                else if (_empty)
                  const SliverToBoxAdapter(
                    child: EmptyStateWidget(
                      icon: HugeIcons.strokeRoundedFolder01,
                      title: 'No archived items here',
                    ),
                  )
                else ...[
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        Spacing.lg,
                        0,
                        Spacing.lg,
                        12,
                      ),
                      child: TextInputComponent(
                        controller: _search,
                        hintText: _root
                            ? 'Search archive'
                            : 'Search this folder',
                        prefix: const HugeIcon(
                          icon: HugeIcons.strokeRoundedSearch01,
                        ),
                        isClearable: true,
                        autocorrect: false,
                        enableSuggestions: false,
                        height: 44,
                        radius: 22,
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
                    sliver: ItemListView(
                      files: _matches,
                      folderTree: _tree,
                      collections: _filtered,
                      selectedFiles: _root ? _selection : null,
                      selectedCollections: _root ? _folders : null,
                      onFileSelectionStarted: _folders.clearAll,
                      onCollectionSelectionStarted: _selection.clearAll,
                      onOpenFolder: (folder) => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              ArchivePage(folder: folder, load: widget.load),
                        ),
                      ),
                      emptyStateWidget: const EmptyStateWidget(
                        icon: HugeIcons.strokeRoundedSearch01,
                        title: 'No matching files',
                      ),
                    ),
                  ),
                ],
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: FloatingBarComponent.spaceFor(context) + 40,
                  ),
                ),
              ],
            ),
            if (_root)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: _folders.hasSelections
                    ? CollectionSelectionOverlayBar(
                        selectedCollections: _folders,
                        isArchiveMode: true,
                      )
                    : FileSelectionOverlayBar(
                        selectedFiles: _selection,
                        isArchiveMode: true,
                      ),
              ),
          ],
        ),
      ),
    ),
  );
}
