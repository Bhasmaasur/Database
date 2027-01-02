# Database 1.13.0 for Android

**Stable · Build 55 · Android 8.0 or newer · ARM64 and ARMv7**

[Download the signed APK](https://github.com/Bhasmaasur/Database/releases/download/v1.13.0/Database-1.13.0.apk) · [Source with offline models](https://github.com/Bhasmaasur/Database/releases/download/v1.13.0/Database-1.13.0-source.zip) · [SHA-256 checksums](https://github.com/Bhasmaasur/Database/releases/download/v1.13.0/SHA256SUMS.txt)

## Update safely

Verify a separate backup before updating. If the phone holds your only copy, wait to update. On an older version, open **Settings → General → Check for updates**. You can also open the APK above and choose **Update**. If Android refuses the update, keep the existing installation and its data intact.

## What changed

- In Settings → Security, Allow screenshots also allows screen recording throughout Database. Recovery phrase windows stay protected.
- Choose a device lock, PIN or password for Database. Turn on Archive lock separately to require fresh fingerprint or device passcode authentication each time you enter Archive.
- Starting with this version, Download runs in the background. Return to unlocked Home to see Install after verification. You can also use Settings → General → Check for updates.

## Verification

[GitHub Actions](https://github.com/Bhasmaasur/Database/actions/runs/53316136456) tested [8ce5182d](https://github.com/Bhasmaasur/Database/commit/8ce5182dbd3c1662216e5ccab8c01fe62fc76617). The APK uses the same signing certificate as 1.12.5. See [how to verify a build](../SECURITY.md#checking-a-build).

APK SHA-256

```text
4c7308c567c4f34275e7ddf7109c0b079600959a28d1574ef458767ad38a5629
```

Physical-device upgrades, live Google Drive and Telegram restores, and 144 Hz performance remain unverified.

[Previous releases](https://github.com/Bhasmaasur/Database/releases) · [User guide](GUIDE.md)
