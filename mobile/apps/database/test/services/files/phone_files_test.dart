import 'dart:io';

import 'package:database/services/files/phone_files.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../../test_utils/configuration_test_util.dart';

void main() {
  const channel = MethodChannel('app.database.vault/phone_files');
  late Directory root;
  final calls = <MethodCall>[];
  Object? Function(MethodCall call) answer = (_) => null;

  setUp(() async {
    root = await setupDatabaseConfigurationForTest('phone_files');
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return answer(call);
        });
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    clearDatabaseConfigurationTestHandlers();
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('fetches a picked file only when it is needed', () async {
    answer = (call) {
      final arguments = call.arguments as Map?;
      if (call.method == 'pick') {
        return [
          for (var i = 0; i < 100; i++)
            {'uri': 'content://files/$i', 'name': 'Same name.txt'},
        ];
      }
      File(arguments!['path'] as String)
        ..createSync(recursive: true)
        ..writeAsStringSync(arguments['uri'] as String);
      return null;
    };

    final files = await PhoneFiles.instance.pick();
    expect(files, hasLength(100));
    expect({for (final file in files) file.path}, hasLength(100));
    expect(files.any((file) => file.existsSync()), isFalse);

    await PhoneFiles.instance.prepare(files[7]);
    expect(p.basename(files[7].path), 'Same name.txt');
    expect(files[7].readAsStringSync(), 'content://files/7');
    expect(files.where((file) => file.existsSync()), hasLength(1));

    await PhoneFiles.instance.discard(files[7]);
    expect(files.any((file) => file.existsSync()), isFalse);
  });

  test('mixed shares preserve text and links and defer file reads', () async {
    const link = 'https://example.org/path?a=1&b=%20#frag';
    const note = '  नमस्ते 👋\nnext line  ';
    answer = (call) => call.method == 'takeShared'
        ? [
            {'uri': 'content://files/1', 'name': 'image.svg'},
            {'text': note, 'extension': 'txt'},
            {'text': link, 'extension': 'txt'},
            {'text': '<p>Hello</p>', 'extension': 'html'},
          ]
        : null;
    final phone = PhoneFiles.instance;
    final batch = await phone.takeShared();
    expect(batch, hasLength(4));
    expect(batch.any((file) => file.existsSync()), isFalse);
    expect(phone.sourceOf(batch.first), 'content://files/1');
    expect(p.basename(batch[2].path), startsWith('Link '));
    for (final file in batch.skip(1)) {
      expect(phone.sourceOf(file), isNull);
      await phone.prepare(file);
      await phone.prepare(file);
    }
    expect(batch[1].readAsStringSync(), note);
    expect(batch[2].readAsStringSync(), link);
    expect(batch[3].readAsStringSync(), '<p>Hello</p>');
    expect(p.extension(batch[2].path), '.txt');
    expect(p.extension(batch[3].path), '.html');
    expect(calls.single.method, 'takeShared');
    for (final file in batch) {
      await phone.discard(file);
      expect(file.existsSync(), isFalse);
    }
  });

  test('cancelled shared text is discarded before any write', () async {
    answer = (_) => [
      {'text': 'Private note'},
    ];
    final phone = PhoneFiles.instance;
    final file = (await phone.takeShared()).single;
    await phone.discard(file);
    await phone.prepare(file);
    expect(file.existsSync(), isFalse);
  });

  test('says why a file cannot be uploaded', () async {
    answer = (call) => call.method == 'pick'
        ? [
            {'uri': 'content://files/1', 'name': 'a'},
          ]
        : throw PlatformException(code: 'NO_SPACE');
    final file = (await PhoneFiles.instance.pick()).single;
    await expectLater(
      PhoneFiles.instance.prepare(file),
      throwsA(
        isA<PhoneFilesException>().having(
          (e) => e.message,
          'message',
          contains('out of space'),
        ),
      ),
    );
  });

  test('keeps the screen on until the last transfer is done', () async {
    answer = (_) => null;
    PhoneFiles.instance
      ..keepAwake(true)
      ..keepAwake(true)
      ..keepAwake(false);
    expect([for (final call in calls) call.arguments], [true]);
    PhoneFiles.instance.keepAwake(false);
    expect([for (final call in calls) call.arguments], [true, false]);
  });
}
