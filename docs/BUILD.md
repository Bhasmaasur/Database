# Building Database for Android

The app targets Android API 36, with API 26 as the minimum. The packaged native dependencies support ARM64 and ARMv7. The eraser runs in the Android host. Rebuild the host together with the Flutter app.

## Tools

Use Linux, Git, Python 3.11 or newer, Flutter 3.50.3 with its bundled Dart SDK, a JDK (the workflow selects 21), Android SDK platform 36, Build Tools 36.0.0, NDK 28.2.13676358, and stable Rust with rustup. Set the Android SDK path and accept SDK licences locally. Start in the repository root.

```sh
flutter doctor -v
rustup target add aarch64-linux-android armv7-linux-androideabi
python3 scripts/check_source.py
bash scripts/test_flutter.sh
```

The Flutter script fetches workspace dependencies, generates localizations and runs the selected tests. The first build needs network access for Flutter, Cargo, Gradle, the Android runtime packages and MuPDF. The GitHub workflow runs the source checks on pushes to main and pull requests. Running **Database checks** manually adds the Android job with a disposable signing key. The job retains a test-signed APK for one day. Only distribute a release signed with the original key.

## Development build

After preparing Flutter dependencies, run the following in a fresh shell from the root.

```sh
cd mobile/apps/database
flutter build apk --debug --target-platform android-arm,android-arm64
```

Test development builds on a separate device or profile. A debug signature cannot update the distributed APK.

## Signed build

Keep your production key and passwords outside the repository. For a local build, supply the following environment variables through your private build environment.

| Variable | Purpose |
| --- | --- |
| `SIGNING_KEY_PATH` | Absolute path to the private keystore |
| `SIGNING_KEY_ALIAS` | Key alias |
| `SIGNING_KEY_PASSWORD` | Key password |
| `SIGNING_STORE_PASSWORD` | Keystore password |

A local `mobile/apps/database/android/key.properties` takes precedence if present. Never commit that file. From the repository root, after running the Flutter setup above, run the following.

```sh
cd mobile/apps/database
flutter build apk --release --target-platform android-arm,android-arm64
apk=build/app/outputs/flutter-apk/app-release.apk
python3 tool/check_android_apk.py "$apk"
"$ANDROID_HOME/build-tools/36.0.0/apksigner" verify --verbose --print-certs "$apk"
sha256sum "$apk"
```

Compare the signing certificate with the previous release before testing an upgrade. If you distribute a newly built APK, calculate fresh checksums and update the release notes. Direct Drive sign-in also needs the matching Google Android client configuration.

## Additional tests and code generation

The Rust bridge code is checked in. After changes to its API use `cargo codegen frb database` from `rust` and review the resulting bindings. For the larger test suite, install libsodium and SQLite on the host and run the following from the repository root.

```sh
(cd rust && cargo test -p telegram-store)
(cd rust && cargo build --release -p database-frb --features flutter)
(cd rust && cargo build -p telegram-store --example mock_telegram)
(cd mobile/apps/database && flutter test -j 1)
```

The document end-to-end test uses [a desktop PDF host](../mobile/apps/database/test/end_to_end/pdf_host.dart) and skips when `PDF_HOST` is unset. Its three-page fixture contains fictional practice text. The short suite uses mocks and cannot validate device camera quality, real storage providers or recovery after an upgrade.

## AI eraser checks

Run `bash scripts/test_eraser.sh` from the repository root with JDK 21, curl, unzip and Android SDK platform 36 under `ANDROID_HOME`. It compiles the Android Java sources against the app's MuPDF version and tests the detector, pixel filter, PDF operators and link matching on the JVM. These checks do not load the native PDF engine or exercise the Android UI.

To regenerate the offline gray stamp classifier, run `node tool/train_gray.cjs` from `mobile/apps/database` with Node 18 or later. The script uses a fixed seed, 16,000 synthetic letter and graphics masks and a separate 4,800-mask validation set. It prints a confusion matrix and writes `GrayModel.java`. Those counts describe the binary mask classifier only. The page detector also checks tone, position, geometry and overlapping print.

For the restoration network, download [FODUU’s original weights](https://huggingface.co/foduucom/Watermark_Removal/resolve/e75b840dc74b7d213833c4ef5cc1cea63c19e81d/model.pth) outside the checkout. From `mobile/apps/database` run `python3 tool/convert_watermark.py /path/to/model.pth assets/models/watermark-v1.onnx` with Python 3.12, NumPy and ONNX 1.24.0. The converter checks the upstream digest, reads weight arrays directly, stores convolution weights at 8 bits per channel value and uses 128 × 128 tiles. Check the result with `bash scripts/test_eraser.sh` from the repository root. The test uses the desktop ONNX runtime for CPU inference and the APK packages the Android runtime for both ARM architectures.

For device testing, compare Original and Cleaned on a mix of scans, digital PDFs, cropped pages and documents with internal links. Reopen the saved copy and verify text selection, page count, retained citations and any intended link removals. Include clean control pages to check for unintended edits.
