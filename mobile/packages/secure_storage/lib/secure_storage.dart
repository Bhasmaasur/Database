import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

const _keychain = MethodChannel('app.database.vault.secure_storage/keychain');

extension CheckedSecureStorage on FlutterSecureStorage {
  Future<String?> readChecked({required String key}) {
    if (!Platform.isIOS) return read(key: key);
    return _keychain.invokeMethod<String>('read', {
      'key': key,
      ...iOptions.toMap(),
    });
  }

  Future<void> deleteChecked({required String key}) async {
    await delete(key: key);
    if (await readChecked(key: key) != null) {
      throw StateError('Secure storage delete failed: $key');
    }
  }
}

/// Keep legacy reads and migration in the same queue as sign-out.
class DeviceStorage {
  final FlutterSecureStorage legacy;
  final bool android;
  static const _channel = MethodChannel('app.database.vault/device_secrets');
  static Future<void> _tail = Future.value();

  DeviceStorage(this.legacy, {bool? android})
    : android = android ?? Platform.isAndroid;

  Future<T> _serial<T>(Future<T> Function() action) {
    final work = _tail.then((_) => action());
    _tail = work.then<void>((_) {}, onError: (Object _) {});
    return work;
  }

  Future<String?> _read(String key) =>
      _channel.invokeMethod<String>('read', {'key': key});

  Future<void> _put(String key, String value) async {
    await _channel.invokeMethod<void>('write', {'key': key, 'value': value});
    if (await _read(key) != value) throw StateError('Protected write failed');
  }

  Future<void> _forgetOld(String key) async {
    if (await legacy.containsKey(key: key)) {
      await legacy.deleteChecked(key: key);
    }
  }

  Future<String?> read({required String key}) => _serial(() async {
    if (!android) return legacy.readChecked(key: key);
    final current = await _read(key);
    if (current != null) {
      await _forgetOld(key);
      return current;
    }
    final old = await legacy.readChecked(key: key);
    if (old == null) return null;
    await _put(key, old);
    await legacy.deleteChecked(key: key);
    return old;
  });

  Future<void> write({required String key, required String? value}) {
    if (value == null) return delete(key: key);
    return _serial(() async {
      if (!android) return legacy.write(key: key, value: value);
      await _put(key, value);
      await _forgetOld(key);
    });
  }

  Future<void> delete({required String key}) => _serial(() async {
    if (!android) return legacy.deleteChecked(key: key);
    await _forgetOld(key);
    await _channel.invokeMethod<void>('delete', {'key': key});
    if (await _read(key) != null) throw StateError('Protected delete failed');
  });
}
