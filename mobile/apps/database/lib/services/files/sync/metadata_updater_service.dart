import 'dart:convert';
import 'dart:typed_data';

import 'package:database/services/collections/collections_service.dart';
import 'package:database/services/collections/models/collection.dart';
import 'package:database/services/configuration.dart';
import 'package:database/services/db/vault_db.dart';
import 'package:database/services/files/sync/models/common_keys.dart';
import 'package:database/services/files/sync/models/file.dart';
import 'package:database/services/files/sync/models/file_magic.dart';
import 'package:database/utils/crypto_helper.dart';
import 'package:database/utils/folder_tree.dart';
import 'package:logging/logging.dart';
import 'package:vault_crypto_api/vault_crypto_api.dart';
import 'package:vault_network/network.dart';

class MetadataUpdaterService {
  MetadataUpdaterService._privateConstructor();

  static final MetadataUpdaterService instance =
      MetadataUpdaterService._privateConstructor();

  Future<void> init() async {}

  final _logger = Logger("MetadataUpdaterService");
  final _vaultDio = Network.instance.vaultDio;

  /// Change only the encrypted private metadata. Never move, copy or trash
  /// the document, even when it belongs to several collections.
  Future<void> setArchived(
    List<DatabaseFile> files, {
    required bool archived,
  }) async {
    final owner = Configuration.instance.getUserID();
    if (owner == null ||
        files.any((f) => f.ownerID != owner || !f.canArchive)) {
      throw StateError('Only your uploaded files can be archived.');
    }
    final ids = files.map((f) => f.uploadedFileID!).toSet();
    final updates = <Map<String, dynamic>>[];
    for (final id in ids) {
      final current = await VaultDB.instance.getFile(id);
      if (current == null || current.ownerID != owner || !current.canArchive) {
        throw StateError(
          'The selection changed. Please select the files again.',
        );
      }
      if (current.isArchived == archived) continue;
      final key = await CollectionService.instance.getFileKey(current);
      updates.add(await archiveUpdate(current, key, archived: archived));
    }
    if (updates.isNotEmpty) {
      await _vaultDio.put(
        '/files/magic-metadata',
        data: {'metadataList': updates},
      );
    }
    await CollectionService.instance.sync();
    // Collection sync can defer individual failures. Confirm the local view
    // before dismissing the selection as successful.
    for (final id in ids) {
      if ((await VaultDB.instance.getFile(id))?.isArchived != archived) {
        throw StateError('Archive could not be refreshed. Please try again.');
      }
    }
  }

  static Future<Map<String, dynamic>> archiveUpdate(
    DatabaseFile file,
    Uint8List key, {
    required bool archived,
  }) async {
    if (!file.canArchive) throw StateError('This file cannot be archived.');
    return _sealVisibility(
      file.uploadedFileID!,
      file.mMdEncodedJson,
      file.mMdVersion,
      key,
      archived,
    );
  }

  Future<void> setFoldersArchived(
    List<Collection> folders, {
    required bool archived,
  }) async {
    final owner = Configuration.instance.getUserID();
    final tree = FolderTree(await CollectionService.instance.getCollections());
    final updates = <Map<String, dynamic>>[];
    for (final id in folders.map((f) => f.id).toSet()) {
      final folder = tree[id];
      if (folder == null ||
          owner == null ||
          !folder.isOwner(owner) ||
          !folder.type.canNest ||
          folder.magicMetadata.visibility == hiddenVisibility) {
        throw StateError('Only your own folders can be archived.');
      }
      if (folder.isArchived() == archived) continue;
      updates.add(
        await _sealVisibility(
          id,
          folder.mMdEncodedJson,
          folder.mMdVersion,
          CryptoHelper.instance.getCollectionKey(folder),
          archived,
        ),
      );
    }
    if (updates.isNotEmpty) {
      await _vaultDio.put(
        '/collections/magic-metadata',
        data: {'metadataList': updates},
      );
    }
    await CollectionService.instance.sync();
    final saved = FolderTree(await CollectionService.instance.getCollections());
    if (folders.any((folder) => saved[folder.id]?.isArchived() != archived)) {
      throw StateError('Archive could not be refreshed. Please try again.');
    }
  }

  static Future<Map<String, dynamic>> _sealVisibility(
    int id,
    String? encoded,
    int version,
    Uint8List key,
    bool archived,
  ) async {
    final data = jsonDecode(encoded ?? '{}') as Map<String, dynamic>;
    data[magicKeyVisibility] = archived ? archiveVisibility : visibleVisibility;
    final sealed = await CryptoUtil.encryptData(
      utf8.encode(jsonEncode(data)),
      key,
    );
    return UpdateMagicMetadataRequest(
      id: id,
      magicMetadata: MetadataRequest(
        version: version,
        count: data.length,
        data: CryptoUtil.bin2base64(sealed.encryptedData!),
        header: CryptoUtil.bin2base64(sealed.header!),
      ),
    ).toJson();
  }

  Future<bool> editFileCaption(DatabaseFile file, String caption) async {
    try {
      await _updatePublicMetadata([file], captionKey, caption);
      await CollectionService.instance.sync();
      return true;
    } catch (e) {
      return false;
    }
  }

  Future<bool> editFileName(DatabaseFile file, String name) async {
    try {
      final Map<String, dynamic> updates = {editNameKey: name};
      await _updatePublicMetadataBulk([file], updates);
      await CollectionService.instance.sync();
      return true;
    } catch (e) {
      return false;
    }
  }

  Future<bool> updateFileMetadata(
    DatabaseFile file,
    Map<String, dynamic> metadata,
  ) async {
    try {
      await _updatePublicMetadataBulk([file], metadata);
      await CollectionService.instance.sync();
      return true;
    } catch (e) {
      return false;
    }
  }

  /// Adds a preview to a file that was saved without one. Null forgets it.
  Future<void> savePreview(DatabaseFile file, String? preview) =>
      _updateQuietly(file, {previewKey: preview});

  /// What is done with [file] right after this does not count as a change of it, like moving it.
  Future<void> keepTime(DatabaseFile file) => _updateQuietly(file, const {});

  /// The file keeps the time of its last change.
  Future<void> _updateQuietly(
    DatabaseFile file,
    Map<String, dynamic> metadata,
  ) async {
    // The list may be a moment old, and must not undo what was changed since.
    final current = await VaultDB.instance.getFile(file.uploadedFileID!);
    final latest = current ?? file;
    final until = DateTime.now().add(const Duration(minutes: 1));
    await _updatePublicMetadataBulk(
      [latest],
      {
        ...metadata,
        if (latest.changedTime case final changed?)
          beforePreviewKey: [changed, until.microsecondsSinceEpoch],
      },
    );
  }

  Future<void> _updatePublicMetadata(
    List<DatabaseFile> files,
    String key,
    dynamic value,
  ) async {
    if (files.isEmpty) {
      return;
    }
    try {
      final Map<String, dynamic> update = {key: value};
      await _updatePublicMagicMetadata(files, update);
    } catch (e, s) {
      _logger.severe(
        "Failed to update public metadata for files: $files",
        e,
        s,
      );
      rethrow;
    }
  }

  Future<void> _updatePublicMetadataBulk(
    List<DatabaseFile> files,
    Map<String, dynamic> updates,
  ) async {
    if (files.isEmpty) {
      return;
    }
    try {
      await _updatePublicMagicMetadata(files, updates);
    } catch (e, s) {
      _logger.severe(
        "Failed to update public metadata for files: $files",
        e,
        s,
      );
      rethrow;
    }
  }

  Future<void> _updatePublicMagicMetadata(
    List<DatabaseFile> files,
    Map<String, dynamic>? newMetadataUpdate, {
    Map<int, Map<String, dynamic>>? metadataUpdateMap,
  }) async {
    final params = <String, dynamic>{};
    params['metadataList'] = [];
    final int ownerID = Configuration.instance.getUserID()!;
    try {
      for (final file in files) {
        if (file.uploadedFileID == null) {
          throw AssertionError(
            "operation is only supported on backed up files",
          );
        } else if (file.ownerID != ownerID) {
          throw AssertionError("cannot modify memories not owned by you");
        }
        final newUpdates = metadataUpdateMap != null
            ? metadataUpdateMap[file.uploadedFileID]
            : newMetadataUpdate;
        assert(
          newUpdates != null && newUpdates.isNotEmpty,
          "can not apply empty updates",
        );
        final Map<String, dynamic> jsonToUpdate = jsonDecode(
          file.pubMmdEncodedJson ?? '{}',
        );
        newUpdates!.forEach((key, value) {
          jsonToUpdate[key] = value;
        });

        file.pubMmdEncodedJson = jsonEncode(jsonToUpdate);
        file.pubMagicMetadata = PubMagicMetadata.fromJson(jsonToUpdate);

        final fileKey = await CollectionService.instance.getFileKey(file);

        final encryptedMMd = await CryptoUtil.encryptData(
          utf8.encode(jsonEncode(jsonToUpdate)),
          fileKey,
        );

        params['metadataList'].add(
          UpdateMagicMetadataRequest(
            id: file.uploadedFileID!,
            magicMetadata: MetadataRequest(
              version: file.pubMmdVersion,
              count: jsonToUpdate.length,
              data: CryptoUtil.bin2base64(encryptedMMd.encryptedData!),
              header: CryptoUtil.bin2base64(encryptedMMd.header!),
            ),
          ),
        );
        file.pubMmdVersion = file.pubMmdVersion + 1;
      }

      await _vaultDio.put("/files/public-magic-metadata", data: params);
    } catch (e, s) {
      _logger.severe("Failed to update public metadata: $e", e, s);
      rethrow;
    }
  }
}

class UpdateMagicMetadataRequest {
  final int id;
  final MetadataRequest? magicMetadata;

  UpdateMagicMetadataRequest({required this.id, required this.magicMetadata});

  factory UpdateMagicMetadataRequest.fromJson(dynamic json) {
    return UpdateMagicMetadataRequest(
      id: json['id'],
      magicMetadata: json['magicMetadata'] != null
          ? MetadataRequest.fromJson(json['magicMetadata'])
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{};
    map['id'] = id;
    if (magicMetadata != null) {
      map['magicMetadata'] = magicMetadata!.toJson();
    }
    return map;
  }
}

class MetadataRequest {
  int? version;
  int? count;
  String? data;
  String? header;

  MetadataRequest({
    required this.version,
    required this.count,
    required this.data,
    required this.header,
  });

  MetadataRequest.fromJson(dynamic json) {
    version = json['version'];
    count = json['count'];
    data = json['data'];
    header = json['header'];
  }

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{};
    map['version'] = version;
    map['count'] = count;
    map['data'] = data;
    map['header'] = header;
    return map;
  }
}
