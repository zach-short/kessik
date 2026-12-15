#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mkdir -p build
swiftc -target "$(uname -m)-apple-macosx26.0" -O -parse-as-library Mac/MiniLink.swift Mac/ClickTest.swift Mac/Checks/ClickRun.swift -o build/KessikClickTest
