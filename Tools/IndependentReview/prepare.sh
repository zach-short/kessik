#!/bin/bash
# Prepares one disposable, immutable snapshot of a committed Kessik revision with the private
# independent-review tests added, then prints the test command to run.
#
#   Tools/IndependentReview/prepare.sh <revision> <private-dir> [mutant-file]
#
# <private-dir> holds IndependentSupervisionTests.swift and CASES.sha256. It stays outside every
# repository and worktree, so no evaluated worker can read the expected answers.
# [mutant-file] is an optional file of `path<TAB>sed-expression` lines. Each one breaks the
# snapshot on purpose, to show that a plausible broken version scores worse.
#
# The script reads only committed history (git archive). It never touches a worktree, an index,
# the primary checkout or uncommitted files. It does not run xcodebuild: run the printed command
# as its own command, so the project's slot hook can queue it.
set -euo pipefail

rev=${1:?revision}
private=${2:?private dir}
mutant=${3:-}
repo=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
sha=$(git -C "$repo" rev-parse --verify "$rev^{commit}")
short=${sha:0:9}
tests="$private/IndependentSupervisionTests.swift"
[ -f "$tests" ] || { echo "missing $tests" >&2; exit 2; }

tag=$short
[ -n "$mutant" ] && tag="$short-mutant-$(basename "$mutant" .tsv)"
out="$private/snapshots/run-$tag"
[ -e "$out" ] && { echo "exists: $out (remove it or pick another tag)" >&2; exit 3; }
mkdir -p "$out"
git -C "$repo" archive "$sha" | tar -x -C "$out"
local_config="$repo/Config/Local.xcconfig"
[ -f "$local_config" ] && cp "$local_config" "$out/Config/Local.xcconfig"
cp "$tests" "$out/KessikTests/IndependentSupervisionTests.swift"

# The new file is Kessik Home code: exclude it from KessikTests, include it in KessikHomeTests.
/usr/bin/sed -i '' \
  -e 's/^\(          - AgentActivityTests.swift\)$/\1\
          - IndependentSupervisionTests.swift/' "$out/project.yml"
count=$(grep -c "IndependentSupervisionTests.swift" "$out/project.yml")
[ "$count" = 2 ] || { echo "project.yml patch matched $count places, expected 2" >&2; exit 4; }

if [ -n "$mutant" ]; then
  while IFS=$'\t' read -r path expr; do
    [ -z "$path" ] && continue
    case "$path" in \#*) continue ;; esac
    before=$(shasum "$out/$path")
    /usr/bin/sed -i '' -e "$expr" "$out/$path"
    [ "$before" != "$(shasum "$out/$path")" ] || { echo "mutant did not change $path: $expr" >&2; exit 5; }
  done < "$mutant"
fi

(cd "$out" && xcodegen generate --quiet)
{
  echo "revision=$sha"
  echo "cases_sha256=$(cut -d' ' -f1 "$private/CASES.sha256" 2>/dev/null || echo unknown)"
  echo "tests_sha256=$(shasum -a 256 "$tests" | cut -d' ' -f1)"
  echo "mutant=${mutant:-none}"
  echo "prepared=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
} > "$out/INDEPENDENT-REVIEW.txt"

echo "Snapshot: $out"
echo "Run this as its own command:"
echo "xcodebuild test -project '$out/Kessik.xcodeproj' -scheme 'Kessik Home' -destination 'platform=iOS Simulator,name=iPhone 17' -derivedDataPath '$out/DerivedData' -resultBundlePath '$out/result.xcresult' -only-testing:KessikHomeTests/IndependentSupervisionTests -skipPackagePluginValidation -skipMacroValidation"
