#!/usr/bin/env bash
# Build from the same source revision on Android and in the JVM checks.
set -euo pipefail
cd "$(dirname "$0")/.."
src=.deps/mupdf
rev=7f219ad862f17bb33eb1f4f716a8c03c1b588d9e
if [[ ! -d "$src/.git" ]]; then
  git clone --depth 1 --single-branch --branch 1.28.7 https://github.com/ArtifexSoftware/mupdf.git "$src"
fi
cd "$src"
test "$(git rev-parse HEAD)" = "$rev" || { echo 'Unexpected MuPDF revision' >&2; exit 1; }
git diff --quiet HEAD --ignore-submodules || { echo 'Modified MuPDF source' >&2; exit 1; }
if [[ ${1:-} == --java-only ]]; then exit 0; fi
git submodule update --init --depth 1 --jobs 4 -- thirdparty
git diff --quiet HEAD || { echo 'Modified MuPDF dependency' >&2; exit 1; }
