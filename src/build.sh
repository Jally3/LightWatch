#!/bin/bash
set -eu
cd "$(dirname "$0")"
out="${1:-../build}"
app="$out/LightWatch.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>LightWatch</string>
<key>CFBundleIdentifier</key><string>local.qingshao.monitor</string>
<key>CFBundleName</key><string>LightWatch</string>
<key>CFBundleDisplayName</key><string>LightWatch</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleIconFile</key><string>Monitor.icns</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>LSUIElement</key><true/>
<key>CFBundleDevelopmentRegion</key><string>zh-Hans</string>
<key>CFBundleLocalizations</key><array><string>zh-Hans</string></array>
</dict></plist>
PLIST
cp Monitor.icns "$app/Contents/Resources/"
clang -O2 -mmacosx-version-min=13.0 -c Native.c -o "$out/native.o"
swiftc -module-cache-path ../build/ModuleCache -target "$(uname -m)-apple-macosx13.0" -O -whole-module-optimization -import-objc-header Native.h "$out/native.o" Core.swift Panel.swift Floating.swift main.swift -o "$app/Contents/MacOS/LightWatch"
codesign --force -s - --identifier local.qingshao.monitor "$app"
