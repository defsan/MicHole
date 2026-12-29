#!/bin/bash
set -eu
cd "$(dirname "$0")"
app=work/MicHole.app
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Silence.wav Cues/*.wav MicHole.icns "$app/Contents/Resources/"
swiftc -O Input.swift Press.swift Routing.swift Hotkey.swift Access.swift CallControl.swift Recent.swift Voice.swift Settings.swift main.swift -o "$app/Contents/MacOS/MicHole"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIconFile</key><string>MicHole.icns</string>
<key>CFBundleURLTypes</key><array><dict><key>CFBundleURLName</key><string>io.github.defsan.MicHole.sound</string><key>CFBundleURLSchemes</key><array><string>michole</string></array></dict></array>
<key>CFBundleExecutable</key><string>MicHole</string>
<key>CFBundleIdentifier</key><string>io.github.defsan.MicHole</string>
<key>CFBundleName</key><string>MicHole</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>13</string>
<key>CFBundleShortVersionString</key><string>2.10</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$app"
codesign --verify --strict "$app"
