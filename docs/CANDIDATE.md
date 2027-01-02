# Database 1.12.4 • Android build 53

Unreleased candidate for testing. The last stable download remains 1.12.3.

- Protect interrupted drafts at sign-out and show when saving to the phone fails.
- Resume a matching vault without clearing its index before the download.
- Keep a pending phone edit when a newer remote edit arrives. Open Backup to review conflicts before signing out. Choose Later if the record is unclear. A deleted item may need restoration from Trash.
- Require local authentication for sensitive account actions. Set up a device credential if prompted.
- Mark recovery words and local invitations as sensitive on the clipboard. Remove temporary recovery exports after sharing.
- Verify remote key and compacted index uploads before retiring older copies. Reject unexpected Drive destinations and invalid byte ranges.
- Add checks for recovery, document streaming and release dependencies.

Keep an independent verified backup. Local conflicts and unreadable drafts still need the original installation. Do not uninstall the app to install a test build. Distribution requires the original signer, a verified upgrade and confirmed cloud restore.
