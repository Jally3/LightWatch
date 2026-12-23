#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
version="1.0.0"
out="${1:-../build}"
app="$out/LightWatch.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>LightWatch</string>
<key>CFBundleIdentifier</key><string>local.qingshao.monitor</string>
<key>CFBundleName</key><string>LightWatch</string>
<key>CFBundleDisplayName</key><string>LightWatch</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>$version</string>
<key>CFBundleIconFile</key><string>Monitor.icns</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>LSUIElement</key><true/>
<key>CFBundleDevelopmentRegion</key><string>zh-Hans</string>
<key>CFBundleLocalizations</key><array><string>zh-Hans</string></array>
</dict></plist>
PLIST
cp Monitor.icns "$app/Contents/Resources/"
architectures=("$(uname -m)")
if [[ "${UNIVERSAL:-0}" == 1 ]]; then
  architectures=(arm64 x86_64)
fi
binary="$app/Contents/MacOS/LightWatch"
slices=()
for arch in "${architectures[@]}"; do
  target="$arch-apple-macosx13.0"
  clang -O2 -target "$target" -c Native.c -o "$out/native-$arch.o"
  swiftc -module-cache-path "$out/ModuleCache" -target "$target" \
    -O -whole-module-optimization -import-objc-header Native.h "$out/native-$arch.o" \
    Core.swift Panel.swift Floating.swift main.swift -o "$out/LightWatch-$arch"
  slices+=("$out/LightWatch-$arch")
done
xcrun lipo -create "${slices[@]}" -output "$binary"
codesign --force -s - --identifier local.qingshao.monitor "$app"
codesign --verify --strict --all-architectures "$app"
