#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
umask 077
out="$PWD/build/91503"
export TMPDIR="$out/tmp" CLANG_MODULE_CACHE_PATH="$out/cache"
mkdir -p "$out/mini" "$out/tmp" "$out/cache"
swiftc -target "$(uname -m)-apple-macosx26.0" -module-cache-path "$out/cache" -parse-as-library \
    -D CHECK -D SWITCH_FIXTURE ../WindowSearch.swift ./*.swift UI/*.swift Checks/Mini/Switch.swift -o "$out/mini/Switch"
for name in Fixture SwitchCheck; do
    app="$out/mini/$name.app"
    mkdir -p "$app/Contents/MacOS"
    cp "$out/mini/Switch" "$app/Contents/MacOS/$name"
    cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleName</key><string>$name</string>
<key>CFBundleExecutable</key><string>$name</string>
<key>CFBundleIdentifier</key><string>local.kessik.reach.switch$(echo "$name" | tr A-Z a-z)</string>
<key>CFBundlePackageType</key><string>APPL</string>
</dict></plist>
PLIST
    codesign --force --sign - "$app"
done
"$out/mini/SwitchCheck.app/Contents/MacOS/SwitchCheck"
