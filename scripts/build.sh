#!/bin/sh
# Usage: scripts/build.sh [version] -> dist/DeskPaw.app and dist/DeskPaw-<version>.zip (universal)
set -e
cd "$(dirname "$0")/.."
VER="${1:-1.0.0}"

if [ ! -f assets/AppIcon.icns ]; then
  swift scripts/make_icon.swift
fi

rm -rf dist && mkdir -p dist/DeskPaw.app/Contents/MacOS dist/DeskPaw.app/Contents/Resources
if [ -f assets/AppIcon.icns ]; then
  cp assets/AppIcon.icns dist/DeskPaw.app/Contents/Resources/AppIcon.icns
fi

swiftc -O -target arm64-apple-macos13.0 DeskPawCore.swift DeskPawRenderer.swift DeskPawUI.swift main.swift -o dist/deskpaw-arm64
swiftc -O -target x86_64-apple-macos13.0 DeskPawCore.swift DeskPawRenderer.swift DeskPawUI.swift main.swift -o dist/deskpaw-x86_64
lipo -create dist/deskpaw-arm64 dist/deskpaw-x86_64 -output dist/DeskPaw.app/Contents/MacOS/deskpaw
rm dist/deskpaw-arm64 dist/deskpaw-x86_64

sed "s/__VERSION__/$VER/g" Info.plist > dist/DeskPaw.app/Contents/Info.plist
codesign --force --deep --sign - -r="designated => identifier \"dev.lookforexcuses.deskpaw\"" dist/DeskPaw.app
(cd dist && ditto -c -k --keepParent DeskPaw.app "DeskPaw-$VER.zip")
mkdir -p web/downloads
cp "dist/DeskPaw-$VER.zip" "web/downloads/DeskPaw-$VER.zip"
shasum -a 256 "dist/DeskPaw-$VER.zip"
echo "built dist/DeskPaw-$VER.zip"
