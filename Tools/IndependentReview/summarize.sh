#!/bin/bash
# Prints one line per independent-review test from an xcodebuild log: verdict, then name.
# Reads the result word at the end of each "Test Case ... passed|failed (n seconds)" line, so a
# test whose name contains "failed" is never miscounted.
#
#   Tools/IndependentReview/summarize.sh <xcodebuild-log> [other-log]
#
# With two logs it prints only the tests whose verdict differs, as "name first second".
set -euo pipefail

verdicts() {
  sed -nE "s/^Test Case '-\[[A-Za-z]+\.IndependentSupervisionTests ([A-Za-z0-9_]+)\]' (passed|failed) \(.*$/\1 \2/p" "$1" | sort -u
}

if [ $# -eq 2 ]; then
  join <(verdicts "$1") <(verdicts "$2") | awk '$2 != $3'
  exit 0
fi
verdicts "${1:?log}" | awk '{ print $2 "\t" $1 }'
echo "frozen failed: $(verdicts "$1" | grep -c '^test_E.* failed$' || true)"
echo "frozen passed: $(verdicts "$1" | grep -cE '^test(_E.*|HomeBindingIsCurrent) passed$' || true)"
echo "exploratory failed: $(verdicts "$1" | grep -c '^testX.* failed$' || true)"
