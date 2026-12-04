#!/bin/bash
# Regenerate the checked-in ICNS and documentation mark after editing draw-icon.swift.
set -euo pipefail
cd "$(dirname "$0")/../.."
mkdir -p .build
work=$(mktemp -d "$PWD/.build/icon.XXXXXX")
trap 'rm -rf "$work"' EXIT
setdir="$work/Folderit.iconset"
mkdir "$setdir"
swift scripts/artwork/draw-icon.swift "$work/master.png"
for points in 16 32 128 256 512; do
    sips -z "$points" "$points" "$work/master.png" --out "$setdir/icon_${points}x${points}.png" >/dev/null
    double=$((points * 2))
    sips -z "$double" "$double" "$work/master.png" --out "$setdir/icon_${points}x${points}@2x.png" >/dev/null
done
iconutil -c icns "$setdir" -o scripts/artwork/Folderit.icns
cp "$setdir/icon_128x128@2x.png" docs/images/folderit.png
