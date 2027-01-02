"""Static Android configuration checks. Also test the merged APK on a device."""
from pathlib import Path
from xml.etree import ElementTree as ET

root = Path(__file__).resolve().parents[1]
main = root / 'mobile/apps/database/android/app/src/main'
xml = main / 'res/xml'
attr = '{http://schemas.android.com/apk/res/android}'
app = ET.parse(main / 'AndroidManifest.xml').find('application')
assert app.get(attr+'allowBackup') == app.get(attr+'fullBackupContent') == 'false'
assert app.get(attr+'dataExtractionRules') == '@xml/data_extraction_rules'
rules = ET.parse(xml / 'data_extraction_rules.xml')
for method in ('cloud-backup', 'device-transfer'):
    entries = rules.find(method)
    assert {x.get('domain') for x in entries if x.tag == 'exclude' and x.get('path') == '.'} == {
        'root', 'file', 'database', 'sharedpref', 'external',
        'device_root', 'device_file', 'device_database', 'device_sharedpref'}
assert app.get(attr+'usesCleartextTraffic') == 'false'
network = ET.parse(xml / 'network_security_config.xml')
assert network.find('base-config').get('cleartextTrafficPermitted') == 'false'
assert [el.text for el in network.findall('.//domain')] == ['127.0.0.1']
assert [el.get('src') for el in network.findall('.//certificates')] == ['system']
assert [a.get(attr+'name') for a in app if a.get(attr+'exported') == 'true'] == ['.MainActivity']
assert app.find('provider').get(attr+'exported') == 'false'
assert [(el.tag, el.get('path')) for el in ET.parse(xml / 'file_paths.xml').getroot()] == [
    ('cache-path', 'cache/open_handoff/'), ('cache-path', 'updates/')]
native = main / 'kotlin/app/database/vault'
installer = (native / 'UpdateInstaller.kt').read_text()
for required in ('ReleaseIdentity.matches(certificate.toByteArray())', 'sha256(apk) == digest',
                 'code(update) > code(current)', 'signers(update) == trusted',
                 'update.packageName == activity.packageName',
                 'update.versionName == version', 'FLAG_GRANT_READ_URI_PERMISSION'):
    assert required in installer
web = (native / 'pdf/WebPageView.kt').read_text()
assert 'handler.cancel()' in web and 'handler.proceed()' not in web
assert 'addJavascriptInterface' not in web and 'allowContentAccess = false' in web
assert 'MIXED_CONTENT_NEVER_ALLOW' in web and 'allowFileAccess = false' in web
assert 'FLAG_SECURE' in (native / 'MainActivity.kt').read_text()
assert 'FLAG_GRANT_WRITE_URI_PERMISSION' not in (native / 'FileOpener.kt').read_text()
gradle = (main.parents[1] / 'build.gradle').read_text()
assert 'com.artifex.mupdf:fitz:' not in gradle
assert "new File(fitz, 'Android.mk')" in gradle
assert "sourceSets.main.java.srcDir new File(fitz, 'src')" in gradle
print('Android source configuration checks passed')

host = (native / 'MainActivity.kt').read_text()
assert 'android.content.extra.IS_SENSITIVE' in host
assert 'primaryClipDescription?.label?.toString() == label' in host
assert 'clipboard.clearPrimaryClip()' in host
lib = main.parents[3] / 'lib'
account = (lib / 'services/configuration.dart').read_text()
assert account.index('vault.flush()') < account.index('Vault.instance.disconnect(')
assert 'if (pending > 0) throw PendingChangesException' in account
assert 'await _vault.disconnect()' not in (lib / 'vault/vault_accounts_client.dart').read_text()

pages = (lib / 'pages/page_store.dart').read_text()
assert 'if (afterDeletion) await _draftFolder()' in pages
assert 'folder.list(followLinks: false).isEmpty' in pages
assert 'hasDrafts: PageStore.instance.hasLocalDrafts' in account

vault = (lib / 'vault/vault.dart').read_text()
restore = vault[vault.index('Future<void> restore('):vault.index('Future<void> _keep(')]
assert '_db.clear(' not in restore and 'prior.sameVault(keys)' in restore
assert '_db.clear(' not in vault[vault.index('Future<int> create('):vault.index('Future<void> prepareBackup(')]

assert 'await _db.conflictCount() > 0' in vault

auth = (root / 'mobile/packages/lock_screen/lib/local_authentication_service.dart').read_text()
assert auth.split('Future<bool> requestVaultAuthForLockScreen')[0].rstrip().endswith('return false;\n  }')
assert (lib / 'ui/settings/pages/account_settings_page.dart').read_text().count('useDebugAuthCache: false') == 3

for file in [lib / 'ui/components/recovery_key_sheet.dart', root / 'mobile/packages/accounts/lib/pages/recovery_key_page.dart']:
    assert 'copyPrivateText(recoveryKey)' in file.read_text()
    assert 'withRecoveryExport(' in file.read_text()
    assert 'Clipboard.setData' not in file.read_text()

assert "throw StateError('Draft key unavailable')" in pages
assert '_unsaved.add(id)' in pages and '_unsaved.remove(id)' in pages

sync = (lib / 'vault/vault_sync.dart').read_text()
assert sync.count('verify: true') >= 2
assert 'listEquals(await _download(store, ref), bytes)' in sync

drive = (lib / 'vault/stores/drive_store.dart').read_text()
assert "destination.host != 'www.googleapis.com'" in drive
assert "response.headers.value('content-range')" in drive

telegram = (lib / 'vault/stores/telegram_store.dart').read_text()
assert telegram.index('await onSessionChanged!(session)') < telegram.index('_savedSession = session;')
assert '_sessionWrites.synchronized' in telegram

base = (root / 'mobile/packages/configuration/lib/base_configuration.dart').read_text()
assert base.index('read(key: emailKey) != email') < base.index('_preferences.remove(emailKey)')
assert '_preferences.setString(emailKey,' not in base

import tomllib
packages = tomllib.loads((root / 'rust/Cargo.lock').read_text())['package']
assert all(p['version'] != '5.4.1' for p in packages if p['name'] == 'event-listener')

cleanup = (lib / 'services/files/working_copies.dart').read_text()
assert "name.startsWith('database_ocr_')" in cleanup and "name.startsWith('recovery_')" in cleanup

import hashlib
android = main.parents[2]
assert hashlib.sha256((android / 'gradle/wrapper/gradle-wrapper.jar').read_bytes()).hexdigest() == '621008afc4f5d59357fcf06ffa644dd5aade5e091bdc363742710445f73cdaf8'
assert hashlib.sha256((android / 'app/libs/tesseract4android-4.8.jar').read_bytes()).hexdigest() == 'b0c04b87a5b760fe449ba686071a859d275a4d806cbe6268700c5a117ff6106a'
verification = ET.parse(android / 'gradle/verification-metadata.xml')
import re
trust, = verification.findall('.//{*}trust')
artifacts = verification.findall('.//{*}artifact')
assert len(artifacts) >= 5
for artifact in artifacts:
    group = next(c.get('group') for c in verification.findall('.//{*}component') if artifact in c)
    assert not (re.fullmatch(trust.get('group'), group) and re.fullmatch(trust.get('file'), artifact.get('name')))
    assert re.fullmatch('[0-9a-f]{64}', artifact.find('{*}sha256').get('value'))
for version in ['2.24.0', '2.27.0']:
    assert any(a.get('name') == f'error_prone_annotations-{version}.jar' for a in artifacts)

assert 'maxBytes: maxEnvelope' in sync and 'gzip.decode(plain)' not in sync
assert 'scratch.usableSpace' in (native / 'PhoneFiles.kt').read_text()

details = (root / 'mobile/packages/accounts/lib/services/user_service.dart').read_text()
assert "details.toMap(), 'email': ''" in details and 'userDetails.toJson()' not in details

assert 'remoteLogoutUnconfirmed = true' in vault
assert 'if (_config.remoteLogoutUnconfirmed)' in details

assert 'await copy.create(exclusive: true)' in pages
assert 'await entity.rename(destination)' in pages

assert pages.index('await copy.create(exclusive: true)') < pages.index('await copy.writeAsBytes(bytes')
assert 'if (await copy.length() < bytes.length) await copy.delete()' in pages

settings = (android / 'settings.gradle').read_text()
app_build = (android / 'app/build.gradle').read_text()
assert 'id "com.android.application" version "9.3.3"' in settings
assert 'play-services-auth:22.0.0' in app_build
assert 'error_prone_annotations:2.24.0' in app_build
names = {a.get('name') for a in artifacts}
assert {'gradle-9.1.1.jar', 'gradle-9.3.3.jar', 'play-services-auth-22.0.0.aar'} <= names
