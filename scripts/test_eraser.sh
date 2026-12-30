#!/usr/bin/env bash
# JVM tests for the actual Android eraser classes. No emulator or OCR session.
set -euo pipefail
cd "$(dirname "$0")/../mobile/apps/database"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
src=android/app/src/main/java/app/database/vault
version=$(sed -n "s/.*implementation 'com.artifex.mupdf:fitz:\([^']*\)'.*/\1/p" android/app/build.gradle)
curl -fsSL --retry 2 --max-time 60 \
  "https://maven.ghostscript.com/com/artifex/mupdf/fitz/$version/fitz-$version.aar" -o "$work/fitz.aar"
unzip -p "$work/fitz.aar" classes.jar > "$work/fitz.jar"
cp="$work/fitz.jar:android/app/libs/tesseract4android-4.8.jar:$ANDROID_HOME/platforms/android-36/android.jar"
javac -proc:none -cp "$cp" -d "$work" "$src"/*.java \
  tool/Test{GrayStamp,Eraser,OverlayIndex,Ink,Margin,OutlineStamp}.java
for test in GrayStamp Eraser OverlayIndex Ink Margin OutlineStamp; do
  java -ea -Djava.awt.headless=true -cp "$work:$cp" "app.database.vault.Test$test"
done
