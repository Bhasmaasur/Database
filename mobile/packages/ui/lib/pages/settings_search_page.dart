import 'dart:async';

import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:vault_strings/vault_strings.dart';
import 'package:vault_ui/models/settings_search_item.dart';
import 'package:material_ui/material_ui.dart';

typedef SettingsSearchNavigation =
    FutureOr<void> Function(BuildContext context, WidgetBuilder routeBuilder);

class SettingsSearchPage extends StatefulWidget {
  const SettingsSearchPage({
    required this.items,
    required this.suggestions,
    required this.onNavigate,
    super.key,
  });

  final List<SettingsSearchItem> items;
  final List<SettingsSearchSuggestion> suggestions;
  final SettingsSearchNavigation onNavigate;

  @override
  State<SettingsSearchPage> createState() => _SettingsSearchPageState();
}

class _SettingsSearchPageState extends State<SettingsSearchPage> {
  final _searchController = TextEditingController();
  final _searchFocusNode = FocusNode();
  String _searchQuery = '';
  List<_SearchResultEntry> _filteredItems = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    setState(() {
      _searchQuery = query;
      if (query.isEmpty) {
        _filteredItems = [];
        return;
      }

      final sectionOrder = <String, int>{};
      for (var i = 0; i < widget.items.length; i++) {
        sectionOrder.putIfAbsent(
          _sectionKey(widget.items[i].sectionPath),
          () => i,
        );
      }

      final entries = <_SearchResultEntry>[];
      for (var i = 0; i < widget.items.length; i++) {
        final item = widget.items[i];
        final matchType = item.matchType(query);
        if (matchType == SettingsSearchMatchType.none) continue;

        final sectionKey = _sectionKey(item.sectionPath);
        entries.add(
          _SearchResultEntry(
            item: item,
            matchType: matchType,
            sectionKey: sectionKey,
            sectionOrder: sectionOrder[sectionKey] ?? i,
            itemOrder: i,
            sectionItemOrder: item.sectionItemPriority ?? 100 + i,
          ),
        );
      }

      final sectionsWithSubPageMatches = <String>{
        for (final entry in entries)
          if (entry.item.isSubPage) entry.sectionKey,
      };
      _filteredItems =
          entries
              .where(
                (entry) =>
                    !sectionsWithSubPageMatches.contains(entry.sectionKey) ||
                    entry.item.isSubPage,
              )
              .toList()
            ..sort(_compareResults);
    });
  }

  void _clearSearch() {
    _searchController.clear();
    _searchFocusNode.unfocus();
    _onSearchChanged('');
  }

  Future<void> _open(
    WidgetBuilder? routeBuilder,
    SettingsSearchAction? action,
  ) async {
    if (action != null) {
      await action(context);
    } else {
      await widget.onNavigate(context, routeBuilder!);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PageGlow(
      ground: context.componentColors.backgroundBase,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSearchBar(),
              Expanded(
                child: _searchQuery.isEmpty
                    ? _buildSuggestions()
                    : _buildSearchResults(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSearchBar() {
    final colors = context.componentColors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Spacing.lg, 8, 6, 8),
      child: Row(
        children: [
          Expanded(
            child: GlassSurface(
              hasShadow: false,
              child: TextInputComponent(
                controller: _searchController,
                focusNode: _searchFocusNode,
                hintText: context.strings.searchSettings,
                shouldUnfocusOnClearOrSubmit: true,
                onChanged: _onSearchChanged,
                fillColor: Colors.transparent,
                radius: 22,
                height: 44,
                prefix: HugeIcon(
                  icon: HugeIcons.strokeRoundedSearch01,
                  size: 20,
                  color: colors.textLight,
                  strokeWidth: 2,
                ),
                suffix: _searchQuery.isEmpty
                    ? null
                    : Icon(Icons.cancel, color: colors.textLighter, size: 20),
                onSuffixTap: _searchQuery.isEmpty ? null : _clearSearch,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: RoundButtonComponent(
              tooltip: context.strings.cancel,
              onTap: () => Navigator.of(context).pop(),
              icon: const HugeIcon(
                icon: HugeIcons.strokeRoundedCancel01,
                strokeWidth: 2.2,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSuggestions() => _list([
    _heading(context.strings.suggestions),
    MenuGroupComponent(
      dividerPadding: const EdgeInsetsDirectional.only(start: Spacing.lg),
      items: [
        for (final suggestion in widget.suggestions)
          MenuComponent(
            title: suggestion.title,
            titleColor: context.componentColors.primary,
            onTap: () => _open(suggestion.routeBuilder, suggestion.onTap),
          ),
      ],
    ),
  ]);

  Widget _buildSearchResults() {
    if (_filteredItems.isEmpty) {
      return Align(
        alignment: const Alignment(0, -.5),
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            context.strings.noResultsFound,
            textAlign: TextAlign.center,
            style: TextStyles.h2.copyWith(
              color: context.componentColors.textBase,
            ),
          ),
        ),
      );
    }

    // What belongs together is in one group, under its name.
    final sections = <String, List<SettingsSearchItem>>{};
    for (final entry in _filteredItems) {
      (sections[entry.sectionKey] ??= []).add(entry.item);
    }
    return _list([
      for (final MapEntry(key: name, value: items) in sections.entries) ...[
        if (items.length > 1) _heading(name) else const SizedBox(height: 12),
        MenuGroupComponent(items: [for (final item in items) _result(item)]),
      ],
    ]);
  }

  Widget _list(List<Widget> children) => ListView(
    padding: EdgeInsets.fromLTRB(
      Spacing.lg,
      0,
      Spacing.lg,
      Spacing.lg + MediaQuery.paddingOf(context).bottom,
    ),
    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
    children: children,
  );

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(4, Spacing.lg, 4, Spacing.sm),
    child: Text(
      text,
      style: TextStyles.h2.copyWith(color: context.componentColors.textBase),
    ),
  );

  Widget _result(SettingsSearchItem item) => SettingsItem(
    title: item.title,
    subtitle: item.sectionPath != item.title ? item.sectionPath : null,
    icon: item.icon,
    tint: item.tint,
    subtitleMaxLines: 2,
    showOnlyLoadingState: true,
    onTap: () => _open(item.routeBuilder, item.onTap),
  );

  static String _sectionKey(String sectionPath) {
    return sectionPath.split(' > ').first;
  }

  static int _compareResults(
    _SearchResultEntry first,
    _SearchResultEntry second,
  ) {
    var result = first.matchType.index.compareTo(second.matchType.index);
    if (result != 0) return result;
    result = first.sectionOrder.compareTo(second.sectionOrder);
    if (result != 0) return result;
    result = first.sectionItemOrder.compareTo(second.sectionItemOrder);
    if (result != 0) return result;
    return first.itemOrder.compareTo(second.itemOrder);
  }
}

class _SearchResultEntry {
  const _SearchResultEntry({
    required this.item,
    required this.matchType,
    required this.sectionKey,
    required this.sectionOrder,
    required this.itemOrder,
    required this.sectionItemOrder,
  });

  final SettingsSearchItem item;
  final SettingsSearchMatchType matchType;
  final String sectionKey;
  final int sectionOrder;
  final int itemOrder;
  final int sectionItemOrder;
}
