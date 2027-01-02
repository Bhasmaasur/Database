"""Rebuild the verified APK from CI payloads and public ZIP headers/signatures."""
import hashlib
import lzma
import struct
from pathlib import Path

original = Path('candidate/app-release.apk').read_bytes()
if hashlib.sha256(original).hexdigest() != 'e6cfebba4c56bb3847249e9be65ebee3b8287c05c5fad5d6f471218e6415b34b':
    raise ValueError('Unexpected APK')
patch = lzma.decompress(Path('release/public.xz').read_bytes())
pos = 0
with Path('Database-1.13.0.apk').open('wb') as output:
    while pos < len(patch):
        length, offset, count = struct.unpack_from('<III', patch, pos)
        pos += 12
        output.write(patch[pos:pos + length])
        pos += length
        output.write(original[offset:offset + count])
