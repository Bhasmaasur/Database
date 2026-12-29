import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:database/pages/page_store.dart';
import 'package:database/services/collections/collections_service.dart';
import 'package:database/services/configuration.dart';
import 'package:database/services/documents/document.dart';
import 'package:database/services/documents/document_kind.dart';
import 'package:database/services/files/sync/metadata_updater_service.dart';
import 'package:database/services/files/sync/models/file.dart';
import 'package:database/services/info_file_service.dart';
import 'package:database/vault/remote_store.dart';
import 'package:database/vault/vault.dart';
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;

/// Small pictures of documents, to recognise them by.
///
/// They are made on this phone, and are part of the encrypted list of files. So they are there at
/// once, and on every phone.
class PreviewService {
  PreviewService._();

  static final PreviewService instance = PreviewService._();

  static const _channel = MethodChannel('app.database.vault/previews');

  /// The longest side of a preview, and of the lighter copy of a photo.
  static const _small = 256;
  static const _large = 1920;

  /// Photos that are smaller than this are just as quick to open themselves.
  static const _viewCopyFrom = 600 * 1024;

  /// Files from before there were previews are fetched once to make one, unless they are larger.
  /// Those get theirs when they are opened.
  static const _fetchUpTo = 8 * 1024 * 1024;

  /// Mobile data can be expensive. The rest waits for Wi-Fi.
  static const _fetchUpToOnMobileData = 1024 * 1024;
  int _mobileDataLeft = 20 * 1024 * 1024;

  /// These would lose their movement or their sharp edges.
  static const _withoutViewCopy = {'.gif', '.webp', '.bmp'};

  final _logger = Logger('PreviewService');
  final Set<int> _tried = {};
  final Map<String, ImageProvider> _images = {};
  bool _isFillingIn = false;

  /// Makes a preview of a file that is about to be uploaded, and a lighter copy if it is a large
  /// photo. Null when that is not possible.
  Future<({Uint8List small, Uint8List? viewCopy})?> ofFile(
    File file,
    String name,
  ) async {
    final size = await file.length();
    final wantsCopy =
        DocumentKind.of(name) == DocumentKind.image &&
        size >= _viewCopyFrom &&
        !_withoutViewCopy.contains(p.extension(name).toLowerCase());
    final made = await _make(
      {'path': file.path},
      name,
      large: wantsCopy ? _large : null,
    );
    if (made == null) return null;
    final copy = made.viewCopy;
    // Only worth it when it saves something.
    return (
      small: made.small,
      viewCopy: copy != null && copy.length < size * .6 ? copy : null,
    );
  }

  /// A preview of a file that was only picked so far.
  Future<Uint8List?> ofPicked(String uri, String name) async =>
      (await _make({'uri': uri}, name))?.small;

  Future<({Uint8List small, Uint8List? viewCopy})?> _make(
    Map<String, Object?> source,
    String name, {
    int? large,
  }) async {
    final kind = DocumentKind.of(name);
    if (!kind.hasPreview) return null;
    try {
      final made = await _channel.invokeMapMethod<String, Object?>('make', {
        ...source,
        'kind': kind.name,
        'small': _small,
        'large': large,
      });
      final small = made?['small'] as Uint8List?;
      if (small == null) return null;
      return (small: small, viewCopy: made!['large'] as Uint8List?);
    } catch (e, s) {
      _logger.warning('No preview', e, s);
      return null;
    }
  }

  /// The preview of a document in the backup, if it has one.
  ImageProvider? imageOf(DatabaseFile file) {
    final encoded = file.pubMagicMetadata.preview;
    if (encoded == null || encoded.isEmpty) return null;
    final known = _images.remove(encoded);
    if (known != null) return _images[encoded] = known;
    final bytes = StoredDocument.decodePreview(file);
    if (bytes == null) return null;
    while (_images.length >= 400) {
      _images.remove(_images.keys.first);
    }
    return _images[encoded] = MemoryImage(bytes);
  }

  /// Remembers the preview of a document that was saved without one, from its content.
  Future<void> learn(DatabaseFile file, Uint8List content) async {
    if (await _learn(file, {'bytes': content})) await _showNew();
  }

  /// The same for a film that is being played from [address], without fetching all of it.
  Future<void> learnFrom(DatabaseFile file, Uri address) async {
    if (await _learn(file, {'uri': '$address'}, isWhole: false)) {
      await _showNew();
    }
  }

  Future<bool> _learn(
    DatabaseFile file,
    Map<String, Object?> source, {
    bool isWhole = true,
  }) async {
    if (!_isMissing(file) || !_tried.add(file.uploadedFileID!)) return false;
    try {
      final made = await _make(source, file.displayName);
      if (made == null && !isWhole) return false;
      // Remembered as well if there cannot be one, so as not to fetch it again.
      await MetadataUpdaterService.instance.savePreview(
        file,
        made == null ? '' : base64Encode(made.small),
      );
      return made != null;
    } catch (e, s) {
      _logger.warning('Could not save a preview', e, s);
      return false;
    }
  }

  Future<void> _showNew() async {
    try {
      await CollectionService.instance.sync();
    } catch (e, s) {
      _logger.warning('Could not update the list', e, s);
    }
  }

  bool _isMissing(DatabaseFile file) =>
      file.uploadedFileID != null &&
      file.ownerID == Configuration.instance.getUserID() &&
      file.pubMagicMetadata.preview == null &&
      !InfoFileService.instance.isInfoFile(file) &&
      !file.isPage &&
      DocumentKind.of(file.displayName).hasPreview;

  /// Makes the previews of files that were saved before there were any, one after the other.
  Future<void> fillIn(Iterable<DatabaseFile> files) async {
    if (_isFillingIn) return;
    _isFillingIn = true;
    var isShown = true;
    final sinceShown = Stopwatch()..start();
    try {
      for (final file in files.toList()) {
        final size = file.fileSize ?? _fetchUpTo + 1;
        if (!_isMissing(file) ||
            _tried.contains(file.uploadedFileID) ||
            size > _fetchUpTo) {
          continue;
        }
        if (await _usesMobileData()) {
          if (size > min(_fetchUpToOnMobileData, _mobileDataLeft)) continue;
          _mobileDataLeft -= size;
        }
        final state = WidgetsBinding.instance.lifecycleState;
        if (state != null && state != AppLifecycleState.resumed) return;
        final document = StoredDocument(file);
        try {
          final content = await (await document.stream()).bytes();
          if (await _learn(file, {'bytes': content})) isShown = false;
          // Not after every one, as that reads the whole list again.
          if (!isShown && sinceShown.elapsed > const Duration(seconds: 4)) {
            await _showNew();
            isShown = true;
            sinceShown.reset();
          }
        } on ObjectMissing {
          _tried.add(file.uploadedFileID!);
        } finally {
          document.close();
        }
      }
    } on StoreException catch (e) {
      // Another time, when the backup can be reached.
      _logger.info('Not all previews were made', e);
    } catch (e, s) {
      _logger.warning('Could not make a preview', e, s);
    } finally {
      if (!isShown) await _showNew();
      _isFillingIn = false;
    }
  }

  Future<bool> _usesMobileData() async {
    if (Vault.instance.isPhoneOnly) return false;
    try {
      return await _channel.invokeMethod<bool>('isMetered') ?? false;
    } catch (e) {
      _logger.info('Could not tell what kind of connection there is', e);
      return true;
    }
  }

  void clear() {
    _tried.clear();
    _images.clear();
  }
}
