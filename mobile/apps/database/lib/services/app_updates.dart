import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _repository = 'Bhasmaasur/Database';

/// Only a published stable release, with a single version-matched APK.
class AppRelease {
  const AppRelease._(this.version, this.size, this.sha256);

  final String version;
  final int size;
  final String sha256;
  Uri get url => Uri.https(
    'github.com',
    '/$_repository/releases/download/v$version/Database-$version.apk',
  );

  static final _version = RegExp(
    r'^(0|[1-9]\d{0,8})\.(0|[1-9]\d{0,8})\.(0|[1-9]\d{0,8})$',
  );
  static final _digest = RegExp(r'^sha256:[a-f0-9]{64}$');

  static AppRelease? newer(Map<String, dynamic> release, String installed) {
    if (release['draft'] != false || release['prerelease'] != false) {
      return null;
    }
    final tag = release['tag_name'] as String;
    if (!tag.startsWith('v')) throw const FormatException('Invalid release');
    final version = tag.substring(1);
    if (!_version.hasMatch(version) || !_version.hasMatch(installed)) {
      throw const FormatException('Invalid version');
    }
    final next = version.split('.').map(int.parse).toList();
    final current = installed.split('.').map(int.parse).toList();
    for (var i = 0; i < 3; ++i) {
      if (next[i] < current[i]) return null;
      if (next[i] > current[i]) break;
      if (i == 2) return null;
    }
    final apk = (release['assets'] as List).whereType<Map>().singleWhere(
      (item) =>
          item['name'] == 'Database-$version.apk' &&
          item['state'] == 'uploaded',
    );
    final size = apk['size'] as int;
    final digest = apk['digest'] as String;
    if (!_digest.hasMatch(digest) || size <= 0 || size > 1024 * 1024 * 1024) {
      throw const FormatException('Invalid APK metadata');
    }
    return AppRelease._(version, size, digest.substring(7));
  }
}

class AppUpdates {
  AppUpdates(this.prefs, this.installed, {this.fetch = _latest});

  final SharedPreferences prefs;
  final String installed;
  final Future<AppRelease?> Function(String) fetch;
  static const _auto = 'updates.auto';
  static const _next = 'updates.next.v2';
  static const _later = 'updates.later';
  static const _until = 'updates.until';
  static const _interval = Duration(hours: 1);
  AppRelease? _pending;
  DateTime? _fetched;
  static const _day = Duration(days: 1);
  Future<AppRelease?>? _checking;

  bool get automatic => prefs.getBool(_auto) ?? true;
  Future<void> toggle() async {
    await prefs.setBool(_auto, !automatic);
    if (automatic) await prefs.remove(_next);
  }

  // Finding an update is not the same as showing it. Never start a cooldown
  // for a release that arrived while Home was covered or the app was paused.
  Future<AppRelease?> check({bool manual = false}) async {
    if (!manual && !automatic) return null;
    final now = DateTime.now();
    final wait = (prefs.getInt(_next) ?? 0) - now.millisecondsSinceEpoch;
    if (!manual && _checking == null) {
      final age = _fetched == null ? null : now.difference(_fetched!);
      if (_pending != null &&
          age != null &&
          !age.isNegative &&
          age < _interval) {
        return _pending;
      }
      if (wait > 0 && wait <= _interval.inMilliseconds) return null;
    }
    final result = await (_checking ??= _check().whenComplete(
      () => _checking = null,
    ));
    if (!manual && (!automatic || _snoozed(result))) return null;
    return result;
  }

  bool _snoozed(AppRelease? release) {
    if (release == null || prefs.getString(_later) != release.version) {
      return false;
    }
    final remaining =
        (prefs.getInt(_until) ?? 0) - DateTime.now().millisecondsSinceEpoch;
    return remaining > 0 && remaining <= _day.inMilliseconds;
  }

  Future<void> presented(AppRelease release) async {
    _pending = null;
    final now = DateTime.now();
    await prefs.setString(_later, release.version);
    await prefs.setInt(_until, now.add(_day).millisecondsSinceEpoch);
    await prefs.setInt(_next, now.add(_interval).millisecondsSinceEpoch);
  }

  Future<AppRelease?> _check() async {
    try {
      final result = await fetch(
        installed,
      ).timeout(const Duration(seconds: 20));
      final now = DateTime.now();
      _fetched = now;
      _pending = _snoozed(result) ? null : result;
      if (_pending == null) {
        await prefs.setInt(_next, now.add(_interval).millisecondsSinceEpoch);
      } else {
        await prefs.remove(_next);
      }
      return result;
    } catch (_) {
      await prefs.setInt(
        _next,
        DateTime.now().add(const Duration(minutes: 10)).millisecondsSinceEpoch,
      );
      rethrow;
    }
  }

  // A dedicated unauthenticated client never sends vault headers to GitHub.
  static Future<AppRelease?> _latest(String installed) async {
    final client = HttpClient()
      ..userAgent = 'Database-Android'
      ..connectionTimeout = const Duration(seconds: 8);
    try {
      final request = await client.getUrl(
        Uri.https('api.github.com', '/repos/$_repository/releases/latest'),
      );
      request.followRedirects = false;
      request.headers.set(
        HttpHeaders.acceptHeader,
        'application/vnd.github+json',
      );
      final response = await request.close().timeout(
        const Duration(seconds: 10),
      );
      if (response.statusCode == 404) return null; // No stable releases yet.
      if (response.statusCode != 200) {
        throw const HttpException('Release check failed');
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(const Duration(seconds: 8))) {
        if (bytes.length + chunk.length > 1024 * 1024) {
          throw const FormatException();
        }
        bytes.add(chunk);
      }
      return AppRelease.newer(
        jsonDecode(utf8.decode(bytes.takeBytes())) as Map<String, dynamic>,
        installed,
      );
    } finally {
      client.close(force: true);
    }
  }
}

/// Stream into private cache with backpressure. Only the Android host can
/// approve the complete APK for handoff to the package installer.
class UpdateDownload {
  static const _channel = MethodChannel('app.database.vault/updates');
  HttpClient? _client;
  bool _cancelled = false;

  void cancel() {
    _cancelled = true;
    _client?.close(force: true);
  }

  static bool trusted(Uri uri) =>
      uri.scheme == 'https' &&
      uri.port == 443 &&
      uri.userInfo.isEmpty &&
      const {
        'github.com',
        'release-assets.githubusercontent.com',
        'objects.githubusercontent.com',
      }.contains(uri.host);

  Future<void> download(AppRelease release, void Function(int) progress) async {
    final root = await getTemporaryDirectory();
    final directory = await Directory(
      '${root.path}/updates',
    ).create(recursive: true);
    final target = File('${directory.path}/${release.sha256}.apk');
    if (await target.exists() && await target.length() == release.size) return;
    final partial = File('${target.path}.part');
    if (_cancelled) return;
    final client = _client = HttpClient()
      ..userAgent = 'Database-Android'
      ..autoUncompress = false
      ..connectionTimeout = const Duration(seconds: 15);
    const timeout = Duration(seconds: 30);
    try {
      var uri = release.url;
      for (var redirects = 0; redirects <= 4 && trusted(uri); ++redirects) {
        final request = await client.getUrl(uri);
        request.followRedirects = false;
        final response = await request.close().timeout(timeout);
        if (response.isRedirect) {
          uri = uri.resolve(
            response.headers.value(HttpHeaders.locationHeader)!,
          );
          await response.drain<void>().timeout(timeout);
          continue;
        }
        if (response.statusCode != 200 ||
            (response.contentLength >= 0 &&
                response.contentLength != release.size)) {
          throw const HttpException('Unexpected APK response');
        }
        final output = await partial.open(mode: FileMode.write);
        var received = 0;
        var percent = -1;
        try {
          await for (final bytes in response.timeout(timeout)) {
            if (_cancelled) return;
            received += bytes.length;
            if (received > release.size) {
              throw const FormatException('Oversized APK');
            }
            await output.writeFrom(bytes);
            final next = received * 100 ~/ release.size;
            if (percent != next) progress(percent = next);
          }
        } finally {
          await output.close();
        }
        if (_cancelled) return;
        if (received != release.size) {
          throw const FormatException('Incomplete APK');
        }
        await partial.rename(target.path);
        return;
      }
      throw const HttpException('Unexpected download redirect');
    } finally {
      client.close(force: true);
      if (await partial.exists()) await partial.delete();
    }
  }

  Future<String> install(AppRelease release) async =>
      (await _channel.invokeMethod<String>('install', {
        'version': release.version,
        'sha256': release.sha256,
        'size': release.size,
      }))!;
}
