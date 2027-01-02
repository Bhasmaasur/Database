# Data and permissions

Database can be used locally. Files, previews, preferences and edits use app storage. Document tools may create temporary copies during editing, conversion or sharing. A file saved to another folder or sent to another app can remain there after it is removed from Database.

## When data leaves the device

- Scanning, bundled OCR and the AI eraser run locally. The eraser uses models installed with the app. Opening a web address or converting a web page requires network access. The website receives a request. Web to PDF sends searches to DuckDuckGo. Do not enter credentials in the address bar.
- With Google Drive backup enabled, Database uses the folder or Google account you authorize. Telegram backup uses your account and Saved Messages. Backup contents are encrypted by the app. A service can still observe account activity, transfer times and file sizes.
- When enabled, automatic update checks on opening or resuming Home send an HTTPS request to GitHub for public release metadata. GitHub can see your IP address and request time. The updater sends no vault credentials or documents. You can turn off automatic checks under Settings → General. APK downloads start only on request.
- The vault encrypts content, previews and index entries on the device. The backup also carries a public unlock record with password-protected keys and key derivation settings. New records include an authentication proof checked after unlock. Older records remain readable for recovery. This protection does not cover exported copies, the unlocked screen or every local setting.
- Sharing or exporting sends a copy to the selected destination. Its own storage and retention rules apply.
- New diagnostic records are limited to basic event and network information. Older logs and exported copies may contain sensitive details. Review them before sharing. Never post an unedited log or a private document in a public issue.

## Copied passwords

Copying a password places it on the Android clipboard. Database marks it sensitive and tries to remove that copy after 30 seconds. Android may prevent cleanup while Database is in the background. A different app or keyboard could retain a copy.

## Android access

The camera is used for scanning. File pickers provide access to selected files or folders. The app also declares storage permissions for older Android versions. Network access supports backups, web content and update checks. Android requires permission to request installation of a downloaded update and asks you to confirm installation. App lock and device authentication depend on the device configuration.

## Retention

Local-only content may be lost when app data is cleared. Trash, synced files, exported files and provider-managed copies have different lifetimes. Check backup and trash locations separately. Keep recovery information outside the app.

## Android device protection

Database uses an Android Keystore key for login records, vault keys and app-lock records. It keeps the existing vault format for compatibility with encrypted backups. Android system backups and phone-to-phone transfer are excluded. Keep an independent recovery method for your documents. Removing the app or clearing its storage can permanently remove access to local-only files.

Android blocks screen capture by default. Allow screenshots also permits recording of private files and lock entry. Recovery phrase screens remain protected. Archive lock asks for Android authentication separately on each entry. To protect access while the phone is unlocked, enable App lock under Security.

## Account and recovery changes since 1.12.4

Account labels move to protected storage. The app keeps basic usage and subscription details in its preferences. Pending edits that conflict with newer records may remain in the local index until you review them in Backup. These local alternatives do not automatically follow you to another phone.

Recovery words are as sensitive as your password. Choosing Share sends a readable copy to the destination you choose. That destination or Android may keep a copy. The app removes its own staging file after handoff and checks for abandoned recovery and OCR sources at startup. Clipboard cleanup has the same Android limitations as copied passwords.

Nearby sharing and shared boards connect directly over the local network. Invitations contain the network address, port and a session key. Treat them as private, send them only to the intended person and close sharing when done. Your peer can save transferred content.

Signing out locally does not guarantee a remote session was revoked. If disconnected or uncertain, review active devices in Telegram and connected applications in Google. Keep a verified independent backup before changing cloud permissions.
