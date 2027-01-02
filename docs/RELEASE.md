# Database 1.12.5 for Android

**Stable · Build 54 · Android 8.0 or newer · ARM64 and ARMv7**

[Download the signed APK](https://github.com/Bhasmaasur/Database/releases/download/v1.12.5/Database-1.12.5.apk) · [Source with offline models](https://github.com/Bhasmaasur/Database/releases/download/v1.12.5/Database-1.12.5-source.zip) · [SHA-256 checksums](https://github.com/Bhasmaasur/Database/releases/download/v1.12.5/SHA256SUMS.txt)

## Update safely

Verify a separate backup before updating. If the phone holds your only copy, wait to update. On an older version, open **Settings → General → Check for updates**. You can also open the APK above and choose **Update**. If Android refuses the update, keep the existing installation and its data intact.

## What changed

- The liquid glass prompt appears for newer stable releases when automatic checks are enabled. The app waits for Home to be visible and unlocked. Rapid returns share a one-minute cooldown.
- Long local PDFs open after the reader measures the first four pages. This applies to documents over 32 pages. The reader also recalculates fewer page positions when page sizes change.
- Home reads up to 24 folders per query. A local test with 240 synthetic folders returned the same 3,200 file memberships in 10 queries instead of 240. Actual speed varies by device.

## Verification

The [release tag](https://github.com/Bhasmaasur/Database/tree/v1.12.5) points to [676f203c](https://github.com/Bhasmaasur/Database/commit/676f203c55bfc27d884e7c5472f6d54376ed1511). The [automated checks](https://github.com/Bhasmaasur/Database/actions/runs/53307321635) recorded 370 passing tests and one skipped animation export test. The APK uses the same signing certificate as 1.12.4. See [how to verify a build](../SECURITY.md#checking-a-build).

APK SHA-256

```text
bc5bd3fd3ce9215683867a004420899ca61dfbdec5f4484ab3212307e366e13b
```

Physical-device upgrades, live Google Drive and Telegram restores, and 144 Hz performance remain unverified.

[Previous releases](https://github.com/Bhasmaasur/Database/releases) · [User guide](GUIDE.md)
