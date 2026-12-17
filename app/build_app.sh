#!/bin/sh
# Build ClaudeMeter.app into the build folder at the top of the repo.
set -eu

app_source="$(cd "$(dirname "$0")" && pwd)"
bundle="$app_source/../build/ClaudeMeter.app"

swift build --package-path "$app_source" --configuration release --product ClaudeMeter
binary_folder="$(swift build --package-path "$app_source" --configuration release --show-bin-path)"

rm -rf "$bundle"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources"
cp "$binary_folder/ClaudeMeter" "$bundle/Contents/MacOS/ClaudeMeter"
cp "$app_source/Resources/Info.plist" "$bundle/Contents/Info.plist"

# On non-Retina screens, macOS draws a gray frame around icons that have their
# own 16 and 32 pixel images. Without these two, it scales down a larger image
# and adds no frame. This uses a copy, so the original icon set stays complete.
iconset="$app_source/../build/AppIcon.iconset"
rm -rf "$iconset"
cp -R "$app_source/Resources/AppIcon.iconset" "$iconset"
rm "$iconset/icon_16x16.png" "$iconset/icon_32x32.png"
iconutil --convert icns --output "$bundle/Contents/Resources/AppIcon.icns" "$iconset"
rm -rf "$iconset"

# "-" means an ad hoc signature, which is enough to run on this Mac.
codesign --force --sign - "$bundle"
