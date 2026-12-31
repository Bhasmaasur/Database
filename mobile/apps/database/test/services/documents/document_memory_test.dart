import 'dart:async';
import 'dart:typed_data';

import 'package:database/services/documents/document.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final memory = DocumentMemory.instance;
  tearDown(memory.clear);

  test(
    'a cached screen copy can supply a thumbnail but never an export',
    () async {
      await memory.use('42/view', () async => Uint8List.fromList([1]));
      expect(memory.forPreview(42), [1]);
      expect(memory[42], isNull);
      await memory.use('42', () async => Uint8List.fromList([2]));
      expect(memory[42], [2]);
      memory.forget(42);
      expect(memory.forPreview(42), isNull);
    },
  );

  test(
    'a late preview cannot repopulate the cache after logout or deletion',
    () async {
      for (final invalidate in [memory.clear, () => memory.forget(42)]) {
        final bytes = Completer<Uint8List>();
        final pending = memory.use('42', () => bytes.future);
        invalidate();
        bytes.complete(Uint8List.fromList([1]));
        await pending;
        expect(memory[42], isNull);
        await memory.use('42', () async => Uint8List.fromList([2]));
        expect(memory[42], [2]);
        memory.clear();
      }
    },
  );
}
