# Database for Android

Use Database without an account to try the app with a copy of a document. Open **Tools** to find actions by name.

## Install

Open [Android releases](https://github.com/Bhasmaasur/Database/releases), select the APK and [check the build](../SECURITY.md#checking-a-build). Open the APK on an Android 8.0 or later ARM phone or tablet. Source archives are for developers.

## Update

Back up your files first. Open the new APK and choose **Update**. If Android rejects it, leave your current installation and its storage intact. Check the version, package name and signing certificate. Clearing app data can erase a local vault.

## Read

Open a PDF from Files or **Tools → Open file**. Tap the pencil to draw or highlight, and use the tools icon for document actions. Use the page counter to jump to a page. Save a separate copy when trying annotations for the first time.

## Scan

Choose **Scan** and hold the camera parallel to the paper. Include the corners in the frame. Review the detected edges, correct them if necessary and split book spreads into pages. Check page order and legibility before saving.

## Erase

Open **AI eraser** and compare Original with Cleaned. Use **Adjust** to refine a selection. Drag the middle of a box to move it, a corner to resize it or the round handle to rotate it. Check the repeat setting before applying a box to every page.

**Full cleanup** looks for separate watermark layers, faint stamps across dark print and promotional text in the margins. Check small print and diagrams in the preview. Editing a page image can make its text unselectable. **Links only** targets clickable links and matching image banners. **Promotional links** keeps internal navigation. Choose **All links** to remove page links too.

Automatic cleanup can remove real artwork or leave marks behind. A printed address may survive hyperlink removal. Use **Redact** for sensitive content and independently verify the saved file before sharing.

## Organize

Use **Organize** to rotate, reorder or delete pages. Use **Merge** to combine documents, **Split** for separate PDFs or **Crop & resize** to adjust the visible area. Large documents need temporary storage.

## Export

Choose **Text & OCR** to extract text from a scan. Review the result for recognition errors, especially in numbers and tables. **Page images** exports a picture of each page.

## Backup

With a local-only vault, losing the device or clearing storage can lose your files. Keep a second copy elsewhere. Save the recovery information separately if you enable a cloud backup.

- Google Drive can use a selected folder on supported devices. Direct sign-in requires a registered Google Android OAuth client matching the app package and signing certificate.
- Telegram uses your own API ID and API hash. It stores backup files in Saved Messages. Keep credentials and login codes private.

**Move to Trash** keeps a recoverable copy for 30 days. With a connected Drive backup, **Delete from both** requests permanent removal. Wait for sync and verify the result in Drive. Use disposable files to test these actions during the beta.

[Privacy](../PRIVACY.md) · [Build instructions](BUILD.md) · [Report a problem](../SECURITY.md)
