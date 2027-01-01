#!/usr/bin/env python3
"""Run in a checkout or unpacked source archive with Python 3.11 or newer."""
import hashlib
import json
import re
import subprocess
import tomllib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
APP = ROOT / 'mobile/apps/database'
FIXTURE = APP / 'test/fixtures/Practice document.pdf'
issues = []


def check(ok, message):
    if not ok:
        issues.append(message)


def files():
    if (ROOT / '.git').exists():
        raw = subprocess.check_output(['git', 'ls-files', '-z'], cwd=ROOT)
        return [ROOT / n.decode() for n in raw.split(b'\0') if n]
    return [p for p in ROOT.rglob('*') if p.is_file()]


def toml(file):
    return tomllib.loads(file.read_text(encoding='utf-8'))


# Reject likely secrets without printing their values in CI output.
private = re.compile(
    rb'-----BEGIN (?:[A-Z0-9 ]+ )?PRIVATE KEY-----|'
    rb'gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{22,}|'
    rb'xox[baprs]-[a-zA-Z0-9-]{12,}|sk-(?:proj-)?[A-Za-z0-9_-]{30,}|'
    rb'(?i:(?:storePassword|keyPassword|client_secret|api[_-]?key|apiHash|access_token)'
    rb'''\s*[:=]\s*["'][a-zA-Z0-9_./+-]{16,}["'])|'''
    rb'AIza[\w-]{35}|AKIA[A-Z0-9]{16}|GOCSPX-[\w-]{28}|'
    rb'\b\d{8,12}:[\w-]{35}\b'
)
excluded = {'.jks', '.pfx', '.pem', '.p12', '.key', '.ks', '.keystore',
            '.db', '.sqlite', '.sqlite3', '.session', '.apk', '.aab', '.idsig'}
blocked = {'local.properties', 'key.properties', 'keystore.properties',
           'id_rsa', 'id_ed25519', 'service-account.json', 'google-services.json', 'googleservice-info.plist', 'credentials.json'}
paths = files()
for p in paths:
    rel = p.relative_to(ROOT)
    name = p.name.lower()
    if p.is_symlink() or not p.is_file():
        issues.append(f'Unexpected or missing file: {rel}')
        continue
    check(not (name in blocked or p.suffix.lower() in excluded or
               (name.startswith('.env') and name != '.env.example') or
               (name.endswith('.pdf') and p != FIXTURE) or
               (name.endswith('.zip') and p != APP / 'android/app/src/main/assets/speech.zip') or
               {'.dart_tool', 'build', 'target', '.gradle'} & set(rel.parts)),
          f'Private or generated file: {rel}')
    check(p.stat().st_size < 100 * 1024 * 1024, f'Large file: {rel}')
    if p.stat().st_size < 4 * 1024 * 1024:
        data = p.read_bytes()
        if b'\0' not in data:
            check(not private.search(data), f'Possible credential: {rel}')
for name in ['README.md', 'LICENSE', 'NOTICE.md', 'docs/RELEASE.md', 'mobile/pubspec.lock',
             'rust/Cargo.lock', 'mobile/apps/database/android/gradle/wrapper/gradle-wrapper.jar']:
    check(ROOT / name in paths, f'Missing file: {name}')

rust = ROOT / 'rust'
workspace = toml(rust / 'Cargo.toml')['workspace']
locked = {p['name'] for p in toml(rust / 'Cargo.lock')['package']}
for member in workspace['members']:
    crate = toml(rust / member / 'Cargo.toml')['package']['name']
    check(crate in locked, f'Crate absent from lockfile: {crate}')
for name, spec in workspace['dependencies'].items():
    if isinstance(spec, dict) and 'path' in spec:
        cfg = toml(rust / spec['path'] / 'Cargo.toml')
        check(cfg['package']['name'] == spec.get('package', name), f'Path mismatch: {name}')
for spec in (ROOT / 'mobile').rglob('pubspec.yaml'):
    if spec not in paths:
        continue
    for directory in re.findall(r'^\s*path:\s*(\.\.?/\S+)', spec.read_text(), re.M):
        check((spec.parent / directory / 'pubspec.yaml').resolve() in paths,
              f'Broken package path in {spec.relative_to(ROOT)}: {directory}')
locales = list((ROOT / 'mobile/packages/strings/lib/l10n/arb').glob('*.arb'))
check(bool(locales), 'No translations')
for file in locales:
    json.loads(file.read_text())
catalog = (rust / 'crates/ml/src/ocr/assets.rs').read_text()
for name in ['det.onnx', 'rec.onnx', 'cls.onnx', 'ppocrv5_dict.txt']:
    path = APP / 'assets/models' / name
    digest = hashlib.sha256(path.read_bytes()).hexdigest()
    check(digest in catalog, f'OCR catalogue mismatch: {name}')
check(FIXTURE in paths and b'SYNTHETIC TEST FILE' in FIXTURE.read_bytes(),
      'Missing synthetic PDF fixture')
if issues:
    raise SystemExit('\n'.join(issues))
print(f'Checked {len(paths)} files, {len(locales)} locales, {len(workspace["members"])} Rust crates and four OCR assets.')
