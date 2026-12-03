#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app="$PWD/build/mac/LegacyDrop.app"
mkdir -p "$app/Contents/MacOS"
cp macos/Info.plist "$app/Contents/Info.plist"
mkdir -p "$app/Contents/Resources" build/mac/LegacyDrop.iconset
swift scripts/draw-mac-icon.swift build/mac/LegacyDrop.iconset
iconutil -c icns build/mac/LegacyDrop.iconset -o "$app/Contents/Resources/LegacyDrop.icns"
xcrun swiftc -O -target arm64-apple-macos11.0 -framework AppKit -framework Security macos/LegacyDropMac.swift -o "$app/Contents/MacOS/LegacyDrop"
codesign --force --sign - "$app"
mkdir -p build
ditto -c -k --sequesterRsrc --keepParent "$app" build/LegacyDrop-macOS-0.1.0.zip
echo "Application : $app"
echo "Archive : $PWD/build/LegacyDrop-macOS-0.1.0.zip"
