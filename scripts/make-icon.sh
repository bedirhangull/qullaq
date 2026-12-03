#!/usr/bin/env bash
# Regenerates every AppIcon size from scripts/make-icon.swift.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ICONSET="$ROOT/Qullaq/Assets.xcassets/AppIcon.appiconset"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

swift "$ROOT/scripts/make-icon.swift" "$TMP/icon_1024.png"

for spec in "16 16x16 1x" "32 16x16 2x" "32 32x32 1x" "64 32x32 2x" \
            "128 128x128 1x" "256 128x128 2x" "256 256x256 1x" "512 256x256 2x" \
            "512 512x512 1x" "1024 512x512 2x"; do
    read -r px name scale <<<"$spec"
    if [[ "$scale" == "1x" ]]; then file="icon_${name}.png"; else file="icon_${name}@2x.png"; fi
    sips -z "$px" "$px" "$TMP/icon_1024.png" --out "$ICONSET/$file" >/dev/null
done

echo "AppIcon written to $ICONSET"
