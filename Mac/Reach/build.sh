#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
umask 077
out="$PWD/build/91503"
app="$out/Reach.app"
mkdir -p "$app/Contents/MacOS" "$out/cache" "$out/tmp"
export TMPDIR="$out/tmp" CLANG_MODULE_CACHE_PATH="$out/cache"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Reach</string>
<key>CFBundleExecutable</key><string>Reach</string>
<key>CFBundleIdentifier</key><string>local.kessik.reach.agent91503</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>NSMicrophoneUsageDescription</key><string>Reach uses your microphone to draft a request when you turn it on.</string>
<key>NSSpeechRecognitionUsageDescription</key><string>Reach transcribes speech on this Mac for you to review.</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSQuitAlwaysKeepsWindows</key><false/>
</dict></plist>
PLIST
swiftc -target "$(uname -m)-apple-macosx26.0" -module-cache-path "$out/cache" -parse-as-library \
    -O ../WindowSearch.swift ./*.swift UI/*.swift -o "$app/Contents/MacOS/Reach"
mkdir -p "$app/Contents/Resources/Handoff"
cp Handoff/handoff.py Handoff/page.html Handoff/page.js Handoff/projects.json Handoff/reference.json "$app/Contents/Resources/Handoff/"
mkdir -p "$app/Contents/Resources/General"
cp General/operator_loop.py General/planner.py General/backends.py General/ax_backend.py "$app/Contents/Resources/General/"
cp -R General/fixtures "$app/Contents/Resources/General/"
swiftc -O -parse-as-library -module-cache-path "$out/cache" General/Testbed/Testbed.swift -o "$app/Contents/Resources/General/testbed"
swiftc -O -parse-as-library -module-cache-path "$out/cache" General/AXHelper/AXHelper.swift -o "$app/Contents/Resources/General/ax_helper"
codesign --force --sign - "$app"
codesign --verify "$app"
echo "$app"
