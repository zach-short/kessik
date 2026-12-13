#!/usr/bin/env bash
# Takes a picture of every named app state (UITests/list-states.sh), with crops of the top and
# bottom 15 percent of each screen at native scale. It builds what is checked out, then walks.
#
#   UITests/walk.sh                  # both editions, into build/walk/<date and time>/
#   UITests/walk.sh home             # Kessik Home
#   UITests/walk.sh public           # Kessik
#   UITests/walk.sh both <folder>    # into <folder>
#
# The folder gets home/ and public/, each with <state>.png, <state>-top.png, <state>-bottom.png
# and index.tsv, and time.txt with the build and walk times in seconds. The pictures hold made-up
# data only. KESSIK_WALK_SIM names another simulator than iPhone 17.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
usage="usage: $0 [home|public|both] [folder]"

case "${1:-both}" in
  home) editions=(home) ;;
  public) editions=(public) ;;
  both) editions=(home public) ;;
  *) echo "$usage" >&2; exit 2 ;;
esac
out="${2:-$root/build/walk/$(date +%Y-%m-%d-%H%M%S)}"
mkdir -p "$out"
out="$(cd "$out" && pwd)"
[[ -z "$(ls -A "$out")" ]] || { echo "walk: $out is not empty" >&2; exit 2; }

cd "$root"
xcodegen generate >/dev/null

status=0
for edition in "${editions[@]}"; do
  case "$edition" in
    home) scheme="Kessik Home UI" target=KessikHomeUITests ;;
    public) scheme="Kessik UI" target=KessikUITests ;;
  esac
  args=(-project Kessik.xcodeproj -scheme "$scheme"
    -destination "platform=iOS Simulator,name=${KESSIK_WALK_SIM:-iPhone 17}"
    -skipPackagePluginValidation -skipMacroValidation)

  start=$SECONDS
  xcodebuild build-for-testing "${args[@]}" >"$out/$edition-build.log" 2>&1 || {
    echo "walk: the $edition build failed. See $out/$edition-build.log" >&2
    exit 1
  }
  echo "$edition build $((SECONDS - start))" >>"$out/time.txt"

  start=$SECONDS
  TEST_RUNNER_KESSIK_WALK_OUT="$out/$edition" xcodebuild test-without-building "${args[@]}" \
    -only-testing:"$target/WalkTests" -parallel-testing-enabled NO >"$out/$edition-walk.log" 2>&1 || {
    echo "walk: a $edition state failed. See $out/$edition-walk.log" >&2
    status=1
  }
  echo "$edition walk $((SECONDS - start))" >>"$out/time.txt"
done

cat "$out/time.txt"
echo "$out"
exit "$status"
