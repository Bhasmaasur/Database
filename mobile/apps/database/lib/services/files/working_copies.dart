import 'dart:async';
import 'dart:io';

import 'package:database/services/configuration.dart';
import 'package:database/services/files/sync/models/file.dart';
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

/// Copies of documents that the app needs for a moment: to upload, show, open elsewhere or share
/// them. Documents themselves are kept in the backup, not here.
final _logger = Logger('WorkingCopies');

const _decryptedCacheSuffix = '.decrypted';

/// How long another app may take to read a document that was opened in it or shared with it. There
/// is no way to know when it is done.
const handedOverTime = Duration(minutes: 15);

Timer? _handedOverTimer;
bool _pendingHandoff = false;

String _safeExtension(String fileName) {
  final ext = p.extension(p.basename(fileName));
  if (ext.isEmpty) return '';
  final sanitized = ext.replaceAll(RegExp(r'[\\/:*?"<>|]'), '');
  return sanitized == '.' ? '' : sanitized;
}

String getPreferredFileExtension(
  DatabaseFile? file, {
  String? fallbackPath,
  String? fallbackName,
}) {
  final titleExtension = _safeExtension(file?.title ?? '');
  if (titleExtension.isNotEmpty) {
    return titleExtension;
  }

  final nameExtension = _safeExtension(fallbackName ?? file?.displayName ?? '');
  if (nameExtension.isNotEmpty) {
    return nameExtension;
  }

  final path = fallbackPath ?? '';
  final uploadedFileID = file?.uploadedFileID;
  final isInternalDecryptedCache =
      uploadedFileID != null &&
      p.basename(path) == '$uploadedFileID$_decryptedCacheSuffix';
  if (isInternalDecryptedCache) {
    return '';
  }

  final pathExtension = _safeExtension(path);
  if (pathExtension.isNotEmpty) {
    return pathExtension;
  }

  return '';
}

/// Where a document is while the app shows it.
String getCachedDecryptedFilePath(DatabaseFile file) {
  final String cacheDir = Configuration.instance.getCacheDirectory();
  final String extension = getPreferredFileExtension(file);
  return "$cacheDir${file.uploadedFileID}$_decryptedCacheSuffix$extension";
}

/// Where documents are that were opened in another app.
String getOpenHandoffDirectoryPath() =>
    p.join(Configuration.instance.getCacheDirectory(), 'open_handoff');

/// Where documents are that are being shared with another app.
String getShareDirectoryPath() =>
    p.join(Configuration.instance.getTempDirectory(), 'shared');

/// Where a file from elsewhere on the phone is while it is uploaded.
String newUploadPath(String name) => p.join(
  Configuration.instance.getTempDirectory(),
  'picked',
  const Uuid().v4(),
  name,
);

/// Where a piece of an encrypted file is for the moment between arriving and being decrypted.
String newStreamPath() => p.join(
  Configuration.instance.getTempDirectory(),
  'stream',
  const Uuid().v4(),
);

/// The folders for temporary files. On Android they are the same.
Future<Set<String>> _ownFolders() async => {
  p.normalize((await getApplicationCacheDirectory()).path),
  p.normalize((await getTemporaryDirectory()).path),
};

/// Deletes a file if it is one of the app's own copies. Files of the user are never touched.
Future<void> deleteWorkingCopy(File file) async {
  final own = await _ownFolders();
  if (!own.any((folder) => p.isWithin(folder, file.path))) return;
  if (!await _delete(file)) return;
  // A job can own several files (report, preview, final PDF or split pages).
  // Only the OS may remove the parent, and only if it is still empty.
  final parent = file.parent;
  if (p.basename(parent.parent.path) != 'picked') return;
  try {
    await parent.delete();
  } on FileSystemException {
    // Other outputs are still in use, or another cleanup already removed it.
  }
}

/// Deletes documents that were opened in or shared with another app some time ago.
Future<void> deleteHandedOverCopies({
  Duration olderThan = handedOverTime,
}) async {
  for (final path in [
    getOpenHandoffDirectoryPath(),
    getShareDirectoryPath(),
    // The share plugin makes a copy of its own.
    for (final folder in await _ownFolders()) p.join(folder, 'share_plus'),
  ]) {
    await _deleteFilesIn(Directory(path), olderThan);
  }
}

/// Deletes copies that were just given to another app, once it had time to read them.
void deleteHandedOverCopiesLater() {
  if (_handedOverTimer != null) {
    _pendingHandoff = true;
    return;
  }
  _handedOverTimer = Timer(handedOverTime + const Duration(seconds: 5), () {
    _handedOverTimer = null;
    unawaited(deleteHandedOverCopies());
    if (_pendingHandoff) {
      _pendingHandoff = false;
      deleteHandedOverCopiesLater();
    }
  });
}

/// Only regenerated viewer copies. Do not touch ongoing imports, exports or edits.
Future<void> clearViewerCopies({bool afterRestart = false}) async {
  final config = Configuration.instance;
  final folders = [
    config.getCacheDirectory(),
    if (afterRestart) config.getTempDirectory(),
  ];
  final copy = RegExp(r'^-?[0-9]+[.]decrypted(?:[.].*)?$');
  for (final path in folders) {
    try {
      await for (final file in Directory(path).list(followLinks: false)) {
        if (file is! File) continue;
        final name = p.basename(file.path);
        if (afterRestart && name == 'database-recovery-key.txt') {
          await _delete(file);
          continue;
        }
        if (!copy.hasMatch(name)) continue;
        if (!afterRestart && file.path.endsWith('.part')) continue;
        await _delete(file);
      }
    } on FileSystemException {
      _logger.warning('Could not clean viewer cache');
    }
  }
}

/// Deletes whatever is left from earlier. Only for when nothing is being uploaded or shown.
///
/// This also frees the space that versions before 1.0.3 used: they kept a copy of every uploaded
/// file, and of files marked to be available offline.
Future<void> deleteLeftoverCopies({Duration olderThan = handedOverTime}) async {
  for (final folder in await _ownFolders()) {
    await _deleteFilesIn(Directory(folder), olderThan, keep: 1);
  }
  final support = await getApplicationSupportDirectory();
  final offline = Directory(p.join(support.path, 'offline_documents'));
  if (await offline.exists() && await _deleteFilesIn(offline, Duration.zero)) {
    await _delete(offline);
  }
}

/// Deletes the files in [directory], and the folders in it that are empty then. The first [keep]
/// levels of folders stay, as other parts of the app rely on them.
Future<bool> _deleteFilesIn(
  Directory directory,
  Duration olderThan, {
  int keep = 0,
}) async {
  if (!await directory.exists()) return true;
  final now = DateTime.now();
  var isEmpty = true;
  try {
    await for (final entity in directory.list(followLinks: false)) {
      if (entity is Directory) {
        final isGone =
            await _deleteFilesIn(entity, olderThan, keep: keep - 1) &&
            keep <= 0 &&
            await _delete(entity);
        if (!isGone) isEmpty = false;
        continue;
      }
      final age = now.difference((await entity.stat()).modified);
      if (age < olderThan || !await _delete(entity)) isEmpty = false;
    }
  } catch (e, s) {
    _logger.warning('Could not clean up a folder', e, s);
    return false;
  }
  return isEmpty;
}

Future<bool> _delete(FileSystemEntity entity) async {
  try {
    if (await entity.exists()) {
      await entity.delete();
    }
    return true;
  } catch (e, s) {
    _logger.warning('Could not delete a copy', e, s);
    return false;
  }
}
