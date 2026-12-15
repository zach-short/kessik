#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
swiftc -target "$(uname -m)-apple-macosx26.0" -parse-as-library -D PREVIEW_CHECK Mac/RunPlan.swift Mac/Desk.swift Mac/PreviewChecks.swift \
    Mac/FindSession.swift Mac/MiniLink.swift Mac/ClickTest.swift Mac/ClickWindow.swift Mac/WindowSearch.swift Mac/FindWindow.swift Mac/Checks/FindChecks.swift \
    Kessik/Features/Assistant/TideScene.swift -o build/desk-check
# Exercise capture, text recognition and clipboard use without network access.
sandbox-exec -p '(version 1)(allow default)(deny network*)' build/desk-check "$@" | tee build/mac-check.log
grep -qx "Mac checks complete[.]" build/mac-check.log

bash Mac/workflow-check.sh
