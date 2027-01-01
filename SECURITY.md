# Reporting a security concern

Please keep sensitive reports private. Use the repository's **Security** tab to report a vulnerability privately if that option is available. Otherwise, open an issue requesting a private contact method without posting technical details.

Include the app build, Android version, affected feature and a minimal example using made-up data. Exclude documents, login codes, passwords, API credentials, signing keys, recovery keys and account identifiers.

The current test target is Database 1.12.0 for Android. Device testing and an independent security review are still pending.

## Checking a build

The Database 1.12.0 Android application ID is `app.database.vault`. The release APK supports ARM64 and ARMv7. Compare the downloaded APK's SHA-256 with the value in the [release notes](docs/RELEASE.md). If it differs, discard the download.

The signing certificate SHA-256 for the 1.12.0 release is

```text
8e713e839f600eb6dfdc4b693283375c50a22be669491cb7ca8a859ed43cb5f9
```

With the Android SDK Build Tools available, run

```sh
apksigner verify --verbose --print-certs Database-1.12.0.apk
sha256sum Database-1.12.0.apk
```

For phone troubleshooting, include build number 49 and the Android version. Keep your current installation intact if the signature differs.
