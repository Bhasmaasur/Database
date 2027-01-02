import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:dio/dio.dart';

/// The parts of the Google Drive API that the app uses, answering the way its documentation says.
class FakeDrive {
  final HttpServer _server;
  final files = <String, Map<String, dynamic>>{};
  final contents = <String, List<int>>{};
  final _sessions =
      <
        String,
        ({Map<String, dynamic> metadata, int length, List<int> bytes})
      >{};
  int _next = 0;

  Set<String> validTokens = {'token-1'};
  int pageSize = 1000;
  bool wrongRange = false;
  String uploadHost = 'www.googleapis.com';
  bool isFull = false;

  /// Each of the next requests is answered with one of these, if not null.
  final failures = <({int status, String reason})?>[];

  /// Drops the connection after this many bytes of the next upload or download.
  int? cutUploadAfter;
  int? cutDownloadAfter;
  final requests = <String>[];

  FakeDrive._(this._server) {
    _server.listen((request) async {
      try {
        await _handle(request);
      } on HttpException {
        // The app hung up.
      }
    });
  }

  static Future<FakeDrive> start() async =>
      FakeDrive._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));

  Future<void> stop() => _server.close(force: true);

  String get _origin => 'http://127.0.0.1:${_server.port}';

  /// Sends the app's requests for Google here instead.
  Dio dio() => Dio()
    ..interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          options.path = options.path.replaceFirst(
            'https://www.googleapis.com',
            _origin,
          );
          handler.next(options);
        },
      ),
    );

  Future<void> _handle(HttpRequest request) async {
    final uri = request.uri;
    requests.add('${request.method} ${uri.path}');
    final response = request.response;
    Future<void> answer(int status, [Object? body]) async {
      response.statusCode = status;
      if (body != null) {
        response.headers.contentType = ContentType.json;
        response.write(jsonEncode(body));
      }
      await response.close();
    }

    Future<void> fail(int status, String reason) => answer(status, {
      'error': {
        'code': status,
        'message': reason,
        'errors': [
          {'reason': reason},
        ],
      },
    });

    if (uri.path.startsWith('/upload/drive/v3/session/')) {
      return _upload(request, answer);
    }
    if (failures.isNotEmpty) {
      final failure = failures.removeAt(0);
      if (failure != null) {
        await request.drain<void>();
        return fail(failure.status, failure.reason);
      }
    }
    final token = request.headers.value('authorization');
    if (!validTokens.any((valid) => token == 'Bearer $valid')) {
      await request.drain<void>();
      return fail(401, 'authError');
    }

    final id = uri.pathSegments.last;
    switch ((request.method, uri.path)) {
      case ('GET', '/drive/v3/about'):
        return answer(200, {
          'user': {'emailAddress': 'me@example.com', 'permissionId': '42'},
          'storageQuota': {'limit': '16106127360', 'usage': '1000'},
        });
      case ('GET', '/drive/v3/files'):
        final query = uri.queryParameters['q']!;
        final kind = RegExp("value='(.*?)'").firstMatch(query)!.group(1);
        final found = files.values
            .where(
              (file) => (file['appProperties'] as Map)['databaseApp'] == kind,
            )
            .toList();
        final start = int.parse(uri.queryParameters['pageToken'] ?? '0');
        final end = min(start + pageSize, found.length);
        return answer(200, {
          'files': found.sublist(start, end),
          if (end < found.length) 'nextPageToken': '$end',
        });
      case ('POST', '/drive/v3/files'):
        return answer(200, {'id': _add(await _json(request), const [])});
      case ('POST', '/upload/drive/v3/files'):
        final metadata = await _json(request);
        if (isFull) return fail(403, 'storageQuotaExceeded');
        if (!files.containsKey((metadata['parents'] as List).single)) {
          return fail(404, 'notFound');
        }
        final session = '${++_next}';
        _sessions[session] = (
          metadata: metadata,
          length: int.parse(request.headers.value('x-upload-content-length')!),
          bytes: [],
        );
        response.headers.set(
          'location',
          'https://$uploadHost/upload/drive/v3/session/$session',
        );
        return answer(200);
      case ('GET', _) when files.containsKey(id):
        return _download(request, contents[id]!);
      case ('DELETE', _) when files.containsKey(id):
        files
          ..remove(id)
          ..removeWhere((_, file) => (file['parents'] as List?)?.single == id);
        return answer(204);
    }
    await fail(404, 'notFound');
  }

  Future<Map<String, dynamic>> _json(HttpRequest request) async =>
      jsonDecode(await utf8.decodeStream(request)) as Map<String, dynamic>;

  String _add(Map<String, dynamic> metadata, List<int> bytes) {
    final id = 'file-${++_next}';
    files[id] = {...metadata, 'id': id, 'size': '${bytes.length}'};
    contents[id] = bytes;
    return id;
  }

  Future<void> _upload(
    HttpRequest request,
    Future<void> Function(int status, [Object? body]) answer,
  ) async {
    final session = _sessions[request.uri.pathSegments.last]!;
    final range = request.headers.value('content-range')!;
    if (!range.startsWith('bytes */')) {
      final start = int.parse(range.substring(6).split('-').first);
      if (start != session.bytes.length) return answer(400);
      final cut = cutUploadAfter;
      var received = 0;
      await for (final chunk in request) {
        session.bytes.addAll(chunk);
        received += chunk.length;
        if (cut != null && received >= cut) {
          cutUploadAfter = null;
          (await request.response.detachSocket(writeHeaders: false)).destroy();
          return;
        }
      }
    }
    if (session.bytes.length == session.length) {
      return answer(200, {'id': _add(session.metadata, session.bytes)});
    }
    if (session.bytes.isNotEmpty) {
      request.response.headers.set(
        'range',
        'bytes=0-${session.bytes.length - 1}',
      );
    }
    await answer(308);
  }

  Future<void> _download(HttpRequest request, List<int> bytes) async {
    final response = request.response;
    var part = bytes;
    final range = request.headers.value('range');
    if (range != null) {
      final [start, end] = range.substring(6).split('-');
      final from = int.parse(start);
      if (from >= bytes.length) {
        response.statusCode = 416;
        return response.close();
      }
      part = bytes.sublist(
        from,
        end.isEmpty ? null : min(int.parse(end) + 1, bytes.length),
      );
      response.statusCode = 206;
      response.headers.set(
        'content-range',
        'bytes ${wrongRange ? from + 1 : from}-${from + part.length - 1}/${bytes.length}',
      );
    }
    response.contentLength = part.length;
    final cut = cutDownloadAfter;
    if (cut != null && cut < part.length) {
      cutDownloadAfter = null;
      final socket = await response.detachSocket();
      socket.add(part.sublist(0, cut));
      await socket.flush();
      socket.destroy();
      return;
    }
    response.add(part);
    await response.close();
  }
}
