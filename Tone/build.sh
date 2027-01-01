#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
app="${1:-$HOME/Applications/MonitorControl Tone.app}"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp License.txt "$app/Contents/Resources/"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>io.github.cjl99.MonitorControlTone</string>
<key>CFBundleName</key><string>MonitorControl Tone</string>
<key>CFBundleExecutable</key><string>MonitorControlTone</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSUIElement</key><true/>
<key>CFBundleShortVersionString</key><string>0.1.1</string>
<key>CFBundleVersion</key><string>1</string>
</dict></plist>
PLIST
swiftc -swift-version 5 -import-objc-header MonitorControl/Support/Bridging-Header.h \
  MonitorControl/Support/Arm64DDC.swift Tone/*.swift -F/System/Library/PrivateFrameworks \
  -framework CoreDisplay -o "$app/Contents/MacOS/MonitorControlTone"
codesign --force --sign - "$app"
