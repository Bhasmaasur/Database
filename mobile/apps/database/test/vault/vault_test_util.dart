import 'dart:ffi';
import 'dart:io';

import 'package:vault_crypto_api/vault_crypto_api.dart';
import 'package:vault_crypto_dart_adapter/vault_crypto_dart_adapter.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:database/vault/remote_store.dart';
import 'package:path/path.dart' as p;
import 'package:sodium/sodium.dart' show SodiumInit;
import 'package:sodium/sodium_sumo.dart';
import 'package:sodium_libs/sodium_libs_sumo.dart' show SodiumPlatform;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _HostSodium extends SodiumPlatform {
  static DynamicLibrary _open() => DynamicLibrary.open('libsodium.so.23');

  @override
  Future<Sodium> loadSodium() => SodiumInit.init(_open);

  @override
  Future<SodiumSumo> loadSodiumSumo() => SodiumSumoInit.init(_open);

  @override
  String get updateHint => '';
}

/// Real encryption and a real database, on the machine that runs the tests.
Future<void> useHostLibraries() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  SodiumPlatform.instance = _HostSodium();
  registerCryptoApi(const VaultCryptoDartAdapter());
  await CryptoUtil.init();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
}

final secureStorage = <String, String>{};

void mockSecureStorage() {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
        (call) async {
          final arguments = (call.arguments as Map?) ?? {};
          final key = arguments['key'] as String?;
          switch (call.method) {
            case 'read':
              return secureStorage[key];
            case 'write':
              secureStorage[key!] = arguments['value'] as String;
            case 'delete':
              secureStorage.remove(key);
            case 'readAll':
              return secureStorage;
          }
          return null;
        },
      );
}

/// A cloud account in memory, that phones can share.
class FakeCloud {
  final objects = <String, ({String name, Uint8List bytes})>{};
  int _next = 0;
  bool isOffline = false;

  /// Goes offline by itself after this many uploads.
  int? uploadsUntilOffline;
  bool isSignedOut = false;

  List<String> names(bool Function(String name) test) => [
    for (final object in objects.values)
      if (test(object.name)) object.name,
  ];
}

class FakeStore implements RemoteStore {
  final FakeCloud cloud;
  final String accountID;

  /// Whether listings are partial, as in Telegram, or complete, as in Drive.
  final bool isIncremental;

  @override
  final int maxObjectSize;

  @override
  final Duration deleteDelay;

  int uploads = 0;

  FakeStore(
    this.cloud, {
    this.accountID = 'fake:1',
    this.isIncremental = true,
    this.kind = StoreKind.telegram,
    this.maxObjectSize = 1 << 20,
    this.deleteDelay = Duration.zero,
  });

  void _check() {
    if (cloud.isOffline) throw const StoreUnreachable('offline');
    if (cloud.isSignedOut) throw const StoreSignedOut();
  }

  @override
  final StoreKind kind;

  @override
  Future<StoreAccount> account() async {
    _check();
    return StoreAccount(id: accountID, label: '+15555550100');
  }

  @override
  Future<RemoteListing> listIndex(String? cursor) async {
    _check();
    final after = isIncremental ? int.parse(cursor ?? '0') : 0;
    final found = [
      for (final MapEntry(:key, :value) in cloud.objects.entries)
        if (int.parse(key) > after && ObjectNames.isIndex(value.name))
          RemoteObject(ref: key, name: value.name, size: value.bytes.length),
    ];
    return RemoteListing(
      found,
      cursor: '${cloud._next}',
      isComplete: after == 0,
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
    _check();
    uploads++;
    final bytes = await source.readAsBytes();
    final ref = '${++cloud._next}';
    cloud.objects[ref] = (
      name: name,
      bytes: Uint8List.sublistView(bytes, offset, offset + length),
    );
    if (cloud.uploadsUntilOffline case final left?) {
      cloud.uploadsUntilOffline = left - 1;
      if (left <= 1) cloud.isOffline = true;
    }
    onProgress?.call(length, length);
    return ref;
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
    _check();
    final object = cloud.objects[ref] ?? (throw const ObjectMissing());
    final end = length == null ? object.bytes.length : offset + length;
    await target.writeAsBytes(object.bytes.sublist(offset, end));
  }

  @override
  Future<void> delete(List<String> refs) async {
    _check();
    refs.forEach(cloud.objects.remove);
  }

  @override
  Future<void> deleteAll() async => cloud.objects.clear();

  @override
  Future<void> signOut() async {}

  @override
  void dispose() {}
}

Future<Directory> temporaryDirectory() async {
  final directory = await Directory.systemTemp.createTemp('vault_test_');
  addTearDown(() => directory.delete(recursive: true));
  return directory;
}

String inDirectory(Directory directory, String name) =>
    p.join(directory.path, name);
