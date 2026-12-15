#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mkdir -p build
swiftc -target "$(uname -m)-apple-macosx26.0" -D PREVIEW_CHECK -parse-as-library \
    Mac/RunPlan.swift Mac/Desk.swift Mac/FindSession.swift Mac/MiniLink.swift Mac/ClickTest.swift \
    Mac/ClickWindow.swift Mac/WindowSearch.swift Mac/FindWindow.swift Mac/Checks/LocalChecks.swift \
    Kessik/Features/Assistant/TideScene.swift -o build/KessikLocalChecks
