#!/usr/bin/env bash
# JVM tests for the actual Android eraser classes. No emulator or OCR session.
set -euo pipefail
bash "$(dirname "$0")/prepare_model.sh"
cd "$(dirname "$0")/../mobile/apps/database"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
src=android/app/src/main/java/app/database/vault
version=$(sed -n "s/.*implementation 'com.artifex.mupdf:fitz:\([^']*\)'.*/\1/p" android/app/build.gradle)
curl -fsSL --retry 2 --max-time 60 \
  "https://maven.ghostscript.com/com/artifex/mupdf/fitz/$version/fitz-$version.aar" -o "$work/fitz.aar"
unzip -p "$work/fitz.aar" classes.jar > "$work/fitz.jar"
# Compile against the same JNI bindings as Android, then exercise the model
# on Linux with the desktop CPU runtime. Verify both downloads before use.
curl -fsSL --retry 2 --max-time 180 \
  https://github.com/ente/ort-packaging/releases/download/ort-1.31.0-r1/onnxruntime-webgpu-android-1.31.0-r1.aar -o "$work/ort.aar"
curl -fsSL --retry 2 --max-time 180 \
  https://repo.maven.apache.org/maven2/com/microsoft/onnxruntime/onnxruntime/1.23.2/onnxruntime-1.23.2.jar -o "$work/cpu.jar"
echo "e1a55bd0fe8f03c7c0a2ee4e1f9e90fd0630302bed79cba5cb78418450749f48  $work/ort.aar" | sha256sum -c -
echo "e0ab4a1af57d2da09097202f2dfd691e390c82e81183314788ccde4cf7c3cc38  $work/cpu.jar" | sha256sum -c -
echo "c9535ab7449cc566c0a9509017db34644813af5fba59af0998e4194433c1a832  assets/models/watermark-v1.onnx" | sha256sum -c -
echo "39fdf27282999d5f24a7598037ac07d8ac43be1c37bc806721cd9b7e6c20c16f  assets/models/cleanup-20m-v2.onnx" | sha256sum -c -
unzip -p "$work/ort.aar" classes.jar > "$work/ort.jar"
cp="$work/ort.jar:$work/fitz.jar:android/app/libs/tesseract4android-4.8.jar:$ANDROID_HOME/platforms/android-36/android.jar"
javac -proc:none -cp "$cp" -d "$work" "$src"/*.java \
  tool/Test{CandidateGuards,Restore,GrayStamp,Eraser,OverlayIndex,Ink,Margin,OutlineStamp,PageRecovery,CleanupModel}.java
for test in GrayStamp Eraser OverlayIndex Ink Margin OutlineStamp; do
  java -ea -Djava.awt.headless=true -cp "$work:$cp" "app.database.vault.Test$test"
done
java -ea -cp "$work:$work/cpu.jar:$cp" app.database.vault.TestRestore assets/models/watermark-v1.onnx
java -ea -cp "$work:$work/cpu.jar:$cp" app.database.vault.TestCleanupModel assets/models/cleanup-20m-v2.onnx
# Optional generated classification suite when the training dependencies exist.
if python3 -c 'import numpy, scipy, onnx, onnxruntime' 2>/dev/null; then
  python3 tool/evaluate_cleanup.py --tsv > "$work/candidates.tsv"
  java -ea -cp "$work:$work/cpu.jar:$cp" app.database.vault.TestCandidateGuards \
    assets/models/cleanup-20m-v2.onnx < "$work/candidates.tsv"
fi
javac -proc:none -cp "$work:$cp" -d "$work" tool/TestDeviceSecrets.java tool/TestWebOrigin.java
java -ea -cp "$work:$cp" app.database.vault.TestDeviceSecrets
java -ea -cp "$work:$cp" app.database.vault.TestWebOrigin
