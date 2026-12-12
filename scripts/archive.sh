#!/usr/bin/env bash
#
# One command from a clean checkout to an .ipa of the public edition, Kessik, ready for App Store
# Connect. It builds and checks. It uploads nothing (design 8.1 and 8.6: the upload is a separate,
# fixed script that ships off).
#
#   scripts/archive.sh                archive Kessik, check it, and export the .ipa
#   scripts/archive.sh --check-only   build Kessik Release for the simulator, unsigned, and run
#                                     the same checks; needs no Config/Local.xcconfig
#   BUILD=1234 scripts/archive.sh     pin the build number instead of stamping one
#
# Only the Kessik scheme is archived. Kessik Home is never archived for the store: it holds the
# Assistant and is installed by development signing (`./scripts/kessik phone`).
#
# The checks, in order: the newest entry in release-notes.json is the version in project.yml;
# scripts/check-public.sh passes its self test and finds nothing in the public sources; the
# archive has a real bundle id that is not a Kessik Home id, and the privacy manifest; and
# check-public.sh finds nothing in the built app. Then it builds Kessik Home Release for the
# simulator, unsigned, and check-public.sh finds no test-only string in it. A real archive requires the personal words file
# (Config/personal-words.txt); without it the archive stops. --check-only runs without it if it
# must, and then says plainly that the words half was skipped.
#
# Signing values come from Config/Local.xcconfig (git-ignored).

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

# The compiler writes source paths into the binary (for example the file name in a fatalError
# message). Mapping the checkout to /kessik keeps the home folder, and the user name in it, out
# of the public binary. Set on the command line so it reaches the Swift packages too.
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

# App Store Connect refuses a second upload that reuses a build number under the same version.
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
# The words half of the check: required for a real archive. --check-only skips it, loudly, only
# when there is no words file; the build phase of the Kessik target reads the same setting.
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

# App Store Connect rejects an upload whose app uses a required-reason API with no manifest.
if [[ ! -f "$APP_DIR/PrivacyInfo.xcprivacy" ]]; then
    echo "REFUSING TO SHIP: PrivacyInfo.xcprivacy is not in the app bundle." >&2
    echo "It lives at Kessik/PrivacyInfo.xcprivacy; check that xcodegen copied it as a resource." >&2
    exit 1
fi
echo "    privacy manifest present"

scripts/check-public.sh "${WORDS_ARGS[@]}" --app "$APP_DIR" \
  || { echo "REFUSING TO SHIP: the built app holds personal data or test code (above)." >&2; exit 1; }

# Kessik Home holds personal words, so the scan above cannot read it. It is checked for test-only
# strings alone: the test mode must be in no Release build of either edition.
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
# Export to a local .ipa only. "upload" here would send the build to App Store Connect.
plutil -replace destination -string export "$OPTIONS"
xcodebuild -exportArchive -archivePath "$ARCHIVE" \
  -exportOptionsPlist "$OPTIONS" \
  -exportPath "$EXPORT" -allowProvisioningUpdates

IPA="$(ls "$EXPORT"/*.ipa | head -1)"
echo "==> Built $IPA"
echo "    Nothing was uploaded."
