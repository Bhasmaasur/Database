import 'dart:async';
import 'dart:io';

import 'package:database/services/files/working_copies.dart';
import 'package:flutter/services.dart';
import 'package:logging/logging.dart';
import 'package:vault_base/models/user_facing_error.dart';

/// The user's files elsewhere on the phone: those picked or shared to be saved in this app, and
/// those downloaded from it.
///
/// Such a file is only pointed to until its turn comes to be uploaded. So any number of files can
/// be picked at once, and only the ones being uploaded take up space for a moment.
class PhoneFiles {
  PhoneFiles._();

  static final PhoneFiles instance = PhoneFiles._();

  static const _channel = MethodChannel('app.database.vault/phone_files');

  final _logger = Logger('PhoneFiles');

  /// Where the content is, by the path that it gets when it is needed.
  final Map<String, String> _sources = {};
  final Map<String, String> _sharedText = {};
  int _awake = 0;

  /// Lets the user pick any number of files. They do not exist before [prepare].
  Future<List<File>> pick() => _files('pick');

  /// Files that another app shared with this one since the last time.
  Future<List<File>> takeShared() => _files('takeShared');

  /// Calls [onShared] whenever [takeShared] has something new.
  void listen(void Function() onShared) =>
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'shared') onShared();
      });

  void stopListening() => _channel.setMethodCallHandler(null);

  Future<List<File>> _files(String method) async {
    final found = await _channel.invokeListMethod<Map<Object?, Object?>>(
      method,
    );
    return [
      for (final file in found ?? const <Map<Object?, Object?>>[])
        if (file['text'] case final String text)
          _registerText(text, html: file['extension'] == 'html')
        else
          _register(file['uri']! as String, file['name']! as String),
    ];
  }

  File _registerText(String text, {required bool html}) {
    final url = Uri.tryParse(text.trim());
    final link =
        url != null &&
        (url.isScheme('https') || url.isScheme('http')) &&
        url.host.isNotEmpty &&
        !text.trim().contains(RegExp(r'\s'));
    final label = html
        ? 'Shared HTML'
        : link
        ? 'Link'
        : 'Shared text';
    final stamp = DateTime.now().toIso8601String().replaceAll(':', '-');
    final path = newUploadPath("$label $stamp.${html ? 'html' : 'txt'}");
    _sharedText[path] = text;
    return File(path);
  }

  File _register(String uri, String name) {
    final path = newUploadPath(name);
    _sources[path] = uri;
    return File(path);
  }

  /// Where the content of a picked file is, before [prepare].
  String? sourceOf(File file) => _sources[file.path];

  /// Makes sure that a picked file can be read.
  Future<void> prepare(File file) async {
    final text = _sharedText[file.path];
    if (text != null) {
      try {
        await file.parent.create(recursive: true);
        await file.writeAsString(text);
        _sharedText.remove(file.path);
      } on FileSystemException catch (e) {
        await deleteWorkingCopy(file);
        if (e.osError?.errorCode == 28) {
          throw const PhoneFilesException.noSpace();
        }
        rethrow;
      }
      return;
    }
    final source = _sources[file.path];
    if (source == null || await file.exists()) return;
    try {
      await _channel.invokeMethod<void>('fetch', {
        'uri': source,
        'path': file.path,
      });
    } on PlatformException catch (e) {
      _logger.warning('Could not fetch a picked file', e);
      throw switch (e.code) {
        'NO_SPACE' => const PhoneFilesException.noSpace(),
        _ => const PhoneFilesException(
          'A file could not be read. It may have been moved or deleted.',
        ),
      };
    }
  }

  /// Frees the space of a file that is no longer needed. The user's own file stays where it is.
  Future<void> discard(File file) async {
    _sources.remove(file.path);
    _sharedText.remove(file.path);
    await deleteWorkingCopy(file);
  }

  /// Asks where to save a file. Returns false when the user cancels.
  Future<bool> save(File file, String name) async =>
      await _channel.invokeMethod<bool>('save', {
        'path': file.path,
        'name': name,
      }) ??
      false;

  /// Puts files into a folder of the phone's downloads. Returns false on phones where each file
  /// needs to be asked for.
  Future<bool> saveAll(
    Map<File, String> files, {
    required String folder,
  }) async =>
      await _channel.invokeMethod<bool>('saveAll', {
        'files': {
          for (final MapEntry(:key, :value) in files.entries) key.path: value,
        },
        'folder': folder,
      }) ??
      false;

  /// Keeps the screen on, because phones stop an app soon after the screen turns off. Every call
  /// with true needs one with false.
  void keepAwake(bool on) {
    final wasAwake = _awake > 0;
    _awake += on ? 1 : -1;
    if (_awake < 0) _awake = 0;
    if (wasAwake == _awake > 0) return;
    unawaited(
      _channel.invokeMethod<void>('keepAwake', on).catchError((Object e) {
        _logger.fine('Could not keep the screen on', e);
      }),
    );
  }
}

class PhoneFilesException implements UserFacingError {
  @override
  final String message;

  const PhoneFilesException(this.message);

  const PhoneFilesException.noSpace()
    : message =
          'This phone is out of space. A file needs some free space for a moment while it is '
          'uploaded.';

  @override
  String toString() => message;
}
