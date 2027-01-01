#!/usr/bin/env bash
# Builds the tree that is safe to publish publicly: everything except the raw Mixamo
# character files and their textures, plus the build output and the signing material.
# Usage: ./make_public_repo.sh /path/to/output
set -euo pipefail
PROJ="$(cd "$(dirname "$0")" && pwd)"
OUT="${1:?usage: make_public_repo.sh OUTDIR}"
rm -rf "$OUT"; mkdir -p "$OUT"
cd "$PROJ"
tar cf - \
  --exclude=.godot --exclude=build --exclude=releases --exclude='*.keystore' --exclude=.env \
  --exclude='assets/*.glb' --exclude='assets/*.glb.import' \
  --exclude='assets/*_Diffuse*.png' --exclude='assets/*_Diffuse*.png.import' \
  --exclude='assets/*_Normal*.png' --exclude='assets/*_Normal*.png.import' \
  --exclude='assets/*Glossiness*.jpg' --exclude='assets/*Glossiness*.jpg.import' \
  . | tar xf - -C "$OUT"
# the web build references the full game, so it stays out of the public tree as well
rm -rf "$OUT/docs/index.pck" "$OUT/docs/index.wasm" 2>/dev/null || true
echo "public tree written to $OUT"
echo "glb files in it: $(find "$OUT" -name '*.glb' | wc -l) (expected 0)"
echo "character textures in it: $(find "$OUT" -name '*_Diffuse*.png' -o -name '*_Normal*.png' | wc -l) (expected 0)"
