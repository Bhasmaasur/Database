import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:database/services/documents/document.dart';
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:vault_crypto_api/vault_crypto_api.dart';

/// Lets the phone's player read films and music as if they were on a website. They are fetched and
/// decrypted on the way, from wherever the player wants to start.
///
/// Only this phone can reach it, and only with an address that nobody can guess.
class DocumentServer {
  DocumentServer._();

  static final DocumentServer instance = DocumentServer._();

  static const _types = {
    '.mp4': 'video/mp4',
    '.m4v': 'video/mp4',
    '.mov': 'video/quicktime',
    '.mkv': 'video/x-matroska',
    '.webm': 'video/webm',
    '.3gp': 'video/3gpp',
    '.ts': 'video/mp2t',
    '.avi': 'video/x-msvideo',
    '.mp3': 'audio/mpeg',
    '.m4a': 'audio/mp4',
    '.aac': 'audio/aac',
    '.wav': 'audio/wav',
    '.ogg': 'audio/ogg',
    '.oga': 'audio/ogg',
    '.opus': 'audio/ogg',
    '.flac': 'audio/flac',
    '.amr': 'audio/amr',
  };

  final _logger = Logger('DocumentServer');
  final Map<String, Document> _documents = {};
  Future<HttpServer>? _server;

  /// The address of [document], until [remove] is called with it.
  Future<Uri> add(Document document) async {
    final server = await (_server ??= _start());
    final token = CryptoUtil.bin2hex(CryptoUtil.generateKey());
    _documents[token] = document;
    return Uri(
      scheme: 'http',
      host: server.address.address,
      port: server.port,
      pathSegments: [token],
    );
  }

  Future<void> remove(Uri address) async {
    _documents.remove(address.pathSegments.single);
    if (_documents.isNotEmpty) return;
    final server = _server;
    _server = null;
    await (await server)?.close(force: true);
  }

  Future<HttpServer> _start() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) => unawaited(_answer(request)));
    return server;
  }

  Future<void> _answer(HttpRequest request) async {
    final response = request.response;
    try {
      response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
      response.headers.set('X-Content-Type-Options', 'nosniff');
      final allowed =
          (request.method == 'GET' || request.method == 'HEAD') &&
          request.headers['origin'] == null &&
          request.headers['referer'] == null &&
          request.uri.pathSegments.length == 1 &&
          !request.uri.hasQuery;
      final document = allowed
          ? _documents[request.uri.pathSegments.single]
          : null;
      if (document == null) {
        response.statusCode = HttpStatus.notFound;
        return await response.close();
      }
      final stream = await document.stream();
      final range = _range(
        request.headers.value(HttpHeaders.rangeHeader),
        stream.size,
      );
      response.headers
        ..set(HttpHeaders.acceptRangesHeader, 'bytes')
        ..set(
          HttpHeaders.contentTypeHeader,
          _types[p.extension(document.name).toLowerCase()] ??
              'application/octet-stream',
        );
      if (range == null) {
        response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
        response.headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes */${stream.size}',
        );
        return await response.close();
      }
      final (start, end) = range;
      if (request.headers.value(HttpHeaders.rangeHeader) != null) {
        response.statusCode = HttpStatus.partialContent;
        response.headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes $start-${end - 1}/${stream.size}',
        );
      }
      response
        ..contentLength = end - start
        ..bufferOutput = false;
      if (request.method != 'HEAD') {
        await response.addStream(stream.range(start, end));
      }
      await response.close();
    } catch (e) {
      // The player often stops reading, to start somewhere else.
      _logger.fine('A player stopped reading', e);
      try {
        (await response.detachSocket(writeHeaders: false)).destroy();
      } catch (_) {}
    }
  }

  /// The first and the last byte, exclusive, that are asked for.
  static (int, int)? _range(String? header, int size) {
    if (header == null) return (0, size);
    final match = RegExp(r'^bytes=(\d*)-(\d*)$').firstMatch(header.trim());
    if (match == null) return (0, size);
    final from = int.tryParse(match[1]!), to = int.tryParse(match[2]!);
    if (from == null) {
      return to == null || to == 0 ? null : (max(0, size - to), size);
    }
    final end = to == null ? size : min(to + 1, size);
    return from < end ? (from, end) : null;
  }
}
