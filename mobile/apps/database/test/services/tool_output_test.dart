import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:database/services/files/working_copies.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'removing a tool report keeps the PDF until the last reader closes',
    () async {
      final root = await Directory.systemTemp.createTemp('database-tool-');
      const channel = MethodChannel('plugins.flutter.io/path_provider');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (_) async => root.path);
      addTearDown(() async {
        messenger.setMockMethodCallHandler(channel, null);
        await root.delete(recursive: true);
      });
      final job = await Directory(
        '${root.path}/picked/job',
      ).create(recursive: true);
      final pdf = await File('${job.path}/out.pdf').writeAsString('result');
      final report = await File('${pdf.path}.txt').writeAsString('report');
      await deleteWorkingCopy(report);
      expect(await report.exists(), isFalse);
      expect(await pdf.readAsString(), 'result');
      await deleteWorkingCopy(pdf);
      expect(await job.exists(), isFalse);
    },
  );
}
