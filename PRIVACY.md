# Data and permissions

Database can be used locally. Files, previews, preferences and edits use app storage. Document tools may create temporary copies during editing, conversion or sharing. A file saved to another folder or sent to another app can remain there after it is removed from Database.

## When data leaves the device

- Scanning, bundled OCR and the AI eraser run locally. The eraser uses models installed with the app. Opening a web address or converting a web page requires network access. The website receives a request.
- With Google Drive backup enabled, Database uses the folder or Google account you authorize. Telegram backup uses your account and Saved Messages. Backup contents are encrypted by the app. A service can still observe account activity, transfer times and file sizes.
- Automatic update checks send an HTTPS request to GitHub for public release metadata. GitHub can see your IP address and request time. The updater sends no vault credentials or documents. You can turn off automatic checks under Settings → General. APK downloads start only on request.
- The vault encrypts content, previews and index entries on the device. The backup also carries a public unlock record with password-protected keys and key derivation settings. New records include an authentication proof checked after unlock. Older records remain readable for recovery. This protection does not cover exported copies, the unlocked screen or every local setting.
- Sharing or exporting sends a copy to the selected destination. Its own storage and retention rules apply.
- New diagnostic exports use fixed categories and timestamps. The export excludes logs made by older versions. Keep earlier exports private.
- On Android the app migrates account keys, Telegram session data, profile details and app-lock records to AES-256-GCM with an Android Keystore key. It verifies a new record before removing its old copy. Cloud backups retain the existing portable encryption format.
- Web to PDF accepts HTTPS sites. Search words go to DuckDuckGo. Browser data is cleared when starting and closing the browser and at logout. Explicit copies to the clipboard, exports and shares can outlive the app.
- Signing out removes the local account. Database clears the current Google access token without revoking Drive access to the backup. Review connected apps and Telegram sessions in your provider settings if cleanup fails.

## Android access

The camera is used for scanning. File pickers provide access to selected files or folders. The app also declares storage permissions for older Android versions. Network access supports backups, web content and update checks. Android requires permission to request installation of a downloaded update and asks you to confirm installation. App lock and device authentication depend on the device configuration.

## Retention

Local-only content may be lost when app data is cleared. Trash, synced files, exported files and provider-managed copies have different lifetimes. Check backup and trash locations separately. Keep recovery information outside the app.
