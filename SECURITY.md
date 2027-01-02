# Reporting a security concern

Please keep sensitive reports private. Use the repository's **Security** tab to report a vulnerability privately if that option is available. Otherwise, open an issue requesting a private contact method without posting technical details.

Include the app build, Android version, affected feature and a minimal example using made-up data. Exclude documents, login codes, passwords, API credentials, signing keys, recovery keys and account identifiers.

The current test target is Database 1.12.5 for Android. Device testing and an independent security review are still pending.

## Checking a build

The Database 1.12.5 Android application ID is `app.database.vault`. The release APK supports ARM64 and ARMv7. Compare the downloaded APK's SHA-256 with the value in the [release notes](docs/RELEASE.md). If it differs, discard the download.

The signing certificate SHA-256 for the 1.12.5 release is

```text
8e713e839f600eb6dfdc4b693283375c50a22be669491cb7ca8a859ed43cb5f9
```

With the Android SDK Build Tools available, run

```sh
apksigner verify --verbose --print-certs Database-1.12.5.apk
sha256sum Database-1.12.5.apk
```

For phone troubleshooting, include build number 54 and the Android version. Keep your current installation intact if the signature differs.

## Android security checks for 1.12.3, build 52

This source needs a full native build and device testing. Never replace only the Flutter bundle. The Android host must provide the protected-storage channel. Do not test the first migration on a phone holding the only copy of a vault.

The updater checks the downloaded bytes, package, version and signing certificate. It also checks the public fingerprint above. A future release certificate change requires a planned migration. Development copies signed with a different key cannot install updates through this flow.

Run the build guide tests and the following checks in Bash with a known-good release APK. The signing key stays offline. Only the public certificate is needed.

```bash
set -euo pipefail
python3 scripts/test_security.py
cd mobile/apps/database
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
sdk="$ANDROID_HOME/platforms/android-36/android.jar"
src=android/app/src/main/java/app/database/vault
apksigner verify --print-certs-pem "$KNOWN_RELEASE_APK" | openssl x509 -outform der > "$work/release.der"
javac -cp "$sdk" -d "$work" "$src"/{DeviceSecrets,WebOrigin,ReleaseIdentity}.java tool/Test{DeviceSecrets,WebOrigin,ReleaseIdentity}.java
for test in DeviceSecrets WebOrigin ReleaseIdentity; do
  java -ea -cp "$sdk:$work" "app.database.vault.Test$test" "$work/release.der"
done
```

On Android 8 and a recent Android phone, upgrade a test vault with a device lock set. Compare document contents before and after migration. Test sign-out with a disposable synced account. Verify removal of login records after a restart. Exercise screenshots, Recents, browser cleanup after interruptions, invalid certificates, the system file chooser, Word conversion and a signed update. Confirm files, annotations and searches still work with the updated PDF library.

## Recovery checks introduced in 1.12.4, build 53

Use synthetic test vaults. Build 53 changed draft checks, in-place recovery, sync conflict handling, account authentication, temporary exports and transfer validation. Keep the existing vault format. Do not clear storage when a recovery check blocks sign-out. Local alternatives are retained until reviewed. If a draft is unreadable, preserve the installation and the existing keys.

The release checklist calls for the Android and recovery jobs, a physical upgrade from 1.12.3, two-device conflict tests, provider restore, low-space and interrupted migration checks. Compare actual bytes after restoration. Check biometric and device credential failures, screenshots and Recents. Verify both ARM targets and 144 Hz frame timing on appropriate hardware. Verify the offline signer against the existing public certificate, SHA-256 and the installer. Test-only keys cannot replace the production key.

Direct dependency checksums cover selected Android artifacts. Transitive verification and review of unmaintained Rust dependencies remain open. An advisory in the test dependency chain was addressed by updating event-listener to 5.4.2. No certification is implied.
