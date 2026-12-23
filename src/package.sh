#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

mkdir -p build
out="$(mktemp -d "$PWD/build/package.XXXXXXXX")"
trap 'rm -rf "$out"' EXIT
UNIVERSAL=1 ./src/build.sh "$out"
app="$out/LightWatch.app"
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")
name="LightWatch-$version-universal.dmg"
xcrun lipo "$app/Contents/MacOS/LightWatch" -verify_arch arm64 x86_64

# Only the signed app and the Applications shortcut belong on the disk image.
mkdir "$out/image"
ditto --noextattr --noqtn --norsrc "$app" "$out/image/LightWatch.app"
ln -s /Applications "$out/image/Applications"
hdiutil create -volname "LightWatch $version" -fs HFS+ -format UDZO \
  -srcfolder "$out/image" "$out/$name"
hdiutil verify "$out/$name"
mv "$out/$name" "build/$name"
(cd build && shasum -a 256 "$name" > "$name.sha256" && shasum -a 256 -c "$name.sha256")
