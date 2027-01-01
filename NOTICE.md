# Database notices

Database is developed by **Bhasmaasur**. This version modifies the upstream Android vault application, version 1.0.15, from <https://github.com/ente/ente>.

Original code © Ente Technologies, Inc. and contributors.
Modified on 29 December 2026. Database is distributed under the GNU Affero General Public License, version 3, without any warranty. See [LICENSE](LICENSE).

The upstream authors do not develop, support or endorse Database. Third-party names and marks belong to their owners.

## What was changed

- Database stores documents locally and supports backups through Telegram Saved Messages and Google Drive.
- Server-dependent account, subscription and sharing features were removed. Share sends a document to another app.
- The scanner and text recognition models ship with the app.
- Database uses its own name, Android app ID, logo, icon, interface, PDF tools and offline overlay classifier.

## Models

- [FODUU AI Watermark Removal](https://huggingface.co/foduucom/Watermark_Removal/tree/e75b840dc74b7d213833c4ef5cc1cea63c19e81d),
  [Apache 2.0](mobile/apps/database/assets/models/watermark-LICENSE.txt).
  Converted to ONNX for 128-pixel tiles with per-channel 8-bit convolution weights.
  Database applies the output only within selected regions and protects dark ink.

- Document edges: [FairScan segmentation model](https://github.com/pynicolas/fairscan-segmentation-model)
  by Pierre-Yves Nicolas, GPL-3.0, converted to ONNX by Ente.
- Text recognition: [PP-OCRv5](https://github.com/PaddlePaddle/PaddleOCR) by the PaddlePaddle
  authors, Apache-2.0, converted to ONNX by Ente.

Database renamed the local ONNX function domain in the detection and recognition models on 29 December 2026. Model weights are unchanged.

## Fonts

[Inter](https://rsms.me/inter/) and Inter Display by Rasmus Andersson, SIL Open Font License 1.1
(`mobile/packages/dbui_components/fonts/Inter-LICENSE.txt`).

[Caveat](https://github.com/googlefonts/caveat) by the Caveat Project Authors, for typed signatures,
SIL Open Font License 1.1 (`mobile/packages/dbui_components/fonts/Caveat-LICENSE.txt`).

For pages, with fewer letters and under names of their own, both SIL Open Font License 1.1:

- Page Serif is [Source Serif 4](https://github.com/adobe-fonts/source-serif) by Adobe
  (`mobile/packages/dbui_components/fonts/PageSerif-LICENSE.txt`).
- Page Mono is [IBM Plex Mono](https://github.com/IBM/plex) by IBM
  (`mobile/packages/dbui_components/fonts/PageMono-LICENSE.txt`).

## PDF tools

- [MuPDF](https://mupdf.com) 1.28.7 by Artifex Software, GNU AGPL 3.0, built from [upstream source](https://github.com/ArtifexSoftware/mupdf/tree/7f219ad862f17bb33eb1f4f716a8c03c1b588d9e) and its pinned submodules.
- [docx-preview](https://github.com/VolodymyrBaydalka/docxjs) by Volodymyr Baydalka, Apache-2.0, and
  [JSZip](https://stuk.github.io/jszip/) by Stuart Knightley and others, MIT, for *Word to PDF*. Both
  were translated for older browsers with esbuild (`mobile/apps/database/assets/web`).

## Libraries

The licences of the Dart libraries are in the APK, as `assets/flutter_assets/NOTICES.Z` (gzip). The
Telegram client uses [grammers](https://codeberg.org/Lonami/grammers), MIT or Apache-2.0. Telegram and
Google Drive are services of their owners, who have nothing to do with this app.

The local package vault_crypto_dart comes from [ente_crypto_dart](https://github.com/ente/ente_crypto_dart/tree/b3f17aac6973b630aff663e4d9f7c6ee92334a62), version 1.0.0 by Ente. Its package name, imports and metadata were adapted for Database on 29 December 2026. See [GPL v3](mobile/packages/vault_crypto_dart/LICENSE).

## Additional bundled components

The Android [asset directory](mobile/apps/database/android/app/src/main/assets) contains the Vosk and Tesseract licence files, third-party notices and acknowledgements for the slide template. See also the [Potion model notice](mobile/apps/database/assets/models/potion-NOTICE.txt) and the licences in the [web conversion directory](mobile/apps/database/assets/web).
