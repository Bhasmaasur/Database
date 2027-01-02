# Database 1.12.3 for Android

**Stable · Android 8.0 or newer · ARM64 and ARMv7 · Build 52**

[Download Database 1.12.3 APK](https://github.com/Bhasmaasur/Database/releases/download/v1.12.3/Database-1.12.3.apk) · [Source with offline models](https://github.com/Bhasmaasur/Database/releases/download/v1.12.3/Database-1.12.3-source.zip) · [Checksums](https://github.com/Bhasmaasur/Database/releases/download/v1.12.3/SHA256SUMS.txt)

### Protect your documents

- If Android cannot read a device key, Database stops opening the vault and preserves the local files. Sign-out now checks for unsynced changes before removing account data.
- Android Keystore protects local account keys and sessions with AES-256-GCM. Existing encrypted backups remain compatible.
- Private screens block screenshots. Copied passwords are marked sensitive and Database tries to clear its own copy after 30 seconds when Android allows clipboard access.
- Web-to-PDF clears browsing data before starting a new session. HTTP links prompt you to use HTTPS. File sharing is restricted to dedicated folders.
- The updater checks the official signing certificate in addition to the file digest, app identity and version.

### Archive and PDF tools

Archive files and folders without duplicating them. Open Archive to search or restore items. The PDF engine has been updated to MuPDF 1.28.7.

### Install over your existing app

Back up your important documents first. Use **Settings → General → Check for updates** or download the APK above and choose **Update**. Keep your existing installation and data if Android refuses the update or the vault cannot open. Avoid clearing app storage.

Automated checks cover selected account, backup, document and update flows. A physical phone upgrade, biometric prompts and live provider sign-out still need device testing.

APK SHA-256

```text
e57f2cf0293b76122695ad059428525a69fefe3841bf42fc6fe84c4d3bcda3c9
```
