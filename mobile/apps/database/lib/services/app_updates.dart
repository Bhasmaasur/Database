import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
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
  // Keep throttling in memory. A previous launch must never silence today's
  // first check. Retain a result until a visible route can actually show it.
  DateTime? _retryAt;
  AppRelease? _pending;
  Future<AppRelease?>? _checking;

  bool get automatic => prefs.getBool(_auto) ?? true;

  Future<void> toggle() async {
    await prefs.setBool(_auto, !automatic);
    _pending = null;
    _retryAt = null;
  }

  bool get hasPending => _pending != null;

  void presented(AppRelease release) {
    if (identical(_pending, release)) _pending = null;
  }

  Future<AppRelease?> check({bool manual = false}) {
    if (!manual && !automatic) return Future.value();
    if (!manual && (_retryAt?.isAfter(DateTime.now()) ?? false)) {
      return Future.value(_pending);
    }
    return _checking ??= _check().whenComplete(() => _checking = null);
  }

  Future<AppRelease?> _check() async {
    try {
      final result = await fetch(installed).timeout(const Duration(seconds: 20));
      _pending = automatic ? result : null;
      _retryAt = DateTime.now().add(const Duration(minutes: 1));
      return result;
    } catch (_) {
      _retryAt = DateTime.now().add(const Duration(seconds: 15));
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

/// Android owns transfers across route changes and process restarts.
class UpdateDownload {
  static const _channel = MethodChannel('app.database.vault/updates');

  Future<void> download(AppRelease release) =>
      _channel.invokeMethod<void>('download', {
        'version': release.version,
        'sha256': release.sha256,
        'size': release.size,
      });

  Future<({String state, AppRelease? release})> status() async {
    final data = await _channel.invokeMapMethod<String, dynamic>('status');
    final state = data?['state'] as String? ?? 'idle';
    return (
      state: state,
      release: state == 'ready'
          ? AppRelease._(data!['version'] as String, data['size'] as int,
              data['sha256'] as String)
          : null,
    );
  }

  Future<String> install(AppRelease release) async =>
      (await _channel.invokeMethod<String>('install', {
        'version': release.version,
        'sha256': release.sha256,
        'size': release.size,
      }))!;
}
