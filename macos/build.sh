#!/bin/sh
# Build Fish Pond Wallpaper.app for macOS into dist/, from macos/Sources and the wallpaper page the GNOME
# extension uses (extension/renderer/pond.html). Needs the Xcode command line tools.
set -eu
cd "$(dirname "$0")/.."

app="dist/Fish Pond Wallpaper.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp macos/Info.plist "$app/Contents/"
cp extension/renderer/pond.html macos/orbit.html macos/foxglove.html macos/cloudsound.html macos/reef.html \
    macos/wood.html macos/tunnel.html macos/volcano.html macos/planet.html macos/rain.html \
    macos/lake.html macos/dragon.html macos/pipe.html extension/icons/bar-pond.svg \
    "$app/Contents/Resources/"

arch="${ARCHS:-$(uname -m)}"
for a in $arch; do
    swiftc -O -swift-version 5 -target "$a-apple-macos13.0" \
        -framework AppKit -framework WebKit -framework IOKit -framework ServiceManagement \
        -o "dist/KoiPond-$a" macos/Sources/*.swift
done
lipo -create dist/KoiPond-* -output "$app/Contents/MacOS/KoiPond"
rm -f dist/KoiPond-*

# Ad hoc signature, so the app runs on this Mac and can register itself to open at login.
codesign --force --sign - "$app"
echo "$app"
