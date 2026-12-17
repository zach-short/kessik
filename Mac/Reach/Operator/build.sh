#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077
out="$PWD/build/91503"
mkdir -p "$out/cache" "$out/tmp"
export TMPDIR="$out/tmp" CLANG_MODULE_CACHE_PATH="$out/cache"
swiftc -target "$(uname -m)-apple-macosx26.0" -module-cache-path "$out/cache" -parse-as-library \
    -O Engine.swift Question.swift UI/Notes.swift Operator/Operator.swift -o "$out/reach-operator"
