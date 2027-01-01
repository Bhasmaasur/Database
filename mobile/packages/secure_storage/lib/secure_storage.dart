import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

const _keychain = MethodChannel('app.database.vault.secure_storage/keychain');

extension CheckedSecureStorage on FlutterSecureStorage {
  Future<String?> readChecked({required String key}) {
    if (Platform.isAndroid) return AndroidRecords(this).read(key);
    if (!Platform.isIOS) return read(key: key);
    return _keychain.invokeMethod<String>('read', {
      'key': key,
      ...iOptions.toMap(),
    });
  }

  Future<void> deleteChecked({required String key}) async {
    if (Platform.isAndroid) return AndroidRecords(this).delete(key);
    await delete(key: key);
    if (await readChecked(key: key) != null) {
      throw StateError('Secure storage delete failed: $key');
    }
  }
}

extension PrivateWrite on FlutterSecureStorage {
  Future<void> writeChecked({required String key, required String? value}) {
    if (value == null) return deleteChecked(key: key);
    if (Platform.isAndroid) return AndroidRecords(this).write(key, value);
    return write(key: key, value: value);
  }
}

/// Serialise migration with updates and logout, including the legacy plugin calls.
class AndroidRecords {
  AndroidRecords(this.legacy);
  final FlutterSecureStorage legacy;
  static const channel = MethodChannel('app.database.vault/private_records');
  static Future<void> _tail = Future.value();

  Future<T> _run<T>(Future<T> Function() action) {
    final task = _tail.then((_) => action());
    _tail = task.then<void>((_) {}, onError: (Object _) {});
    return task;
  }

  Future<String?> _read(String key) =>
      channel.invokeMethod<String>('read', {'key': key});

  Future<void> _save(String key, String value) async {
    await channel.invokeMethod<void>('write', {'key': key, 'value': value});
    if (await _read(key) != value) {
      throw StateError('Private record not verified');
    }
  }

  Future<void> _retire(String key) async {
    if (!await legacy.containsKey(key: key)) return;
    await legacy.delete(key: key);
    if (await legacy.containsKey(key: key)) {
      throw StateError('Legacy record removal failed');
    }
  }

  Future<String?> read(String key) => _run(() async {
    final current = await _read(key);
    if (current != null) {
      await _retire(key);
      return current;
    }
    final previous = await legacy.read(key: key);
    if (previous != null) {
      await _save(key, previous);
      await _retire(key);
    }
    return previous;
  });

  Future<void> write(String key, String value) => _run(() async {
    await _save(key, value);
    await _retire(key);
  });

  Future<void> delete(String key) => _run(() async {
    await _retire(key);
    await channel.invokeMethod<void>('delete', {'key': key});
    if (await _read(key) != null) {
      throw StateError('Private record removal failed');
    }
  });
}
