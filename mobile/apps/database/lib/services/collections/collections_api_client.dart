import "dart:async";
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:vault_crypto_api/vault_crypto_api.dart';
import 'package:vault_network/network.dart';
import 'package:database/core/errors.dart';
import "package:database/services/authenticated_session.dart";
import "package:database/services/collections/collections_service.dart";
import 'package:database/services/collections/models/collection.dart';
import 'package:database/services/collections/models/collection_file_item.dart';
import 'package:database/services/collections/models/collection_magic.dart';
import 'package:database/services/collections/models/diff.dart';
import 'package:database/services/configuration.dart';
import "package:database/services/db/vault_db.dart";
import "package:database/services/files/sync/metadata_updater_service.dart";
import 'package:database/services/files/sync/models/file.dart';
import 'package:database/services/files/sync/models/file_magic.dart';
import 'package:database/services/trash/models/trash_item_request.dart';
import "package:database/src/rust/third_party/vault_frb_lib/collections.dart";
import "package:database/utils/crypto_helper.dart";
import 'package:logging/logging.dart';

class CollectionApiClient {
  CollectionApiClient._privateConstructor();

  static final CollectionApiClient instance =
      CollectionApiClient._privateConstructor();

  final _logger = Logger("CollectionApiClient");
  final _vaultDio = Network.instance.vaultDio;
  final _config = Configuration.instance;

  late VaultDB _db;

  Future<void> init() async {
    _db = VaultDB.instance;
  }

  Future<List<Collection>> getCollections(int sinceTime) async {
    try {
      final response = await _vaultDio.get(
        "/collections/v2",
        queryParameters: {"sinceTime": sinceTime},
      );
      final List<Collection> collections = [];
      final c = response.data["collections"];
      for (final collectionData in c) {
        final Collection collection = await _fromRemoteCollection(
          collectionData,
        );
        collections.add(collection);
      }
      return collections;
    } catch (e, s) {
      _logger.warning(e, s);
      if (e is DioException && e.response?.statusCode == 401) {
        throw UnauthorizedError();
      }
      rethrow;
    }
  }

  Future<Diff> getFiles(Collection collection, int sinceTime) async {
    _logger.info("[Collection-${collection.id}] fetch diff since: $sinceTime");
    bool hasMore = true;
    final List<DatabaseFile> updatedFiles = [];
    final List<DatabaseFile> deletedFiles = [];
    int latestUpdatedAtTime = sinceTime;
    final collectionKey = CryptoHelper.instance.getCollectionKey(collection);
    while (hasMore) {
      final diff = await _getDiff(
        collection.id,
        collectionKey,
        latestUpdatedAtTime,
      );
      updatedFiles.addAll(diff.updatedFiles);
      deletedFiles.addAll(diff.deletedFiles);
      latestUpdatedAtTime = max(latestUpdatedAtTime, diff.latestUpdatedAtTime);
      hasMore = diff.hasMore;
    }
    final finalDiff = Diff(
      updatedFiles,
      deletedFiles,
      false,
      latestUpdatedAtTime,
    );
    _logger.info("[Collection-${collection.id}] fetched");
    return finalDiff;
  }

  Future<void> addToCollection(
    Collection collection,
    List<DatabaseFile> files,
  ) async {
    final pendingUpload = files.any(
      (element) => element.uploadedFileID == null,
    );
    if (pendingUpload) {
      throw ArgumentError('Can only add uploaded files');
    }
    if (files.isEmpty) {
      _logger.info("nothing to add to the collection");
      return;
    }
    final params = <String, dynamic>{};
    params["collectionID"] = collection.id;
    final collectionKey = CryptoHelper.instance.getCollectionKey(collection);
    params["files"] = [];
    for (final file in files) {
      final int uploadedFileID = file.uploadedFileID!;

      final fileCurrentCollection = await CollectionService.instance
          .getCollection(file.collectionID!);
      final fileCurrentCollectionKey = CryptoHelper.instance.getCollectionKey(
        fileCurrentCollection,
      );
      final fileKey = CryptoHelper.instance.getFileKey(
        file.encryptedKey!,
        file.keyDecryptionNonce!,
        fileCurrentCollectionKey,
      );

      final encryptedKeyData = CryptoUtil.encryptSync(fileKey, collectionKey);
      final String encryptedKey = CryptoUtil.bin2base64(
        encryptedKeyData.encryptedData!,
      );
      final String keyDecryptionNonce = CryptoUtil.bin2base64(
        encryptedKeyData.nonce!,
      );
      params["files"].add(
        CollectionFileItem(
          uploadedFileID,
          encryptedKey,
          keyDecryptionNonce,
        ).toMap(),
      );
    }
    try {
      await _vaultDio.post("/collections/add-files", data: params);
    } catch (e) {
      _logger.warning('failed to add files to collection', e);
      rethrow;
    }
  }

  Future<void> trash(List<TrashRequest> requests) async {
    final requestData = <String, dynamic>{};
    requestData["items"] = [];
    for (final request in requests) {
      requestData["items"].add(request.toJson());
    }
    final response = await _vaultDio.post("/files/trash", data: requestData);
    if (response.statusCode != 200) {
      throw Exception("Failed to remove files from collection");
    }
  }

  Future<void> removeFromCollection(
    int collectionID,
    List<DatabaseFile> files,
  ) async {
    if (files.isEmpty) return;

    final params = <String, dynamic>{};
    params["collectionID"] = collectionID;

    const batchSize = 100;
    final batchedFiles = <List<DatabaseFile>>[];
    for (int i = 0; i < files.length; i += batchSize) {
      batchedFiles.add(files.sublist(i, min(i + batchSize, files.length)));
    }

    for (final batch in batchedFiles) {
      params["fileIDs"] = <int>[];
      for (final file in batch) {
        if (file.uploadedFileID != null) {
          params["fileIDs"].add(file.uploadedFileID);
        }
      }

      if (params["fileIDs"].isNotEmpty) {
        final response = await _vaultDio.post(
          "/collections/v3/remove-files",
          data: params,
        );
        if (response.statusCode != 200) {
          throw Exception("Failed to remove files from collection");
        }

        await _db.deleteFilesFromCollection(
          await _db.getCollection(collectionID),
          batch,
        );
      }
    }
  }

  Future<void> rename(Collection collection, String newName) async {
    final collectionKey = CryptoHelper.instance.getCollectionKey(collection);
    final encryptedName = CryptoUtil.encryptSync(
      utf8.encode(newName),
      collectionKey,
    );
    final params = <String, dynamic>{};
    params["collectionID"] = collection.id;
    params["encryptedName"] = CryptoUtil.bin2base64(
      encryptedName.encryptedData!,
    );
    params["nameDecryptionNonce"] = CryptoUtil.bin2base64(encryptedName.nonce!);
    try {
      await _vaultDio.post("/collections/rename", data: params);
    } catch (e) {
      _logger.warning("failed to rename collection", e);
      rethrow;
    }
  }

  /// Puts [folder] into another one, or at the top.
  Future<void> setParent(Collection folder, int? parentID) async {
    final metadata = await _encryptPubMetadata(
      {...jsonDecode(folder.mMdPubEncodedJson ?? '{}'), parentKey: parentID},
      CryptoHelper.instance.getCollectionKey(folder),
      version: folder.mMbPubVersion,
    );
    await _vaultDio.put(
      "/collections/public-magic-metadata",
      data: {'id': folder.id, 'magicMetadata': metadata.toJson()},
    );
  }

  Future<MetadataRequest> _encryptPubMetadata(
    Map<String, dynamic> metadata,
    Uint8List collectionKey, {
    required int version,
  }) async {
    metadata.removeWhere((_, value) => value == null);
    final encrypted = await CryptoUtil.encryptData(
      utf8.encode(jsonEncode(metadata)),
      collectionKey,
    );
    return MetadataRequest(
      version: version,
      count: metadata.length,
      data: CryptoUtil.bin2base64(encrypted.encryptedData!),
      header: CryptoUtil.bin2base64(encrypted.header!),
    );
  }

  Future<void> _handleCollectionDeletion(Collection collection) async {
    await _db.deleteCollection(collection);
    final deletedCollection = collection.copyWith(isDeleted: true);
    await _updateCollectionInDB(deletedCollection);
  }

  Future<void> move(
    List<DatabaseFile> files,
    Collection fromCollection,
    Collection toCollection,
  ) async {
    if (files.isEmpty) {
      _logger.info("No files to move");
      return;
    }

    _validateMoveRequest(files, fromCollection, toCollection);

    final params = <String, dynamic>{};
    params["fromCollectionID"] = fromCollection.id;
    params["toCollectionID"] = toCollection.id;

    const batchSize = 100;
    final batchedFiles = <List<DatabaseFile>>[];
    for (int i = 0; i < files.length; i += batchSize) {
      batchedFiles.add(files.sublist(i, min(i + batchSize, files.length)));
    }

    for (final batch in batchedFiles) {
      params["files"] = [];
      for (final file in batch) {
        final fileCollection = await CollectionService.instance.getCollection(
          file.collectionID!,
        );
        final fileCollectionKey = CryptoHelper.instance.getCollectionKey(
          fileCollection,
        );
        final fileKey = CryptoHelper.instance.getFileKey(
          file.encryptedKey!,
          file.keyDecryptionNonce!,
          fileCollectionKey,
        );

        file.collectionID = toCollection.id;

        final destCollectionKey = CryptoHelper.instance.getCollectionKey(
          toCollection,
        );
        final encryptedKeyData = CryptoUtil.encryptSync(
          fileKey,
          destCollectionKey,
        );

        file.encryptedKey = CryptoUtil.bin2base64(
          encryptedKeyData.encryptedData!,
        );
        file.keyDecryptionNonce = CryptoUtil.bin2base64(
          encryptedKeyData.nonce!,
        );

        params["files"].add(
          CollectionFileItem(
            file.uploadedFileID!,
            file.encryptedKey!,
            file.keyDecryptionNonce!,
          ).toMap(),
        );
      }
      await _vaultDio.post("/collections/move-files", data: params);
    }
  }

  void _validateMoveRequest(
    List<DatabaseFile> files,
    Collection fromCollection,
    Collection toCollection,
  ) {
    final userID = _config.getUserID();
    if (userID == null) {
      throw AssertionError("Must be signed in to move files");
    }
    if (!toCollection.isOwner(userID)) {
      throw AssertionError("Can't move to a collection you don't own");
    }
    if (!fromCollection.isOwner(userID)) {
      throw AssertionError("Can't move from a collection you don't own");
    }
    if (toCollection.isDeleted) {
      throw AssertionError("Can't move to a deleted collection");
    }
    if (fromCollection.isDeleted) {
      throw AssertionError("Can't move from a deleted collection");
    }
    for (final file in files) {
      if (file.ownerID != userID) {
        throw AssertionError("Can only move files owned by you");
      }
    }
  }

  Future<void> trashCollection(
    Collection collection, {
    bool keepFiles = false,
    bool skipEventFiring = false,
  }) async {
    try {
      await _vaultDio.delete(
        "/collections/v3/${collection.id}"
        "?keepFiles=${keepFiles ? "True" : "False"}"
        "&collectionID=${collection.id}",
      );
      if (skipEventFiring) {
        await _db.deleteCollection(collection);
        final deletedCollection = collection.copyWith(isDeleted: true);
        await _updateCollectionInDB(deletedCollection);
      } else {
        await _handleCollectionDeletion(collection);
      }
    } catch (e) {
      _logger.severe('failed to trash collection', e);
      rethrow;
    }
  }

  Future<Diff> _getDiff(
    int collectionID,
    Uint8List collectionKey,
    int sinceTime,
  ) async {
    try {
      final response = await _vaultDio.get(
        "/collections/v2/diff",
        queryParameters: {"collectionID": collectionID, "sinceTime": sinceTime},
      );
      int latestUpdatedAtTime = 0;
      final diff = response.data["diff"] as List;
      final bool hasMore = response.data["hasMore"] as bool;
      final startTime = DateTime.now();
      final deletedFiles = <DatabaseFile>[];
      final updatedFiles = <DatabaseFile>[];

      for (final item in diff) {
        final file = DatabaseFile();
        file.uploadedFileID = item["id"];
        file.collectionID = item["collectionID"];
        file.updationTime = item["updationTime"];
        latestUpdatedAtTime = max(latestUpdatedAtTime, file.updationTime!);
        if (item["isDeleted"]) {
          deletedFiles.add(file);
          continue;
        }
        file.ownerID = item["ownerID"];
        file.fileDecryptionHeader = item["file"]["decryptionHeader"];
        file.thumbnailDecryptionHeader = item["thumbnail"]["decryptionHeader"];
        file.metadataDecryptionHeader = item["metadata"]["decryptionHeader"];
        if (item["info"] != null) {
          file.fileSize = item["info"]["fileSize"];
        }
        file.encryptedKey = item["encryptedKey"];
        file.keyDecryptionNonce = item["keyDecryptionNonce"];
        final fileKey = CryptoHelper.instance.getFileKey(
          file.encryptedKey!,
          file.keyDecryptionNonce!,
          collectionKey,
        );
        final encodedMetadata = await CryptoUtil.decryptData(
          CryptoUtil.base642bin(item["metadata"]["encryptedData"]),
          fileKey,
          CryptoUtil.base642bin(file.metadataDecryptionHeader!),
        );
        final Map<String, dynamic> metadata = jsonDecode(
          utf8.decode(encodedMetadata),
        );
        file.applyMetadata(metadata);
        if (item['magicMetadata'] != null) {
          final utfEncodedMmd = await CryptoUtil.decryptData(
            CryptoUtil.base642bin(item['magicMetadata']['data']),
            fileKey,
            CryptoUtil.base642bin(item['magicMetadata']['header']),
          );
          file.mMdEncodedJson = utf8.decode(utfEncodedMmd);
          file.mMdVersion = item['magicMetadata']['version'];
          file.magicMetadata = MagicMetadata.fromEncodedJson(
            file.mMdEncodedJson!,
          );
        }
        if (item['pubMagicMetadata'] != null) {
          final utfEncodedMmd = await CryptoUtil.decryptData(
            CryptoUtil.base642bin(item['pubMagicMetadata']['data']),
            fileKey,
            CryptoUtil.base642bin(item['pubMagicMetadata']['header']),
          );
          file.pubMmdEncodedJson = utf8.decode(utfEncodedMmd);
          file.pubMmdVersion = item['pubMagicMetadata']['version'];
          file.pubMagicMetadata = PubMagicMetadata.fromEncodedJson(
            file.pubMmdEncodedJson!,
          );
        }
        updatedFiles.add(file);
      }
      _logger.info(
        '[Collection-$collectionID] parsed ${diff.length} '
        'diff items ( ${updatedFiles.length} updated) in ${DateTime.now().difference(startTime).inMilliseconds}ms',
      );
      return Diff(updatedFiles, deletedFiles, hasMore, latestUpdatedAtTime);
    } catch (e, s) {
      _logger.severe(e, s);
      rethrow;
    }
  }

  Future<Collection> _fromRemoteCollection(
    Map<String, dynamic> collectionData,
  ) async {
    final Collection collection = Collection.fromMap(collectionData);
    if (!collection.isDeleted) {
      final collectionKey = CryptoHelper.instance.getCollectionKey(collection);
      if (collectionData['magicMetadata'] != null) {
        final utfEncodedMmd = await CryptoUtil.decryptData(
          CryptoUtil.base642bin(collectionData['magicMetadata']['data']),
          collectionKey,
          CryptoUtil.base642bin(collectionData['magicMetadata']['header']),
        );
        collection.mMdEncodedJson = utf8.decode(utfEncodedMmd);
        collection.mMdVersion = collectionData['magicMetadata']['version'];
        collection.magicMetadata = CollectionMagicMetadata.fromEncodedJson(
          collection.mMdEncodedJson ?? '{}',
        );
      }

      if (collectionData['pubMagicMetadata'] != null) {
        final utfEncodedMmd = await CryptoUtil.decryptData(
          CryptoUtil.base642bin(collectionData['pubMagicMetadata']['data']),
          collectionKey,
          CryptoUtil.base642bin(collectionData['pubMagicMetadata']['header']),
        );
        collection.mMdPubEncodedJson = utf8.decode(utfEncodedMmd);
        collection.mMbPubVersion =
            collectionData['pubMagicMetadata']['version'];
        collection.pubMagicMetadata =
            CollectionPubMagicMetadata.fromEncodedJson(
              collection.mMdPubEncodedJson ?? '{}',
            );
      }
      if (collectionData['sharedMagicMetadata'] != null) {
        final utfEncodedMmd = await CryptoUtil.decryptData(
          CryptoUtil.base642bin(collectionData['sharedMagicMetadata']['data']),
          collectionKey,
          CryptoUtil.base642bin(
            collectionData['sharedMagicMetadata']['header'],
          ),
        );
        collection.sharedMmdJson = utf8.decode(utfEncodedMmd);
        collection.sharedMmdVersion =
            collectionData['sharedMagicMetadata']['version'];
        collection.sharedMagicMetadata = ShareeMagicMetadata.fromEncodedJson(
          collection.sharedMmdJson ?? '{}',
        );
      }
    }
    collection.setName(_getDecryptedCollectionName(collection));
    return collection;
  }

  String _getDecryptedCollectionName(Collection collection) {
    if (collection.isDeleted) {
      return "Deleted Collection";
    }
    if (collection.encryptedName != null &&
        collection.encryptedName!.isNotEmpty) {
      try {
        final collectionKey = CryptoHelper.instance.getCollectionKey(
          collection,
        );
        final result = CryptoUtil.decryptSync(
          CryptoUtil.base642bin(collection.encryptedName!),
          collectionKey,
          CryptoUtil.base642bin(collection.nameDecryptionNonce!),
        );
        return utf8.decode(result);
      } catch (e, s) {
        _logger.severe(
          "failed to decrypt collection name: ${collection.id}",
          e,
          s,
        );
      }
    }
    return collection.name ?? "Untitled";
  }

  Future<Collection> create(
    String name,
    CollectionType type, {
    int? parentID,
  }) async {
    final collectionKey = CryptoUtil.generateKey();
    final encryptedName = CryptoUtil.encryptSync(
      utf8.encode(name),
      collectionKey,
    );
    final request = CreateRequest(
      key: lockCollectionKey(
        session: authenticatedSession(),
        collectionKey: collectionKey,
      ),
      encryptedName: CryptoUtil.bin2base64(encryptedName.encryptedData!),
      nameDecryptionNonce: CryptoUtil.bin2base64(encryptedName.nonce!),
      type: type,
      attributes: CollectionAttributes(),
      pubMagicMetadata: parentID == null
          ? null
          : await _encryptPubMetadata(
              {parentKey: parentID},
              collectionKey,
              version: 1,
            ),
    );
    return _vaultDio.post("/collections", data: request.toJson()).then((
      response,
    ) async {
      final collectionData = response.data["collection"];
      final collection = await _fromRemoteCollection(collectionData);
      return collection;
    });
  }

  Future<void> _updateCollectionInDB(Collection collection) async {
    await _db.updateCollections([collection]);
    CollectionService.instance.updateCollectionCache(collection);
  }
}

class CreateRequest {
  LockedCollectionKey key;
  String encryptedName;
  String nameDecryptionNonce;
  CollectionType type;
  CollectionAttributes? attributes;
  MetadataRequest? magicMetadata;
  MetadataRequest? pubMagicMetadata;

  CreateRequest({
    required this.key,
    required this.encryptedName,
    required this.nameDecryptionNonce,
    required this.type,
    this.attributes,
    this.magicMetadata,
    this.pubMagicMetadata,
  });

  CreateRequest copyWith({
    LockedCollectionKey? key,
    String? encryptedName,
    String? nameDecryptionNonce,
    CollectionType? type,
    CollectionAttributes? attributes,
    MetadataRequest? magicMetadata,
    MetadataRequest? pubMagicMetadata,
  }) => CreateRequest(
    key: key ?? this.key,
    encryptedName: encryptedName ?? this.encryptedName,
    nameDecryptionNonce: nameDecryptionNonce ?? this.nameDecryptionNonce,
    type: type ?? this.type,
    attributes: attributes ?? this.attributes,
    magicMetadata: magicMetadata ?? this.magicMetadata,
    pubMagicMetadata: pubMagicMetadata ?? this.pubMagicMetadata,
  );

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{};
    map['encryptedKey'] = key.encryptedKey;
    map['keyDecryptionNonce'] = key.keyDecryptionNonce;
    map['kekEncryptedKey'] = key.kekEncryptedKey;
    map['kekKeyDecryptionNonce'] = key.kekKeyDecryptionNonce;
    map['encryptedName'] = encryptedName;
    map['nameDecryptionNonce'] = nameDecryptionNonce;
    map['type'] = typeToString(type);
    if (attributes != null) {
      map['attributes'] = attributes!.toMap();
    }
    if (magicMetadata != null) {
      map['magicMetadata'] = magicMetadata!.toJson();
    }
    if (pubMagicMetadata != null) {
      map['pubMagicMetadata'] = pubMagicMetadata!.toJson();
    }
    return map;
  }
}
