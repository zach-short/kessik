#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mkdir -p build
case "${1:-current}" in
    reference) set -- -D REFERENCE_SEARCH ;;
    current) set -- ;;
    *) echo "Use reference or current" >&2; exit 2 ;;
esac
swiftc -O "$@" -parse-as-library Mac/WindowSearch.swift Mac/Checks/WindowBenchmark.swift -o build/window-benchmark
build/window-benchmark
