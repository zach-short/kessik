#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077
mkdir -p build/91503/journey build/91503/tmp
export TMPDIR="$PWD/build/91503/tmp"
/usr/bin/sandbox-exec -p '(version 1)(allow default)(deny network*)(allow network* (local unix-socket))' \
    "$HOME/Services/kessik-local/vision/env/bin/python" -IBu Checks/page-journey.py
