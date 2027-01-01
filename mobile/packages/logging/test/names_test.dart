import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault_logging/logging.dart';

void main() {
  test('no free text in support logs', () {
    const secret = 'private-sample';
    final options = RequestOptions(
      path: secret,
      headers: {'x-request-id': secret},
    );
    final failure = DioException(
      requestOptions: options,
      message: secret,
      response: Response(
        requestOptions: options,
        data: secret,
        statusCode: 403,
      ),
    );
    for (final error in [failure, StateError(secret)]) {
      final line = LogRecord(
        Level.WARNING,
        secret,
        secret,
        error,
        StackTrace.fromString(secret),
      ).toPrettyString(secret);
      expect(line, isNot(contains(secret)));
      expect(line, contains('WARNING'));
      if (error is DioException) expect(line, contains('403'));
    }
  });
  test('logs do not show the names of the shared packages', () {
    const lines = {
      '#1 upload (package:vault_crypto_api/src/a.dart:12)':
          '#1 upload (package:crypto_api/src/a.dart:12)',
      "Instance of 'VaultFile'": "Instance of 'File'",
      'dlopen failed: "libdatabase_frb.so"':
          'dlopen failed: "libdatabase_frb.so"',
      'at io.dbui.dbui_screen_cover.DbuiScreenCoverPlugin':
          'at io.dbui.screen_cover.ScreenCoverPlugin',
      '_saveToVault': '_saveToVault',
      'The user entered a wrong password in the Center':
          'The user entered a wrong password in the Center',
    };
    for (final MapEntry(key: line, value: expected) in lines.entries) {
      expect(SuperLogging.withoutPackagePrefix(line), expected);
    }
  });
}
