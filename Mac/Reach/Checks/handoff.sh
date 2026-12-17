#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077
mkdir -p build/91503/relay build/91503/tmp
export TMPDIR="$PWD/build/91503/tmp"
python="$HOME/Services/kessik-local/vision/env/bin/python"
case "${1:-}" in
    product)
        build/91503/Reach.app/Contents/MacOS/Reach --handoff-preview | "$python" -IBu Checks/handoff.py launch
        ;;
    baseline) ;;
    *) echo "Use baseline or product." >&2; exit 2 ;;
esac
/usr/bin/sandbox-exec -p '(version 1)(allow default)(deny network*)(allow network* (local unix-socket))' \
    "$python" -IBu Checks/handoff.py "$@"
