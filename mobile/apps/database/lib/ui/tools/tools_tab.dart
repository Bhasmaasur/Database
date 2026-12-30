import 'dart:async';
import 'dart:io';

import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:database/services/files/sync/models/file.dart';
import 'package:database/ui/tools/catalog.dart';
import 'package:database/ui/components/action_glyph.dart';
import 'package:database/ui/tools/pdf_tool.dart';
import 'package:database/ui/tools/start_tool.dart';
import 'package:database/ui/tools/suggest_tool.dart';
import 'package:material_ui/material_ui.dart';

class ToolsTab extends StatefulWidget {
  const ToolsTab({super.key, required this.onUploadFiles});
  final Future<bool> Function(List<File> files) onUploadFiles;
  @override
  State<ToolsTab> createState() => _ToolsTabState();
}

class _ToolsTabState extends State<ToolsTab> {
  final _search = TextEditingController();
  final _scroll = ScrollController();
  final _chips = ScrollController();
  String _query = '';
  bool _opening = false;
  int _generation = 0;
  List<(String, ToolCard)> _results = [];
  Shelf? _category;
  Timer? _timer;
  bool _matching = false;
  List<ToolCard> _suggestions = [];
  void _changed(String value) {
    final query = value.trim().toLowerCase();
    if (query == _query) return;
    _timer?.cancel();
    final generation = ++_generation;
    final results = <(String, ToolCard)>[
      if (query.isNotEmpty)
        for (final shelf in Shelf.values)
          for (final item in shelf.cards)
            if (item.filter(query, shelf.title) case final match?)
              (shelf.title, match),
    ];
    final missing = query.length >= 4 && results.isEmpty;
    setState(() {
      _category = null;
      _query = query;
      _results = results;
      _suggestions = [];
      _matching = missing;
    });
    if (_scroll.hasClients && _scroll.offset > 0) _scroll.jumpTo(0);
    if (_chips.hasClients && _chips.offset > 0) _chips.jumpTo(0);
    if (!missing) return;
    _timer = Timer(const Duration(milliseconds: 350), () async {
      List<ToolCard> cards = [];
      try {
        cards = await suggestTools(query);
      } on Object {
        /* exact search is always available */
      }
      if (!mounted || _generation != generation) return;
      setState(() {
        _suggestions = cards;
        _matching = false;
      });
    });
  }

  Future<void> _open(ToolCard card) async {
    if (_opening) return;
    _opening = true;
    try {
      FocusScope.of(context).unfocus();
      final selected = await _resolve(context, card);
      if (selected != null && mounted) {
        await startTool(context, selected, onUploadFiles: widget.onUploadFiles);
      }
    } finally {
      _opening = false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _scroll.dispose();
    _chips.dispose();
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.componentColors;
    final searching = _query.isNotEmpty;
    final sections = <Widget>[];
    if (!searching) {
      final groups = _category == null ? Shelf.values : [_category!];
      sections.add(
        SliverList.builder(
          // Six shelves at most. Defer unseen shelves but retain their rows
          // after first use so a reverse fling doesn't rebuild the grid.
          addAutomaticKeepAlives: false,
          addRepaintBoundaries: false,
          addSemanticIndexes: false,
          itemCount: groups.length,
          itemBuilder: (context, index) {
            final group = groups[index];
            return KeepAlive(
              keepAlive: true,
              child: RepaintBoundary(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Section(group.title),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: _Tiles(group.cards, _open),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      );
    } else if (_results.isNotEmpty || _suggestions.isNotEmpty) {
      final results = _results.isEmpty
          ? [for (final card in _suggestions) ('Suggested', card)]
          : _results;
      sections.add(
        SliverToBoxAdapter(
          child: _Section(
            _results.isEmpty
                ? 'Suggested tools'
                : results.length == 1
                ? '1 result'
                : '${results.length} results',
          ),
        ),
      );
      sections.add(
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverList.builder(
            itemCount: results.length,
            itemBuilder: (context, index) {
              final (group, card) = results[index];
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Material(
                  color: c.fillLight,
                  borderRadius: BorderRadius.circular(18),
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    leading: _ToolIcon(card.icon, size: 40),
                    title: Text(
                      card.title,
                      style: TextStyles.body.copyWith(
                        color: c.textBase,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      card.hasOptions
                          ? '$group · ${card.commands.length} options'
                          : group,
                      style: TextStyles.mini.copyWith(color: c.textLight),
                    ),
                    trailing: HugeIcon(
                      icon: card.hasOptions
                          ? HugeIcons.strokeRoundedArrowDown01
                          : HugeIcons.strokeRoundedArrowRight01,
                      size: 17,
                      color: c.textLight,
                    ),
                    onTap: () => _open(card),
                  ),
                ),
              );
            },
          ),
        ),
      );
    }
    // Keep the title and background outside the moving viewport. A fixed
    // header also avoids a second snap animation after a short drag.
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomCenter,
          stops: const [0, .48],
          colors: [
            Color.alphaBlend(
              c.primary.withValues(alpha: .12),
              c.backgroundBase,
            ),
            c.backgroundBase,
          ],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (MediaQuery.disableAnimationsOf(context)) {
                    _scroll.jumpTo(0);
                  } else {
                    _scroll.animateTo(
                      0,
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                    );
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                  child: Text(
                    'Tools',
                    style: TextStyles.display1.copyWith(color: c.textBase),
                  ),
                ),
              ),
            ),
            Expanded(
              child: CustomScrollView(
                controller: _scroll,
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                slivers: [
                  SliverToBoxAdapter(
                    child: RepaintBoundary(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 2, 16, 12),
                        child: TextInputComponent(
                          controller: _search,
                          prefix: HugeIcon(
                            icon: HugeIcons.strokeRoundedSearch01,
                            size: 19,
                            color: c.textLight,
                          ),
                          hintText: 'Search tools or describe a task',
                          isClearable: true,
                          onChanged: _changed,
                        ),
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: MediaQuery.textScalerOf(context).scale(18) + 22,
                      child: ListView.separated(
                        controller: _chips,
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        itemCount: Shelf.values.length + 1,
                        separatorBuilder: (_, _) => const SizedBox(width: 7),
                        itemBuilder: (ctx, i) {
                          final shelf = i == 0 ? null : Shelf.values[i - 1];
                          final active = _category == shelf;
                          return Semantics(
                            selected: active,
                            button: true,
                            child: Material(
                              color: active ? c.primary : c.fillLight,
                              borderRadius: BorderRadius.circular(28),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: () {
                                  _timer?.cancel();
                                  _generation++;
                                  if (_search.text.isNotEmpty) _search.clear();
                                  if (_scroll.hasClients &&
                                      _scroll.offset > 0) {
                                    _scroll.jumpTo(0);
                                  }
                                  setState(() {
                                    _category = shelf;
                                    _suggestions = [];
                                    _matching = false;
                                  });
                                  FocusScope.of(context).unfocus();
                                },
                                child: Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal:
                                        MediaQuery.sizeOf(ctx).width < 360
                                        ? 10
                                        : 15,
                                  ),
                                  child: Center(
                                    child: Text(
                                      shelf == Shelf.quick
                                          ? 'Quick'
                                          : shelf?.title ?? 'All',
                                      style: TextStyles.mini.copyWith(
                                        fontWeight: FontWeight.w600,
                                        color: active
                                            ? c.onPrimary
                                            : c.textBase,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  ...sections,
                  if (sections.isEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.all(30),
                        child: Column(
                          children: [
                            if (_matching)
                              const CircularProgressIndicator.adaptive()
                            else
                              HugeIcon(
                                icon: HugeIcons.strokeRoundedSearch01,
                                size: 30,
                                color: c.textLight,
                              ),
                            const SizedBox(height: 12),
                            Text(
                              _matching
                                  ? 'Finding related tools…'
                                  : 'No matching tools',
                              textAlign: TextAlign.center,
                              style: TextStyles.body.copyWith(
                                color: c.textBase,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (!_matching) ...[
                              const SizedBox(height: 6),
                              Text(
                                'Try a format like JPG or an action like merge.',
                                textAlign: TextAlign.center,
                                style: TextStyles.mini.copyWith(
                                  color: c.textLight,
                                ),
                              ),
                              TextButton(
                                onPressed: _search.clear,
                                child: const Text('Show all tools'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: FloatingBarComponent.spaceFor(context) + 12,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title);
  final String title;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(19, 22, 16, 10),
    child: Text(
      title,
      style: TextStyles.h2.copyWith(color: context.componentColors.textBase),
    ),
  );
}

class _Tiles extends StatelessWidget {
  const _Tiles(this.cards, this.onTap);
  final List<ToolCard> cards;
  final ValueChanged<ToolCard> onTap;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (ctx, box) {
      final scaler = MediaQuery.textScalerOf(ctx);
      final roomy = scaler.scale(14) > 17;
      if (cards.every((item) => item.hint.isNotEmpty)) {
        final stack = cards.length == 1 || roomy || box.maxWidth < 300;
        if (stack || box.maxWidth >= 560) {
          Widget action(ToolCard item) => Material(
            color: ctx.componentColors.fillLight,
            clipBehavior: Clip.antiAlias,
            borderRadius: BorderRadius.circular(20),
            child: InkWell(
              onTap: () => onTap(item),
              child: Padding(
                padding: const EdgeInsets.all(13),
                child: Row(
                  children: [
                    _ToolIcon(item.icon, size: 43),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.title,
                            style: TextStyles.body.copyWith(
                              color: ctx.componentColors.textBase,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            item.hint,
                            style: TextStyles.mini.copyWith(
                              color: ctx.componentColors.textLight,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (stack)
                      HugeIcon(
                        icon: HugeIcons.strokeRoundedArrowRight01,
                        size: 16,
                        color: ctx.componentColors.textLight,
                      ),
                  ],
                ),
              ),
            ),
          );
          return stack
              ? Column(spacing: 8, children: cards.map(action).toList())
              : Row(
                  spacing: 10,
                  children: [
                    for (final card in cards) Expanded(child: action(card)),
                  ],
                );
        }
      }
      final maxCols = (box.maxWidth / (roomy ? 143 : 94)).floor().clamp(1, 6);
      var columns = maxCols.clamp(1, cards.length);
      if (cards.length == 6 && columns > 3 && columns < 6) columns = 3;
      if (cards.length == 4 && columns == 3) columns = 2;
      double tileWidth(int index) {
        final remaining = cards.length - index ~/ columns * columns;
        final count = remaining < columns ? remaining : columns;
        return (box.maxWidth - (count - 1) * 10) / count;
      }

      final quick = cards.any((e) => e.hint.isNotEmpty);
      final height = (quick ? 86 : 78) + scaler.scale(quick ? 59 : 36);
      return Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final (index, item) in cards.indexed)
            SizedBox(
              width: tileWidth(index),
              height: height,
              child: _ToolTile(item: item, onTap: () => onTap(item)),
            ),
        ],
      );
    },
  );
}

class _ToolTile extends StatelessWidget {
  const _ToolTile({required this.item, required this.onTap});
  final ToolCard item;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final c = context.componentColors;
    final quick = item.hint.isNotEmpty;
    return Semantics(
      button: true,
      label: item.title,
      hint: item.hasOptions ? 'Choose an option' : item.hint,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: c.fillLight,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          splashFactory: NoSplash.splashFactory,
          onTap: onTap,
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (item.hasOptions)
                Positioned(
                  top: 8,
                  right: 9,
                  child: ActionGlyph(
                    HugeIcons.strokeRoundedArrowDown01,
                    size: 14,
                    ink: c.textLight,
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(5, 13, 5, 7),
                child: Column(
                  children: [
                    _ToolIcon(item.icon, size: quick ? 52 : 45),
                    const SizedBox(height: 8),
                    Expanded(
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              item.title,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyles.mini.copyWith(
                                color: c.textBase,
                                height: 1.15,
                                fontSize: quick ? 14 : 13,
                                fontWeight: quick
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                              ),
                            ),
                            if (quick) ...[
                              const SizedBox(height: 4),
                              Text(
                                item.hint,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: TextStyles.mini.copyWith(
                                  color: c.textLight,
                                  fontSize: 11,
                                  height: 1.12,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<PdfTool?> _resolve(BuildContext context, ToolCard item) async {
  if (!item.hasOptions) return item.icon;
  return showBottomSheetComponent<PdfTool>(
    context: context,
    builder: (ctx) => BottomSheetComponent(
      title: item.title,
      content: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(ctx).height * .6,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          children: [
            for (final command in item.commands)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  vertical: 5,
                  horizontal: 8,
                ),
                leading: _ToolIcon(command, size: 38),
                title: Text(
                  optionNames[command] ?? command.title,
                  style: TextStyles.body.copyWith(
                    color: ctx.componentColors.textBase,
                  ),
                ),
                trailing: HugeIcon(
                  icon: HugeIcons.strokeRoundedArrowRight01,
                  size: 17,
                  color: ctx.componentColors.textLight,
                ),
                onTap: () => Navigator.of(ctx).pop(command),
              ),
          ],
        ),
      ),
    ),
  );
}

Future<void> showPdfTools(BuildContext context, DatabaseFile file) async {
  final tool = await choosePdfTool(context);
  if (tool != null && context.mounted) {
    await startTool(context, tool, file: file);
  }
}

Future<PdfTool?> choosePdfTool(BuildContext context) async {
  final card = await showBottomSheetComponent<ToolCard>(
    context: context,
    builder: (ctx) => BottomSheetComponent(
      title: 'PDF tools',
      content: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(ctx).height * .68,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          children: [
            for (final group in Shelf.values)
              if (group.forViewer().isNotEmpty) ...[
                if (group != Shelf.quick) _Section(group.title),
                _Tiles(
                  group.forViewer(),
                  (item) => Navigator.of(ctx).pop(item),
                ),
              ],
          ],
        ),
      ),
    ),
  );
  if (card == null || !context.mounted) return null;
  return _resolve(context, card);
}

/// The button for [showPdfTools] in a viewer.
class EditPdfButton extends StatelessWidget {
  const EditPdfButton({super.key, required this.file});

  final DatabaseFile file;

  @override
  Widget build(BuildContext context) => RoundButtonComponent(
    icon: const HugeIcon(icon: HugeIcons.strokeRoundedTools, strokeWidth: 1.9),
    tooltip: 'PDF tools',
    onTap: () => showPdfTools(context, file),
  );
}

class _ToolIcon extends StatelessWidget {
  const _ToolIcon(this.tool, {this.size = 49});
  final PdfTool tool;
  final double size;
  @override
  Widget build(BuildContext context) {
    final hue = switch (tool) {
      PdfTool.erase => const Color(0xFF8F35F4),
      _ => tool.tint(context.componentColors),
    };

    final icon = switch (tool) {
      PdfTool.erase => HugeIcons.strokeRoundedEraser,
      PdfTool.editFile => HugeIcons.strokeRoundedFolder01,
      _ => tool.icon,
    };
    return ActionGlyph(
      icon,
      size: size,
      tint: hue,
      sparkle: tool == PdfTool.erase,
    );
  }
}
