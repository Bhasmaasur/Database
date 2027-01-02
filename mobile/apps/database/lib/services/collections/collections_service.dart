import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:database/core/errors.dart';
import 'package:database/events/collections_updated_event.dart';
import 'package:database/events/user_details_refresh_event.dart';
import 'package:database/pages/page_store.dart';
import "package:database/services/collections/collections_api_client.dart";
import 'package:database/services/collections/models/collection.dart';
import "package:database/services/collections/models/files_split.dart";
import 'package:database/services/configuration.dart';
import "package:database/services/db/vault_db.dart";
import 'package:database/services/files/sync/metadata_updater_service.dart';
import 'package:database/services/files/sync/models/file.dart';
import 'package:database/services/trash/models/trash_item_request.dart';
import "package:database/services/trash/trash_service.dart";
import "package:database/utils/collection_list_util.dart";
import "package:database/utils/crypto_helper.dart";
import "package:database/utils/folder_tree.dart";
import "package:flutter/foundation.dart";
import 'package:logging/logging.dart';
import "package:material_ui/material_ui.dart";
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vault_events/event_bus.dart';
import 'package:vault_events/models/signed_in_event.dart';
import "package:vault_events/models/trigger_logout_event.dart";
import 'package:vault_strings/vault_strings.dart';
import "package:vault_ui/utils/toast_util.dart";

/// Takes back what was just done.
typedef Undo = Future<void> Function();

class CollectionService {
  static final CollectionService instance =
      CollectionService._privateConstructor();

  final _logger = Logger("CollectionService");

  late CollectionApiClient _apiClient;
  late VaultDB _db;

  final _collectionIDToCollections = <int, Collection>{};

  static const String _firstSyncCompletedPrefKey = 'first_sync_completed';
  late SharedPreferences _prefs;
  Future<void>? _defaultSetupInFlight;

  CollectionService._privateConstructor();

  Future<void> init(SharedPreferences preferences) async {
    _db = VaultDB.instance;
    _apiClient = CollectionApiClient.instance;
    _prefs = preferences;
    _archivedCounts.clear();

    Bus.instance.on<SignedInEvent>().listen((event) async {
      _logger.info("User signed in, starting initial sync.");
      await _init();
    });

    if (Configuration.instance.hasConfiguredAccount()) {
      await _init();
    }
  }

  Future<void> sync() async {
    final previousSyncTime = _db.getSyncTime();
    final shouldCheckFirstSyncCompletion = previousSyncTime == 0;

    final updatedCollections = await CollectionApiClient.instance
        .getCollections(previousSyncTime);
    if (updatedCollections.isEmpty) {
      if (shouldCheckFirstSyncCompletion) {
        final didMarkFirstSync = await _setFirstSyncCompleted();
        if (didMarkFirstSync) {
          Bus.instance.fire(
            CollectionsUpdatedEvent('first_sync_complete_empty'),
          );
        }
      }
      _logger.info("No collections to sync.");
      return;
    }
    final userID = Configuration.instance.getUserID();
    final collections = <Collection>[];
    for (var collection in updatedCollections) {
      if (collection.isDeleted &&
          collection.owner.id != userID &&
          (collection.encryptedKey?.isEmpty ?? true)) {
        final held = await getCollectionByID(collection.id);
        if (held == null) {
          continue;
        }
        collection = collection.copyWith(
          encryptedKey: held.encryptedKey,
          pqEncryptedKey: held.pqEncryptedKey,
          pqWrappedEncryptedKey: held.pqWrappedEncryptedKey,
        );
      }
      collections.add(collection);
    }
    await _db.updateCollections(collections);
    for (final collection in collections) {
      _archivedCounts.remove(collection.id);
      _collectionIDToCollections[collection.id] = collection;
    }
    final List<Future<bool>> fileFutures = [];
    for (final collection in updatedCollections) {
      if (collection.isDeleted) {
        continue;
      }
      final syncTime = _db.getCollectionSyncTime(collection.id);
      fileFutures.add(
        _apiClient
            .getFiles(collection, syncTime)
            .then((diff) async {
              if (diff.updatedFiles.isNotEmpty) {
                await _db.addFilesToCollection(collection, diff.updatedFiles);
              }
              if (diff.deletedFiles.isNotEmpty) {
                await _db.deleteFilesFromCollection(
                  collection,
                  diff.deletedFiles,
                );
              }
              await _db.setCollectionSyncTime(
                collection.id,
                diff.latestUpdatedAtTime,
              );
              return true;
            })
            .catchError((e) {
              _logger.severe(
                "Failed to fetch files for collection ${collection.id}: $e",
              );
              return false;
            }),
      );
    }
    final fileSyncResults = await Future.wait(fileFutures);
    if (fileSyncResults.every((didSync) => didSync)) {
      await _db.setSyncTime(
        updatedCollections
            .map((collection) => collection.updationTime)
            .reduce(max),
      );
      if (shouldCheckFirstSyncCompletion) {
        await _setFirstSyncCompleted();
      }
    }
    if (updatedCollections.isNotEmpty) {
      Bus.instance.fire(CollectionsUpdatedEvent('sync'));
    }
  }

  bool hasCompletedFirstSync() {
    if (!Configuration.instance.hasConfiguredAccount()) {
      return false;
    }
    if (_db.getSyncTime() > 0) {
      return true;
    }
    return _hasCompletedFirstSyncInPrefs();
  }

  Future<bool> _setFirstSyncCompleted() async {
    if (_hasCompletedFirstSyncInPrefs()) {
      return false;
    }
    await _prefs.setBool(_firstSyncCompletedPrefKey, true);
    return true;
  }

  bool _hasCompletedFirstSyncInPrefs() {
    return _prefs.getBool(_firstSyncCompletedPrefKey) ?? false;
  }

  Future<Collection> createCollection(
    String name, {
    CollectionType type = CollectionType.folder,
    Collection? parent,
  }) async {
    try {
      final collection = await _apiClient.create(
        name,
        type,
        parentID: parent?.id,
      );
      _logger.info("Created collection: ${collection.id}");

      _collectionIDToCollections[collection.id] = collection;

      await _db.updateCollections([collection]);

      Bus.instance.fire(CollectionsUpdatedEvent('collection_created'));

      await sync();

      return collection;
    } catch (e) {
      _logger.severe("Failed to create collection: $e");
      rethrow;
    }
  }

  /// Which folder is in which.
  Future<FolderTree> getFolderTree() async =>
      FolderTree(await getCollections()).active;

  Future<Set<int>> filesInArchivedFolders(FolderTree tree) =>
      _db.fileIDsIn(tree.archivedIDs);

  Future<List<DatabaseFile>> pickerFiles() async {
    final ids = await filesInArchivedFolders(
      FolderTree(await getCollections()),
    );
    return (await getAllFiles())
        .where((file) => !file.isArchived && !ids.contains(file.uploadedFileID))
        .toList();
  }

  /// Moves folders, with all that is in them, into another one. Without [into] they go to the top.
  /// What it returns moves them back.
  Future<Undo> moveFolders(
    Iterable<Collection> folders,
    Collection? into,
  ) async {
    final tree = await getFolderTree();
    final before = <int, int?>{};
    for (final folder in folders) {
      if (!tree.canMove(folder, into)) {
        throw ArgumentError('A folder cannot be moved into itself');
      }
      await _apiClient.setParent(folder, into?.id);
      before[folder.id] = tree.parentOf(folder)?.id;
    }
    await sync();
    return () async {
      final tree = await getFolderTree();
      for (final MapEntry(:key, :value) in before.entries) {
        final folder = tree[key];
        final parent = value == null ? null : tree[value];
        // Something may have been deleted or moved since then.
        if (folder == null || value != null && parent == null) continue;
        if (!tree.canMove(folder, parent)) continue;
        await _apiClient.setParent(folder, value);
      }
      await sync();
    };
  }

  /// The files right in [folder], or those on the home screen, which are in none.
  Future<List<DatabaseFile>> getFilesRightIn(Collection? folder) async {
    if (folder != null) {
      final files = await getFilesInCollection(folder);
      final hidden = folder.type.canNest
          ? const <int>{}
          : await filesInArchivedFolders(FolderTree(await getCollections()));
      return PageStore.instance.withoutInner(
        files.where(
          (file) => !file.isArchived && !hidden.contains(file.uploadedFileID),
        ),
      );
    }
    final files = <int?, DatabaseFile>{};
    final inFolders = <int?>{};
    for (final collection in await getCollections()) {
      for (final file in await getFilesInCollection(collection)) {
        if (file.isArchived) continue;
        files[file.uploadedFileID] = file;
        if (collection.type.canNest) inFolders.add(file.uploadedFileID);
      }
    }
    inFolders.forEach(files.remove);
    int timeOf(DatabaseFile file) =>
        file.changedTime ?? file.modificationTime ?? 0;
    // The newest first, as on the home screen.
    return PageStore.instance.withoutInner(files.values.toList())
      ..sort((a, b) => timeOf(b).compareTo(timeOf(a)));
  }

  /// The folders that [file] is in. None if it is on the home screen.
  Future<List<Collection>> foldersOf(DatabaseFile file) async => [
    for (final folder in await getCollectionsForFile(file))
      if (folder.type.canNest) folder,
  ];

  /// Moves files into a folder and out of all others. Whether they are important stays the same.
  /// What it returns moves them back.
  Future<Undo> moveFilesToFolder(
    Iterable<DatabaseFile> files,
    Collection into,
  ) async {
    final before = <int, List<int>>{};
    // The pages and pictures in a page go with it.
    for (final file in await PageStore.instance.withInner(files)) {
      final folders = await _placesOf(file);
      before[file.uploadedFileID!] = [for (final folder in folders) folder.id];
      await _putInto(file, folders, [into]);
    }
    await sync();
    return () async {
      final folders = {
        for (final folder in await getCollections()) folder.id: folder,
      };
      for (final file in await getFilesInCollection(into)) {
        final ids = before[file.uploadedFileID];
        if (ids == null) continue;
        final places = [for (final id in ids) ?folders[id]];
        // Its folder was deleted since then, so it stays where it is.
        if (places.isEmpty && ids.isNotEmpty) continue;
        await _putInto(file, await _placesOf(file), places);
      }
      await sync();
    };
  }

  /// All that [file] is in, but not whether it is important.
  Future<List<Collection>> _placesOf(DatabaseFile file) async => [
    for (final folder in await getCollectionsForFile(file))
      if (folder.type != CollectionType.favorites) folder,
  ];

  /// Takes [file] out of the folders [from], and puts it in those of [into].
  Future<void> _putInto(
    DatabaseFile file,
    List<Collection> from,
    List<Collection> into,
  ) async {
    final wanted = {for (final folder in into) folder.id};
    final there = {for (final folder in from) folder.id};
    final others = from.where((folder) => !wanted.contains(folder.id)).toList();
    if (others.isEmpty && wanted.difference(there).isEmpty) return;
    try {
      await MetadataUpdaterService.instance.keepTime(file);
    } catch (e, s) {
      // Moving it matters more.
      _logger.warning('The time of a file could not be kept', e, s);
    }
    for (final folder in into) {
      if (there.contains(folder.id)) continue;
      if (others.isEmpty) {
        await addToCollection(folder, file, runSync: false);
      } else {
        await move([file], others.removeAt(0), folder, runSync: false);
      }
    }
    for (final folder in others) {
      await _apiClient.removeFromCollection(folder.id, [file]);
    }
  }

  /// Deletes folders, and all folders in them.
  Future<void> deleteFolders(
    BuildContext? context,
    Iterable<Collection> folders, {
    required bool keepFiles,
  }) async {
    final tree = await getFolderTree();
    final all = <int, Collection>{
      for (final folder in folders)
        for (final each in [folder, ...tree.descendantsOf(folder)])
          each.id: each,
    };
    // The innermost first, so that nothing is left over if this stops halfway.
    final ordered = all.values.toList()
      ..sort(
        (a, b) =>
            tree.ancestorsOf(b).length.compareTo(tree.ancestorsOf(a).length),
      );
    for (final folder in ordered) {
      if (!folder.type.canDelete) continue;
      await trashCollection(
        context != null && context.mounted ? context : null,
        folder,
        keepFiles: keepFiles,
      );
    }
  }

  Future<List<Collection>> getCollections({bool includeDeleted = false}) async {
    final collections = await _db.getCollections();
    if (includeDeleted) {
      return collections;
    }
    return collections.where((collection) => !collection.isDeleted).toList();
  }

  Future<List<Collection>> getCollectionsForUI({
    bool includeViewerCollections = false,
  }) async {
    final collections = await getCollections();
    final int userID = Configuration.instance.getUserID()!;
    final hidden = FolderTree(collections).archivedIDs;

    return collections.where((c) {
      if (hidden.contains(c.id)) return false;
      if (c.type == CollectionType.uncategorized && c.isOwner(userID)) {
        return false;
      }

      if (includeViewerCollections) {
        return true;
      }

      return c.canAdd(userID);
    }).toList();
  }

  Future<Collection?> getCollectionByID(int collectionID) async {
    if (_collectionIDToCollections.containsKey(collectionID)) {
      return _collectionIDToCollections[collectionID];
    }

    final collections = await _db.getCollections();
    for (final collection in collections) {
      if (collection.id == collectionID) {
        _collectionIDToCollections[collectionID] = collection;
        return collection;
      }
    }
    return null;
  }

  Future<List<Collection>> getCollectionsForFile(DatabaseFile file) async {
    return _db.getCollectionsForFile(file);
  }

  // Home reads every folder on refresh. Reuse that work for tile counts
  // without storing the archive status outside the encrypted payload.
  final _archivedCounts = <int, int>{};

  Stream<(Collection, List<DatabaseFile>)> homeGroups(
    List<Collection> collections,
  ) async* {
    const batchSize = 24;
    for (var i = 0; i < collections.length; i += batchSize) {
      final batch = collections.sublist(i, min(i + batchSize, collections.length));
      final groups = await _db.homeFiles([for (final c in batch) c.id]);
      for (final collection in batch) {
        final files = groups[collection.id]!;
        _archivedCounts[collection.id] = files.where((f) => f.isArchived).length;
        yield (collection, files);
      }
    }
  }

  Future<List<DatabaseFile>> getFilesInCollection(Collection collection) async {
    try {
      final files = await _db.getFilesInCollection(collection);
      _archivedCounts[collection.id] = files.where((f) => f.isArchived).length;
      return files;
    } catch (e) {
      _logger.severe(
        "Failed to fetch files for collection ${collection.id}: $e",
      );
      rethrow;
    }
  }

  /// Without what is only shown in another page.
  Future<int> getFileCount(Collection collection) async {
    if (!_archivedCounts.containsKey(collection.id)) {
      await getFilesInCollection(collection);
    }
    final count = await _db.getFileCount(collection);
    return max(
      0,
      count -
          await PageStore.instance.countInside(collection) -
          (_archivedCounts[collection.id] ?? 0),
    );
  }

  Future<int> getFileSize(DatabaseFile file) async {
    int fileSize;
    if (file.fileSize != null) {
      fileSize = file.fileSize!;
    } else {
      // TODO: Need to write the code to getFile from server
      // fileSize = await getFile(file).then((f) => f!.length());
      fileSize = 0;
    }
    return fileSize;
  }

  Future<List<DatabaseFile>> getAllFiles() async {
    try {
      final allFiles = await _db.getAllFiles();
      return allFiles;
    } catch (e) {
      _logger.severe("Failed to fetch all files: $e");
      rethrow;
    }
  }

  Future<void> cleanupOrphanedFiles() async {
    try {
      await _db.cleanupOrphanedFiles();
      _logger.info("Cleaned up orphaned files from database");
    } catch (e) {
      _logger.severe("Failed to cleanup orphaned files: $e");
      rethrow;
    }
  }

  Future<void> addToCollection(
    Collection collection,
    DatabaseFile file, {
    bool runSync = true,
  }) async {
    try {
      await _apiClient.addToCollection(collection, [file]);
      _logger.info(
        "Added file (ID: ${file.uploadedFileID}) to collection ${collection.id}",
      );

      await _db.addFilesToCollection(collection, [file]);

      Bus.instance.fire(CollectionsUpdatedEvent('add_to_collection'));

      if (runSync) {
        await sync();
      }
    } catch (e, stackTrace) {
      _logger.severe("Failed to add file to collection: $e", e, stackTrace);
      rethrow;
    }
  }

  Future<void> trashFile(
    DatabaseFile file,
    Collection collection, {
    bool runSync = true,
  }) async {
    try {
      final List<TrashRequest> requests = [];
      requests.add(TrashRequest(file.uploadedFileID!, collection.id));
      await _apiClient.trash(requests);

      await _db.deleteFilesFromCollection(collection, [file]);

      if (runSync) {
        await TrashService.instance.syncTrash();
        await sync();
        Bus.instance.fire(UserDetailsRefreshEvent());
      }
    } catch (e) {
      _logger.severe("Failed to remove file from collections: $e");
      rethrow;
    }
  }

  Future<void> rename(Collection collection, String newName) async {
    try {
      await _apiClient.rename(collection, newName);
      _logger.info("Renamed collection ${collection.id}");
      await sync();
    } catch (e, s) {
      _logger.severe("failed to rename collection", e, s);
      rethrow;
    }
  }

  Future<Collection> getOrCreateUncategorizedCollection() async {
    final collections = await getCollections();
    final userID = Configuration.instance.getUserID()!;
    final collection = findUserUncategorizedCollection(collections, userID);
    if (collection != null) {
      return collection;
    }
    _logger.info("No collections found, creating uncategorized collection.");
    return await createCollection(
      "Uncategorized",
      type: CollectionType.uncategorized,
    );
  }

  Future<void> _init() async {
    // One-time cleanup of orphaned files from before the trash deletion fix
    unawaited(cleanupOrphanedFiles());

    unawaited(
      sync()
          .then((_) {
            ensureDefaultCollections();
          })
          .catchError((error) {
            if (error is UnauthorizedError) {
              _logger.info("Session expired, triggering logout");
              Bus.instance.fire(TriggerLogoutEvent());
            } else {
              _logger.severe("Failed to initialize collections: $error");
            }
          }),
    );
    final collections = await _db.getCollections();
    for (final collection in collections) {
      _collectionIDToCollections[collection.id] = collection;
    }
  }

  Future<Collection> getOrCreateImportantCollection() async {
    final collections = await getCollections();
    final userID = Configuration.instance.getUserID()!;
    final ownedCollection = findOwnedCollection(
      collections,
      ownerID: userID,
      type: CollectionType.favorites,
    );
    if (ownedCollection != null) {
      return ownedCollection;
    }
    _logger.info(
      "No favorites collection found, creating important collection.",
    );
    final collection = await createCollection(
      "Important",
      type: CollectionType.favorites,
    );
    return collection;
  }

  Future<void> removeFromCollection(
    int collectionId,
    List<DatabaseFile> files,
  ) async {
    if (files.isEmpty) {
      _logger.info("No files to remove");
      return;
    }

    try {
      await _apiClient.removeFromCollection(collectionId, files);

      Bus.instance.fire(CollectionsUpdatedEvent('files_removed'));

      await sync();
    } catch (e, stackTrace) {
      _logger.severe(
        "Failed to remove files from collection: $e",
        e,
        stackTrace,
      );
      rethrow;
    }
  }

  Future<void> move(
    List<DatabaseFile> files,
    Collection from,
    Collection to, {
    bool runSync = true,
  }) async {
    if (files.isEmpty) {
      _logger.info("No files to move");
      return;
    }

    try {
      await _apiClient.move(files, from, to);

      for (final file in files) {
        file.collectionID = to.id;
      }

      // Write the destination row first so local key material and offline state
      // stay attached to the moved file before the source mapping is removed.
      await _db.addFilesToCollection(to, files);
      await _db.deleteFilesFromCollection(from, files);

      if (runSync) {
        await sync();
      }
    } catch (e, stackTrace) {
      _logger.severe("Failed to move files: $e", e, stackTrace);
      rethrow;
    }
  }

  Future<void> trashCollection(
    BuildContext? context,
    Collection collection, {
    bool keepFiles = true,
  }) async {
    if (keepFiles) {
      await trashCollectionKeepingFiles(context, collection);
    } else {
      await trashCollectionWithFiles(collection);
    }
  }

  Future<void> trashCollectionKeepingFiles(
    BuildContext? context,
    Collection collection,
  ) async {
    try {
      final files = await _db.getFilesInCollection(collection);

      if (files.isNotEmpty) {
        await moveFilesFromCurrentCollection(
          context != null && context.mounted ? context : null,
          collection,
          files,
        );
      }

      await _apiClient.trashCollection(collection, keepFiles: true);
      await sync();
      await TrashService.instance.syncTrash();
    } catch (e) {
      _logger.severe("Failed to trash collection keeping files: $e");
      rethrow;
    }
  }

  Future<void> trashCollectionWithFiles(Collection collection) async {
    try {
      final files = await _db.getFilesInCollection(collection);

      // A folder's delete confirmation only lists active items. Rescue
      // archived files first, just as when deleting a folder but keeping files.
      final archived = files.where((file) => file.isArchived).toList();
      if (archived.isNotEmpty) {
        await moveFilesFromCurrentCollection(null, collection, archived);
      }
      if (files.isNotEmpty) {
        for (final file in files) {
          if (file.isArchived) continue;
          final fileCollections = await getCollectionsForFile(file);
          for (final fileCollection in fileCollections) {
            await trashFile(file, fileCollection, runSync: false);
          }
        }
      }

      await _apiClient.trashCollection(collection);

      await sync();
      await TrashService.instance.syncTrash();
      Bus.instance.fire(UserDetailsRefreshEvent());
    } catch (e) {
      _logger.severe("Failed to trash collection with files: $e");
      rethrow;
    }
  }

  Future<void> moveFilesFromCurrentCollection(
    BuildContext? context,
    Collection collection,
    Iterable<DatabaseFile> files, {
    bool isHidden = false,
  }) async {
    final int currentUserID = Configuration.instance.getUserID()!;
    final isCollectionOwner = collection.owner.id == currentUserID;
    final FilesSplit split = FilesSplit.split(
      files,
      Configuration.instance.getUserID()!,
    );
    if (isCollectionOwner && split.ownedByOtherUsers.isNotEmpty) {
      await _apiClient.removeFromCollection(
        collection.id,
        split.ownedByOtherUsers,
      );
    } else if (!isCollectionOwner && split.ownedByCurrentUser.isNotEmpty) {
      await _apiClient.removeFromCollection(
        collection.id,
        split.ownedByCurrentUser,
      );
      return;
    }

    if (!isCollectionOwner && split.ownedByOtherUsers.isNotEmpty) {
      if (context != null && context.mounted) {
        showShortToast(context, context.strings.canOnlyRemoveFilesOwnedByYou);
      }
      return;
    }

    final Map<int, DatabaseFile> pendingAssignMap = {};
    final Map<int, List<DatabaseFile>> destCollectionToFilesMap = {};
    final List<int> uploadedIDs = [];
    for (DatabaseFile f in split.ownedByCurrentUser) {
      if (f.uploadedFileID != null) {
        pendingAssignMap[f.uploadedFileID!] = f;
        uploadedIDs.add(f.uploadedFileID!);
      }
    }

    final Map<int, List<DatabaseFile>> collectionToFilesMap = await _db
        .getAllFilesGroupByCollectionID(uploadedIDs);

    // Preserve another album membership instead of moving to Uncategorized.
    for (MapEntry<int, List<DatabaseFile>> entry
        in collectionToFilesMap.entries) {
      if (!await _isAutoMoveCandidate(
        collection.id,
        entry.key,
        currentUserID,
      )) {
        continue;
      }
      final Collection? targetCollection = await getCollectionByID(entry.key);
      if (targetCollection != null) {
        for (DatabaseFile file in entry.value) {
          if (pendingAssignMap.containsKey(file.uploadedFileID)) {
            if (!destCollectionToFilesMap.containsKey(targetCollection.id)) {
              destCollectionToFilesMap[targetCollection.id] = <DatabaseFile>[];
            }
            destCollectionToFilesMap[targetCollection.id]!.add(
              pendingAssignMap[file.uploadedFileID!]!,
            );
            pendingAssignMap.remove(file.uploadedFileID);
          }
        }
      }
    }
    if (pendingAssignMap.isNotEmpty) {
      late final int toCollectionID;

      final Collection uncategorizedCollection =
          await getOrCreateUncategorizedCollection();
      toCollectionID = uncategorizedCollection.id;

      for (MapEntry<int, DatabaseFile> entry in pendingAssignMap.entries) {
        final file = entry.value;
        if (pendingAssignMap.containsKey(file.uploadedFileID)) {
          if (!destCollectionToFilesMap.containsKey(toCollectionID)) {
            destCollectionToFilesMap[toCollectionID] = <DatabaseFile>[];
          }
          destCollectionToFilesMap[toCollectionID]!.add(
            pendingAssignMap[file.uploadedFileID!]!,
          );
        }
      }
    }

    int mappedFilesCount = 0;
    destCollectionToFilesMap.forEach((key, value) {
      mappedFilesCount += value.length;
    });
    if (mappedFilesCount != uploadedIDs.length) {
      throw AssertionError(
        "Failed to map all files toMap: ${uploadedIDs.length} and mapped "
        "$mappedFilesCount",
      );
    }

    for (MapEntry<int, List<DatabaseFile>> entry
        in destCollectionToFilesMap.entries) {
      if (collection.type == CollectionType.uncategorized &&
          entry.key == collection.id) {
        _logger.info(
          'skipping moving ${entry.value.length} files to uncategorized collection',
        );
      } else {
        final toCollection = await getCollection(entry.key);
        await move(entry.value, collection, toCollection, runSync: false);
      }
    }
  }

  Future<bool> _isAutoMoveCandidate(
    int fromCollectionID,
    toCollectionID,
    int userID,
  ) async {
    if (fromCollectionID == toCollectionID) {
      return false;
    }
    final Collection? targetCollection = await getCollectionByID(
      toCollectionID,
    );
    if (targetCollection == null ||
        targetCollection.isDeleted ||
        (CollectionType.uncategorized == targetCollection.type ||
            targetCollection.type == CollectionType.favorites) ||
        targetCollection.owner.id != userID) {
      return false;
    }
    return true;
  }

  Future<void> setupDefaultCollections() async {
    try {
      if (Configuration.instance.getKey() == null) {
        _logger.warning(
          "Cannot setup default collections - master key not available",
        );
        return;
      }

      _logger.info("Setting up default collections...");

      await getOrCreateUncategorizedCollection();

      await getOrCreateImportantCollection();

      _logger.info("Default collections setup completed.");
    } catch (e, s) {
      _logger.severe("Failed to setup default collections", e, s);
    }
  }

  Future<void> ensureDefaultCollections() async {
    if (!Configuration.instance.hasConfiguredAccount()) {
      _logger.warning(
        "Skipping default collections setup - account not configured",
      );
      return;
    }

    if (!hasCompletedFirstSync()) {
      _logger.info(
        "Skipping default collections setup - first sync not completed yet",
      );
      return;
    }

    final inFlight = _defaultSetupInFlight;
    if (inFlight != null) {
      await inFlight;
      return;
    }

    final setupFuture = Future<void>.sync(setupDefaultCollections);
    _defaultSetupInFlight = setupFuture.whenComplete(() {
      _defaultSetupInFlight = null;
    });
    await _defaultSetupInFlight;
  }

  Future<Collection> getCollection(int collectionID) async {
    if (_collectionIDToCollections.containsKey(collectionID)) {
      return _collectionIDToCollections[collectionID]!;
    }
    final collection = await _db.getCollection(collectionID);
    _collectionIDToCollections[collectionID] = collection;
    return collection;
  }

  Uint8List getCollectionKey(int collectionID) {
    final collection = _collectionIDToCollections[collectionID];
    final collectionKey = CryptoHelper.instance.getCollectionKey(collection!);
    return collectionKey;
  }

  Future<Uint8List> getFileKey(DatabaseFile file) async {
    try {
      final collection = await getCollection(file.collectionID!);
      final collectionKey = CryptoHelper.instance.getCollectionKey(collection);

      final fileKey = CryptoHelper.instance.getFileKey(
        file.encryptedKey!,
        file.keyDecryptionNonce!,
        collectionKey,
      );

      _logger.info(
        "Successfully decrypted file key for file (ID: ${file.uploadedFileID})",
      );
      return fileKey;
    } catch (e) {
      _logger.severe("Failed to get file key: $e");
      rethrow;
    }
  }

  List<Collection> getActiveCollections() {
    return _collectionIDToCollections.values
        .toList()
        .where((element) => !element.isDeleted)
        .toList();
  }

  void clearCache() {
    _collectionIDToCollections.clear();
    _defaultSetupInFlight = null;
  }

  void updateCollectionCache(Collection collection) {
    _collectionIDToCollections[collection.id] = collection;
  }

  void removeFromCache(int collectionId) {
    _collectionIDToCollections.remove(collectionId);
  }

  Collection? getFromCache(int collectionId) {
    return _collectionIDToCollections[collectionId];
  }
}
