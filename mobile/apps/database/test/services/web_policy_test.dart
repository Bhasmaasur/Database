import 'package:database/services/web_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('allow secure websites and ordinary searches', () {
    expect(webDestination('example.org/a')?.scheme, 'https');
    expect(
      webDestination('blue mountains')?.queryParameters['q'],
      'blue mountains',
    );
  });
  test('reject insecure or private links without sending them to search', () {
    for (final link in [
      'http://example.com',
      'HTTP://example.com',
      'file:///private',
      'javascript:alert(1)',
      'content://any/doc',
      'https://u:p@example.org',
      'intent://example.org',
      '//example.org',
    ]) {
      expect(webDestination(link), isNull, reason: link);
    }
  });
}
