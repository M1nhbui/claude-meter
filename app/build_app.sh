#!/bin/sh
# Build ClaudeMeter.app into the build folder at the top of the repo.
set -eu

app_source="$(cd "$(dirname "$0")" && pwd)"
bundle="$app_source/../build/ClaudeMeter.app"

swift build --package-path "$app_source" --configuration release --product ClaudeMeter
binary_folder="$(swift build --package-path "$app_source" --configuration release --show-bin-path)"

rm -rf "$bundle"
mkdir -p "$bundle/Contents/MacOS"
cp "$binary_folder/ClaudeMeter" "$bundle/Contents/MacOS/ClaudeMeter"
cp "$app_source/Resources/Info.plist" "$bundle/Contents/Info.plist"

# "-" means an ad hoc signature, which is enough to run on this Mac.
codesign --force --sign - "$bundle"
