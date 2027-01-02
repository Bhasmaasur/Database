# Database for Android

Use Database without an account to try the app with a copy of a document. Open **Tools** to find actions by name.

## Install

Open [the latest Android release](https://github.com/Bhasmaasur/Database/releases/latest), select the APK and [check the build](../SECURITY.md#checking-a-build). Open the APK on an Android 8.0 or later ARM phone or tablet. Source archives are for developers.

## Update

From 1.12.5, Database checks for a newer stable release when Home opens or resumes after unlock. Rapid returns share a one-minute cooldown. On older versions, use the manual check if no prompt appears. Open **Settings → General** to disable automatic checks or select **Check for updates**. From 1.13.0, tap **Download** and continue working. Android downloads the update in the background. Return to unlocked Home to let Database verify the APK and show **Update ready to install**. Tap **Install** or choose **Later** and use **Check for updates** when ready. If Android asks for permission, allow installs from Database, return and tap **Install** again. Confirm the update in Android.

Older builds need one manual update. Back up your files first. Open the new APK and choose **Update**. If Android rejects it, leave your current installation and its storage intact. Check the version, package name and signing certificate. Clearing app data can erase a local vault.

## Security

**Settings → Security → App lock** supports device authentication, a private PIN or a password. With **Allow screenshots** enabled, recordings can capture documents and lock entry. Recovery phrase entry and display remain protected. Stop sharing before entering credentials or exporting sensitive content to another app.

## Archive

Available since 1.12.3. Touch and hold an uploaded file or a folder, select more files or folders of the same kind if needed, and choose **Archive**. Open the box icon beside the backup button on **Home**. Tap a folder to browse it. Tap a document, photo, audio file or video to open it directly. Search works in the current view.

To put an item back, touch and hold it in the main **Archive** list and choose **Unarchive**. A folder keeps its contents together. Items you archived separately stay in Archive when you restore their parent folder. Standalone pages written in Database cannot be archived individually.

Archive keeps the original data in the vault and syncs the archive status with your configured backup. It does not free up storage. In 1.13.0, enable **Settings → Security → Archive lock** to ask for Android fingerprint or device passcode authentication each time you enter Archive. This device setting is independent of App lock. It gates the folder and does not add another encryption key. Older versions may still show these files in Home.

## Share to Database

In another Android app, select text, a link or one or more files. Tap **Share → Database**, review the items, choose a destination and tap **Save**. You can rename or remove an item before saving.

Database saves a link as an editable text file, including its query string and fragment. Sharing a URL saves the address without fetching the web page. Plain text takes priority when an app also sends HTML. If it sends only HTML, Database saves the source as an HTML file.

## File formats

Open a file in the vault or use **Tools → Open file**. Keep the original when experimenting with edits.

| Format | What you can do |
| --- | --- |
| SVG, SVGZ | Pinch to zoom, pan, change the canvas color or switch between **Preview** and **Source**. Use **Save a copy** to keep the original. SVGZ stays compressed. |
| Android vector XML | Preview simple standalone paths, groups and literal colors. App-specific resources and complex fills may require a separate editor. |
| TIFF, TGA, PSD, PNM, PPM, PGM, PBM | View the first image, rotate, mirror or crop it, then export a flat PNG. Layers and extra pages stay in the original. |
| Text, code and structured data | Read by section and edit smaller files. Examples include Markdown, JSON Lines, TOML, Dart, GPX and vCard. UTF-8 and byte-order-marked UTF-16 are supported. |

Vector previews are for static drawings. Scripts, external resources and embedded images can prevent a preview. Switch to **Source** to inspect the markup. File Studio accepts drawings up to 4 MiB including decompressed SVGZ content. The new image decoders limit input to 16 MiB and 8 million pixels. Text editing is limited to 2 MiB. Unsupported or oversized files may open in the byte viewer.

## Read

Open a PDF from Files or **Tools → Open file**. Tap the pencil to draw or highlight, and use the tools icon for document actions. Use the page counter to jump to a page. Save a separate copy when trying annotations for the first time.

In dark mode, page colors change on screen only. Switch to light mode to check the original colors before printing or sharing.

Open a backed-up document from the vault as usual. On Android, Database requests encrypted portions of PDFs and text from Telegram or Google Drive as you read. You can jump ahead without saving a separate copy. Reading still uses data. Small files can fit in one encrypted chunk. Some PDF layouts and folder providers may require the entire file. Office and EPUB previews read the archive in memory up to 16 MiB. Larger archives open in the byte viewer. Images, editing, sharing and exporting can require the full document.

Update all linked devices before changing the vault password. Older clients cannot authenticate new password changes. Keep your recovery information and a separate copy of important files.

## Folders and pages

Open documents, folders and pages from **Home**. Tap **+** to scan a document, import a file or create a folder, page, note, physical record or login. On smaller screens and at larger text sizes the actions appear in one list.

## Sign a PDF

1. Open **Tools → eSign** and select a PDF. You can draw, type or choose **Gallery**.
2. Choose one signature photo from your device. A close photo of dark ink on plain, light paper works best. Avoid lines, printed text and hard shadows, which may appear as ink.
3. Inspect the edges over the checkerboard. It shows the transparent areas. Pick black, blue or red ink. Use **Change** for another image.
4. Tap **Use**, drag the signature into place and resize it with the corner handle. Drag the curved arrow to rotate. Tap it for a 90° turn.
5. For a precise angle, move the slider or tap the degree value and enter a whole number from 0 to 360. The reset button returns that signature to 0°. Each copy rotates independently.
6. Tap **Sign** and review the result before saving.

Database processes the image on the device. The original photo stays in place. This produces a visual signature without a digital certificate.

## Tools

Tap the **Tools** title to return to the top of the list. The 19 tools are grouped by task. Search shows the same tools. Opening a PDF in the viewer shows the actions available for that document.

- **Quick access** includes Open file, Scan and AI eraser.
- **Pages** includes Organize, Merge, Split, Crop & resize, Cut and Compress.
- **Edit & sign** includes Annotate, eSign and Watermark.
- **Create PDF** includes Images to PDF, From Office, Web page and Text files.
- **Export PDF** includes To Office and PDF to images.
- **Privacy** includes Passwords. Choose **Lock PDF** to add a password or **Unlock PDF** to save a copy without one. You need the original password to open a protected file.

## Scan

Choose **Scan** and hold the camera parallel to the paper. Include the corners in the frame. Review the detected edges, correct them if necessary and split book spreads into pages. Check page order and legibility before saving.

## Erase

Open **AI eraser** and compare Original with Cleaned. Use **Adjust** to refine a selection. Drag the middle of a box to move it, a corner to resize it or the round handle to rotate it. Check the repeat setting before applying a box to every page.

**Full cleanup** checks for watermark layers, large translucent diagonal text repeated at the same position and angle, and faint stamps across dark print. Keep **Clear ad banners and strips** on to check for print credits and promotional labels along the edges. If removing a layer would lose readable text, Database restores the affected page artwork and retries safer edits. Review any pages listed in the preview. Database also checks the saved copy for missing text.

For an isolated label at the top or bottom, choose **Adjust → Erase** and draw a tight, unrotated box around the whole label. Turn on **Repeat box** to match the same selectable label in the same place. A different heading there stays visible. On image-only pages or if the app cannot identify a single label, the box applies at the same position on all pages. Check for page numbers or headings in that area.

For a missed mark, tap **Adjust**, choose **Restore** and draw a tight box around the mark. Restore runs offline and can take longer on large selections. It lightens pale marks and protects dark ink. It cannot recover letters hidden completely by opaque ink.

**All links** is the default. It removes clickable PDF links, including links in the table of contents. To keep internal navigation, choose **Adjust → Promotional links** and preview the result again. **Links only** skips watermark cleanup and targets matching links and image banners.

Automatic cleanup can remove real artwork or leave marks behind. A printed address may survive hyperlink removal. Visual changes can leave the original content in the PDF. Use a dedicated redaction tool for sensitive content and independently verify the saved file before sharing.

## Organize

Use **Organize** to rotate, reorder or delete pages. Use **Merge** to combine documents, **Split** for separate PDFs or **Crop & resize** to adjust the visible area. Large documents need temporary storage.

### Split PDF

Select **Tools → Split** and open your PDF. The panel shows the page count.

- **Every N pages** makes groups of the size you enter. The last group can be shorter.
- **Custom ranges** accepts entries such as `1-5, 7-8, 10`. Tap **Split** to save three files or merge the eight pages in the order entered. Each page can appear only once.
- **Every page** saves each page as its own PDF.
- **Pick visually** lets you select thumbnails to extract or choose where each part begins.

## Export

Choose **To Office** to export a Word, Excel, PowerPoint or CSV file. Review the result for recognition errors, especially in numbers and tables. **PDF to images** exports pictures of the pages.

## Backup

With a local-only vault, losing the device or clearing storage can lose your files. Keep a second copy elsewhere. Save the recovery information separately if you enable a cloud backup.

- Google Drive can use a selected folder on supported devices. Direct sign-in requires a registered Google Android OAuth client matching the app package and signing certificate.
- Telegram uses your own API ID and API hash. It stores backup files in Saved Messages. Keep credentials and login codes private.

**Move to Trash** keeps a recoverable copy for 30 days. With a connected Drive backup, **Delete from both** requests permanent removal. Wait for sync and verify the result in Drive. Use disposable files to test these actions.

[Privacy](../PRIVACY.md) · [Build instructions](BUILD.md) · [Report a problem](../SECURITY.md)
