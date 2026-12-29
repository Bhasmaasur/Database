import 'dart:async';

import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:vault_strings/vault_strings.dart';
import 'package:flutter/services.dart';
import 'package:database/extensions/collection_extension.dart';
import 'package:database/services/collections/collections_service.dart';
import 'package:database/services/collections/models/collection.dart';
import 'package:database/services/files/sync/models/file.dart';
import 'package:database/ui/components/collection_list_widget.dart';
import 'package:database/ui/components/empty_state_widget.dart';
import 'package:database/ui/components/file_list_widget.dart';
import 'package:database/ui/components/list_row.dart';
import 'package:database/utils/collection_actions.dart';
import 'package:database/utils/folder_tree.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';

/// Where something should go.
class FolderChoice {
  const FolderChoice(this.folder);

  /// Null is the home screen, outside of all folders.
  final Collection? folder;
}

/// Lets the user go through the folders to a place, and choose it there. It begins in [start].
///
/// [about] says what is going on, like "Moving “Budget”". [isThere] tells whether a place makes no
/// sense, because all of it is there already. Nobody can go into the folders in [closed].
Future<FolderChoice?> browseFolders(
  BuildContext context, {
  required String about,
  required String actionLabel,
  Collection? start,
  bool Function(Collection? place)? isThere,
  Set<int> closed = const {},
}) async {
  final tree = await CollectionService.instance.getFolderTree();
  if (!context.mounted) return null;
  return Navigator.of(context).push<FolderChoice>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => FolderBrowserPage(
        about: about,
        actionLabel: actionLabel,
        tree: tree,
        start: start,
        isThere: isThere,
        closed: closed,
      ),
    ),
  );
}

/// The same for files that are not on the home screen in any special way: those there have a
/// collection of their own, which is no folder to the user.
Future<Collection?> browseFoldersForFiles(
  BuildContext context, {
  required String about,
  required String actionLabel,
  Collection? start,
  bool Function(Collection? place)? isThere,
}) async {
  final choice = await browseFolders(
    context,
    about: about,
    actionLabel: actionLabel,
    start: start,
    isThere: isThere,
  );
  if (choice == null) return null;
  return choice.folder ??
      await CollectionService.instance.getOrCreateUncategorizedCollection();
}

class FolderBrowserPage extends StatefulWidget {
  const FolderBrowserPage({
    super.key,
    required this.about,
    required this.actionLabel,
    required this.tree,
    required this.start,
    required this.isThere,
    required this.closed,
  });

  final String about;
  final String actionLabel;
  final FolderTree tree;
  final Collection? start;
  final bool Function(Collection? place)? isThere;
  final Set<int> closed;

  @override
  State<FolderBrowserPage> createState() => _FolderBrowserPageState();
}

class _FolderBrowserPageState extends State<FolderBrowserPage> {
  static const _margin = 10.0;
  static const _padding = 12.0;
  static const _buttonHeight = 52.0;

  late FolderTree _tree = widget.tree;

  /// The way from the home screen to what is shown.
  late List<Collection> _path = _wayTo(widget.start);

  Collection? get _place => _path.lastOrNull;

  List<Collection> _wayTo(Collection? folder) {
    final current = folder == null ? null : _tree[folder.id];
    if (current == null || !current.type.canNest) return const [];
    return [..._tree.ancestorsOf(current), current];
  }

  void _open(Collection? folder) => setState(() => _path = _wayTo(folder));

  /// Always of the same type. Otherwise no two of them are the same.
  static ValueKey<int?> _keyOf(Collection? folder) => ValueKey(folder?.id);

  /// The user went back by the arrow, or by a swipe.
  void _onRemoved(Page<Object?> page) {
    final at = _path.indexWhere((folder) => _keyOf(folder) == page.key);
    if (at >= 0) setState(() => _path = _path.sublist(0, at));
  }

  Future<void> _createFolder() async {
    final created = await CollectionActions.createCollection(
      context,
      parent: _place,
    );
    if (created == null) return;
    final tree = await CollectionService.instance.getFolderTree();
    if (!mounted) return;
    _tree = tree;
    // It was made for what is moved.
    _open(created);
  }

  void _choose() {
    unawaited(HapticFeedback.lightImpact());
    Navigator.of(context).pop(FolderChoice(_place));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final below = MediaQuery.viewPaddingOf(context).bottom + _margin;
    final isThere = widget.isThere?.call(_place) ?? false;
    return PopScope(
      canPop: _path.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _path = _path.sublist(0, _path.length - 1));
      },
      child: Scaffold(
        backgroundColor: colors.backgroundBase,
        resizeToAvoidBottomInset: false,
        body: Stack(
          children: [
            Positioned.fill(
              child: Navigator(
                pages: [
                  for (final (i, folder) in [null, ..._path].indexed)
                    MaterialPage(
                      key: _keyOf(folder),
                      child: _FolderLevel(
                        folder: folder,
                        above: _path.take(i > 0 ? i - 1 : 0).toList(),
                        tree: _tree,
                        about: widget.about,
                        closed: widget.closed,
                        onOpen: _open,
                        onNewFolder: _createFolder,
                        bottom: below + _buttonHeight + 2 * _padding + 16,
                      ),
                    ),
                ],
                onDidRemovePage: _onRemoved,
              ),
            ),
            Positioned(
              left: _margin,
              right: _margin,
              bottom: below,
              child: GlassSurface(
                kind: GlassKind.panel,
                borderRadius: BorderRadius.circular(38),
                child: Padding(
                  padding: const EdgeInsets.all(_padding),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: ButtonComponent(
                          label: context.strings.cancel,
                          variant: ButtonComponentVariant.secondary,
                          shouldSurfaceExecutionStates: false,
                          onTap: () => Navigator.of(context).pop(),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 3,
                        child: ButtonComponent(
                          label: isThere ? 'Already here' : widget.actionLabel,
                          isDisabled: isThere,
                          shouldSurfaceExecutionStates: false,
                          onTap: isThere ? null : _choose,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// What is in one folder, or on the home screen for null.
class _FolderLevel extends StatefulWidget {
  const _FolderLevel({
    required this.folder,
    required this.above,
    required this.tree,
    required this.about,
    required this.closed,
    required this.onOpen,
    required this.onNewFolder,
    required this.bottom,
  });

  final Collection? folder;

  /// The folders that it is in, from the outside in.
  final List<Collection> above;
  final FolderTree tree;
  final String about;
  final Set<int> closed;
  final void Function(Collection? folder) onOpen;
  final VoidCallback onNewFolder;

  /// The height of what floats over the end of the list.
  final double bottom;

  @override
  State<_FolderLevel> createState() => _FolderLevelState();
}

class _FolderLevelState extends State<_FolderLevel> {
  static final _logger = Logger('FolderBrowser');

  /// From so many folders on, looking for one is quicker than going there.
  static const _manyFolders = 10;

  final _search = TextEditingController();
  List<DatabaseFile>? _files;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    List<DatabaseFile> files;
    try {
      files = await CollectionService.instance.getFilesRightIn(widget.folder);
    } catch (e, s) {
      // They are only there for finding the way.
      _logger.warning('Files of a folder could not be listed', e, s);
      files = const [];
    }
    if (mounted) setState(() => _files = files);
  }

  List<Collection> get _folders => [
    for (final folder in widget.tree.childrenOf(widget.folder))
      if (folder.type.canNest) folder,
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = context.strings;
    final folder = widget.folder;
    final words = _search.text.trim().toLowerCase();
    final all = [
      if (folder == null)
        for (final (folder, _) in widget.tree.list())
          if (folder.type.canNest) folder,
    ];
    return Scaffold(
      backgroundColor: context.componentColors.backgroundBase,
      resizeToAvoidBottomInset: false,
      body: AppBarComponent(
        isMainPage: folder == null,
        eyebrow: widget.about,
        title: folder == null
            ? l10n.homeScreen
            : folder.displayName ?? l10n.unnamedFolder,
        actions: [
          RoundButtonComponent(
            tooltip: l10n.newFolder,
            onTap: widget.onNewFolder,
            icon: HugeIcon(
              icon: HugeIcons.strokeRoundedFolderAdd,
              color: context.componentColors.textBase,
              size: 22,
              strokeWidth: 2,
            ),
          ),
        ],
        slivers: [
          if (widget.above.isNotEmpty)
            SliverToBoxAdapter(
              child: _Way(above: widget.above, onOpen: widget.onOpen),
            ),
          if (all.length >= _manyFolders)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              sliver: SliverToBoxAdapter(child: _searchField(context)),
            ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: words.isEmpty
                ? _content(context)
                : _found(context, [
                    for (final folder in all)
                      if ((folder.displayName ?? '').toLowerCase().contains(
                        words,
                      ))
                        folder,
                  ]),
          ),
          SliverToBoxAdapter(child: SizedBox(height: widget.bottom)),
        ],
      ),
    );
  }

  Widget _content(BuildContext context) {
    final folders = _folders;
    final files = _files;
    if (files == null) return const SliverToBoxAdapter();
    if (folders.isEmpty && files.isEmpty) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.only(top: 40),
          child: EmptyStateWidget(
            icon: HugeIcons.strokeRoundedFolder01,
            title: widget.folder == null
                ? context.strings.noFoldersYet
                : context.strings.folderIsEmpty,
          ),
        ),
      );
    }
    return SliverMainAxisGroup(
      slivers: [
        if (folders.isNotEmpty)
          _card(folders.length, (i, place) => _folder(folders[i], place)),
        if (folders.isNotEmpty && files.isNotEmpty)
          const SliverToBoxAdapter(child: SizedBox(height: 14)),
        // Nothing can go into a file, but they tell what the folder is for.
        if (files.isNotEmpty)
          _card(
            files.length,
            (i, place) => _Faint(
              child: FileListWidget(
                file: files[i],
                place: place,
                onTapCallback: (_) {},
              ),
            ),
          ),
      ],
    );
  }

  Widget _found(BuildContext context, List<Collection> folders) {
    if (folders.isEmpty) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.only(top: 40),
          child: EmptyStateWidget(
            icon: HugeIcons.strokeRoundedSearch01,
            title: context.strings.searchEmptyTitle,
          ),
        ),
      );
    }
    return _card(
      folders.length,
      (i, place) => _folder(folders[i], place, showsPlace: true),
    );
  }

  Widget _card(int count, Widget Function(int index, RowPlace place) row) =>
      DecoratedSliver(
        decoration: ListRow.card(context.componentColors),
        sliver: SliverList.builder(
          itemCount: count,
          itemBuilder: (context, i) =>
              row(i, (isFirst: i == 0, isLast: i == count - 1)),
        ),
      );

  Widget _folder(Collection folder, RowPlace place, {bool showsPlace = false}) {
    final row = CollectionListWidget(
      key: ValueKey(folder.id),
      collection: folder,
      folderTree: widget.tree,
      showPlace: showsPlace,
      place: place,
      onTapCallback: (folder) {
        FocusScope.of(context).unfocus();
        widget.onOpen(folder);
      },
    );
    final isClosed =
        widget.closed.contains(folder.id) ||
        widget.tree
            .ancestorsOf(folder)
            .any((ancestor) => widget.closed.contains(ancestor.id));
    return isClosed ? _Faint(child: row) : row;
  }

  Widget _searchField(BuildContext context) {
    final colors = context.componentColors;
    return GlassSurface(
      hasShadow: false,
      child: TextInputComponent(
        controller: _search,
        hintText: 'Search folders',
        autocorrect: false,
        isClearable: true,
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
        onChanged: (_) => setState(() {}),
      ),
    );
  }
}

/// Something that can be seen here, but not used.
class _Faint extends StatelessWidget {
  const _Faint({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    enabled: false,
    child: IgnorePointer(child: Opacity(opacity: .36, child: child)),
  );
}

/// The folders that a deeper one is in. Each of them is only a tap away.
class _Way extends StatelessWidget {
  const _Way({required this.above, required this.onOpen});

  final List<Collection> above;
  final void Function(Collection? folder) onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final l10n = context.strings;
    Widget step(Collection? folder) => Semantics(
      button: true,
      child: LiquidPress(
        onTap: () => onOpen(folder),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.fillLight,
            borderRadius: BorderRadius.circular(17),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
            child: Text(
              folder == null
                  ? l10n.homeScreen
                  : folder.displayName ?? l10n.unnamedFolder,
              style: TextStyles.mini.copyWith(
                fontSize: 14,
                color: colors.textBase,
              ),
            ),
          ),
        ),
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        // If there is no room for all of them, the nearest are seen.
        reverse: true,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: constraints.maxWidth - 32),
          child: Row(
            children: [
              step(null),
              for (final folder in above) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  child: HugeIcon(
                    icon: HugeIcons.strokeRoundedArrowRight01,
                    size: 15,
                    strokeWidth: 2,
                    color: colors.textLighter,
                  ),
                ),
                step(folder),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
