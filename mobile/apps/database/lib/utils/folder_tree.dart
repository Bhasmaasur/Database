import 'package:database/extensions/collection_extension.dart';
import 'package:database/services/collections/models/collection.dart';
import 'package:database/utils/collection_sort_util.dart';

/// Which folder is in which. The app calls collections folders.
///
/// Every folder only knows the one that it is in. Two phones can change that at the same time, so what
/// they say together may make no sense: a folder in one that was deleted, or two that are in each
/// other. Such folders are at the top, so that nothing can ever get lost.
class FolderTree {
  final Map<int, Collection> _folders = {};
  final Map<int, int> _parents = {};
  final Map<int?, List<Collection>> _children = {};

  FolderTree(Iterable<Collection> collections) {
    for (final collection in collections) {
      if (!collection.isDeleted) _folders[collection.id] = collection;
    }
    for (final folder in _folders.values) {
      final parent = _folders[folder.pubMagicMetadata.parentID];
      if (parent != null && folder.type.canNest && parent.type.canNest) {
        _parents[folder.id] = parent.id;
      }
    }
    final visited = <int>{};
    for (final id in _parents.keys.toList()) {
      if (!visited.contains(id)) _openCircle(id, visited);
    }
    for (final folder in CollectionSortUtil.getSortedCollections(
      _folders.values.toList(),
    )) {
      (_children[_parents[folder.id]] ??= []).add(folder);
    }
  }

  /// Folders in a circle have no way to the top. The oldest of them goes there, on every phone.
  void _openCircle(int start, Set<int> visited) {
    final path = <int, int>{};
    for (int? id = start; id != null; id = _parents[id]) {
      final at = path[id];
      if (at != null) {
        _parents.remove(path.keys.skip(at).reduce((a, b) => a < b ? a : b));
        break;
      }
      if (!visited.add(id)) break;
      path[id] = path.length;
    }
  }

  /// Derive inherited archive status from the cycle-safe tree. Descendants
  /// retain their own flags so restoring a parent respects earlier choices.
  late final Set<int> archivedIDs = _archivedIDs();

  Set<int> _archivedIDs() {
    final ids = <int>{};
    for (final (folder, _) in list()) {
      if (folder.type.canNest &&
          (folder.isArchived() || ids.contains(_parents[folder.id]))) {
        ids.add(folder.id);
      }
    }
    return ids;
  }

  FolderTree get active => archivedIDs.isEmpty
      ? this
      : FolderTree(_folders.values.where((f) => !archivedIDs.contains(f.id)));

  List<Collection> get archivedRoots => [
    for (final folder in _folders.values)
      if (folder.type.canNest && folder.isArchived()) folder,
  ];

  /// The current state of a folder, or null if it is gone.
  Collection? operator [](int id) => _folders[id];

  Collection? parentOf(Collection folder) => _folders[_parents[folder.id]];

  /// The folders right in [folder], or those at the top. Sorted by name.
  List<Collection> childrenOf(Collection? folder) =>
      List.unmodifiable(_children[folder?.id] ?? const []);

  /// Those that [folder] is in, from the outside in.
  List<Collection> ancestorsOf(Collection folder) {
    final ancestors = <Collection>[];
    for (
      var parent = parentOf(folder);
      parent != null;
      parent = parentOf(parent)
    ) {
      ancestors.add(parent);
    }
    return ancestors.reversed.toList();
  }

  /// All folders in [folder], however deep. Every one comes before those that are in it.
  List<Collection> descendantsOf(Collection folder) => [
    for (final row in list(from: folder)) row.$1,
  ];

  /// Depth-first traversal without recursion on very deeply nested folders.
  List<(Collection, int)> list({Collection? from, int depth = 0}) {
    final rows = <(Collection, int)>[];
    final pending = [for (final c in childrenOf(from).reversed) (c, depth)];
    while (pending.isNotEmpty) {
      final row = pending.removeLast();
      rows.add(row);
      for (final child in childrenOf(row.$1).reversed) {
        pending.add((child, row.$2 + 1));
      }
    }
    return rows;
  }

  bool canMove(Collection folder, Collection? into) {
    if (!folder.type.canNest) return false;
    if (into == null) return true;
    return into.type.canNest &&
        into.id != folder.id &&
        !ancestorsOf(into).any((ancestor) => ancestor.id == folder.id);
  }

  /// Like "Documents / 2026". Null for a folder at the top.
  String? placeOf(Collection folder) {
    final ancestors = ancestorsOf(folder);
    if (ancestors.isEmpty) return null;
    return ancestors.map((folder) => folder.displayName ?? '').join(' / ');
  }
}
