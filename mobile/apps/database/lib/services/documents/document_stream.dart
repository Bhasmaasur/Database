import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:database/services/files/working_copies.dart';
import 'package:database/src/rust/api/stream_api.dart';
import 'package:database/vault/remote_store.dart';
import 'package:vault_crypto_api/vault_crypto_api.dart';

typedef StreamProgress = void Function(int received, int total);

/// Fetches [length] bytes of an encrypted file from [offset], a multiple of [DocumentStream.step],
/// into [target].
typedef CipherSource =
    Future<void> Function(
      File target, {
      required int offset,
      required int length,
      TransferProgress? onProgress,
      TransferControl? control,
    });

/// Reads a document while the rest of it is still in the cloud.
///
/// It is decrypted in memory, chunk by chunk, and never written to the phone.
class DocumentStream {
  /// Of the decrypted content. The last chunk is smaller.
  static const chunkSize = 4 * 1024 * 1024;
  static const _overhead = 17;
  static const _cipherChunkSize = chunkSize + _overhead;

  /// The stores only read from multiples of this.
  static const step = 512 * 1024;
  static const _macSize = 16;

  /// How much of a MAC is needed to open a later chunk.
  static const _macPart = 8;
  static const _keptChunks = 5;

  final int _cipherSize;
  final Uint8List _key;
  final Uint8List _header;
  final CipherSource _source;
  final int _atOnce;
  final _control = TransferControl();

  /// The first bytes of the MACs of the chunks, as far as they are known.
  final Map<int, Uint8List> _macs = {};
  final Map<int, Future<Uint8List>> _chunks = {};
  final Map<int, StreamProgress> _listeners = {};

  /// Total number of decrypted bytes.
  final int size;
  final int chunkCount;

  DocumentStream({
    required int cipherSize,
    required Uint8List key,
    required Uint8List header,
    required CipherSource source,
    Uint8List? macs,

    /// How many small pieces to fetch at the same time.
    int atOnce = 4,
  }) : _atOnce = atOnce,
       _cipherSize = cipherSize,
       _key = key,
       _header = header,
       _source = source,
       chunkCount = (cipherSize / _cipherChunkSize).ceil(),
       size = cipherSize - (cipherSize / _cipherChunkSize).ceil() * _overhead {
    if (cipherSize < _overhead ||
        (cipherSize - 1) % _cipherChunkSize + 1 < _overhead ||
        atOnce < 1) {
      throw const DocumentDamagedException();
    }
    if (macs != null && macs.length == (chunkCount - 1) * _macPart) {
      for (var i = 0; i < chunkCount - 1; i++) {
        _macs[i] = Uint8List.sublistView(
          macs,
          i * _macPart,
          (i + 1) * _macPart,
        );
      }
    }
  }

  /// Reads from an encrypted file what [DocumentStream] needs to start in the middle of it. Null for
  /// files of a single chunk.
  static Future<Uint8List?> macsOf(File encrypted) async {
    final count = (await encrypted.length() / _cipherChunkSize).ceil();
    if (count < 2) return null;
    final macs = BytesBuilder();
    final file = await encrypted.open();
    try {
      for (var i = 1; i < count; i++) {
        await file.setPosition(i * _cipherChunkSize - _macSize);
        macs.add(await file.read(_macPart));
      }
    } finally {
      await file.close();
    }
    return macs.takeBytes();
  }

  /// The decrypted chunk number [index].
  Future<Uint8List> chunk(int index, {StreamProgress? onProgress}) {
    if (_control.isCancelled) throw const TransferCancelled();
    if (onProgress != null && !_chunks.containsKey(index)) {
      _listeners[index] = onProgress;
    }
    final existing = _chunks.remove(index);
    final chunk = existing ?? _load(index);
    // The most recently used come last.
    _chunks[index] = chunk;
    if (existing == null) {
      while (_chunks.length > _keptChunks) {
        _chunks.remove(_chunks.keys.first);
      }
      chunk.then(
        (_) => _listeners.remove(index),
        onError: (Object _) {
          _listeners.remove(index);
          // Asking again tries again.
          if (identical(_chunks[index], chunk)) _chunks.remove(index);
        },
      );
    }
    return chunk;
  }

  Future<Uint8List> _load(int index) async {
    RangeError.checkValidIndex(index, null, 'index', chunkCount);
    final macs = await _macsBefore(index);
    final start = index * _cipherChunkSize;
    final cipher = await _fetch(
      start,
      min(start + _cipherChunkSize, _cipherSize),
      onProgress: (done, total) => _listeners[index]?.call(done, total),
    );
    final opened = await decryptStreamChunk(
      key: _key,
      header: _header,
      macs: macs,
      index: index,
      chunk: cipher,
    );
    if (opened == null || opened.isLast != (index == chunkCount - 1)) {
      throw const DocumentDamagedException();
    }
    final expected = min(chunkSize, size - index * chunkSize);
    if (opened.data.length != expected) throw const DocumentDamagedException();
    // Never carry a failed chunk's authentication state into a later read.
    _macs[index] ??= Uint8List.fromList(
      Uint8List.sublistView(
        cipher,
        cipher.length - _macSize,
        cipher.length - _macSize + _macPart,
      ),
    );
    return opened.data;
  }

  /// Older files do not come with their MACs. Those are at the end of every chunk, which is just
  /// after a multiple of [step], so they can be fetched without the rest.
  Future<Uint8List> _macsBefore(int index) async {
    final missing = [
      for (var i = 0; i < index; i++)
        if (!_macs.containsKey(i)) i,
    ];
    for (var at = 0; at < missing.length; at += _atOnce) {
      await Future.wait([
        for (final i in missing.skip(at).take(_atOnce))
          _fetch(
            (i + 1) * _cipherChunkSize - _macSize,
            (i + 1) * _cipherChunkSize - _macSize + _macPart,
          ).then((mac) => _macs[i] ??= Uint8List.fromList(mac)),
      ]);
    }
    final macs = BytesBuilder(copy: false);
    for (var i = 0; i < index; i++) {
      macs.add(_macs[i]!);
    }
    return macs.takeBytes();
  }

  Future<Uint8List> _fetch(
    int start,
    int end, {
    StreamProgress? onProgress,
  }) async {
    final from = start - start % step;
    final file = File(newStreamPath());
    try {
      await file.parent.create(recursive: true);
      await _source(
        file,
        offset: from,
        length: end - from,
        onProgress: onProgress,
        control: _control,
      );
      if (_control.isCancelled) throw const TransferCancelled();
      if (await file.length() != end - from) {
        throw const DocumentDamagedException();
      }
      final bytes = await file.readAsBytes();
      if (bytes.length != end - from) throw const DocumentDamagedException();
      return Uint8List.sublistView(bytes, start - from);
    } finally {
      await deleteWorkingCopy(file);
    }
  }

  /// Serve a bounded random read without prefetching unrelated data.
  Future<Uint8List> readAt(int offset, int count) async {
    if (offset < 0 || count < 0 || count > chunkSize || offset + count > size) {
      throw RangeError('Invalid document range');
    }
    if (count == 0) return Uint8List(0);
    final index = offset ~/ chunkSize;
    final start = offset % chunkSize;
    final first = await chunk(index);
    if (_control.isCancelled) throw const TransferCancelled();
    if (start + count <= first.length) {
      return Uint8List.sublistView(first, start, start + count);
    }
    final split = first.length - start;
    final second = await chunk(index + 1);
    if (_control.isCancelled) throw const TransferCancelled();
    return Uint8List(count)
      ..setRange(0, split, first, start)
      ..setRange(split, count, second);
  }

  /// The decrypted bytes from [start] up to [end], as they arrive. The next chunk is fetched while
  /// the one before it is being used.
  Stream<Uint8List> range(int start, int end) {
    final controller = StreamController<Uint8List>(sync: true);
    controller.onListen = () {
      final pieces = _pieces(start, end).listen(
        controller.add,
        onError: controller.addError,
        onDone: controller.close,
      );
      controller
        ..onPause = pieces.pause
        ..onResume = pieces.resume
        // Whoever stops reading does not care what becomes of the piece that is on its way.
        ..onCancel = () => pieces.cancel().ignore();
    };
    return controller.stream;
  }

  Stream<Uint8List> _pieces(int start, int end) async* {
    var at = start;
    while (at < end) {
      final index = at ~/ chunkSize;
      final offset = index * chunkSize;
      final bytes = await chunk(index);
      if (index + 1 < chunkCount && offset + chunkSize < end) {
        chunk(index + 1).ignore();
      }
      final until = min(end, offset + bytes.length);
      // In small pieces, so that whoever stops reading does so soon.
      while (at < until) {
        final next = min(at + 256 * 1024, until);
        yield Uint8List.sublistView(bytes, at - offset, next - offset);
        at = next;
      }
    }
  }

  /// All of it.
  Future<Uint8List> bytes({StreamProgress? onProgress}) async {
    final all = Uint8List(size);
    var at = 0;
    for (var i = 0; i < chunkCount; i++) {
      final part = await chunk(
        i,
        onProgress: (done, _) => onProgress?.call(min(at + done, size), size),
      );
      all.setAll(at, part);
      at += part.length;
    }
    onProgress?.call(size, size);
    return all;
  }

  /// Stops fetching.
  void close() {
    _control.cancel();
    _chunks.clear();
    _listeners.clear();
  }
}

class DocumentDamagedException extends StoreFailure {
  const DocumentDamagedException()
    : super('This file is damaged or incomplete in your backup');
}

/// Decrypts something small that was stored as a whole.
Future<Uint8List> decryptWhole(
  Uint8List bytes,
  Uint8List key,
  Uint8List header,
) => CryptoUtil.decryptData(bytes, key, header);
