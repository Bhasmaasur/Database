import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart' show ProgressCallback;
import 'package:vault_crypto_api/vault_crypto_api.dart';
import 'package:vault_pure_utils/vault_pure_utils.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:database/service_locator.dart';
import 'package:database/services/configuration.dart';
import 'package:database/services/documents/document.dart';
import 'package:database/services/files/download/models/task.dart';
import 'package:database/services/files/sync/models/file.dart';
import 'package:database/services/files/working_copies.dart';
import 'package:database/src/rust/api/stream_api.dart';
import 'package:database/vault/remote_store.dart';
import 'package:database/vault/vault.dart';
import 'package:logging/logging.dart';

final _logger = Logger("FileDownloader");

@visibleForTesting
String getTemporaryDecryptedFilePath(DatabaseFile file) {
  final String tempDir = Configuration.instance.getTempDirectory();
  return "$tempDir${file.uploadedFileID}.decrypted";
}

Future<DownloadResult> _downloadInChunks(
  DatabaseFile file,
  ProgressCallback? progressCallback,
) async {
  final id = file.uploadedFileID!;
  final progress = downloadManager
      .watchDownload(id)
      .listen(
        (task) => progressCallback?.call(task.bytesDownloaded, task.totalBytes),
      );
  try {
    return await downloadManager.download(id, file.displayName, file.fileSize!);
  } finally {
    await progress.cancel();
  }
}

Future<File?> openFile(
  DatabaseFile file,
  Uint8List fileKey, {
  ProgressCallback? progressCallback,
  bool useTemporaryDecryptedFile = false,
}) => downloadAndDecrypt(
  file,
  fileKey,
  progressCallback: progressCallback,
  shouldUseCache: !useTemporaryDecryptedFile,
);

/// The decrypted copy is for the caller to delete. With [shouldUseCache] it is shared by
/// everything that uses the document at the same time.
Future<File?> downloadAndDecrypt(
  DatabaseFile file,
  Uint8List fileKey, {
  ProgressCallback? progressCallback,
  bool shouldFakeProgress = false,
  bool shouldUseCache = false,
}) async {
  final String logPrefix = 'File-${file.uploadedFileID}:';
  _logger.info('$logPrefix starting download');

  final String tempDir = Configuration.instance.getTempDirectory();

  final String cachedDecryptedFilePath = getCachedDecryptedFilePath(file);
  final String tempEncryptedFilePath =
      "$tempDir${file.uploadedFileID}.encrypted";
  String encryptedFilePath = tempEncryptedFilePath;
  File encryptedFile = File(encryptedFilePath);

  final String decryptedFilePath = shouldUseCache
      ? cachedDecryptedFilePath
      : getTemporaryDecryptedFilePath(file);
  final File decryptedFile = File(decryptedFilePath);

  final startTime = DateTime.now().millisecondsSinceEpoch;

  try {
    if (shouldUseCache && await decryptedFile.exists()) {
      final decryptedSize = await decryptedFile.length();
      if (decryptedSize > 0) {
        progressCallback?.call(decryptedSize, decryptedSize);
        return decryptedFile;
      } else {
        await decryptedFile.delete();
      }
    }

    final inMemory = DocumentMemory.instance[file.uploadedFileID!];
    if (inMemory != null) {
      return await decryptedFile.writeAsBytes(inMemory, flush: true);
    }

    if (downloadManager.enableResumableDownload(file.fileSize)) {
      final DownloadResult result = await _downloadInChunks(
        file,
        progressCallback,
      );
      if (!result.success) {
        _logger.warning(
          '$logPrefix download failed ${result.task.error} ${result.task.status}',
        );
        return null;
      }
      encryptedFilePath = result.task.filePath!;
      encryptedFile = File(encryptedFilePath);
    } else {
      await Vault.instance.getFile(
        file.uploadedFileID!,
        encryptedFile,
        onProgress: progressCallback,
      );
      if (!encryptedFile.existsSync()) {
        _logger.warning('$logPrefix download failed');
        return null;
      }
    }

    final int sizeInBytes = file.fileSize ?? await encryptedFile.length();
    final double elapsedSeconds =
        (DateTime.now().millisecondsSinceEpoch - startTime) / 1000;
    final double speedInKBps = sizeInBytes / 1024.0 / elapsedSeconds;

    _logger.info(
      '$logPrefix download completed: ${formatBytes(sizeInBytes)}, avg speed: ${speedInKBps.toStringAsFixed(2)} KB/s',
    );

    final FakePeriodicProgress? fakeProgress = shouldFakeProgress
        ? FakePeriodicProgress(
            callback: (_) {
              progressCallback?.call(sizeInBytes, sizeInBytes);
            },
            duration: const Duration(milliseconds: 5000),
          )
        : null;
    try {
      fakeProgress?.start();
      if (await decryptedFile.exists()) {
        await decryptedFile.delete();
      }
      await decryptFile(
        source: encryptedFilePath,
        target: decryptedFilePath,
        key: fileKey,
        header: CryptoUtil.base642bin(file.fileDecryptionHeader!),
      );
      fakeProgress?.stop();
    } catch (e, s) {
      fakeProgress?.stop();
      _logger.severe("Critical: $logPrefix failed to decrypt", e, s);
      try {
        if (await decryptedFile.exists()) {
          await decryptedFile.delete();
        }
      } catch (_) {}
      return null;
    }

    return decryptedFile;
  } on StoreException {
    // The caller tells the user why.
    rethrow;
  } catch (e, s) {
    _logger.severe("$logPrefix failed to download or decrypt", e, s);
    return null;
  } finally {
    await deleteWorkingCopy(encryptedFile);
  }
}
