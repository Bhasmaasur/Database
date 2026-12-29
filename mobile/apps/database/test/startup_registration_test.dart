import 'package:vault_crypto_api/vault_crypto_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:database/main.dart' show nativeLogLabel, registerVaultCrypto;
import 'package:sodium_libs/sodium_libs.dart' show SodiumPlatform;

void main() {
  test('diagnostic labels use modules instead of native package names', () {
    expect(nativeLogLabel('vendor_ml::scan::page'), 'scan::page');
    expect(nativeLogLabel('vault_frb_lib::ocr'), 'ocr');
    expect(nativeLogLabel('vendor_ml'), 'native');
    expect(nativeLogLabel(''), 'native');
  });

  test('Android registers the vault loader before opening storage', () {
    registerVaultCrypto(android: true);
    expect(isCryptoApiRegistered, isTrue);
    expect(SodiumPlatform.instance.runtimeType.toString(), 'SodiumAndroid');
  });
}
