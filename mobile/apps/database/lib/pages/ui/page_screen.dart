import 'dart:async';

import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:vault_ui/utils/toast_util.dart';
import 'package:flutter/services.dart';
import 'package:database/pages/model/block.dart';
import 'package:database/pages/model/page_content.dart';
import 'package:database/pages/page_editor.dart';
import 'package:database/pages/page_store.dart';
import 'package:database/pages/ui/block_view.dart';
import 'package:database/pages/ui/editor_session.dart';
import 'package:database/pages/ui/editor_tools.dart';
import 'package:database/pages/ui/icon_picker.dart';
import 'package:database/pages/ui/media_blocks.dart';
import 'package:database/pages/ui/page_host.dart';
import 'package:database/pages/ui/page_menu.dart';
import 'package:database/pages/ui/page_style.dart';
import 'package:database/pages/ui/table_body.dart';
import 'package:database/services/collections/models/collection.dart';
import 'package:database/services/files/sync/models/file.dart';
import 'package:database/ui/tools/file_picker_page.dart';
import 'package:database/ui/tools/tool_page.dart';
import 'package:database/utils/error_sheet.dart';
import 'package:material_ui/material_ui.dart';

/// Opens a page to read and write in it.
Future<void> openPageScreen(BuildContext context, String id) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => PageScreen(id: id)));

/// Opens a page that is not saved before something is in it.
Future<void> openNewPage(
  BuildContext context, {
  PageContent? content,
  String? parent,
  Collection? folder,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => PageScreen(
      id: null,
      fresh: content ?? PageStore.fresh(),
      parent: parent,
      folder: folder,
    ),
  ),
);

/// Shows a page of the trash.
Future<void> openTrashedPage(BuildContext context, DatabaseFile file) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PageScreen(id: null, trashed: file),
      ),
    );

class PageScreen extends StatefulWidget {
  const PageScreen({
    super.key,
    required this.id,
    this.fresh,
    this.parent,
    this.folder,
    this.trashed,
  });

  final String? id;
  final PageContent? fresh;
  final String? parent;
  final Collection? folder;
  final DatabaseFile? trashed;

  @override
  State<PageScreen> createState() => _PageScreenState();
}

class _PageScreenState extends State<PageScreen> with WidgetsBindingObserver {
  static final _store = PageStore.instance;

  PageContent? _content;
  EditorSession? _session;
  Object? _error;
  final _title = TextEditingController();
  final _titleFocus = FocusNode();
  final _scroll = ScrollController();
  final _isScrolled = ValueNotifier(false);
  double _keyboard = 0;
  bool _isGone = false;

  bool get _isTrashed => widget.trashed != null;

  bool get _isLocked => _isTrashed || (_content?.isLocked ?? false);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scroll.addListener(
      () => _isScrolled.value = _scroll.offset > (_hasCover ? 180 : 60),
    );
    _store.addListener(_onStore);
    if (widget.fresh case final fresh?) {
      _show(fresh);
      _startWriting(fresh);
      if (!fresh.isEmpty) {
        // From a template or a file: it is kept, also if nothing is changed.
        Timer.run(
          () => _store.save(
            _content!,
            parent: widget.parent,
            folder: widget.folder,
          ),
        );
      }
    } else {
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _store.removeListener(_onStore);
    // Lists of pages may only change once this page is off the screen.
    Timer.run(() => unawaited(_leave()));
    _session?.editor.dispose();
    _session?.dispose();
    _title.dispose();
    _titleFocus.dispose();
    _scroll.dispose();
    _isScrolled.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final content = _isTrashed
          ? await PageStore.openFile(widget.trashed!)
          : await _store.open(widget.id!);
      if (!mounted) return;
      setState(() => _show(content));
      _startWriting(content);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  /// The caret waits in the title of a page that nothing is in yet.
  void _startWriting(PageContent content) {
    if (!content.isEmpty || _isLocked) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _titleFocus.requestFocus();
    });
  }

  void _show(PageContent content) {
    _content = content;
    _title.text = content.title;
    if (content.table != null) return;
    final editor = PageEditor(content.blocks)..addListener(_onEditor);
    _session =
        EditorSession(
            editor: editor,
            style: PageStyle(
              colors: ColorTokens.light,
              isDark: false,
              font: content.font,
            ),
            host: StoreHost(content.id),
            isLocked: _isLocked,
          )
          ..pageContext = context
          ..onGoTo = _goTo;
  }

  /// Nothing stays of a new page that nothing was written in.
  Future<void> _leave() async {
    final content = _content;
    if (content == null || _isTrashed || _isGone) return;
    final info = _store.page(content.id);
    if (info == null) return;
    if (info.file == null && info.parent == null && content.isEmpty) {
      return _store.forget(content.id);
    }
    await _store.upload(content.id);
    await _store.trashUnused(content.id);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The phone may stop the app soon.
    if (state == AppLifecycleState.paused && _content != null && !_isTrashed) {
      unawaited(_store.upload(_content!.id));
    }
  }

  @override
  void didChangeMetrics() {
    final keyboard = View.of(context).viewInsets.bottom;
    // Closed with the phone's own button
    if (keyboard == 0 &&
        _keyboard > 0 &&
        (ModalRoute.of(context)?.isCurrent ?? false)) {
      _session?.stopTyping();
      _titleFocus.unfocus();
    }
    _keyboard = keyboard;
  }

  void _onStore() {
    if (mounted) setState(() {});
  }

  void _onEditor() {
    final content = _content!;
    final blocks = _session!.editor.blocks;
    if (!identical(blocks, content.blocks)) {
      _update(content.copyWith(blocks: blocks), rebuilds: false);
    }
  }

  void _update(PageContent content, {bool rebuilds = true}) {
    if (_isTrashed) return;
    _content = content;
    if (rebuilds) setState(() {});
    _store.save(content, parent: widget.parent, folder: widget.folder);
  }

  bool get _hasCover => _content?.cover.isNotEmpty ?? false;

  Future<void> _goTo(String id) async {
    final session = _session!;
    for (var i = 0; i < 80 && mounted; i++) {
      await WidgetsBinding.instance.endOfFrame;
      final place = session.places[id];
      if (place != null && place.mounted) {
        await Scrollable.ensureVisible(
          place,
          alignment: .14,
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeOutCubic,
        );
        return;
      }
      // Not on the screen yet: a step towards it
      final target = session.editor.indexOf(id);
      final near = [
        for (final MapEntry(:key, :value) in session.places.entries)
          if (value.mounted) session.editor.indexOf(key),
      ];
      if (target < 0 || near.isEmpty || !_scroll.hasClients) return;
      final isAbove = target < near.reduce((a, b) => a < b ? a : b);
      final step = _scroll.position.viewportDimension * .8;
      _scroll.jumpTo(
        (_scroll.offset + (isAbove ? -step : step)).clamp(
          0,
          _scroll.position.maxScrollExtent,
        ),
      );
    }
  }

  // What the user can change about the page as a whole

  Future<void> _changeIcon() async {
    final icon = await pickIcon(context, canRemove: _content!.icon.isNotEmpty);
    if (icon != null) _update(_content!.copyWith(icon: icon));
  }

  Future<void> _changeCover() async {
    final cover = await pickCover(context, hasCover: _hasCover);
    if (cover == null || !mounted) return;
    if (cover != 'picture') return _update(_content!.copyWith(cover: cover));
    final picked = await pickToolFiles(
      context,
      title: 'Cover',
      kinds: imageKinds,
      kindName: 'images',
    );
    if (picked.isEmpty || !mounted) return;
    final file = await StoreHost(_content!.id).store(context, picked.single);
    if (file == null) return;
    _update(_content!.copyWith(cover: 'file:${file.uploadedFileID}'));
  }

  Future<void> _openMenu(BuildContext button) async {
    final content = _content!;
    final action = await showPageMenu(
      button,
      content: content,
      info: _store.page(content.id),
    );
    if (action == null || !mounted) return;
    switch (action) {
      case PageAction.icon:
        await _changeIcon();
      case PageAction.cover:
        await _changeCover();
      case PageAction.style:
        await showStyleSheet(context, content: _content!, onChanged: _update);
      case PageAction.lock:
        final isLocked = !content.isLocked;
        _update(content.copyWith(isLocked: isLocked));
        _session?.setLocked(isLocked);
        if (isLocked) FocusScope.of(context).unfocus();
        showToast(
          context,
          isLocked ? 'Locked against changes' : 'Can be changed again',
        );
      case PageAction.favorite:
        await _try(
          () => _store.setFavorite(
            content.id,
            !(_store.page(content.id)?.isFavorite ?? false),
          ),
        );
      case PageAction.duplicate:
        final copy = await _try(() => _store.duplicate(content.id));
        if (copy != null && mounted) {
          await Navigator.of(context).pushReplacement(
            MaterialPageRoute<void>(builder: (_) => PageScreen(id: copy.id)),
          );
        }
      case PageAction.move:
        await movePage(context, content.id);
      case PageAction.export:
        await exportPage(context, content);
      case PageAction.info:
        await showPageInfo(context, content, _store.page(content.id));
      case PageAction.delete:
        if (!await confirmDeletingPage(context, content.id) || !mounted) return;
        _isGone = true;
        final isDone = await _try(() async {
          await _store.trash(content.id);
          return true;
        });
        _isGone = isDone ?? false;
        if (_isGone && mounted) {
          showToast(context, 'Moved to the trash');
          Navigator.of(context).pop();
        }
    }
  }

  Future<T?> _try<T>(Future<T> Function() action) =>
      runJob(context, 'Working…', (_) => action());

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final content = _content;
    if (content != null) {
      _session
        ?..style = PageStyle.of(context, content)
        ..pageContext = context;
    }
    return Scaffold(
      backgroundColor: colors.backgroundBase,
      body: PageGlow(
        strength: _hasCover ? 0 : .6,
        child: Stack(
          children: [
            Positioned.fill(
              child: content == null
                  ? _waiting()
                  : content.table != null
                  ? _table(content)
                  : _page(content),
            ),
            Positioned(top: 0, left: 0, right: 0, child: _bar(content)),
            if (_session case final session?)
              Positioned(
                left: 0,
                right: 0,
                bottom: MediaQuery.viewInsetsOf(context).bottom > 0
                    ? 0
                    : MediaQuery.viewPaddingOf(context).bottom,
                child: EditorTools(session: session),
              ),
          ],
        ),
      ),
    );
  }

  Widget _waiting() => Center(
    child: _error == null
        ? const LoadingComponent()
        : Padding(
            padding: const EdgeInsets.all(40),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SymbolComponent(icon: HugeIcons.strokeRoundedCloudOff),
                const SizedBox(height: 16),
                Text(
                  'This page could not be opened. It is in your backup, and the internet is '
                  'needed to get it.',
                  textAlign: TextAlign.center,
                  style: TextStyles.body.copyWith(
                    color: context.componentColors.textLight,
                  ),
                ),
                const SizedBox(height: 20),
                ButtonComponent(
                  label: 'Try again',
                  shouldSurfaceExecutionStates: false,
                  onTap: _load,
                ),
                const SizedBox(height: 8),
                GlassTextButton(
                  label: 'Details',
                  onTap: () => showDatabaseErrorSheet(context, _error!),
                ),
              ],
            ),
          ),
  );

  Widget _bar(PageContent? content) {
    final colors = context.componentColors;
    final top = MediaQuery.paddingOf(context).top;
    final editor = _session?.editor;
    return ValueListenableBuilder(
      valueListenable: _isScrolled,
      builder: (context, isScrolled, _) => Stack(
        children: [
          Positioned.fill(
            child: AnimatedOpacity(
              opacity: isScrolled ? 1 : 0,
              duration: const Duration(milliseconds: 180),
              child: const ScrollEdge(),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(16, top + 6, 16, 14),
            child: Row(
              children: [
                const BackButtonComponent(),
                const SizedBox(width: 12),
                Expanded(
                  child: AnimatedOpacity(
                    opacity: isScrolled ? 1 : 0,
                    duration: const Duration(milliseconds: 180),
                    child: Text.rich(
                      content == null
                          ? const TextSpan()
                          : namedSpan(content.icon, content.title, size: 17),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyles.large.copyWith(color: colors.textBase),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                if (editor != null && !_isLocked)
                  ListenableBuilder(
                    listenable: editor,
                    builder: (context, _) => editor.canUndo || editor.canRedo
                        ? Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              RoundButtonComponent(
                                tooltip: 'Undo',
                                icon: const HugeIcon(
                                  icon: HugeIcons.strokeRoundedUndo02,
                                  strokeWidth: 1.9,
                                ),
                                onTap: editor.canUndo ? editor.undo : null,
                              ),
                              const SizedBox(width: 8),
                              RoundButtonComponent(
                                tooltip: 'Redo',
                                icon: const HugeIcon(
                                  icon: HugeIcons.strokeRoundedRedo02,
                                  strokeWidth: 1.9,
                                ),
                                onTap: editor.canRedo ? editor.redo : null,
                              ),
                              const SizedBox(width: 8),
                            ],
                          )
                        : const SizedBox.shrink(),
                  ),
                if (content != null && !_isTrashed)
                  Builder(
                    builder: (context) => RoundButtonComponent(
                      tooltip: 'More',
                      icon: const HugeIcon(
                        icon: HugeIcons.strokeRoundedMoreHorizontal,
                        strokeWidth: 2.2,
                      ),
                      onTap: () => _openMenu(context),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _header(PageContent content) => PageHeader(
    content: content,
    title: _title,
    titleFocus: _titleFocus,
    style: PageStyle.of(context, content),
    isLocked: _isLocked,
    state: _isTrashed || _store.page(content.id) == null
        ? null
        : _store.stateOf(content.id),
    path: _store.pathTo(content.id),
    onTitle: (title) => _update(_content!.copyWith(title: title)),
    onTitleDone: () {
      final editor = _session?.editor;
      if (editor == null) return;
      final first = editor.blocks.first;
      if (first.type.hasText) {
        editor.putCaret(first.id, 0);
      } else {
        editor.insertAtStart(Block());
      }
    },
    onIcon: _changeIcon,
    onCover: _changeCover,
  );

  Widget _page(PageContent content) {
    final session = _session!;
    final linked = {
      for (final block in session.editor.blocks)
        if (block.type == BlockType.page) ?block.word('page'),
    };
    final loose = _isTrashed
        ? const <PageInfo>[]
        : [
            for (final page in _store.childrenOf(content.id))
              if (!linked.contains(page.id)) page,
          ];
    final page = CustomScrollView(
      controller: _scroll,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
      slivers: [
        SliverToBoxAdapter(child: _header(content)),
        BlockList(session: session),
        if (loose.isNotEmpty)
          SliverToBoxAdapter(
            child: _LoosePages(pages: loose, session: session),
          ),
        SliverFillRemaining(
          hasScrollBody: false,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _isLocked ? null : session.editor.writeAtEnd,
            child: SizedBox(
              height: MediaQuery.sizeOf(context).height * .5,
              width: double.infinity,
            ),
          ),
        ),
      ],
    );
    return _isLocked
        ? SelectionArea(
            contextMenuBuilder: (_, state) => GlassSelectionMenu(state: state),
            child: page,
          )
        : page;
  }

  Widget _table(PageContent content) => TableBody(
    page: content,
    isLocked: _isLocked,
    header: _header(content),
    controller: _scroll,
    onChanged: (table) => _update(_content!.copyWith(table: table)),
  );
}

/// Pages that are in a page without a link to them in its text.
class _LoosePages extends StatelessWidget {
  const _LoosePages({required this.pages, required this.session});

  final List<PageInfo> pages;
  final EditorSession session;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(pageMargin, 22, pageMargin, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Pages in here',
          style: TextStyles.miniBold.copyWith(
            color: context.componentColors.textLight,
          ),
        ),
        const SizedBox(height: 4),
        for (final page in pages)
          PageLinkBlock(
            session: session,
            block: Block(
              id: page.id,
              type: BlockType.page,
              data: {'page': page.id},
            ),
          ),
      ],
    ),
  );
}

/// The cover, the icon and the title of a page.
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.content,
    required this.title,
    required this.titleFocus,
    required this.style,
    required this.isLocked,
    required this.state,
    required this.path,
    required this.onTitle,
    required this.onTitleDone,
    required this.onIcon,
    required this.onCover,
  });

  final PageContent content;
  final TextEditingController title;
  final FocusNode titleFocus;
  final PageStyle style;
  final bool isLocked;

  /// Null if it is not said.
  final PageState? state;
  final List<PageInfo> path;
  final ValueChanged<String> onTitle;
  final VoidCallback onTitleDone;
  final VoidCallback onIcon;
  final VoidCallback onCover;

  static const _coverHeight = 176.0;

  @override
  Widget build(BuildContext context) {
    final colors = style.colors;
    final top = MediaQuery.paddingOf(context).top;
    final hasCover = content.cover.isNotEmpty;
    final hasIcon = content.icon.isNotEmpty;
    // A table needs the room for itself. Its icon is beside the title, and the rest in the menu.
    final isTable = content.table != null;
    final about = [
      if (path.isNotEmpty) path.map((page) => page.name).join(' / '),
      if (isLocked && state != null) 'Locked',
      ?switch (state) {
        PageState.unsaved => 'Save failed. Keep this page open. Retrying…',
        PageState.saving => 'Saving…',
        PageState.waiting => 'Saved on this phone',
        PageState.saved => 'Saved',
        null => null,
      },
    ].join('  ·  ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (hasCover)
          GestureDetector(
            onTap: isLocked ? null : onCover,
            child: SizedBox(
              height: (isTable ? 104 : _coverHeight) + top,
              width: double.infinity,
              child: CoverView(cover: content.cover),
            ),
          )
        else
          SizedBox(height: top + 62),
        Padding(
          padding: EdgeInsets.fromLTRB(
            pageMargin,
            isTable ? 12 : 0,
            pageMargin,
            0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (hasIcon && !isTable)
                Transform.translate(
                  offset: Offset(-3, hasCover ? -34 : 0),
                  child: GestureDetector(
                    onTap: isLocked ? null : onIcon,
                    child: Semantics(
                      button: true,
                      label: 'Icon',
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(3, 2, 0, 6),
                        child: IconView(icon: content.icon, size: 66),
                      ),
                    ),
                  ),
                ),
              if (!isLocked && !isTable && (!hasIcon || !hasCover))
                Padding(
                  padding: EdgeInsets.only(
                    top: hasCover && !hasIcon ? 10 : 0,
                    bottom: 6,
                  ),
                  child: Row(
                    children: [
                      if (!hasIcon)
                        _Hint(
                          icon: HugeIcons.strokeRoundedSmile,
                          label: 'Icon',
                          onTap: onIcon,
                        ),
                      if (!hasCover)
                        _Hint(
                          icon: HugeIcons.strokeRoundedImage02,
                          label: 'Cover',
                          onTap: onCover,
                        ),
                    ],
                  ),
                )
              else if (hasIcon && hasCover)
                const SizedBox.shrink(),
              Transform.translate(
                offset: Offset(0, hasCover && hasIcon && !isTable ? -22 : 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (isTable && hasIcon)
                          GestureDetector(
                            onTap: isLocked ? null : onIcon,
                            child: Padding(
                              padding: const EdgeInsets.only(right: 9),
                              child: SizedBox(
                                height:
                                    style.title.fontSize! * style.title.height!,
                                child: Center(
                                  child: IconView(
                                    icon: content.icon,
                                    size: style.title.fontSize! * 1.05,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        Expanded(
                          child: TextField(
                            // The keyboard stays while tools or other blocks are tapped.
                            onTapOutside: (_) {},
                            controller: title,
                            focusNode: titleFocus,
                            readOnly: isLocked,
                            maxLines: null,
                            textCapitalization: TextCapitalization.sentences,
                            textInputAction: TextInputAction.next,
                            keyboardType: TextInputType.text,
                            style: style.title,
                            cursorColor: colors.primary,
                            contextMenuBuilder: (_, state) =>
                                GlassTextMenu(state: state),
                            inputFormatters: [
                              FilteringTextInputFormatter.singleLineFormatter,
                            ],
                            decoration: InputDecoration.collapsed(
                              hintText: content.table == null
                                  ? 'New page'
                                  : 'New table',
                              hintStyle: style.title.copyWith(
                                color: colors.textLighter,
                              ),
                            ),
                            onChanged: onTitle,
                            onEditingComplete: onTitleDone,
                            onSubmitted: (_) {},
                          ),
                        ),
                      ],
                    ),
                    if (about.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          about,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyles.mini.copyWith(
                            color: colors.textLight,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              SizedBox(height: hasCover && hasIcon && !isTable ? 0 : 12),
            ],
          ),
        ),
      ],
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint({required this.icon, required this.label, required this.onTap});

  final List<List<dynamic>> icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = context.componentColors.textLight;
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(0, 8, 18, 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              HugeIcon(icon: icon, size: 17, color: color),
              const SizedBox(width: 6),
              Text(label, style: TextStyles.mini.copyWith(color: color)),
            ],
          ),
        ),
      ),
    );
  }
}
