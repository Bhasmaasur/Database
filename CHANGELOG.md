# Changelog

## 1.13.0 (candidate)

Android build 55

- Allow screenshots and recording throughout Database when enabled, except when entering or viewing recovery words.
- Set an app PIN or password even without a device credential. Enable Archive lock separately to request fresh device authentication whenever Archive opens.
- Keep downloading updates through Android after dismissing the prompt. Return to unlocked Home for the verified installation prompt.

## 1.12.5

Android build 54 · [Release and verification notes](docs/RELEASE.md)

- Check for updates on opening or resuming unlocked Home. Keep unseen results and show a liquid glass dialog for newer stable releases.
- Read folders in groups and reuse decoded metadata within each group.
- Open long local PDFs after measuring the first four pages. Measure remaining pages as you read.
- Recalculate fewer positions when pages change size in long streamed PDFs.

## 1.12.4

Android build 53 · [Security and recovery](https://github.com/Bhasmaasur/Database/releases/tag/v1.12.4)

## 1.12.3

Android build 52 · [Account and document protection](https://github.com/Bhasmaasur/Database/releases/tag/v1.12.3)

- Preserve vault files if Android cannot read an account key. Check for pending edits, local files and unfinished backups before signing out.
- Mark copied passwords sensitive and request clipboard cleanup after 30 seconds.

- Archive uploaded documents, media and folders from Home or a folder. Browse, open and search inside [Archive](docs/GUIDE.md#archive). Restore items without copying their contents.
- Protect account records with Android Keystore, reduce sensitive details in new logs and prevent screenshots on private Android screens.
- Tighten browser cleanup, website checks, file sharing and verification of downloaded updates.
- Update the PDF engine to MuPDF 1.28.7.

## 1.12.0

Android build 49 · [Stable release and verification notes](https://github.com/Bhasmaasur/Database/releases/tag/v1.12.0)

- Share text, links and attachments together from Android. Database now keeps the text and offers it on the save screen.
- Zoom into SVG and SVGZ drawings, edit their source and save a copy. Preview standalone Android vector paths and groups.
- View more image formats and export edits as a flat PNG. The text reader recognizes 60 more file extensions. UTF-16 edits preserve byte order.
- Discard prompts, menus and tool panels now follow the selected theme. Android uses glass effects on supported hardware and a lighter treatment for scrolling controls.

## 1.11.0

Android build 48 · [Stable release and verification notes](https://github.com/Bhasmaasur/Database/releases/tag/v1.11.0)

- PDF pages, thumbnails and document previews follow the app theme. Flicks travel farther, and the reader prioritizes pages in the direction of travel.
- Read encrypted vault PDFs and text on demand from Telegram and Google Drive. The Android PDF reader measures pages as they come into view.
- New backup key records are authenticated. An unreadable index stops sync before the cursor moves, so it can be retried. Interrupted downloads no longer leave partial files in the completed cache.
- Database checks GitHub for stable updates. Download the APK from the glass dialog and confirm installation in Android.

## 1.10.3 beta 1

Android build 47 · [Release and verification notes](docs/RELEASE.md)

- The Database logo now animates while your files load. The sheets fan out, the lock opens and the front sheet reveals the app. Tap to skip. With reduced motion enabled, the logo stays still until the app is ready.

## 1.10.2 beta 1

Android build 46

- Rotate each drawn, typed or imported signature through a full turn. Drag the curved arrow, tap for a quarter turn or enter the exact angle. The saved PDF uses the same position and rotation as the preview.

## 1.10.1 beta 1

Android build 45

- Tools keeps visited sections ready for return scrolls and draws the icon outlines from cached paths. Tap the fixed Tools title to return to the top.
- The floating **+** menu puts scanning and importing up front. It uses a translucent glass surface with touch highlights and shorter transitions. Small screens and large text switch to a single list.
- The menu respects reduced motion and high contrast. Android still controls the actual display refresh rate.

## 1.10.0 beta 1

Android build 44 · [Release and verification notes](https://github.com/Bhasmaasur/Database/releases/tag/v1.10.0-beta.1)

- Home, Tools and Settings share a shorter navigation bar. Use **+** to create folders and pages.
- Open **eSign → Gallery** to select a signature photo. Database separates the ink from light paper on the device, trims the margins and previews transparency. Choose black, blue or red before placing the signature.
- Signatures remain available for additional pages of the open document. Closing the editor releases the temporary signatures.

## 1.9.9 beta 1

Android build 43 · [Release and verification notes](https://github.com/Bhasmaasur/Database/releases/tag/v1.9.9-beta.1)

- Split every N pages, split each page separately or enter ranges such as `1-5, 7-8, 10`. Save each range separately or merge the ranges in the order entered. Pick visually still supports thumbnail selection and manual split points.
- Use a 20-million-parameter offline classifier for candidate watermark text and promotional links. Keep the smaller classifier as a low-storage fallback. The image restoration model is unchanged.
- AI eraser now previews removal of all clickable links, including internal navigation. Choose **Adjust → Promotional links** to preserve internal links. Review the copy before saving.

## 1.9.8 beta 1

Android build 42 · [Release and verification notes](https://github.com/Bhasmaasur/Database/releases/tag/v1.9.8-beta.1)

- Simplify Tools to 19 entries. Search suggestions and the PDF viewer use the same catalog. Passwords contains Lock PDF and Unlock PDF.
- Recover risky edits page by page so a single ambiguous watermark need not block an entire PDF.
- Add a one-million-parameter offline classifier for candidate watermarks and promotional links.
- Detect repeated translucent diagonal stamps, isolated print credits and more promotional labels.
- Use a tight **Erase** box on one margin label. **Repeat box** checks for the same selectable text before covering it on another page.
- Keep small tilted captions and check the saved PDF for missing text.

## 1.9.7 beta 1

Android build 41 · [Release and verification notes](https://github.com/Bhasmaasur/Database/releases/tag/v1.9.7-beta.1)

- In Compare PDFs, skip previews for pages scrolled past, sharpen after zooming and avoid computing text embeddings for unchanged runs.
- Find pale stamps on scanned pages and run offline restoration on selected regions.
- Preserve selectable text and OCR layers during visual edits. Check the saved copy for lost document text.
- Recognize more channel invitations and printed promotional links. Keep internal page links in Promotional links mode.

## 1.9.6 beta 1

Android build 40 · [Release and verification notes](https://github.com/Bhasmaasur/Database/releases/tag/v1.9.6-beta.1)

- Open directly into the app or the lock screen after Android finishes startup.
- Keep the swipe-back gesture and shorten page transitions to 210 ms on entry and 170 ms on exit.
- Use lighter tinted controls and menus on Android. Follow the keyboard without a second padding animation.
- Build the Tools sections as you scroll and reuse title measurements during scrolling.
- Update the Save button when a field becomes valid or invalid without rebuilding the entire form.

## 1.9.5 beta 1

Android build 39 · [Release and verification notes](https://github.com/Bhasmaasur/Database/releases/tag/v1.9.5-beta.1)

- Updated the bundled OCR graphs and added a one-time refresh for existing installations. The recognition weights are unchanged.
- Shortened the module names displayed in diagnostic logs.
- Added a regression test for OCR upgrades and a fictional PDF for document tests.
