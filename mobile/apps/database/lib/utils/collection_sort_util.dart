import 'package:vault_pure_utils/vault_pure_utils.dart';
import 'package:database/services/collections/models/collection.dart';

class CollectionSortUtil {
  /// By name, but what is important comes first, and what is in no folder last.
  static void sortCollections(List<Collection> collections) {
    collections.sort((a, b) {
      final order = _rank(a).compareTo(_rank(b));
      return order != 0 ? order : compareNames(a.name ?? '', b.name ?? '');
    });
  }

  static int _rank(Collection collection) => switch (collection.type) {
    CollectionType.favorites => 0,
    CollectionType.uncategorized => 2,
    _ => 1,
  };

  static List<Collection> getSortedCollections(List<Collection> collections) {
    final sortedList = List<Collection>.from(collections);
    sortCollections(sortedList);
    return sortedList;
  }

  static List<Collection> filterAndSortCollections(
    List<Collection> collections,
    int userID,
  ) {
    final filtered = collections
        .where(
          (c) => c.type != CollectionType.uncategorized || !c.isOwner(userID),
        )
        .toList();
    sortCollections(filtered);
    return filtered;
  }
}
