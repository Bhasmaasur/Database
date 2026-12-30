# Database 1.9.7 beta 1 for Android

**Android 8.0 or newer · ARM64 and ARMv7 · Build 41**

[Download Database 1.9.7 for Android](https://github.com/Bhasmaasur/Database/releases/download/v1.9.7-beta.1/Database-1.9.7.apk)

### What changed

- Compare PDFs skips pages you scroll past and sharpens previews after zooming. Text comparison avoids computing embeddings for long runs of identical pages.
- AI eraser now detects faint stamps across printed text and removes more separate PDF watermark layers. It uses a bundled neural network for selected darker and tinted marks.
- To treat a missed mark, choose **Adjust → Restore** and draw a tight box. Processing stays on your phone.
- Visual edits preserve the PDF text layer. Database checks the saved copy and stops if it detects missing document text.
- Promotional link removal recognizes more invitations and keeps internal navigation. **All links** also removes page links.

### Install or update

Back up your documents. Open **Database-1.9.7.apk** and choose **Update**. If Android rejects the update, keep your existing installation and app data.

### Before sharing

Compare Original and Cleaned, especially on faint print, diagrams and scans. A watermark can remain where it overlaps letters. Restore cannot reconstruct text hidden by opaque ink. Visual cleanup can leave recoverable content in a PDF. Use **Redact** for sensitive material.

### Verification

The [Android build and checks](https://github.com/Bhasmaasur/Database/actions/runs/52735835204) covered the eraser, the bundled model, scrolling and zooming in a simulated 500-page comparison, 63 Flutter app tests and the ARM APK. The release was signed separately and its certificate matches 1.9.6. Desktop PDF tests covered selectable text, scans, cropped and rotated pages, promotional and internal links, and password protection. Physical-device upgrades and performance have not been tested.

In a desktop test on 37 pages, reducing preview width from 1,140 to 600 pixels at the default zoom cut pixel data by 72%. Median rendering time across nine runs fell from 628 to 388 ms. These figures cover PDF rendering and copying pixels into Java. Scrolling on a phone also depends on the display and hardware.

APK SHA-256

```text
9acea947f7c90d3b6a656c099e2cdb6d6005d25dac951aa6e20d08efc8c9c000
```

[Source archive](https://github.com/Bhasmaasur/Database/releases/download/v1.9.7-beta.1/Database-1.9.7-beta.1-source.zip) · [Checksums](https://github.com/Bhasmaasur/Database/releases/download/v1.9.7-beta.1/SHA256SUMS.txt)
