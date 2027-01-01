#!/usr/bin/env bash
# Build the Windows and Android release files.
# The Android signing password is NOT stored in export_presets.cfg.
# It is read from the environment (GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD),
# or from /workspace/secrets/keystore.env, and written into the preset only
# for the duration of the export. The preset is always restored on exit.
set -euo pipefail

PROJ="$(cd "$(dirname "$0")" && pwd)"
GODOT="${GODOT:-/workspace/godot48/Godot_v4.8-stable_linux.x86_64}"
PRESET="$PROJ/export_presets.cfg"
BACKUP="$(mktemp)"
cp "$PRESET" "$BACKUP"
restore() { cp "$BACKUP" "$PRESET"; rm -f "$BACKUP"; }
trap restore EXIT

if [ -z "${GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD:-}" ]; then
  if [ -f /workspace/secrets/keystore.env ]; then
    set -a; . /workspace/secrets/keystore.env; set +a
  fi
fi
if [ -z "${GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD:-}" ]; then
  echo "ERROR: GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD is not set" >&2
  exit 1
fi

GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD" python3 - "$PRESET" <<'PY'
import os, sys
p = sys.argv[1]
pw = os.environ["GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD"].replace('"', '\\"')
lines = open(p, encoding="utf-8").read().splitlines()
out = [f'keystore/release_password="{pw}"' if l.startswith("keystore/release_password=") else l for l in lines]
open(p, "w", encoding="utf-8").write("\n".join(out) + "\n")
PY

# usage: ./build_release.sh [windows] [android]   (no args = both)
TARGETS="${*:-windows android}"
mkdir -p "$PROJ/build/windows" "$PROJ/build/android"
for t in $TARGETS; do
  case "$t" in
    windows) echo "== Windows =="
      "$GODOT" --headless --path "$PROJ" --export-release "Windows Desktop" "$PROJ/build/windows/TheLostValley.exe" ;;
    android) echo "== Android =="
      "$GODOT" --headless --path "$PROJ" --export-release "Android" "$PROJ/build/android/TheLostValley.apk" ;;
    *) echo "unknown target: $t" >&2; exit 2 ;;
  esac
done

echo "== sizes / md5 =="
for f in "$PROJ/build/windows/TheLostValley.exe" "$PROJ/build/android/TheLostValley.apk"; do
  printf '%s  %s bytes  md5=%s\n' "$f" "$(stat -c%s "$f")" "$(md5sum "$f" | cut -d' ' -f1)"
done
