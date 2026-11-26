#!/usr/bin/env bash
# Build Moonie-AppBar.app from the sources and sign it ad hoc (locally, no developer ID).
#
#   scripts/build.sh <output folder>
#
# macOS only by nature (AppKit, Accessibility): see the decision register. Needs the Xcode
# Command Line Tools (swiftc, codesign). The bundle is built under a temporary name and
# moved into place, so an interrupted build never leaves a broken app.
set -euo pipefail

out=${1:?usage: build.sh <output folder>}
repo=$(cd "$(dirname "$0")/.." && pwd)
if [ "$(uname)" != Darwin ]; then
  echo "build: Moonie-AppBar is a macOS app; build it on macOS" >&2
  exit 1
fi

version=$(tr -d '[:space:]' <"$repo/VERSION")
app="$out/Moonie-AppBar.app"
partial="$out/.Moonie-AppBar.app.partial"
rm -rf "$partial"
mkdir -p "$partial/Contents/MacOS" "$partial/Contents/Resources"
sed "s/@VERSION@/$version/" "$repo/Resources/Info.plist" >"$partial/Contents/Info.plist"
# The app icon, derived from the guide's mark by `just icon`.
cp "$repo/Resources/AppIcon.icns" "$partial/Contents/Resources/AppIcon.icns"
/usr/bin/swiftc -O -warnings-as-errors -o "$partial/Contents/MacOS/Moonie-AppBar" "$repo"/Sources/*.swift
# Hardened runtime: without it, a library injected into this trusted binary (DYLD_INSERT_LIBRARIES)
# would inherit its Accessibility permission. Accessibility needs no entitlement.
/usr/bin/codesign --force --options runtime --sign - "$partial"
rm -rf "$app"
mv "$partial" "$app"
echo "$app"
