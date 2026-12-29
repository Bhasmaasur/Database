import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:collection/collection.dart';
import 'package:dio/dio.dart';
import 'package:vault_accounts/services/user_service.dart';
import 'package:vault_crypto_api/vault_crypto_api.dart';
import 'package:vault_events/event_bus.dart';
import 'package:vault_network/network.dart';
import 'package:flutter/foundation.dart';
import 'package:database/core/constants.dart';
import 'package:database/core/errors.dart';
import 'package:database/events/backup_updated_event.dart';
import 'package:database/services/collections/collections_service.dart';
import 'package:database/services/collections/models/collection.dart';
import 'package:database/services/configuration.dart';
import 'package:database/services/documents/document.dart';
import 'package:database/services/documents/preview_service.dart';
import 'package:database/services/files/phone_files.dart';
import "package:database/services/files/sync/metadata_updater_service.dart";
import 'package:database/services/files/sync/models/file.dart';
import 'package:database/services/files/sync/models/file_magic.dart';
import 'package:database/services/files/upload/models/backup_item.dart';
import 'package:database/services/files/upload/models/backup_item_status.dart';
import 'package:database/services/files/working_copies.dart';
import 'package:database/src/rust/api/stream_api.dart';
import "package:database/utils/crypto_helper.dart";
import 'package:database/vault/remote_store.dart';
import 'package:database/vault/vault.dart';
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import "package:uuid/uuid.dart";

class FileUploader {
  static const kMaximumConcurrentUploads = 2;
  static const kMaximumUploadAttempts = 4;
  static const kFileUploadTimeout = Duration(hours: 6);
  static const k20MBStorageBuffer = 20 * 1024 * 1024;
  static const _lastStaleFileCleanupTime = "lastStaleFileCleanupTime";

  final _logger = Logger("FileUploader");
  final _vaultDio = Network.instance.vaultDio;
  final LinkedHashMap<String, FileUploadItem> _queue =
      LinkedHashMap<String, FileUploadItem>();
  final LinkedHashMap<String, BackupItem> _allBackups =
      LinkedHashMap<String, BackupItem>();

  LinkedHashMap<String, BackupItem> get allBackups => _allBackups;

  int _uploadCounter = 0;
  late SharedPreferences _prefs;

  final bool _hasInitiatedForceUpload = false;

  FileUploader._privateConstructor();

  static FileUploader instance = FileUploader._privateConstructor();

  Future<void> init(SharedPreferences preferences, bool isBackground) async {
    _prefs = preferences;
    final currentTime = DateTime.now().microsecondsSinceEpoch;
    if (currentTime - (_prefs.getInt(_lastStaleFileCleanupTime) ?? 0) >
        tempDirCleanUpInterval) {
      await removeStaleFiles();
      await _prefs.setInt(_lastStaleFileCleanupTime, currentTime);
    }
  }

  Future<DatabaseFile> upload(
    File file,
    Collection collection, {
    String? fileName,
    Map<String, dynamic> metadata = const {},
  }) {
    final String path = file.path;
    final completer = Completer<DatabaseFile>();
    _queue[path] = FileUploadItem(
      file,
      collection,
      completer,
      fileName: fileName,
      metadata: metadata,
    );
    _allBackups[path] = BackupItem(
      status: BackupItemStatus.inQueue,
      file: file,
      collection: collection,
      completer: completer,
    );
    Bus.instance.fire(BackupUpdatedEvent(_allBackups));
    _pollQueue();
    return completer.future;
  }

  /// Puts [content] into a file that is already in the backup, instead of what was in it.
  /// [metadata] changes with it. The list of files has it after the next sync.
  Future<void> replace(
    DatabaseFile file,
    File content, {
    Map<String, dynamic> metadata = const {},
    bool wantsPreview = true,
  }) async {
    final key = await CollectionService.instance.getFileKey(file);
    final folder = Directory(Configuration.instance.getTempDirectory());
    final base = '${folder.path}$uploadTempFilePrefix${const Uuid().v4()}';
    final encrypted = File('${base}_file.encrypted');
    final encryptedCopy = File('${base}_thumb.encrypted');
    try {
      final preview = wantsPreview
          ? await PreviewService.instance.ofFile(content, file.displayName)
          : null;
      final seal = await _encrypt(content, encrypted, key);
      final objectKey = await _putFile(content.path, encrypted);
      final viewCopy = await _putViewCopy(
        preview?.viewCopy,
        encryptedCopy,
        key,
      );
      final update = await getPubMetadataRequest(file, {
        previewKey: preview == null ? '' : base64Encode(preview.small),
        viewCopyKey: viewCopy?.size,
        seekKey: seal.macs.isEmpty ? null : base64Encode(seal.macs),
        editTimeKey: DateTime.now().millisecondsSinceEpoch,
        ...metadata,
      }, key);
      final header = CryptoUtil.bin2base64(seal.header);
      await _vaultDio.put(
        '/files/content',
        data: {
          'id': file.uploadedFileID,
          'file': {
            'objectKey': objectKey,
            'decryptionHeader': header,
            'size': await encrypted.length(),
          },
          if (viewCopy != null)
            'thumbnail': {
              'objectKey': viewCopy.objectKey,
              'decryptionHeader': viewCopy.header,
              'size': viewCopy.size,
            },
          'pubMagicMetadata': update.toJson(),
        },
      );
      file.fileDecryptionHeader = header;
      if (viewCopy != null) file.thumbnailDecryptionHeader = viewCopy.header;
      file.pubMmdVersion++;
      DocumentMemory.instance.forget(file.uploadedFileID!);
      await deleteWorkingCopy(File(getCachedDecryptedFilePath(file)));
    } finally {
      for (final copy in [encrypted, encryptedCopy]) {
        if (await copy.exists()) await copy.delete();
      }
    }
  }

  Future<DatabaseFile> uploadInfoFile(
    DatabaseFile infoFile,
    Collection collection,
  ) async {
    try {
      _logger.info('Starting upload of info file');

      final fileKey = CryptoUtil.generateKey();

      final Map<String, dynamic> metadata = infoFile.metadata;
      final encryptedMetadataResult = await CryptoUtil.encryptData(
        utf8.encode(jsonEncode(metadata)),
        fileKey,
      );

      final encryptedMetadata = CryptoUtil.bin2base64(
        encryptedMetadataResult.encryptedData!,
      );
      final metadataDecryptionHeader = CryptoUtil.bin2base64(
        encryptedMetadataResult.header!,
      );

      final encryptedFileKeyData = CryptoUtil.encryptSync(
        fileKey,
        CryptoHelper.instance.getCollectionKey(collection),
      );
      final encryptedKey = CryptoUtil.bin2base64(
        encryptedFileKeyData.encryptedData!,
      );
      final keyDecryptionNonce = CryptoUtil.bin2base64(
        encryptedFileKeyData.nonce!,
      );

      final pubMetadataRequest = await getPubMetadataRequest(infoFile, {
        'info': infoFile.pubMagicMetadata.info,
      }, fileKey);

      final uploadedFile = await _uploadInfoFileMetadata(
        infoFile,
        collection.id,
        encryptedKey,
        keyDecryptionNonce,
        encryptedMetadata,
        metadataDecryptionHeader,
        pubMetadataRequest,
      );

      _logger.info(
        'Successfully uploaded info file (ID: ${uploadedFile.uploadedFileID})',
      );
      return uploadedFile;
    } catch (e, s) {
      _logger.severe('Failed to upload info file', e, s);
      rethrow;
    }
  }

  void clearQueue(final Error reason) {
    final List<String> uploadsToBeRemoved = [];
    _queue.entries
        .where((entry) => entry.value.status == UploadStatus.notStarted)
        .forEach((pendingUpload) {
          uploadsToBeRemoved.add(pendingUpload.key);
        });
    for (final id in uploadsToBeRemoved) {
      _queue.remove(id)?.completer.completeError(reason);
      _allBackups[id] = _allBackups[id]!.copyWith(
        status: BackupItemStatus.retry,
        error: reason,
      );
      Bus.instance.fire(BackupUpdatedEvent(_allBackups));
    }
  }

  void _pollQueue() {
    if (_queue.isEmpty) {
      return;
    }
    if (_uploadCounter < kMaximumConcurrentUploads) {
      final pendingEntry = _queue.entries
          .firstWhereOrNull(
            (entry) => entry.value.status == UploadStatus.notStarted,
          )
          ?.value;
      if (pendingEntry != null) {
        pendingEntry.status = UploadStatus.inProgress;
        _allBackups[pendingEntry.file.path] =
            _allBackups[pendingEntry.file.path]!.copyWith(
              status: BackupItemStatus.uploading,
            );
        Bus.instance.fire(BackupUpdatedEvent(_allBackups));
        _encryptAndUploadFileToCollection(
          pendingEntry.file,
          pendingEntry.collection,
          fileName: pendingEntry.fileName,
          metadata: pendingEntry.metadata,
        );
      }
    }
  }

  Future<DatabaseFile?> _encryptAndUploadFileToCollection(
    File file,
    Collection collection, {
    bool forcedUpload = false,
    String? fileName,
    Map<String, dynamic> metadata = const {},
  }) async {
    _uploadCounter++;
    final path = file.path;
    try {
      final uploadedFile =
          await _tryToUpload(
            file,
            collection,
            forcedUpload,
            fileName: fileName,
            metadata: metadata,
          ).timeout(
            kFileUploadTimeout,
            onTimeout: () {
              const message = "Upload timed out for file";
              _logger.warning(message);
              throw TimeoutException(message);
            },
          );
      _queue.remove(path)!.completer.complete(uploadedFile);
      _allBackups[path] = _allBackups[path]!.copyWith(
        status: BackupItemStatus.uploaded,
      );
      Bus.instance.fire(BackupUpdatedEvent(_allBackups));
      return uploadedFile;
    } catch (e) {
      _queue.remove(path)!.completer.completeError(e);
      _allBackups[path] = _allBackups[path]!.copyWith(
        status: BackupItemStatus.retry,
        error: e,
      );
      Bus.instance.fire(BackupUpdatedEvent(_allBackups));
      return null;
    } finally {
      _uploadCounter--;
      _pollQueue();
    }
  }

  Future<void> removeStaleFiles() async {
    if (_hasInitiatedForceUpload) {
      _logger.info("Force upload was initiated, skipping stale file cleanup");
      return;
    }
    try {
      final String dir = Configuration.instance.getTempDirectory();
      final files = await Directory(dir).list().toList();
      final filesToDelete = files.where((file) {
        return file.path.contains(uploadTempFilePrefix) &&
            file.path.contains(".encrypted");
      });
      if (filesToDelete.isNotEmpty) {
        _logger.info('Deleting ${filesToDelete.length} stale upload files ');
        for (final file in filesToDelete) {
          await file.delete();
        }
      }
    } catch (e, s) {
      _logger.severe("Failed to remove stale files", e, s);
    }
  }

  Future<DatabaseFile> _tryToUpload(
    File file,
    Collection collection,
    bool forcedUpload, {
    String? fileName,
    Map<String, dynamic> metadata = const {},
  }) async {
    if (_allBackups[file.path] != null &&
        _allBackups[file.path]!.status != BackupItemStatus.uploading) {
      _allBackups[file.path] = _allBackups[file.path]!.copyWith(
        status: BackupItemStatus.uploading,
      );
      Bus.instance.fire(BackupUpdatedEvent(_allBackups));
    }

    final tempDirectory = Configuration.instance.getTempDirectory();
    final String uniqueID =
        '${const Uuid().v4().toString()}_${file.path.split('/').last}';

    final encryptedFilePath =
        '$tempDirectory$uploadTempFilePrefix${uniqueID}_file.encrypted';
    final encryptedThumbnailPath =
        '$tempDirectory$uploadTempFilePrefix${uniqueID}_thumb.encrypted';
    late final int encFileSize;

    var uploadCompleted = false;
    var uploadHardFailure = false;
    try {
      _logger.info('starting ${forcedUpload ? 'forced' : ''} upload');

      final key = CryptoUtil.generateKey();
      final encryptedFileExists = File(encryptedFilePath).existsSync();

      if (encryptedFileExists) {
        await File(encryptedFilePath).delete();
      }

      await PhoneFiles.instance.prepare(file);
      final sourceFileSize = await file.length();
      if (sourceFileSize == 0) {
        throw Exception('Source file is empty (0 bytes)');
      }
      _logger.info('Source file size: $sourceFileSize bytes');

      await _checkIfWithinStorageLimit(file);
      final encryptedFile = File(encryptedFilePath);

      // Pages can be called anything, also like a picture.
      final isPage = (metadata[pageKey] as Map?)?['kind'] == 'page';
      final preview = isPage
          ? null
          : await PreviewService.instance.ofFile(
              file,
              fileName ?? p.basename(file.path),
            );
      final seal = await _encrypt(file, encryptedFile, key);
      encFileSize = await encryptedFile.length();
      if (encFileSize == 0) {
        throw Exception('Encrypted file size is 0');
      }

      _logger.info('Uploading file: encFileSize=$encFileSize');

      final fileObjectKey = await _putFile(file.path, encryptedFile);
      final viewCopy = await _putViewCopy(
        preview?.viewCopy,
        File(encryptedThumbnailPath),
        key,
      );

      final databaseFile = DatabaseFile.fromFile(file, fileName: fileName);

      final encryptedMetadataResult = await CryptoUtil.encryptData(
        utf8.encode(jsonEncode(databaseFile.metadata)),
        key,
      );
      final fileDecryptionHeader = CryptoUtil.bin2base64(seal.header);
      final encryptedMetadata = CryptoUtil.bin2base64(
        encryptedMetadataResult.encryptedData!,
      );
      final metadataDecryptionHeader = CryptoUtil.bin2base64(
        encryptedMetadataResult.header!,
      );
      final encryptedFileKeyData = CryptoUtil.encryptSync(
        key,
        CryptoHelper.instance.getCollectionKey(collection),
      );
      final encryptedKey = CryptoUtil.bin2base64(
        encryptedFileKeyData.encryptedData!,
      );
      final keyDecryptionNonce = CryptoUtil.bin2base64(
        encryptedFileKeyData.nonce!,
      );
      final pubMetadata = <String, dynamic>{
        noThumbKey: true,
        // An empty one says that there cannot be any.
        previewKey: preview == null ? '' : base64Encode(preview.small),
        if (viewCopy != null) viewCopyKey: viewCopy.size,
        if (seal.macs.isNotEmpty) seekKey: base64Encode(seal.macs),
        ...metadata,
      };
      final pubMetadataRequest = await getPubMetadataRequest(
        databaseFile,
        pubMetadata,
        key,
      );
      final remoteFile = await _uploadFile(
        databaseFile,
        collection.id,
        encryptedKey,
        keyDecryptionNonce,
        fileObjectKey,
        fileDecryptionHeader,
        encFileSize,
        viewCopy?.objectKey ?? '',
        viewCopy?.header ?? '',
        viewCopy?.size ?? 0,
        encryptedMetadata,
        metadataDecryptionHeader,
        pubMetadata: pubMetadataRequest,
      );
      _logger.info("File upload complete for ID: ${remoteFile.uploadedFileID}");
      uploadCompleted = true;
      return remoteFile;
    } catch (e, s) {
      if (!(e is NoActiveSubscriptionError ||
          e is StorageLimitExceededError ||
          e is WiFiUnavailableError ||
          e is SilentlyCancelUploadsError ||
          e is InvalidFileError ||
          e is FileTooLargeForPlanError ||
          e is FileLimitReachedError)) {
        _logger.severe("File upload failed", e, s);
      }
      if (e is InvalidFileError) {
        _logger.severe("File upload ignored", e);
      }
      if ((e is StorageLimitExceededError ||
          e is FileTooLargeForPlanError ||
          e is NoActiveSubscriptionError ||
          e is FileLimitReachedError)) {
        uploadHardFailure = true;
      }
      rethrow;
    } finally {
      await _onUploadDone(
        file,
        uploadCompleted,
        uploadHardFailure,
        encryptedFilePath,
        encryptedThumbnailPath,
      );
    }
  }

  static Future<FileSeal> _encrypt(
    File source,
    File target,
    Uint8List key,
  ) async {
    try {
      return await encryptFile(
        source: source.path,
        target: target.path,
        key: key,
      );
    } on FileCryptError_NoSpace {
      throw const PhoneFilesException.noSpace();
    }
  }

  /// Uploads the lighter version of a photo. It only saves time later, so nothing depends on it.
  Future<({String objectKey, String header, int size})?> _putViewCopy(
    Uint8List? copy,
    File encrypted,
    Uint8List key,
  ) async {
    if (copy == null) return null;
    try {
      final sealed = await CryptoUtil.encryptData(copy, key);
      await encrypted.writeAsBytes(sealed.encryptedData!);
      return (
        objectKey: await Vault.instance.putFile(encrypted),
        header: CryptoUtil.bin2base64(sealed.header!),
        size: sealed.encryptedData!.length,
      );
    } catch (e, s) {
      _logger.warning('No lighter version of a photo', e, s);
      return null;
    }
  }

  Future<MetadataRequest> getPubMetadataRequest(
    DatabaseFile file,
    Map<String, dynamic> newData,
    Uint8List fileKey,
  ) async {
    final Map<String, dynamic> jsonToUpdate = jsonDecode(
      file.pubMmdEncodedJson ?? '{}',
    );
    newData.forEach((key, value) {
      jsonToUpdate[key] = value;
    });

    file.pubMmdEncodedJson = jsonEncode(jsonToUpdate);
    file.pubMagicMetadata = PubMagicMetadata.fromJson(jsonToUpdate);
    final encryptedMMd = await CryptoUtil.encryptData(
      utf8.encode(jsonEncode(jsonToUpdate)),
      fileKey,
    );
    return MetadataRequest(
      version: file.pubMmdVersion == 0 ? 1 : file.pubMmdVersion,
      count: jsonToUpdate.length,
      data: CryptoUtil.bin2base64(encryptedMMd.encryptedData!),
      header: CryptoUtil.bin2base64(encryptedMMd.header!),
    );
  }

  Future<void> _onUploadDone(
    File sourceFile,
    bool uploadCompleted,
    bool uploadHardFailure,
    String encryptedFilePath,
    String encryptedThumbnailPath,
  ) async {
    if (File(encryptedFilePath).existsSync()) {
      await File(encryptedFilePath).delete();
    }
    if (File(encryptedThumbnailPath).existsSync()) {
      await File(encryptedThumbnailPath).delete();
    }
    await PhoneFiles.instance.discard(sourceFile);
  }

  // Keep the client buffer 30 MB below the server buffer for thumbnail and
  // encryption overhead. Cached user details make this check best-effort.
  Future<void> _checkIfWithinStorageLimit(File fileToBeUploaded) async {
    try {
      final userDetails = UserService.instance.getCachedUserDetails();
      if (userDetails == null) {
        return;
      }
      final num freeStorage = userDetails.getFreeStorage() + k20MBStorageBuffer;
      final num fileSize = await fileToBeUploaded.length();
      if (fileSize > freeStorage) {
        _logger.warning(
          'Storage limit exceeded fileSize $fileSize and freeStorage $freeStorage',
        );
        throw StorageLimitExceededError();
      }
    } catch (e) {
      if (e is StorageLimitExceededError || e is InvalidFileError) {
        rethrow;
      } else {
        _logger.severe('Error checking storage limit', e);
      }
    }
  }

  Future<DatabaseFile> _uploadFile(
    DatabaseFile file,
    int collectionID,
    String encryptedKey,
    String keyDecryptionNonce,
    String fileObjectKey,
    String fileDecryptionHeader,
    int fileSize,
    String thumbnailObjectKey,
    String thumbnailDecryptionHeader,
    int thumbnailSize,
    String encryptedMetadata,
    String metadataDecryptionHeader, {
    MetadataRequest? pubMetadata,
    int attempt = 1,
  }) async {
    final request = {
      "collectionID": collectionID,
      "encryptedKey": encryptedKey,
      "keyDecryptionNonce": keyDecryptionNonce,
      "file": {
        "objectKey": fileObjectKey,
        "decryptionHeader": fileDecryptionHeader,
        "size": fileSize,
      },
      "thumbnail": {
        "objectKey": thumbnailObjectKey,
        "decryptionHeader": thumbnailDecryptionHeader,
        "size": thumbnailSize,
      },
      "metadata": {
        "encryptedData": encryptedMetadata,
        "decryptionHeader": metadataDecryptionHeader,
      },
    };
    if (pubMetadata != null) {
      request["pubMagicMetadata"] = pubMetadata;
    }
    try {
      final response = await _vaultDio.post("/files", data: request);
      final data = response.data;
      file.uploadedFileID = data["id"];
      file.collectionID = collectionID;
      file.updationTime = data["updationTime"];
      file.ownerID = data["ownerID"];
      file.encryptedKey = encryptedKey;
      file.keyDecryptionNonce = keyDecryptionNonce;
      file.thumbnailDecryptionHeader = thumbnailDecryptionHeader;
      file.fileDecryptionHeader = fileDecryptionHeader;
      file.metadataDecryptionHeader = metadataDecryptionHeader;
      return file;
    } on DioException catch (e) {
      final int statusCode = e.response?.statusCode ?? -1;
      if (_isFileLimitReachedResponse(e.response)) {
        throw FileLimitReachedError();
      } else if (statusCode == 402) {
        final error = NoActiveSubscriptionError();
        clearQueue(error);
        throw error;
      } else if (statusCode == 413) {
        throw FileTooLargeForPlanError();
      } else if (statusCode == 426) {
        _onStorageLimitExceeded();
      } else if (attempt < kMaximumUploadAttempts && statusCode == -1) {
        _logger.info("Upload failed, will retry in 3 seconds");
        await Future.delayed(const Duration(seconds: 3));
        return _uploadFile(
          file,
          collectionID,
          encryptedKey,
          keyDecryptionNonce,
          fileObjectKey,
          fileDecryptionHeader,
          fileSize,
          thumbnailObjectKey,
          thumbnailDecryptionHeader,
          thumbnailSize,
          encryptedMetadata,
          metadataDecryptionHeader,
          attempt: attempt + 1,
          pubMetadata: pubMetadata,
        );
      } else {
        _logger.severe("Failed to upload file", e);
      }
      rethrow;
    }
  }

  bool _isFileLimitReachedResponse(Response? response) {
    if (response?.statusCode != 403) {
      return false;
    }
    final dynamic data = response?.data;
    if (data is! Map) {
      return false;
    }
    final code = data['code'];
    return code is String && code == 'FILE_LIMIT_REACHED';
  }

  void _onStorageLimitExceeded() {
    clearQueue(StorageLimitExceededError());
    throw StorageLimitExceededError();
  }

  Future<String> _putFile(String path, File encryptedFile) async {
    var attempt = 1;
    while (true) {
      try {
        return await Vault.instance.putFile(
          encryptedFile,
          onProgress: (done, total) {
            final backup = _allBackups[path];
            if (backup == null || total == 0) return;
            _allBackups[path] = backup.copyWith(progress: done / total);
            Bus.instance.fire(BackupUpdatedEvent(_allBackups));
          },
        );
      } on StoreFull {
        final error = StorageLimitExceededError();
        clearQueue(error);
        throw error;
      } on StoreUnreachable catch (e) {
        if (attempt >= kMaximumUploadAttempts) rethrow;
        _logger.info("Upload failed, retrying", e);
        await Future<void>.delayed(Duration(seconds: 3 * attempt));
        attempt++;
      }
    }
  }

  Future<DatabaseFile> _uploadInfoFileMetadata(
    DatabaseFile file,
    int collectionID,
    String encryptedKey,
    String keyDecryptionNonce,
    String encryptedMetadata,
    String metadataDecryptionHeader,
    MetadataRequest pubMetadata,
  ) async {
    final request = {
      "collectionID": collectionID,
      "encryptedKey": encryptedKey,
      "keyDecryptionNonce": keyDecryptionNonce,
      "metadata": {
        "encryptedData": encryptedMetadata,
        "decryptionHeader": metadataDecryptionHeader,
      },
      "pubMagicMetadata": pubMetadata,
    };
    try {
      final response = await _vaultDio.post("/files/meta", data: request);
      final data = response.data;
      file.uploadedFileID = data["id"];
      file.collectionID = collectionID;
      file.updationTime = data["updationTime"];
      file.ownerID = data["ownerID"];
      file.encryptedKey = encryptedKey;
      file.keyDecryptionNonce = keyDecryptionNonce;
      file.metadataDecryptionHeader = metadataDecryptionHeader;
      return file;
    } on DioException catch (e, s) {
      if (_isFileLimitReachedResponse(e.response)) {
        throw FileLimitReachedError();
      }
      final statusCode = e.response?.statusCode;
      if (statusCode == 402) {
        throw NoActiveSubscriptionError();
      } else if (statusCode == 426) {
        throw StorageLimitExceededError();
      }
      _logger.severe("Info file upload failed", e, s);
      rethrow;
    } catch (e, s) {
      _logger.severe("Info file upload failed", e, s);
      rethrow;
    }
  }
}

class FileUploadItem {
  final File file;
  final String? fileName;
  final Collection collection;
  final Completer<DatabaseFile> completer;

  /// What else to say about the file, for this app only.
  final Map<String, dynamic> metadata;
  UploadStatus status;

  FileUploadItem(
    this.file,
    this.collection,
    this.completer, {
    this.fileName,
    this.metadata = const {},
    this.status = UploadStatus.notStarted,
  });
}

enum UploadStatus { notStarted, inProgress }
