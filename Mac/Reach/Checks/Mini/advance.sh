#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
umask 077
out="$PWD/build/91503"
export TMPDIR="$out/tmp" CLANG_MODULE_CACHE_PATH="$out/cache"
app="$out/mini/AdvanceCheck.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$out/Reach.app/Contents/MacOS/Reach" "$app/Contents/MacOS/"
cp -R "$out/Reach.app/Contents/Resources/Handoff" "$app/Contents/Resources/"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleName</key><string>AdvanceCheck</string>
<key>CFBundleExecutable</key><string>AdvanceCheck</string>
<key>CFBundleIdentifier</key><string>local.kessik.reach.advancecheck</string>
<key>CFBundlePackageType</key><string>APPL</string>
</dict></plist>
PLIST
swiftc -target "$(uname -m)-apple-macosx26.0" -module-cache-path "$out/cache" -parse-as-library \
    -O -D CHECK ../WindowSearch.swift ./*.swift UI/*.swift Checks/Mini/Advance.swift -o "$app/Contents/MacOS/AdvanceCheck"
codesign --force --sign - "$app"
"$app/Contents/MacOS/AdvanceCheck"
