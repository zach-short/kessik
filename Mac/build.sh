#!/bin/bash
set -e
cd "$(dirname "$0")/.."
app="build/Kessik Mac Preview.app"
mkdir -p "$app/Contents/MacOS"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Kessik Mac Preview</string>
<key>CFBundleExecutable</key><string>KessikMac</string>
<key>CFBundleIdentifier</key><string>local.kessik.mac.preview</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
swiftc -target "$(uname -m)-apple-macosx26.0" -O -parse-as-library Mac/MiniLink.swift Mac/ClickTest.swift Mac/ClickWindow.swift Mac/WindowSearch.swift Mac/FindSession.swift Mac/FindWindow.swift Mac/RunPlan.swift Mac/Desk.swift Kessik/Features/Assistant/TideScene.swift -o "$app/Contents/MacOS/KessikMac"
codesign --force --sign - "$app"
codesign --verify "$app"
