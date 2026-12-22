#!/usr/bin/env bash

set -euo pipefail

cd "$(dirname "$0")/.."
ROOT="$PWD"

CHECK_ONLY=0
case "${1:-}" in
  "") ;;
  --check-only) CHECK_ONLY=1 ;;
  --upload)
    echo "archive.sh uploads nothing. App Store uploads ship off; the upload is a separate script (design 8.6)." >&2
    exit 2 ;;
  *) echo "archive.sh: no option $1" >&2; exit 2 ;;
esac

PREFIX_MAP=(
  "OTHER_SWIFT_FLAGS=\$(inherited) -file-prefix-map $ROOT=/kessik"
  "OTHER_CFLAGS=\$(inherited) -ffile-prefix-map=$ROOT=/kessik"
)

if (( ! CHECK_ONLY )); then
  LOCAL="$ROOT/Config/Local.xcconfig"
  [[ -f "$LOCAL" ]] || { echo "No $LOCAL. Copy Config/Local.xcconfig.example and fill it in." >&2; exit 1; }
  TEAM="$(awk -F' *= *' '/^DEVELOPMENT_TEAM/{print $2}' "$LOCAL")"
  [[ -n "$TEAM" && "$TEAM" != "YOURTEAMID" ]] || { echo "DEVELOPMENT_TEAM is not set in $LOCAL" >&2; exit 1; }
fi

BUILD="${BUILD:-$(date -u +%Y%m%d%H%M)}"
ARCHIVE="$ROOT/build/Kessik-$BUILD.xcarchive"
EXPORT="$ROOT/build/export"

echo "==> Checking the version against release-notes.json"
VERSION="$(grep -m1 'MARKETING_VERSION:' project.yml | awk '{print $2}' | tr -d '"')"
NOTES_VERSION="$(plutil -extract versions.0.version raw -o - release-notes.json 2>/dev/null || true)"
if [[ "$NOTES_VERSION" != "$VERSION" ]]; then
    echo "REFUSING TO SHIP: project.yml is at version $VERSION, but the newest entry in release-notes.json is '${NOTES_VERSION:-none}'." >&2
    echo "Add an entry for $VERSION at the top of release-notes.json, or fix MARKETING_VERSION." >&2
    exit 1
fi
echo "    version $VERSION has release notes"

echo "==> Checking the public sources"
WORDS_ARGS=(--require-words)
SKIP_WORDS=()
if (( CHECK_ONLY )) && [[ ! -e "$ROOT/Config/personal-words.txt" ]]; then
  echo "    WARNING: no Config/personal-words.txt. The personal words half is SKIPPED in this check;"
  echo "    only the generic half runs. A real archive refuses to run without the words file."
  WORDS_ARGS=(--generic-only)
  SKIP_WORDS=(KESSIK_SKIP_PERSONAL_WORDS=YES)
fi

scripts/check-public.sh --self-test
scripts/check-public.sh "${WORDS_ARGS[@]}" || { echo "REFUSING TO SHIP: the public sources hold personal data (above)." >&2; exit 1; }

echo "==> Regenerating the project"
xcodegen generate --spec project.yml --project .

if (( CHECK_ONLY )); then
  echo "==> Building Kessik Release for the simulator, unsigned"
  # -skipPackagePluginValidation is required. Without it SwiftTerm's build plugin fails with
  # "Validate plug-in" and no other error (same as kessik phone).
  xcodebuild -project Kessik.xcodeproj -scheme Kessik -configuration Release \
    -destination 'generic/platform=iOS Simulator' \
    -skipPackagePluginValidation -skipMacroValidation \
    -derivedDataPath build/check \
    CODE_SIGNING_ALLOWED=NO "${PREFIX_MAP[@]}" ${SKIP_WORDS[@]+"${SKIP_WORDS[@]}"} \
    build
  APP_DIR="$ROOT/build/check/Build/Products/Release-iphonesimulator/Kessik.app"
else
  echo "==> Archiving Kessik  (version $VERSION, build $BUILD)"
  xcodebuild -project Kessik.xcodeproj -scheme Kessik -configuration Release \
    -destination 'generic/platform=iOS' -allowProvisioningUpdates \
    -skipPackagePluginValidation -skipMacroValidation \
    -derivedDataPath build \
    -archivePath "$ARCHIVE" \
    CURRENT_PROJECT_VERSION="$BUILD" "${PREFIX_MAP[@]}" \
    archive
  APP_DIR="$ARCHIVE/Products/Applications/Kessik.app"
fi

echo "==> Checking the app"
[[ -d "$APP_DIR" ]] || { echo "REFUSING TO SHIP: no app at $APP_DIR" >&2; exit 1; }

BUNDLE_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP_DIR/Info.plist")"
if [[ "$BUNDLE_ID" == *.home ]]; then
    echo "REFUSING TO SHIP: $BUNDLE_ID is a Kessik Home id. Kessik Home never goes to App Store Connect." >&2
    exit 1
fi
if (( ! CHECK_ONLY )) && [[ "$BUNDLE_ID" == com.example.* ]]; then
    echo "REFUSING TO SHIP: the bundle ID is $BUNDLE_ID, the placeholder from Base.xcconfig." >&2
    echo "Set SSHTERM_BUNDLE_ID in Config/Local.xcconfig." >&2
    exit 1
fi
echo "    bundle ID $BUNDLE_ID"

if [[ ! -f "$APP_DIR/PrivacyInfo.xcprivacy" ]]; then
    echo "REFUSING TO SHIP: PrivacyInfo.xcprivacy is not in the app bundle." >&2
    echo "It lives at Kessik/PrivacyInfo.xcprivacy; check that xcodegen copied it as a resource." >&2
    exit 1
fi
echo "    privacy manifest present"

scripts/check-public.sh "${WORDS_ARGS[@]}" --app "$APP_DIR" \
  || { echo "REFUSING TO SHIP: the built app holds personal data or test code (above)." >&2; exit 1; }

echo "==> Building Kessik Home Release for the simulator, unsigned, to check for test code"
xcodebuild -project Kessik.xcodeproj -scheme 'Kessik Home' -configuration Release \
  -destination 'generic/platform=iOS Simulator' \
  -skipPackagePluginValidation -skipMacroValidation \
  -derivedDataPath build/check-home \
  CODE_SIGNING_ALLOWED=NO \
  build
scripts/check-public.sh --test-strings-only --app "$ROOT/build/check-home/Build/Products/Release-iphonesimulator/KessikHome.app" \
  || { echo "REFUSING TO SHIP: test code is in a Release build (above)." >&2; exit 1; }

if (( CHECK_ONLY )); then
  echo "==> Checks passed. Nothing was archived or exported."
  (( ${#SKIP_WORDS[@]} )) && echo "    The personal words half was SKIPPED (no Config/personal-words.txt)."
  exit 0
fi

echo "==> Exporting"
rm -rf "$EXPORT"
OPTIONS="$ROOT/build/ExportOptions.plist"
cp scripts/ExportOptions.plist "$OPTIONS"
plutil -replace teamID -string "$TEAM" "$OPTIONS"
plutil -replace destination -string export "$OPTIONS"
xcodebuild -exportArchive -archivePath "$ARCHIVE" \
  -exportOptionsPlist "$OPTIONS" \
  -exportPath "$EXPORT" -allowProvisioningUpdates

IPA="$(ls "$EXPORT"/*.ipa | head -1)"
echo "==> Built $IPA"
echo "    Nothing was uploaded."
