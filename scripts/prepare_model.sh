#!/usr/bin/env bash
# Materialize the published classifier in a checkout. Full source ZIPs include it.
set -euo pipefail
cd "$(dirname "$0")/../mobile/apps/database/assets/models"
model=cleanup-20m-v2.onnx
digest=39fdf27282999d5f24a7598037ac07d8ac43be1c37bc806721cd9b7e6c20c16f
if [ -f "$model" ]; then
  echo "$digest  $model" | sha256sum -c -
  exit 0
fi
temporary=$(mktemp ".${model}.XXXXXX")
trap 'rm -f "$temporary"' EXIT
curl -fsSL --retry 3 --max-time 240 --proto '=https' --proto-redir '=https' \
  "https://github.com/Bhasmaasur/Database/releases/download/v1.9.9-beta.1/$model" -o "$temporary"
echo "$digest  $temporary" | sha256sum -c -
chmod 644 "$temporary"
mv "$temporary" "$model"
