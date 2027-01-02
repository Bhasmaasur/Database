# Building Database for Android

For the published build, use the [v1.12.5 source with offline models](https://github.com/Bhasmaasur/Database/releases/download/v1.12.5/Database-1.12.5-source.zip) or check out [the exact release tag](https://github.com/Bhasmaasur/Database/tree/v1.12.5). The default branch may differ from the published app.

The app targets Android API 36, with API 26 as the minimum. The packaged native dependencies support ARM64 and ARMv7. The eraser runs in the Android host. Rebuild the host together with the Flutter app.

## Stable Android updates

For 1.12.5 use build 54, tag `v1.12.5` and asset `Database-1.12.5.apk`. Future releases must increase both the three-part version and the Android version code. Use the original signing key and application ID. Stage the signed APK in a draft, verify the GitHub asset size and SHA-256 digest against the local APK, then publish the full release as latest with prerelease disabled. The updater reads GitHub's latest release endpoint and checks the APK, version and installed signer before asking Android to install it.

Before publishing, test an in-place upgrade from the previous stable build on an ARM device with a disposable vault. Test Android text, URL and attachment shares from cold and warm starts. Check light and dark discard dialogs, SVG editing and compressed SVG round trips. Verify Drive and Telegram random access on mixed-size PDFs, network loss and retry, legacy restore, password changes across updated devices, and light and dark previews. Exercise update cancellation, declined installer permission, re-entry and a mismatched signer on a test device. Keep signing material outside the repository.

## Tools

Use Linux, Git, Python 3.11 or newer, Flutter 3.50.3 with its bundled Dart SDK, a JDK (the workflow selects 21), Android SDK platform 36, Build Tools 36.0.0, NDK 28.2.13676358, and stable Rust with rustup. Set the Android SDK path and accept SDK licences locally. Start in the repository root.

```sh
flutter doctor -v
rustup target add aarch64-linux-android armv7-linux-androideabi
python3 scripts/check_source.py
bash scripts/prepare_model.sh
bash scripts/prepare_mupdf.sh
bash scripts/test_flutter.sh
```

The Android build compiles the Java bindings and native engine from the pinned MuPDF 1.28.7 source. Keep the checkout under `.deps/mupdf` next to the app source. The JVM tests use the same Java code.

The full release source ZIP includes the offline classifier. In a Git checkout, run `bash scripts/prepare_model.sh` before building. It downloads the 80 MB model from this repository’s 1.9.9 beta 1 release and checks its SHA-256. Both test scripts also perform this step. The app ships with the model and uses it offline.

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

### Eraser regression test with desktop MuPDF

The Java source check compiles `tool/TestPageRecovery.java` with the Android classes. To run it, use a desktop JVM with the matching MuPDF Java JNI library on the native library path, MuPDF bindings and the eraser classes on the classpath, and assertions enabled. Run `app.database.vault.TestPageRecovery`. It builds a six-page test PDF, exercises the promotional link, nested form, repeated translucent stamps and a tilted caption, then reopens the result and checks the original bytes and retained text. This integration test requires native MuPDF and runs separately from the regular CI checks.

### Offline watermark and link classifier

The 1.9.9 preview uses a 20,000,000-parameter ONNX classifier. It starts with the 1.9.8 checkpoint, widens the first two layers, adds a hidden layer and fine-tunes all four layers on 40,986 synthetic rows for four epochs. The second stage trains a low-rank correction and the output layers on 22,000 rows, including examples reused from the first stage. It folds the correction into the second weight matrix for export. The layer widths are 1,536 → 9,293 → 605 → 154 → 3, including 19,989,945 weights and 10,055 biases. The three classes are ordinary content, watermark and promotion.

Run these commands in `mobile/apps/database` with Python 3.12. Keep the 1.9.8 checkpoint unchanged.

```sh
python3 -m pip install numpy==2.6.0 scipy==1.17.0 onnx==1.24.0 onnxruntime==1.32.0
OPENBLAS_NUM_THREADS=4 python3 tool/train_cleanup_20m.py
python3 tool/evaluate_cleanup.py
```

Training uses synthetic text and URLs only. The script writes `assets/models/cleanup-20m-v2.onnx`. Its packaged SHA-256 is `39fdf27282999d5f24a7598037ac07d8ac43be1c37bc806721cd9b7e6c20c16f`. Math libraries can change the exported bytes. Check the results before updating the hash pins in the Android package checker and the eraser tests. The previous 4 MB model is available when the 80 MB model cannot be copied to local storage.

The model needs structural checks. The Android classifier requires eligible text geometry, labels or URL paths and a model score of at least 0.995. The development set and stress cases informed calibration. The separate 900-example validation set includes generator credits, invitation paths, follow prompts, references and handbook URLs. With the Java eligibility checks enabled, results were as follows.

| Classifier | Credits detected | Promotions detected | Ordinary references flagged |
| --- | ---: | ---: | ---: |
| 1.9.8 | 171/180 | 155/360 | 0/360 |
| 1.9.9 | 180/180 | 223/360 | 0/360 |

The 20M classifier by itself flagged 124 of 360 ordinary references in this test. Keep the Java checks in place. The Python command above reports unguarded results. Run `bash scripts/test_eraser.sh` from the repository root with the same Python dependencies for guarded results. These counts measure individual synthetic candidates. They cannot predict success on whole PDFs. Larger weights increase memory and per-candidate latency. The app caches repeated candidates within each job.

All links mode removes PDF Link annotations, including internal page links, through the document engine. Printed text and URLs embedded in images can remain. The classifier does not reconstruct pixels. The separate image restoration model is unchanged. With desktop MuPDF JNI available, run `TestPageRecovery` with the classifier path and assertions enabled to verify both link modes, repeated stamps, protected text and the unchanged source in a generated six-page PDF.

### Signature photo cleanup

The small ink opacity network ships as Dart constants. Its two inputs measure darkness relative to nearby paper and the support of adjacent pixels. A lookup table keeps inference independent of image size per pixel. Image decoding limits the long edge to 2,560 pixels. A worker isolate builds a transparent mask, which the editor recolours before PDF insertion.

From `mobile/apps/database`, regenerate the parameters with `OPENBLAS_NUM_THREADS=1 python3 tool/train_signature.py` and NumPy 2.6.0. This uses generated numerical samples and reads no photos. The Flutter tests exercise both opaque and transparent input, cancellation, and the navigation buttons.
