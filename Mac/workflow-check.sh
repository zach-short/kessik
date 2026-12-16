#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
target="$(uname -m)-apple-macosx26.0"
swiftc -target "$target" -parse-as-library -D TEST_RECIPIENT -D HANDOFF_TOOL Mac/Workflow.swift Mac/Handoff.swift -o build/test-review
swiftc -target "$target" -parse-as-library -D TEST_RECIPIENT -D PREVIEW_CHECK Mac/Workflow*.swift Mac/Handoff.swift Mac/Workspace.swift Mac/WorkIndex.swift Mac/Paired.swift Mac/MiniActivity.swift \
    Mac/Desk.swift Mac/RunPlan.swift Mac/FindSession.swift Mac/MiniLink.swift Mac/ClickTest.swift Mac/ClickWindow.swift \
    Mac/WindowSearch.swift Mac/FindWindow.swift Mac/Checks/WorkflowChecks.swift Kessik/Features/Assistant/TideScene.swift -o build/workflow-check
swiftc -target "$target" -parse-as-library Mac/WorkflowLocal.swift Mac/Checks/WorkflowLocalChecks.swift -o build/draft-check
sandbox-exec -p '(version 1)(allow default)(deny network*)' build/draft-check
sandbox-exec -p '(version 1)(allow default)(deny network*)' build/workflow-check
swiftc -target "$target" -parse-as-library -D TEST_RECIPIENT Mac/Workflow.swift Mac/WorkflowLocal.swift Mac/Handoff.swift \
    Mac/Workspace.swift Mac/WorkIndex.swift Mac/Paired.swift Mac/MiniService.swift Mac/Checks/PairedChecks.swift -o build/paired-check
sandbox-exec -p '(version 1)(allow default)(deny network*)' build/paired-check
