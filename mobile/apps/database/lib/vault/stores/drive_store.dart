import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:database/vault/remote_store.dart';
import 'package:database/vault/vault.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart';
import 'package:logging/logging.dart';

/// Google refused because this build of the app is not registered in a Google Cloud project.
class DriveNotConfiguredException implements Exception {
  /// What Google said.
  final String? details;

  const DriveNotConfiguredException([this.details]);

  @override
  String toString() => 'Google refused this app: $details';
}

/// Gets access tokens for the user's Google account from Google Play services.
class DriveAuthorizer {
  static const _channel = MethodChannel('app.database.vault/drive_auth');

  const DriveAuthorizer();

  /// Shows Google's account and permission screens when [isInteractive]. Without an [email], the
  /// user picks the account.
  Future<String> authorize({String? email, required bool isInteractive}) async {
    try {
      final token = await _channel.invokeMethod<String>('authorize', {
        'email': email,
        'interactive': isInteractive,
      });
      return token ?? (throw const StoreFailure('Google gave no access'));
    } on PlatformException catch (e) {
      throw switch (e.code) {
        'NOT_CONFIGURED' => DriveNotConfiguredException(e.message),
        'CANCELLED' => const TransferCancelled(),
        'NEEDS_CONSENT' => const StoreSignedOut(),
        'NETWORK' => const StoreUnreachable(DriveStore._unreachable),
        'NO_PLAY_SERVICES' => const StoreFailure(
          'Google sign-in needs Google Play services, which this phone does not have or has '
          'switched off.',
        ),
        _ => StoreFailure('Google sign-in failed. ${e.message ?? ''}'.trim()),
      };
    }
  }

  /// What must be entered in Google Cloud to register this build of the app.
  Future<({String package, String fingerprint})> identity() async {
    final map = await _channel.invokeMapMethod<String, String>('identity');
    return (package: map?['package'] ?? '', fingerprint: map?['sha1'] ?? '');
  }

  Future<void> forget(String token) =>
      _channel.invokeMethod<void>('clearToken', {'token': token});
}

/// Keeps objects in a "Database" folder in the user's Google Drive. The app can only see the files
/// it made itself.
class DriveStore implements RemoteStore {
  static const _api = 'https://www.googleapis.com/drive/v3';
  static const _uploadApi = 'https://www.googleapis.com/upload/drive/v3';
  static const _folderType = 'application/vnd.google-apps.folder';
  static const _folderName = 'Database';
  static const _uploadChunk = 8 * 1024 * 1024;
  static const _attempts = 5;
  static const _unreachable =
      'Could not reach Google Drive. Check your connection and try again.';

  static final _logger = Logger('DriveStore');

  /// Lets tests use a server of their own.
  @visibleForTesting
  static Dio Function()? newDio;

  final DriveAuthorizer _authorizer;
  final Dio _dio;
  final Duration _retryDelay;
  String? _email;
  String? _token;
  bool _signedOut = false;
  Future<String>? _tokenRequest;
  Future<String>? _folder;

  DriveStore({
    String? email,
    String? token,
    DriveAuthorizer authorizer = const DriveAuthorizer(),
    Dio? dio,
    Duration retryDelay = const Duration(seconds: 1),
  }) : _email = email,
       _token = token,
       _authorizer = authorizer,
       _retryDelay = retryDelay,
       _dio =
           dio ??
           newDio?.call() ??
           Dio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 20),
               // Between two pieces of a download, not for all of it.
               receiveTimeout: const Duration(seconds: 60),
             ),
           );

  static Future<DriveStore> reopen(VaultConnection connection) async =>
      DriveStore(email: connection.label);

  static VaultConnection connectionFor(StoreAccount account) => VaultConnection(
    kind: StoreKind.googleDrive,
    accountID: account.id,
    label: account.label,
    credentials: const {},
  );

  @override
  Duration get deleteDelay => Duration.zero;

  @override
  StoreKind get kind => StoreKind.googleDrive;

  /// Drive itself has no limit that matters here; this only keeps a failed upload short.
  @override
  int get maxObjectSize => 1900 * 1024 * 1024;

  Future<String> _accessToken() async {
    if (_signedOut) throw const StoreSignedOut();
    final cached = _token;
    if (cached != null) return cached;
    return _tokenRequest ??= _authorize().whenComplete(
      () => _tokenRequest = null,
    );
  }

  Future<String> _authorize() async {
    final token = await _authorizer.authorize(
      email: _email,
      isInteractive: false,
    );
    if (_signedOut) {
      await _authorizer.forget(token);
      throw const StoreSignedOut();
    }
    return _token = token;
  }

  Future<void> _dropToken() async {
    final token = _token;
    _token = null;
    if (token != null) await _authorizer.forget(token);
  }

  /// Sends a request with a valid token, and again when that may help.
  Future<Response<T>> _send<T>(
    String method,
    String url, {
    Map<String, dynamic>? query,
    Object? Function()? data,
    Map<String, dynamic>? headers,
    ResponseType? responseType,
    TransferProgress? onSend,
    CancelToken? cancelToken,
    int attempts = _attempts,
    Set<int> accept = const {},
  }) async {
    for (var attempt = 1; ; attempt++) {
      try {
        final token = await _accessToken();
        if (_signedOut) throw const StoreSignedOut();
        final response = await _dio.request<T>(
          url,
          queryParameters: query,
          data: data?.call(),
          cancelToken: cancelToken,
          onSendProgress: onSend,
          options: Options(
            method: method,
            headers: {...?headers, 'Authorization': 'Bearer $token'},
            responseType: responseType,
            followRedirects: false,
            validateStatus: (_) => true,
          ),
        );
        final status = response.statusCode ?? 0;
        if ((status >= 200 && status < 300) || accept.contains(status)) {
          return response;
        }
        final reason = await _reason(response);
        if (status == 401) {
          if (attempt >= 2) throw const StoreSignedOut();
          await _dropToken();
          continue;
        }
        if (status == 404) throw const ObjectMissing();
        if (reason.contains('storageQuotaExceeded')) throw const StoreFull();
        if (reason.contains('accessNotConfigured') ||
            reason.contains('SERVICE_DISABLED') ||
            reason.contains('it is disabled')) {
          throw const StoreFailure(
            'The Google Drive API is not enabled in your Google Cloud project yet. Enable it, wait '
            'a few minutes, and try again.',
          );
        }
        if (reason.contains('nsufficient')) {
          await _dropToken();
          throw const StoreFailure(
            'Google did not give Database access to Drive. Connect again and allow it.',
          );
        }
        final isBusy =
            status == 429 ||
            status >= 500 ||
            reason.contains('ateLimitExceeded');
        if (!isBusy) throw StoreFailure('Google Drive: $status $reason');
        if (attempt >= attempts) {
          throw StoreUnreachable('Google Drive is busy ($status)');
        }
      } on DioException catch (e) {
        if (CancelToken.isCancel(e)) throw const TransferCancelled();
        if (attempt >= attempts) {
          throw StoreUnreachable(_unreachable, e.type.name);
        }
      }
      await Future<void>.delayed(_retryDelay * pow(2, attempt - 1).toInt());
    }
  }

  static Future<String> _reason(Response<dynamic> response) async {
    try {
      final data = switch (response.data) {
        final ResponseBody body => jsonDecode(
          await utf8.decodeStream(body.stream),
        ),
        final String text when text.isNotEmpty => jsonDecode(text),
        final data => data,
      };
      final error = (data as Map)['error'];
      if (error is! Map) return '$error';
      final details = (error['errors'] as List?)?.firstOrNull;
      return '${(details as Map?)?['reason'] ?? ''} ${error['message'] ?? ''}';
    } catch (_) {
      return '';
    }
  }

  static CancelToken? _cancelToken(TransferControl? control) {
    if (control == null) return null;
    final token = CancelToken();
    control.onCancel(token.cancel);
    return token;
  }

  @override
  Future<StoreAccount> account() async {
    final response = await _send<Map<String, dynamic>>(
      'GET',
      '$_api/about',
      query: {'fields': 'user(emailAddress,permissionId),storageQuota'},
    );
    final user = response.data!['user'] as Map<String, dynamic>;
    final quota = response.data!['storageQuota'] as Map<String, dynamic>? ?? {};
    final email = user['emailAddress'] as String;
    _email = email;
    return StoreAccount(
      id: 'drive:${user['permissionId'] ?? email}',
      label: email,
      totalBytes: int.tryParse('${quota['limit']}'),
      usedBytes: int.tryParse('${quota['usage']}'),
    );
  }

  Future<List<Map<String, dynamic>>> _find(
    String query, {
    String? orderBy,
  }) async {
    final files = <Map<String, dynamic>>[];
    String? page;
    do {
      final response = await _send<Map<String, dynamic>>(
        'GET',
        '$_api/files',
        query: {
          'q': query,
          'spaces': 'drive',
          'pageSize': 1000,
          'fields': 'nextPageToken,files(id,name,size)',
          'orderBy': ?orderBy,
          'pageToken': ?page,
        },
      );
      files.addAll(
        (response.data!['files'] as List).cast<Map<String, dynamic>>(),
      );
      page = response.data!['nextPageToken'] as String?;
    } while (page != null);
    return files;
  }

  Future<String> _folderID() async {
    final request = _folder ??= _findOrCreateFolder();
    try {
      return await request;
    } catch (_) {
      if (identical(_folder, request)) _folder = null;
      rethrow;
    }
  }

  Future<String> _findOrCreateFolder() async {
    final existing = await _find(
      "mimeType = '$_folderType' and trashed = false and "
      "appProperties has { key='databaseApp' and value='folder' }",
      orderBy: 'createdTime',
    );
    if (existing.isNotEmpty) return existing.first['id'] as String;
    final response = await _send<Map<String, dynamic>>(
      'POST',
      '$_api/files',
      query: {'fields': 'id'},
      data: () => {
        'name': _folderName,
        'mimeType': _folderType,
        'description':
            'Encrypted backup of the Database app. Deleting this folder deletes '
            'the backup.',
        'appProperties': {'databaseApp': 'folder'},
      },
    );
    return response.data!['id'] as String;
  }

  /// Looks for index files anywhere the app can see, so moving the folder does no harm.
  @override
  Future<RemoteListing> listIndex(String? cursor) async {
    final files = await _find(
      "trashed = false and "
      "appProperties has { key='databaseApp' and value='index' }",
    );
    return RemoteListing(
      [
        for (final file in files)
          if (ObjectNames.isIndex(file['name'] as String))
            RemoteObject(
              ref: file['id'] as String,
              name: file['name'] as String,
              size: int.tryParse('${file['size']}') ?? 0,
            ),
      ],
      cursor: null,
      isComplete: true,
    );
  }

  @override
  Future<String> put(
    File source,
    String name, {
    required int offset,
    required int length,
    TransferProgress? onProgress,
    TransferControl? control,
  }) async {
    final cancelToken = _cancelToken(control);
    final metadata = {
      'name': name,
      'parents': [await _folderID()],
      'mimeType': 'application/octet-stream',
      'appProperties': {
        'databaseApp': ObjectNames.isIndex(name) ? 'index' : 'file',
      },
    };
    Future<Response<Object?>> start() => _send(
      'POST',
      '$_uploadApi/files',
      query: {'uploadType': 'resumable', 'fields': 'id'},
      data: () => metadata,
      headers: {
        'X-Upload-Content-Type': 'application/octet-stream',
        'X-Upload-Content-Length': '$length',
      },
      cancelToken: cancelToken,
    );

    Response<Object?> started;
    try {
      started = await start();
    } on ObjectMissing {
      // The folder was deleted since this app last looked.
      _folder = null;
      metadata['parents'] = [await _folderID()];
      started = await start();
    }
    final session =
        started.headers.value('location') ??
        (throw const StoreFailure('Google Drive refused the upload'));

    final destination = Uri.tryParse(session);
    if (destination == null ||
        destination.scheme != 'https' ||
        destination.host != 'www.googleapis.com' ||
        destination.port != 443 ||
        destination.userInfo.isNotEmpty ||
        destination.hasFragment ||
        !destination.path.startsWith('/upload/drive/')) {
      throw const StoreFailure('Unexpected Google Drive upload destination');
    }

    var sent = 0;
    var failures = 0;
    while (true) {
      final end = min(sent + _uploadChunk, length);
      try {
        final response = await _dio.put<Object?>(
          session,
          data: source.openRead(offset + sent, offset + end),
          cancelToken: cancelToken,
          onSendProgress: (bytes, _) => onProgress?.call(sent + bytes, length),
          options: Options(
            headers: {
              Headers.contentLengthHeader: end - sent,
              'Content-Range': 'bytes $sent-${end - 1}/$length',
            },
            contentType: 'application/octet-stream',
            followRedirects: false,
            validateStatus: (_) => true,
          ),
        );
        switch (response.statusCode) {
          case 200 || 201:
            onProgress?.call(length, length);
            return _idFrom(response);
          case 308:
            final next = _receivedBytes(response);
            if (next > sent) failures = 0;
            sent = next;
            continue;
          case 404 || 410:
            throw const StoreUnreachable('The upload was interrupted');
        }
        final reason = await _reason(response);
        if (reason.contains('storageQuotaExceeded')) throw const StoreFull();
        if (reason.contains('accessNotConfigured') ||
            reason.contains('SERVICE_DISABLED') ||
            reason.contains('it is disabled')) {
          throw const StoreFailure(
            'The Google Drive API is not enabled in your Google Cloud project yet. Enable it, wait '
            'a few minutes, and try again.',
          );
        }
        if (reason.contains('nsufficient')) {
          await _dropToken();
          throw const StoreFailure(
            'Google did not give Database access to Drive. Connect again and allow it.',
          );
        }
        _logger.info('Upload chunk: ${response.statusCode} $reason');
      } on DioException catch (e) {
        if (CancelToken.isCancel(e)) throw const TransferCancelled();
      }
      if (++failures >= _attempts) {
        throw const StoreUnreachable(_unreachable);
      }
      await Future<void>.delayed(_retryDelay * pow(2, failures - 1).toInt());

      // Ask how much arrived, and go on from there.
      try {
        final response = await _dio.put<Object?>(
          session,
          cancelToken: cancelToken,
          options: Options(
            headers: {
              Headers.contentLengthHeader: 0,
              'Content-Range': 'bytes */$length',
            },
            followRedirects: false,
            validateStatus: (_) => true,
          ),
        );
        if (response.statusCode == 200 || response.statusCode == 201) {
          return _idFrom(response);
        }
        if (response.statusCode == 308) sent = _receivedBytes(response);
      } on DioException catch (e) {
        if (CancelToken.isCancel(e)) throw const TransferCancelled();
      }
    }
  }

  static int _receivedBytes(Response<Object?> response) {
    final range = response.headers.value('range');
    return range == null ? 0 : int.parse(range.split('-').last) + 1;
  }

  static String _idFrom(Response<Object?> response) {
    final data = response.data;
    final map = data is String ? jsonDecode(data) : data;
    return (map as Map)['id'] as String;
  }

  @override
  Future<void> get(
    String ref,
    File target, {
    int offset = 0,
    int? length,
    TransferProgress? onProgress,
    TransferControl? control,
  }) async {
    final cancelToken = _cancelToken(control);
    final isRange = offset > 0 || length != null;
    final output = await target.open(mode: FileMode.write);
    try {
      var done = 0;
      for (var attempt = 1; ; attempt++) {
        final from = offset + done;
        if (length != null && done >= length) return;
        final response = await _send<ResponseBody>(
          'GET',
          '$_api/files/${Uri.encodeComponent(ref)}',
          query: {'alt': 'media'},
          headers: {
            if (isRange || done > 0)
              'Range':
                  'bytes=$from-${length == null ? '' : offset + length - 1}',
          },
          responseType: ResponseType.stream,
          cancelToken: cancelToken,
          accept: const {416},
        );
        final body = response.data!;
        if (response.statusCode == 416) {
          throw const StoreFailure(
            'Requested part is missing from Google Drive',
          );
        }
        int? rangeTotal;
        if (response.statusCode == 206) {
          final range = RegExp(
            r'^bytes (\d+)-(\d+)/(\d+)$',
          ).firstMatch(response.headers.value('content-range') ?? '');
          if (range == null ||
              int.parse(range[1]!) != from ||
              int.parse(range[2]!) !=
                  (length == null
                      ? int.parse(range[3]!) - 1
                      : offset + length - 1) ||
              int.parse(range[2]!) >= int.parse(range[3]!) ||
              (body.contentLength > 0 &&
                  body.contentLength != int.parse(range[2]!) - from + 1)) {
            throw const StoreFailure('Google Drive sent the wrong part');
          }
          rangeTotal = int.parse(range[2]!) + 1 - offset;
        } else if (response.statusCode != 200 || isRange) {
          throw const StoreFailure('Google Drive sent the wrong part');
        }
        if (response.statusCode == 200 && done > 0) {
          done = 0;
          await output.setPosition(0);
          await output.truncate(0);
        }
        final total =
            length ??
            rangeTotal ??
            (body.contentLength > 0 ? done + body.contentLength : null);
        try {
          await for (final chunk in body.stream) {
            if (total != null && done + chunk.length > total) {
              throw const StoreFailure(
                'Google Drive exceeded the requested length',
              );
            }
            await output.writeFrom(chunk);
            done += chunk.length;
            onProgress?.call(done, total ?? done);
          }
          if (total == null || done == total) return;
        } on StoreFailure {
          rethrow;
        } catch (e) {
          if (cancelToken?.isCancelled ?? false) {
            throw const TransferCancelled();
          }
          _logger.info('Download stopped at $done bytes', e);
        }
        if (attempt >= _attempts) {
          throw const StoreUnreachable(_unreachable);
        }
        await Future<void>.delayed(_retryDelay * pow(2, attempt - 1).toInt());
      }
    } finally {
      await output.close();
    }
  }

  @override
  Future<void> delete(List<String> refs) async {
    for (final ref in refs) {
      try {
        await _send<Object?>(
          'DELETE',
          '$_api/files/${Uri.encodeComponent(ref)}',
        );
      } on ObjectMissing {
        // Already gone.
      }
    }
  }

  @override
  Future<void> deleteAll() async {
    // The folder goes last, so that a failure half way can be tried again.
    for (final kind in ['index', 'file', 'folder']) {
      final files = await _find(
        "appProperties has { key='databaseApp' and value='$kind' }",
      );
      await delete([for (final file in files) file['id'] as String]);
    }
    _folder = null;
  }

  /// Access is not revoked, because Google may then hide the backup from the app for good.
  @override
  Future<void> signOut() async {
    _signedOut = true;
    await _dropToken();
  }

  @override
  void dispose() {
    _signedOut = true;
    _token = null;
    _dio.close(force: true);
  }
}
