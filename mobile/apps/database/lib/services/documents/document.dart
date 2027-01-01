import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:database/services/collections/collections_service.dart';
import 'package:database/services/documents/document_kind.dart';
import 'package:database/services/documents/document_stream.dart';
import 'package:database/services/documents/preview_service.dart';
import 'package:database/services/files/sync/models/file.dart';
import 'package:database/services/files/working_copies.dart';
import 'package:database/services/trash/models/trash_file.dart';
import 'package:database/vault/remote_store.dart';
import 'package:database/vault/vault.dart';
import 'package:database/vault/vault_server.dart';
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;

/// A document that is being looked at. Its content comes straight from the backup into memory.
abstract class Document {
  String get name;

  DocumentKind get kind => DocumentKind.of(name);

  /// A small picture of it, there at once.
  Uint8List? get preview;

  /// Whether there is a lighter version of a photo, which is enough to fill the screen.
  bool get hasViewCopy => false;

  Future<Uint8List> viewCopy({StreamProgress? onProgress});

  /// The whole document.
  Future<Uint8List> original({StreamProgress? onProgress});

  /// The document in pieces.
  Future<DocumentStream> stream();

  File? _file;

  bool _closed = false;
  Future<File>? _writing;

  /// Share one private working copy across preview, password retries and editing.
  Future<File> asFile({StreamProgress? onProgress}) {
    if (_closed) throw StateError('Document closed');
    if (_file case final existing?) return Future.value(existing);
    return _writing ??= _materialize(
      onProgress,
    ).whenComplete(() => _writing = null);
  }

  Future<File> _materialize(StreamProgress? onProgress) async {
    final file = File('${newStreamPath()}${p.extension(name)}');
    await file.parent.create(recursive: true);
    try {
      final source = await stream();
      if (_closed) throw StateError('Document closed');
      final dest = await file.open(mode: FileMode.write);
      try {
        var written = 0;
        for (var i = 0; i < source.chunkCount; i++) {
          if (_closed) throw StateError('Document closed');
          final chunk = await source.chunk(i);
          if (_closed) throw StateError('Document closed');
          await dest.writeFrom(chunk);
          written += chunk.length;
          onProgress?.call(written, source.size);
        }
        if (written != source.size) throw const DocumentDamagedException();
      } finally {
        await dest.close();
      }
      if (_closed) throw StateError('Document closed');
      return _file = file;
    } catch (_) {
      await deleteWorkingCopy(file);
      rethrow;
    }
  }

  @mustCallSuper
  void close() {
    _closed = true;
    final file = _file;
    _file = null;
    if (file != null) unawaited(deleteWorkingCopy(file));
  }
}

/// A document in the user's backup.
class StoredDocument extends Document {
  final DatabaseFile file;
  DocumentStream? _stream;

  StoredDocument(this.file);

  int get _id => file.uploadedFileID!;

  @override
  String get name => file.displayName;

  @override
  late final Uint8List? preview = decodePreview(file);

  static Uint8List? decodePreview(DatabaseFile file) {
    final encoded = file.pubMagicMetadata.preview;
    if (encoded == null || encoded.isEmpty) return null;
    try {
      return base64Decode(encoded);
    } on FormatException {
      return null;
    }
  }

  @override
  bool get hasViewCopy =>
      file.pubMagicMetadata.viewCopy != null &&
      (file.thumbnailDecryptionHeader?.isNotEmpty ?? false);

  @override
  Future<Uint8List> viewCopy({StreamProgress? onProgress}) =>
      DocumentMemory.instance.use('$_id/view', () async {
        final key = await CollectionService.instance.getFileKey(file);
        final target = File(newStreamPath());
        try {
          await target.parent.create(recursive: true);
          await Vault.instance.getFile(
            _id,
            target,
            part: StoredPart.viewCopy,
            onProgress: onProgress,
          );
          return await decryptWhole(
            await target.readAsBytes(),
            key,
            base64Decode(file.thumbnailDecryptionHeader!),
          );
        } finally {
          await deleteWorkingCopy(target);
        }
      });

  @override
  Future<Uint8List> original({StreamProgress? onProgress}) async {
    final bytes = await DocumentMemory.instance.use(
      '$_id',
      () async => (await stream()).bytes(onProgress: onProgress),
    );
    if (file is! TrashFile) {
      unawaited(PreviewService.instance.learn(file, bytes));
    }
    return bytes;
  }

  @override
  Future<DocumentStream> stream() async => _stream ??= DocumentStream(
    cipherSize: await Vault.instance.sizeOf(_id),
    key: await CollectionService.instance.getFileKey(file),
    header: base64Decode(file.fileDecryptionHeader!),
    macs: switch (file.pubMagicMetadata.seek) {
      final String macs => base64Decode(macs),
      null => null,
    },
    // The Drive app may only read forwards, and start over for every reader.
    atOnce: Vault.instance.connection?.kind == StoreKind.driveFolder ? 1 : 4,
    source: (target, {required offset, required length, onProgress, control}) =>
        Vault.instance.getFile(
          _id,
          target,
          offset: offset,
          length: length,
          onProgress: onProgress,
          control: control,
        ),
  );

  @override
  void close() {
    _stream?.close();
    super.close();
  }
}

/// Documents that were looked at a moment ago, so that looking again needs no internet. This is
/// only in memory, and gone when the app closes.
class DocumentMemory with WidgetsBindingObserver {
  DocumentMemory._() {
    WidgetsBinding.instance.addObserver(this);
  }

  static final DocumentMemory instance = DocumentMemory._();

  static const _largest = 24 * 1024 * 1024;
  static const _most = 64 * 1024 * 1024;

  final Map<String, Uint8List> _documents = {};
  int _generation = 0;

  Uint8List? operator [](int fileID) => _documents['$fileID'];

  /// A thumbnail can use the smaller photo already seen in the viewer.
  /// Exports must continue to use the full original through operator [].
  Uint8List? forPreview(int fileID) =>
      _documents['$fileID/view'] ?? this[fileID];

  Future<Uint8List> use(String key, Future<Uint8List> Function() load) async {
    final generation = _generation;
    final known = _documents.remove(key);
    final bytes = known ?? await load();
    if (_generation != generation || bytes.length > _largest) return bytes;
    // The most recently used come last.
    _documents[key] = bytes;
    var total = _documents.values.fold(0, (sum, bytes) => sum + bytes.length);
    while (total > _most) {
      total -= _documents.remove(_documents.keys.first)!.length;
    }
    return bytes;
  }

  /// What was in a file before it changed.
  void forget(int fileID) {
    _generation++;
    _documents.remove('$fileID');
    _documents.remove('$fileID/view');
  }

  void clear() {
    _generation++;
    _documents.clear();
  }

  @override
  void didHaveMemoryPressure() => clear();
}
