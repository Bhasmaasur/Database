import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoActivityIndicator;
import 'package:dbui_components/dbui_components.dart';
import "package:dbui_components/hugeicons.dart";
import 'package:vault_events/event_bus.dart';
import 'package:vault_strings/vault_strings.dart';
import 'package:database/events/collections_updated_event.dart';
import 'package:database/models/selected_collections.dart';
import 'package:database/services/collections/collections_service.dart';
import 'package:database/services/collections/models/collection.dart';
import "package:database/ui/components/empty_state_widget.dart";
import 'package:database/ui/components/item_list_view.dart';
import 'package:database/ui/components/selection_bar.dart';
import "package:database/ui/viewer/actions/collection_selection_overlay_bar.dart";
import 'package:database/utils/folder_tree.dart';
import 'package:database/utils/refresh_queue.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';

/// All main folders, and what is important. One of the main pages.
class FoldersPage extends StatefulWidget {
  const FoldersPage({super.key, required this.selectedFolders});

  final SelectedCollections selectedFolders;

  @override
  State<FoldersPage> createState() => _FoldersPageState();
}

class _FoldersPageState extends State<FoldersPage> {
  final _logger = Logger("FoldersPage");
  final _scrollController = ScrollController();
  late final StreamSubscription<CollectionsUpdatedEvent> _updates;

  FolderTree? _tree;
  List<Collection> _folders = const [];
  bool _hasFailed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    _updates = Bus.instance.on<CollectionsUpdatedEvent>().listen(
      (_) => unawaited(_load()),
    );
  }

  @override
  void dispose() {
    unawaited(_updates.cancel());
    _scrollController.dispose();
    super.dispose();
  }

  final _reads = RefreshQueue();
  Future<void> _load() => _reads.run(_readFolders);
  Future<void> _readFolders() async {
    if (!mounted) return;
    try {
      final tree = await CollectionService.instance.getFolderTree();
      if (!mounted) return;
      setState(() {
        _tree = tree;
        // Files that are in no folder are on the home screen.
        _folders = [
          for (final folder in tree.childrenOf(null))
            if (folder.type != CollectionType.uncategorized) folder,
        ];
        _hasFailed = false;
      });
      widget.selectedFolders.retainSelection(_folders);
    } catch (e, s) {
      _logger.severe("Failed to load folders", e, s);
      if (mounted && _tree == null) setState(() => _hasFailed = true);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.selectedFolders,
    builder: (context, _) => _page(context),
  );

  Widget _page(BuildContext context) {
    final l10n = context.strings;
    // Those that somebody made, and can change.
    final own = _folders.where((folder) => folder.type.canNest).toList();
    final fixed = _folders.where((folder) => !folder.type.canNest).toList();
    return Stack(
      children: [
        AppBarComponent(
          title: l10n.folders,
          selection: selectionTitle(
            context,
            selectedFolders: widget.selectedFolders,
            folders: own,
          ),
          isMainPage: true,
          controller: _scrollController,
          slivers: [
            if (_tree == null)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _hasFailed
                    ? _failure(context)
                    : const Center(
                        child: CupertinoActivityIndicator(radius: 14),
                      ),
              )
            else ...[
              if (fixed.isNotEmpty)
                _section(
                  ItemListView(
                    collections: fixed,
                    folderTree: _tree,
                    foldersAsTiles: false,
                  ),
                ),
              if (own.isEmpty)
                SliverToBoxAdapter(
                  child: EmptyStateWidget(
                    icon: HugeIcons.strokeRoundedFolder01,
                    title: l10n.noFoldersYet,
                    subtitle: l10n.noFoldersYetDetails,
                  ),
                )
              else
                _section(
                  ItemListView(
                    collections: own,
                    folderTree: _tree,
                    foldersAsTiles: false,
                    selectedCollections: widget.selectedFolders,
                  ),
                ),
            ],
            SliverToBoxAdapter(
              child: SizedBox(
                height: FloatingBarComponent.spaceFor(context) + 8,
              ),
            ),
          ],
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: CollectionSelectionOverlayBar(
            selectedCollections: widget.selectedFolders,
          ),
        ),
      ],
    );
  }

  Widget _section(Widget sliver) => SliverPadding(
    padding: const EdgeInsets.fromLTRB(Spacing.lg, 0, Spacing.lg, Spacing.lg),
    sliver: sliver,
  );

  Widget _failure(BuildContext context) => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      EmptyStateWidget(
        icon: HugeIcons.strokeRoundedAlert02,
        title: context.strings.somethingWentWrong,
        subtitle: context.strings.failedToLoadFolders,
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: ButtonComponent(label: context.strings.retry, onTap: _load),
      ),
    ],
  );
}
