"""Catch a missing Android vault loader in compiled releases before shipping.

Usage: python3 tool/check_android_apk.py path/to/database.apk
This is a packaging check. Also test cold launch and upgrade on Android.
"""
import sys
from zipfile import ZipFile


def check(path):
    errors = []
    with ZipFile(path) as archive:
        paths = set(archive.namelist())
        for abi in ('arm64-v8a', 'armeabi-v7a'):
            prefix = f'lib/{abi}/'
            for name in ('libapp.so', 'libflutter.so', 'libdatabase_frb.so', 'libsodium.so'):
                if prefix + name not in paths:
                    errors.append(f'Missing {prefix}{name}')
            if prefix + 'libapp.so' not in paths:
                continue
            code = archive.read(prefix + 'libapp.so')
            for symbol in (b'database_frb', b'libsodium.so', b'sodium_init', b'crypto_secretbox_easy'):
                if symbol not in code:
                    errors.append(f'{abi} missing Dart binding for {symbol.decode()}')
            bridge = prefix + 'libdatabase_frb.so'
            if bridge in paths:
                native = archive.read(bridge)
                if b'frb_get_rust_content_hash' not in native:
                    errors.append(f'{abi} native bridge entry point missing')
    if errors:
        raise SystemExit('\n'.join(errors))
    print('Android vault loader and bundled libraries present on both ABIs.')


if __name__ == '__main__':
    check(sys.argv[1])
