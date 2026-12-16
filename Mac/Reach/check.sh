#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
umask 077
out="$PWD/build/91503"
mkdir -p "$out/cache" "$out/tmp"
export TMPDIR="$out/tmp" CLANG_MODULE_CACHE_PATH="$out/cache"
swiftc -target "$(uname -m)-apple-macosx26.0" -module-cache-path "$out/cache" -parse-as-library \
    -O -D CHECK ../WindowSearch.swift ./*.swift UI/*.swift Checks/*.swift -o "$out/check"
for round in 1 2; do
    time /usr/bin/sandbox-exec -p '(version 1)(allow default)(deny network*)' "$out/check" | tee "$out/run-$round.log"
    /usr/bin/sandbox-exec -p '(version 1)(allow default)(deny network*)' "$HOME/Services/kessik-local/vision/env/bin/python" -IB Checks/frames.py "$out/run-$round.log"
done
