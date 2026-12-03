#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export THEOS=${THEOS:-"$PWD/.toolchain/theos"}
sdk=${IOS_SDK:-"$PWD/.toolchain/iPhoneOS9.3.sdk"}
test -f "$THEOS/makefiles/common.mk" || { echo "Theos manquant : $THEOS" >&2; exit 1; }
test -d "$sdk" || { echo "SDK iOS manquant : $sdk" >&2; exit 1; }
mkdir -p "$THEOS/sdks" build
if [ ! -e "$THEOS/sdks/iPhoneOS9.3.sdk" ]; then
    ln -s "$sdk" "$THEOS/sdks/iPhoneOS9.3.sdk"
fi
make -C tweak clean package FINALPACKAGE=1
cp tweak/packages/com.legacydrop.share_0.1.0_iphoneos-arm.deb build/
echo "Paquet : $PWD/build/com.legacydrop.share_0.1.0_iphoneos-arm.deb"
