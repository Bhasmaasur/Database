import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault_secure_storage/secure_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const original = FlutterSecureStorage();
  final records = AndroidRecords(original);
  final data = <String, String>{};
  var fail = false;
  setUp(() {
    data.clear();
    fail = false;
    FlutterSecureStorage.setMockInitialValues({'token': 'previous'});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(AndroidRecords.channel, (
          MethodCall call,
        ) async {
          final key = call.arguments['key'] as String;
          switch (call.method) {
            case 'read':
              return data[key];
            case 'write':
              if (!fail) data[key] = call.arguments['value'] as String;
            case 'delete':
              data.remove(key);
          }
          return null;
        });
  });
  test(
    'legacy record survives failed verification, migrates on retry',
    () async {
      fail = true;
      await expectLater(records.read('token'), throwsStateError);
      expect(await original.read(key: 'token'), 'previous');
      fail = false;
      expect(await records.read('token'), 'previous');
      expect(await original.read(key: 'token'), isNull);
      expect(await AndroidRecords(original).read('token'), 'previous');
    },
  );
  test(
    'interrupted cleanup keeps newer record and logout cannot resurrect it',
    () async {
      data['token'] = 'newer';
      expect(await records.read('token'), 'newer');
      await Future.wait([
        records.write('token', 'new'),
        records.delete('token'),
      ]);
      expect(await records.read('token'), isNull);
      expect(await original.read(key: 'token'), isNull);
    },
  );
}
