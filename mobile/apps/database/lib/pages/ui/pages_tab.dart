import 'dart:async';

import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:vault_ui/utils/toast_util.dart';
import 'package:flutter/services.dart';
import 'package:database/pages/page_store.dart';
import 'package:database/pages/ui/icon_picker.dart';
import 'package:database/pages/ui/media_blocks.dart';
import 'package:database/pages/ui/new_page_sheet.dart';
import 'package:database/pages/ui/page_menu.dart';
import 'package:database/pages/ui/page_screen.dart';
import 'package:database/ui/tools/tool_page.dart';
import 'package:material_ui/material_ui.dart';

/// All pages: the last ones as cards, and then every page with the pages in it.
class PagesTab extends StatefulWidget {
  const PagesTab({super.key});

  @override
  State<PagesTab> createState() => _PagesTabState();
}

class _PagesTabState extends State<PagesTab> {
  static final _store = PageStore.instance;

  /// The pages whose pages are shown. As long as the app runs.
  static final Set<String> _open = {};

  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _store,
    builder: (context, _) {
      final pages = _store.pages;
      return AppBarComponent(
        title: 'Pages',
        isMainPage: true,
        slivers: [
          if (pages.isEmpty)
            SliverToBoxAdapter(child: _start(context))
          else ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: _searchField(context),
              ),
            ),
            if (_search.text.trim().isNotEmpty)
              ..._found(context, pages)
            else ...[
              SliverToBoxAdapter(child: _recent(context, pages)),
              ..._tree(context),
            ],
          ],
          SliverToBoxAdapter(
            child: SizedBox(height: FloatingBarComponent.spaceFor(context) + 8),
          ),
        ],
      );
    },
  );

  Widget _start(BuildContext context) {
    final colors = context.componentColors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Write notes, plans and lists. Pages can be in other pages, and tables can be boards '
            'and calendars. Everything is encrypted, like your documents.',
            style: TextStyles.body.copyWith(color: colors.textLight),
          ),
          const SizedBox(height: 18),
          ButtonComponent(
            label: 'New page',
            shouldSurfaceExecutionStates: false,
            onTap: () => openNewPage(context),
          ),
        ],
      ),
    );
  }

  Widget _searchField(BuildContext context) {
    final colors = context.componentColors;
    return GlassSurface(
      hasShadow: false,
      child: TextInputComponent(
        controller: _search,
        hintText: 'Search in all pages',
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

  Widget _title(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 24, 20, 10),
    child: Text(
      text,
      style: TextStyles.h2.copyWith(color: context.componentColors.textBase),
    ),
  );

  Widget _recent(BuildContext context, List<PageInfo> pages) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _title(context, 'Recent'),
      SizedBox(
        height: 92 + MediaQuery.textScalerOf(context).scale(58),
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: pages.length.clamp(0, 10),
          separatorBuilder: (_, _) => const SizedBox(width: 12),
          itemBuilder: (context, i) => _Card(
            page: pages[i],
            onTap: () => openPageScreen(context, pages[i].id),
            onLongPress: () => _menu(context, pages[i]),
          ),
        ),
      ),
    ],
  );

  List<Widget> _tree(BuildContext context) {
    final rows = <(PageInfo, int, bool)>[];
    void add(String? parent, int depth) {
      for (final page in _store.childrenOf(parent)) {
        final hasMore = _store.childrenOf(page.id).isNotEmpty;
        rows.add((page, depth, hasMore));
        if (hasMore && _open.contains(page.id) && depth < 12) {
          add(page.id, depth + 1);
        }
      }
    }

    add(null, 0);
    return [
      SliverToBoxAdapter(child: _title(context, 'All pages')),
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverList.builder(
          itemCount: rows.length,
          itemBuilder: (context, i) {
            final (page, depth, hasMore) = rows[i];
            return _Row(
              key: ValueKey(page.id),
              page: page,
              depth: depth,
              isOpen: !hasMore ? null : _open.contains(page.id),
              isFirst: i == 0,
              isLast: i == rows.length - 1,
              onToggle: () => setState(
                () => _open.contains(page.id)
                    ? _open.remove(page.id)
                    : _open.add(page.id),
              ),
              onTap: () => openPageScreen(context, page.id),
              onLongPress: () => _menu(context, page),
              onMore: () => _menu(context, page),
            );
          },
        ),
      ),
    ];
  }

  List<Widget> _found(BuildContext context, List<PageInfo> pages) {
    final colors = context.componentColors;
    final words = _search.text.trim().toLowerCase();
    final found = [
      for (final page in pages)
        if (page.name.toLowerCase().contains(words) ||
            page.words.toLowerCase().contains(words))
          page,
    ];
    if (found.isEmpty) {
      return [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(48),
            child: Text(
              'Nothing found',
              textAlign: TextAlign.center,
              style: TextStyles.body.copyWith(color: colors.textLight),
            ),
          ),
        ),
      ];
    }
    return [
      const SliverToBoxAdapter(child: SizedBox(height: 16)),
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverList.builder(
          itemCount: found.length,
          itemBuilder: (context, i) => _Row(
            key: ValueKey(found[i].id),
            page: found[i],
            depth: 0,
            isOpen: null,
            isFirst: i == 0,
            isLast: i == found.length - 1,
            excerpt: _around(found[i].words, words),
            onToggle: null,
            onTap: () => openPageScreen(context, found[i].id),
            onLongPress: () => _menu(context, found[i]),
            onMore: () => _menu(context, found[i]),
          ),
        ),
      ),
    ];
  }

  /// The words of a page around what was found.
  static String? _around(String text, String words) {
    final at = text.toLowerCase().indexOf(words);
    if (at < 0) return null;
    final start = at < 24 ? 0 : text.indexOf(' ', at - 24) + 1;
    final end = (at + 90).clamp(0, text.length);
    return '${start > 0 ? '…' : ''}${text.substring(start, end).replaceAll('\n', ' ')}';
  }

  Future<void> _menu(BuildContext context, PageInfo page) async {
    unawaited(HapticFeedback.mediumImpact());
    final colors = context.componentColors;
    final action = await showBottomSheetComponent<String>(
      context: context,
      builder: (context) => BottomSheetComponent(
        title: page.name,
        content: MenuGroupComponent(
          items: [
            for (final (id, label, icon, tint) in [
              if (!page.isTable)
                (
                  'inside',
                  'New page in it',
                  HugeIcons.strokeRoundedFileAdd,
                  colors.primary,
                ),
              (
                'important',
                page.isFavorite ? 'Not important' : 'Important',
                HugeIcons.strokeRoundedStar,
                colors.accentOrange,
              ),
              (
                'copy',
                'Duplicate',
                HugeIcons.strokeRoundedCopy01,
                colors.accentTeal,
              ),
              (
                'move',
                'Move to',
                HugeIcons.strokeRoundedFolderTransfer,
                colors.blue,
              ),
              (
                'delete',
                'Delete',
                HugeIcons.strokeRoundedDelete02,
                colors.warning,
              ),
            ])
              SettingsItem(
                icon: icon,
                tint: tint,
                title: label,
                isDestructive: id == 'delete',
                showChevron: false,
                onTap: () => Navigator.of(context).pop(id),
              ),
          ],
        ),
      ),
    );
    if (action == null || !context.mounted) return;
    switch (action) {
      case 'inside':
        setState(() => _open.add(page.id));
        await showNewPageSheet(context, parent: page.id);
      case 'important':
        await runJob(
          context,
          'Working…',
          (_) => _store.setFavorite(page.id, !page.isFavorite),
        );
      case 'copy':
        await runJob(context, 'Working…', (_) => _store.duplicate(page.id));
      case 'move':
        await movePage(context, page.id);
      case 'delete':
        if (!await confirmDeletingPage(context, page.id) || !context.mounted) {
          return;
        }
        final isDone = await runJob(context, 'Working…', (_) async {
          await _store.trash(page.id);
          return true;
        });
        if (isDone != null && context.mounted) {
          showToast(context, 'Moved to the trash');
        }
    }
  }
}

/// When something was changed, in few words.
String timeAgo(DateTime time) {
  final now = DateTime.now();
  final minutes = now.difference(time).inMinutes;
  if (minutes < 1) return 'Just now';
  if (minutes < 60) return '$minutes min ago';
  if (minutes < 24 * 60) return '${minutes ~/ 60} h ago';
  final days = DateTime(
    now.year,
    now.month,
    now.day,
  ).difference(DateTime(time.year, time.month, time.day)).inDays;
  if (days <= 1) return 'Yesterday';
  if (days < 7) return '$days days ago';
  String two(int number) => '$number'.padLeft(2, '0');
  return '${two(time.day)}.${two(time.month)}.${time.year}';
}

class _Card extends StatelessWidget {
  const _Card({
    required this.page,
    required this.onTap,
    required this.onLongPress,
  });

  final PageInfo page;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return Semantics(
      button: true,
      child: LiquidPress(
        onTap: onTap,
        growth: 3,
        child: GestureDetector(
          onLongPress: onLongPress,
          child: Container(
            width: 152,
            decoration: BoxDecoration(
              color: colors.fillLight,
              borderRadius: BorderRadius.circular(22),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: Stack(
                children: [
                  SizedBox(
                    height: 62,
                    width: double.infinity,
                    child: page.cover.isNotEmpty
                        ? CoverView(cover: page.cover)
                        : ColoredBox(
                            color: colors.primary.withValues(alpha: .08),
                          ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(13, 42, 13, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        PageIcon(
                          icon: page.icon,
                          isTable: page.isTable,
                          size: 29,
                        ),
                        const SizedBox(height: 5),
                        Text(
                          page.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyles.miniBold.copyWith(
                            fontSize: 14.5,
                            height: 1.22,
                            color: colors.textBase,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          timeAgo(page.changed),
                          maxLines: 1,
                          style: TextStyles.tiny.copyWith(
                            fontWeight: FontWeight.w400,
                            color: colors.textLight,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    super.key,
    required this.page,
    required this.depth,
    required this.isOpen,
    required this.isFirst,
    required this.isLast,
    required this.onToggle,
    required this.onTap,
    required this.onLongPress,
    required this.onMore,
    this.excerpt,
  });

  final PageInfo page;
  final int depth;

  /// Null if there are no pages in it.
  final bool? isOpen;
  final bool isFirst;
  final bool isLast;
  final VoidCallback? onToggle;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onMore;
  final String? excerpt;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        onLongPress: onLongPress,
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          decoration: BoxDecoration(
            color: colors.fillLight,
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(isFirst ? Radii.button : 0),
              bottom: Radius.circular(isLast ? Radii.button : 0),
            ),
          ),
          padding: EdgeInsetsDirectional.only(start: 6 + depth * 20.0),
          child: Row(
            children: [
              if (onToggle != null)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: isOpen == null ? onTap : onToggle,
                  child: SizedBox(
                    width: 30,
                    height: 52,
                    child: isOpen == null
                        ? null
                        : AnimatedRotation(
                            turns: isOpen! ? .25 : 0,
                            duration: const Duration(milliseconds: 200),
                            child: Icon(
                              Icons.chevron_right_rounded,
                              color: colors.textLight,
                            ),
                          ),
                  ),
                )
              else
                const SizedBox(width: 10),
              PageIcon(icon: page.icon, isTable: page.isTable, size: 21),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (excerpt != null) const SizedBox(height: 8),
                    Text(
                      page.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyles.body.copyWith(color: colors.textBase),
                    ),
                    if (excerpt case final excerpt?)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          excerpt,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyles.mini.copyWith(
                            color: colors.textLight,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (page.isFavorite)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Icon(
                    Icons.star_rounded,
                    size: 17,
                    color: colors.caution,
                  ),
                ),
              if (page.isWaiting)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: HugeIcon(
                    icon: HugeIcons.strokeRoundedCloudUpload,
                    size: 16,
                    color: colors.textLight,
                  ),
                ),
              Semantics(
                button: true,
                label: 'More',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onMore,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: HugeIcon(
                      icon: HugeIcons.strokeRoundedMoreHorizontal,
                      size: 19,
                      color: colors.textLighter,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
