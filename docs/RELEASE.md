# Database 1.9.6 beta 1 for Android

**Android 8.0 or newer · ARM64 and ARMv7 · Build 40**

[Download Database 1.9.6 for Android (168 MB)](https://github.com/Bhasmaasur/Database/releases/download/v1.9.6-beta.1/Database-1.9.6.apk)

### What changed

- Android opens straight to Home or the lock screen, skipping the extra 1.7-second logo animation.
- Pages slide in over 210 ms and out over 170 ms. You can still swipe back.
- The plus menu, New page sheet and navigation controls use simpler effects. Menus follow the keyboard without a second animation.
- Tools loads sections as you scroll. In a 390 × 840 layout test, it built 21 icons on opening instead of 36.
- Typing in Note and Thing updates the Save button without rebuilding the entire form.

### Install or update

Back up your documents first. Open **Database-1.9.6.apk** and choose **Update** if you have Database installed. If Android rejects the update, keep your current installation and storage intact.

APK SHA-256

```text
a93c26069dc2c487a108ca9d11896afc4c37a2933e10b0b941ead97781f7b09c
```

### Verification

The signed APK uses updated Flutter code with the Android host and native libraries from 1.9.5. Its signing certificate matches the previous release. A fresh source build will differ from this APK.

All 62 local Flutter checks passed, including a comparison of the menu layouts, repeated menu opening, scrolling to the last tool and form validation. Frame rates on physical devices, upgrades, cloud restore and camera scans still need testing. Keep original documents when trying automatic erasing.

If you notice stutter, please report your device model, Android version, refresh rate and the steps that triggered it. Use sample files and keep private documents and credentials out of reports.
