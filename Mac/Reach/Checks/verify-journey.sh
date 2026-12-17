#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077
proof="build/91503/journey"
mkdir -p "$proof"
bash verify.sh | tee "$proof/native.log"
bash Operator/build.sh
python3 -IB Operator/smoke.py | tee "$proof/smoke.log"
python3 -IB Checks/questions.py | tee "$proof/questions.log"
if grep -q ' MISS ' "$proof/questions.log"; then exit 1; fi
python3 -IB Checks/journey.py | tee "$proof/after.log"
bash Checks/handoff.sh product | tee "$proof/handoff.log"
bash Checks/page-journey.sh | tee "$proof/chrome.log"
shasum -a 256 build/91503/Reach.app/Contents/MacOS/Reach build/91503/reach-operator | tee "$proof/binaries.sha256"
