# Database 1.9.9 beta 1 for Android

**Android 8.0 or newer · ARM64 and ARMv7 · Build 43 · 273 MB**

[Download Database 1.9.9 APK](https://github.com/Bhasmaasur/Database/releases/download/v1.9.9-beta.1/Database-1.9.9.apk)

### Split PDF

Choose **Every N pages**, **Custom ranges** or **Every page**. Enter `1-5, 7-8, 10` to create three PDFs or merge the eight pages into one. **Pick visually** retains thumbnail selection and manual split points.

### AI eraser

The offline classifier now has 20 million parameters. It checks candidate watermark labels and promotional links. It uses more memory and can take longer on complex documents. The image restoration model is unchanged.

**All links is now the default.** This removes clickable links in the cleaned copy, including internal page navigation. Use **Adjust → Promotional links** to keep internal links. Printed URLs and marks embedded in images can remain. Compare Original and Cleaned before saving. Use a dedicated redaction tool for private information.

### Install or update

Back up your documents, open **Database-1.9.9.apk** and choose **Update**. If Android rejects the update, keep your existing installation and data.

### Verification

The APK uses the 1.9.8 native runtime and signing certificate with the updated Flutter app and bundled classifier. All 71 Flutter tests passed. Desktop tests verified both link modes, stamp removal and preservation of document text in a generated six-page PDF. Physical-device installation and performance remain untested.

APK SHA-256

```text
28f5e6ac9492a21762186515f34d33969e8abb09fbfde2affbb5f40e3978f49f
```

[Source archive](https://github.com/Bhasmaasur/Database/releases/download/v1.9.9-beta.1/Database-1.9.9-beta.1-source.zip) · [Checksums](https://github.com/Bhasmaasur/Database/releases/download/v1.9.9-beta.1/SHA256SUMS.txt)
