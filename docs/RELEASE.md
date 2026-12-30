# Database 1.9.8 beta 1 for Android

**Android 8.0 or newer · ARM64 and ARMv7 · Build 42**

[Download the signed Android APK](https://github.com/Bhasmaasur/Database/releases/download/v1.9.8-beta.1/Database-1.9.8.apk)

### Tools

The Tools tab now has 19 entries. Search suggestions and the PDF viewer use this shorter list. **Passwords** contains **Lock PDF** and **Unlock PDF**.

### AI eraser

- Fixed a failure where removing a download button on page 1 could block the entire preview. If an edit threatens readable text, the eraser now restores that page’s artwork and retries narrower edits. It checks the saved copy again before showing it.
- A new offline model with 1,000,000 parameters checks candidate watermark labels and promotional links. Database also checks placement, transparency and link destinations.
- Detect large, translucent diagonal text by comparing its wording, angle, size and position across pages. Keep small tilted notes.
- Recognize more isolated print credits and corner labels. On scans, the app checks candidate labels with offline OCR.
- To cover a missed margin label, choose **Adjust → Erase**, then draw a tight, unrotated box around the complete label. **Repeat box** checks for matching selectable labels on other pages.

### Before saving

Check Original and Cleaned, especially the pages listed as protected. When the selection contains image content instead of a recognized label, a repeated box can cover different content in the same position on other pages. A mark can remain over printed text. Text hidden by opaque ink may be unrecoverable. Visual cleanup can leave recoverable content in the PDF. Use a dedicated redaction tool for private information.

### Install or update

Back up your documents. Open **Database-1.9.8.apk** and choose **Update**. If Android rejects the update, keep your existing installation and app data.

### Verification

[Android build and tests](https://github.com/Bhasmaasur/Database/actions/runs/52754753375) passed with 65 Flutter app tests. The release APK was signed separately with the same certificate as 1.9.7.

The classifier was trained on 30,783 generated examples. In a synthetic validation set it flagged 850 of 989 watermark examples and 1,022 of 1,098 promotional examples. It left 2,197 ordinary examples unflagged. These results describe the classifier alone. Real PDFs vary in quality, encoding and layout.

Desktop tests used generated documents, including a 168-page Hindi and English PDF and a separate 135 MB scan-based PDF. In the larger test, 503 overlays and one promotional link were removed. All 167 source JPEGs, OCR text, bookmarks and 41 internal links were preserved. These tests do not establish results on every document. Physical-device upgrades and performance remain untested.

APK SHA-256

```text
3c46358ec8b86db756f878bc940398f1ed39529ba26c1e0a8f7c81971b9c472d
```

[Source archive](https://github.com/Bhasmaasur/Database/releases/download/v1.9.8-beta.1/Database-1.9.8-beta.1-source.zip) · [Checksums](https://github.com/Bhasmaasur/Database/releases/download/v1.9.8-beta.1/SHA256SUMS.txt)
