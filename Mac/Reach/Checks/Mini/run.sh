#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
umask 077
out="$PWD/build/91503"
export TMPDIR="$out/tmp" CLANG_MODULE_CACHE_PATH="$out/cache"
mkdir -p "$out/mini/Handoff"
cp Handoff/reference.json "$out/mini/Handoff/"
swiftc -target "$(uname -m)-apple-macosx26.0" -module-cache-path "$out/cache" -parse-as-library \
    -O -D CHECK ../WindowSearch.swift ./*.swift UI/*.swift Checks/Mini/Panel.swift -o "$out/mini/Panel"
/usr/bin/sandbox-exec -p '(version 1)(allow default)(deny network*)' "$out/mini/Panel"
