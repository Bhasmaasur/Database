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
        import hashlib
        model = "assets/flutter_assets/assets/models/watermark-v1.onnx"
        if model not in paths or hashlib.sha256(archive.read(model)).hexdigest() != (
                "c9535ab7449cc566c0a9509017db34644813af5fba59af0998e4194433c1a832"):
            errors.append("Missing or changed watermark model")
        cleanup = "assets/flutter_assets/assets/models/cleanup-20m-v2.onnx"
        if cleanup not in paths or hashlib.sha256(archive.read(cleanup)).hexdigest() != (
                "39fdf27282999d5f24a7598037ac07d8ac43be1c37bc806721cd9b7e6c20c16f"):
            errors.append("Missing or changed cleanup classifier")
        for abi in ('arm64-v8a', 'armeabi-v7a'):
            prefix = f'lib/{abi}/'
            for name in ('libapp.so', 'libflutter.so', 'libmupdf_java.so', 'libdatabase_frb.so', 'libsodium.so',
                         'libonnxruntime.so', 'libonnxruntime4j_jni.so'):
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
