#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077
proof="build/91503/correctness"
mkdir -p "$proof"
bash verify.sh | tee "$proof/regression.log"
bash Operator/build.sh
python3 -IB Operator/smoke.py | tee "$proof/smoke.log"
bash Checks/handoff.sh product | tee "$proof/handoff.log"
python3 -IB Checks/questions.py | tee "$proof/after.log"
shasum -a 256 build/91503/Reach.app/Contents/MacOS/Reach build/91503/reach-operator | tee "$proof/binaries.sha256"
if grep -q ' MISS ' "$proof/after.log"; then exit 1; fi
