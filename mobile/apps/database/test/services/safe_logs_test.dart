import 'package:flutter_test/flutter_test.dart';
import 'package:vault_logging/logging.dart';

void main() {
  test('private fields cannot enter log records or exports', () {
    final record = LogRecord(
      Level.WARNING,
      'Bearer example-secret',
      'example-secret',
      const FormatException('example-secret'),
      StackTrace.fromString('example-secret'),
    );
    final line = record.toPrettyString('example-secret');
    expect(line, isNot(contains('example-secret')));
    expect(line, contains('format error'));
    expect(line, contains('[WARNING]'));
  });
}
