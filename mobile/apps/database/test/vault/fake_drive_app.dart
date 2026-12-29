import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Answers for the Android side of the Drive folder, with the habits of the real Drive app: a file
/// has another ID on every phone, and lists may be unfinished.
class FakeDriveApp {
  /// The folder in the cloud, by a number that the app never sees.
  final Map<int, ({String name, Uint8List bytes})> folder;
  final int phone;

  bool isInstalled = true;
  bool hasAccess = true;
  bool isOffline = false;
  bool isLoading = false;
  bool canCreate = true;
  bool isDrive = true;
  bool isPickerCancelled = false;
  bool rejectsWrites = false;
  final released = <String>[];
  final _cancelled = <String>{};

  FakeDriveApp({
    Map<int, ({String name, Uint8List bytes})>? folder,
    this.phone = 1,
  }) : folder = folder ?? {};

  static const _channel = MethodChannel('app.database.vault/drive_folder');

  void install() => TestDefaultBinaryMessengerBinding
      .instance
      .defaultBinaryMessenger
      .setMockMethodCallHandler(_channel, _handle);

  Iterable<String> get names => folder.values.map((file) => file.name);

  int _number(String id) {
    if (!id.startsWith('phone$phone-')) throw StateError('ID of another phone');
    return int.parse(id.split('-').last);
  }

  Future<void> _progress(String transfer, int done, int total) =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
            _channel.name,
            const StandardMethodCodec().encodeMethodCall(
              MethodCall('progress', {
                'transfer': transfer,
                'done': done,
                'total': total,
              }),
            ),
            (_) {},
          );

  Future<Object?> _handle(MethodCall call) async {
    final arguments = (call.arguments as Map?) ?? {};
    if (call.method == 'hasDriveApp') return isInstalled;
    if (call.method == 'pick') {
      if (isPickerCancelled) return null;
      return {
        'tree': 'content://drive/tree/1',
        'name': 'Database',
        'isDrive': isDrive,
        'canCreate': canCreate,
      };
    }
    if (!hasAccess) throw PlatformException(code: 'NO_ACCESS');
    switch (call.method) {
      case 'info':
        return {'name': 'Database', 'canCreate': canCreate};
      case 'list':
        return {
          'isLoading': isLoading,
          'files': [
            if (!isLoading)
              for (final MapEntry(:key, :value) in folder.entries)
                {
                  'id': 'phone$phone-$key',
                  'name': value.name,
                  'size': value.bytes.length,
                },
          ],
        };
      case 'write':
        if (rejectsWrites) throw PlatformException(code: 'FAILED');
        final bytes = await File(arguments['path'] as String).readAsBytes();
        final offset = arguments['offset'] as int;
        final length = arguments['length'] as int;
        final transfer = arguments['transfer'] as String;
        for (final done in [length ~/ 2, length]) {
          if (_cancelled.contains(transfer)) {
            throw PlatformException(code: 'CANCELLED');
          }
          await _progress(transfer, done, length);
          await Future<void>.delayed(Duration.zero);
        }
        final number = folder.keys.fold(0, max) + 1;
        folder[number] = (
          name: arguments['name'] as String,
          bytes: Uint8List.fromList(bytes.sublist(offset, offset + length)),
        );
        return 'phone$phone-$number';
      case 'read':
        final file = folder[_number(arguments['id'] as String)];
        if (isOffline || file == null) {
          throw PlatformException(code: 'NOT_FOUND');
        }
        final offset = arguments['offset'] as int;
        final length = arguments['length'] as int?;
        final part = file.bytes.sublist(
          offset,
          length == null ? null : offset + length,
        );
        await File(arguments['path'] as String).writeAsBytes(part);
        await _progress(
          arguments['transfer'] as String,
          part.length,
          part.length,
        );
      case 'delete':
        for (final id in arguments['ids'] as List) {
          folder.remove(_number(id as String));
        }
      case 'release':
        released.add(arguments['tree'] as String);
      case 'cancel':
        _cancelled.add(arguments['transfer'] as String);
      default:
        throw MissingPluginException(call.method);
    }
    return null;
  }
}
