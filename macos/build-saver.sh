#!/bin/sh
# Build the Fish Pond Wallpaper screen saver into dist/, from macos/Saver and the wallpaper page.
set -eu
cd "$(dirname "$0")/.."

saver="dist/Fish Pond Wallpaper.saver"
rm -rf "$saver"
mkdir -p "$saver/Contents/MacOS" "$saver/Contents/Resources"
cp macos/Saver/Info.plist "$saver/Contents/"
cp extension/renderer/pond.html macos/orbit.html "$saver/Contents/Resources/"

arch="${ARCHS:-arm64 x86_64}"
for a in $arch; do
    swiftc -O -swift-version 5 -target "$a-apple-macos13.0" -emit-library -module-name KoiPondSaver \
        -Xlinker -bundle -framework AppKit -framework ScreenSaver -framework WebKit -framework IOKit \
        -o "dist/KoiPondSaver-$a" macos/Saver/*.swift
done
lipo -create dist/KoiPondSaver-* -output "$saver/Contents/MacOS/KoiPondSaver"
rm -f dist/KoiPondSaver-*
codesign --force --sign - "$saver"
echo "$saver"
