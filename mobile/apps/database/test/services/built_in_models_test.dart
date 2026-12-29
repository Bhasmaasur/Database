import 'dart:io';

import 'package:database/services/built_in_models.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('OCR updates both installed graphs once and repairs missing files', () async {
    final dir = await Directory.systemTemp.createTemp('database-ocr-');
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (_) async => dir.path);
    addTearDown(() async {
      messenger.setMockMethodCallHandler(channel, null);
      await dir.delete(recursive: true);
    });

    const models = BuiltInModels.textRecognition;
    final files = {
      for (final entry in models.entries)
        entry.value: File(p.join(dir.path, 'assets', 'models', entry.key)),
    };
    for (final name in ['det.onnx', 'rec.onnx']) {
      final file = files[name]!;
      await file.parent.create(recursive: true);
      await file.writeAsString('previous revision');
    }

    await BuiltInModels.install(models);
    for (final entry in files.entries) {
      final source = File(p.join('assets', 'models', entry.key));
      expect(await entry.value.length(), await source.length());
    }
    final detector = files['det.onnx']!;
    await detector.setLastModified(DateTime.utc(2021));
    final timestamp = await detector.lastModified();
    await files['rec.onnx']!.delete();
    await BuiltInModels.install(models);
    expect(await detector.lastModified(), timestamp);
    expect(await files['rec.onnx']!.length(), await File('assets/models/rec.onnx').length());
    expect(dir.listSync(recursive: true).where((f) => f.path.endsWith('.partial')), isEmpty);
  });
}
