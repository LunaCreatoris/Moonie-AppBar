#!/usr/bin/env bash
# Derive the macOS app icon from the guide's mark: every size macOS asks for, from 16 to
# 1024 pixels, rasterised from the SVG, then packed by iconutil.
#
#   scripts/icon.sh <mark.svg> <AppIcon.icns>
#
# The mark is the source asset (moonie-marks); the icon is only ever produced from it.
set -euo pipefail

mark=${1:?usage: icon.sh <mark.svg> <AppIcon.icns>}
icns=${2:?usage: icon.sh <mark.svg> <AppIcon.icns>}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
set=$work/AppIcon.iconset
mkdir -p "$set"
for size in 16 32 128 256 512; do
  nix shell nixpkgs#librsvg --command rsvg-convert -w "$size" -h "$size" "$mark" -o "$set/icon_${size}x${size}.png"
  double=$((size * 2))
  nix shell nixpkgs#librsvg --command rsvg-convert -w "$double" -h "$double" "$mark" -o "$set/icon_${size}x${size}@2x.png"
done
/usr/bin/iconutil -c icns "$set" -o "$icns"
echo "$icns"
