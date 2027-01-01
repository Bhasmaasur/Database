import 'package:database/extensions/collection_extension.dart';
import 'package:database/services/collections/models/collection.dart';
import 'package:database/services/files/sync/models/file.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

enum SearchScope { all, items, collections }

mixin SearchMixin<T extends StatefulWidget> on State<T> {
  String _searchQuery = '';
  bool _isSearchActive = false;
  SearchScope _searchScope = SearchScope.all;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();

  List<Collection> get allCollections;
  List<DatabaseFile> get allFiles;

  void onSearchResultsChanged(
    List<Collection> collections,
    List<DatabaseFile> files,
  );

  void onSearchStateChanged(bool isActive) {}

  void onSearchFilterChanged() {}

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _activateSearch() {
    setState(() {
      _isSearchActive = true;
    });
    onSearchStateChanged(true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _isSearchActive) _searchFocusNode.requestFocus();
    });
  }

  void _deactivateSearch() {
    setState(() {
      _isSearchActive = false;
      _searchQuery = '';
      _searchScope = SearchScope.all;
    });
    _searchController.clear();
    onSearchStateChanged(false);
    _performSearch('');
  }

  void _clearSearch() {
    _searchController.clear();
    _onSearchChanged('');
  }

  void _onSearchChanged(String query) {
    if (!mounted) return;
    if (query == _searchQuery) return;
    onSearchFilterChanged();
    setState(() {
      _searchQuery = query;
    });
    _performSearch(query);
  }

  void _performSearch(String query) {
    if (!mounted) return;

    try {
      final normalizedQuery = query.trim().toLowerCase();
      final collections = _searchScope == SearchScope.items
          ? <Collection>[]
          : normalizedQuery.isEmpty
          ? allCollections
          : allCollections
                .where(
                  (collection) => _containsQuery(
                    collection.displayName ?? '',
                    normalizedQuery,
                  ),
                )
                .toList();
      final files = _searchScope == SearchScope.collections
          ? <DatabaseFile>[]
          : normalizedQuery.isEmpty
          ? allFiles
          : allFiles
                .where((file) => _searchInFile(file, normalizedQuery))
                .toList();
      onSearchResultsChanged(collections, files);
    } catch (e) {
      debugPrint('Local operation reported a diagnostic');
      if (mounted) {
        onSearchResultsChanged(const [], const []);
      }
    }
  }

  bool _searchInFile(DatabaseFile file, String query) {
    try {
      if (_containsQuery(file.title ?? '', query)) {
        return true;
      }

      final metadata = file.pubMagicMetadata;
      if (_containsQuery(metadata.editedName ?? '', query) ||
          _containsQuery(metadata.caption ?? '', query) ||
          _containsQuery(metadata.uploaderName ?? '', query) ||
          _containsQuery('${metadata.page?['words'] ?? ''}', query)) {
        return true;
      }

      final data = metadata.info?['data'];
      if (data is! Map<String, dynamic>) {
        return false;
      }
      for (final key in const [
        'name',
        'title',
        'username',
        'content',
        'notes',
        'location',
        'contactDetails',
      ]) {
        final value = data[key];
        if (value is String && _containsQuery(value, query)) {
          return true;
        }
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  bool _containsQuery(String text, String query) =>
      text.toLowerCase().contains(query);

  bool handleKeyEvent(KeyEvent event) {
    if (event is KeyDownEvent) {
      if (event.logicalKey == LogicalKeyboardKey.escape) {
        if (_isSearchActive) {
          if (_searchQuery.isNotEmpty) {
            _clearSearch();
          } else {
            _deactivateSearch();
          }
          return true;
        }
      } else if (event.logicalKey == LogicalKeyboardKey.keyF &&
          (HardwareKeyboard.instance.isMetaPressed ||
              HardwareKeyboard.instance.isControlPressed)) {
        if (!_isSearchActive) {
          _activateSearch();
          return true;
        }
      }
    }
    return false;
  }

  String get searchQuery => _searchQuery;
  bool get isSearchActive => _isSearchActive;
  SearchScope get searchScope => _searchScope;
  TextEditingController get searchController => _searchController;
  FocusNode get searchFocusNode => _searchFocusNode;

  void updateSearchQuery(String query) => _onSearchChanged(query);

  void refreshSearch() => _performSearch(_searchQuery);

  void updateSearchScope(SearchScope scope) {
    if (scope == _searchScope) return;
    onSearchFilterChanged();
    _searchScope = scope;
    refreshSearch();
  }

  void activateSearchWithQuery(String query) {
    if (query != _searchQuery) onSearchFilterChanged();
    setState(() {
      _isSearchActive = true;
      _searchQuery = query;
    });
    _searchController.text = query;
    onSearchStateChanged(true);
    _performSearch(query);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _isSearchActive) _searchFocusNode.requestFocus();
    });
  }

  void dismissSearch() {
    if (_isSearchActive) {
      _deactivateSearch();
    }
  }
}
