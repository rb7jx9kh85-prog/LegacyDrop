#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
sdk=${IOS_SDK:-"$PWD/.toolchain/iPhoneOS9.3.sdk"}
linker=${LEGACYDROP_LD:-"$(xcode-select -p)/usr/bin/ld-classic"}
test -d "$sdk" || { echo "SDK iOS manquant : $sdk" >&2; exit 1; }
test -x "$linker" || { echo "ld-classic manquant : $linker" >&2; exit 1; }
mkdir -p build/objects build/package/Applications/LegacyDrop.app build/package/DEBIAN
app="$PWD/build/package/Applications/LegacyDrop.app"
objects=()
for source in ios/*.m; do
    object="build/objects/$(basename "$source" .m).o"
    xcrun clang -target armv7-apple-ios6.0 -isysroot "$sdk" -fobjc-arc -fblocks -Oz -Wall -Wextra -Wno-unused-parameter -c "$source" -o "$object"
    objects+=("$object")
done
"$linker" -arch armv7 -ios_version_min 6.0 -sdk_version 9.3 -syslibroot "$sdk" \
    -framework UIKit -framework Foundation -framework CoreFoundation -framework CoreGraphics \
    -framework Security -framework AssetsLibrary -framework MobileCoreServices \
    -lobjc -lSystem -dead_strip -o "$app/LegacyDrop" "${objects[@]}"
cp ios/Info.plist ios/index.html "$app/"
swift scripts/draw-icon.swift "$app"
ldid -Sios/Entitlements.plist "$app/LegacyDrop"
cp repo/control build/package/DEBIAN/control
cp repo/postinst repo/postrm build/package/DEBIAN/
chmod 0755 build/package/DEBIAN/postinst build/package/DEBIAN/postrm
dpkg-deb --build --root-owner-group -Zgzip build/package build/com.legacydrop.app_0.1.0_iphoneos-arm.deb
file "$app/LegacyDrop"
echo "Paquet : $PWD/build/com.legacydrop.app_0.1.0_iphoneos-arm.deb"
