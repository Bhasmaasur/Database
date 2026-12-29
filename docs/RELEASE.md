# Database 1.9.5 beta 1 for Android

**Android 8.0 or newer · ARM64 and ARMv7 · Build 39**

This preview is for people who want to try reading, annotating and scanning documents on Android. Please use copies of your files.

### What changed

- Database refreshes the two bundled text-recognition models the first time OCR runs after the update. Their internal names changed. The recognition weights stayed the same.
- Diagnostic messages use shorter module names.
- The source package includes a fictional three-page test document and a test for updating locally installed OCR files.

### Install or update

Download **Database-1.9.5.apk**. Existing users should back up their documents and install over the previous version. If Android rejects the update, keep the old installation and report the error. Do not clear storage or uninstall to troubleshoot.

APK SHA-256

```text
9adf56aa582015fd51e56f998e8aace7a328ca34a2da248ea17d6d27625c4edd
```

### Verification

The development APK uses the Android host and native runtime from 1.9.4 with updated Flutter code and OCR assets. It was assembled separately from the clean source build. Its signature matches the prior build. The 57 desktop Flutter checks cover selected flows, including reader scrolling, eraser controls, startup registration and OCR upgrades.

Physical-device launch, cloud backup and restore, and real scans still need verification. Automatic erasing can affect artwork or leave visible text. Keep your original. Large files require enough working space on the phone.

For feedback, include the Android version, phone model, build number and steps to reproduce. Use fictional samples. Keep real documents, credentials and recovery keys private.
