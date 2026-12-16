#!/bin/bash
set -e
cd "$(dirname "$0")/.."
app="build/Kessik Mac.app"
case "$1" in
    --paired) app="build/Paired/Kessik Mac.app" ;;
    "") ;;
    *) echo "Use bash Mac/build.sh [--paired]" >&2; exit 2 ;;
esac
icons="build/Kessik.iconset"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$icons"
for size in 16 32 128 256 512; do
    src=Kessik/Assets.xcassets/AppIcon.appiconset/AppIcon.png
    sips -Z "$size" "$src" --out "$icons/icon_${size}x${size}.png" >/dev/null
    sips -Z "$((size * 2))" "$src" --out "$icons/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$icons" -o "$app/Contents/Resources/Kessik.icns"
cp Mac/Coast.png "$app/Contents/Resources/Coast.png"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIconFile</key><string>Kessik</string>
<key>CFBundleName</key><string>Kessik Mac</string>
<key>CFBundleExecutable</key><string>KessikMac</string>
<key>CFBundleIdentifier</key><string>local.kessik.mac</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
if [ "$1" = --paired ]; then
    plutil -replace CFBundleIdentifier -string local.kessik.mac.paired "$app/Contents/Info.plist"
    plutil -insert KessikPaired -bool YES "$app/Contents/Info.plist"
    swiftc -target "$(uname -m)-apple-macosx26.0" -O -parse-as-library -D MINI_SERVICE \
        Mac/Workflow.swift Mac/WorkflowLocal.swift Mac/Paired.swift Mac/MiniService.swift -o build/workflows-v1
fi
swiftc -target "$(uname -m)-apple-macosx26.0" -O -parse-as-library Mac/MiniLink.swift Mac/ClickTest.swift Mac/ClickWindow.swift Mac/WindowSearch.swift Mac/FindSession.swift Mac/FindWindow.swift Mac/RunPlan.swift Mac/WorkflowDesk.swift Mac/WorkflowViews.swift Mac/WorkIndex.swift Mac/Workflow.swift Mac/Workspace.swift Mac/Paired.swift Mac/MiniActivity.swift Mac/WorkflowLocal.swift Mac/Handoff.swift Mac/Desk.swift Kessik/Features/Assistant/TideScene.swift -o "$app/Contents/MacOS/KessikMac"
swiftc -target "$(uname -m)-apple-macosx26.0" -O -parse-as-library -D HANDOFF_TOOL Mac/Workflow.swift Mac/Handoff.swift -o "$app/Contents/MacOS/KessikReview"
codesign --force --sign - "$app"
codesign --verify "$app"
