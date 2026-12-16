# 198. Show a bridge job's results and Close in Tasks

*Opened 2026-12-16 by the autopilot coordinator as a child of item 12, after the owner's decision 1 of 2026-12-16: the task line in the chat, the details in Tasks, in the Quiet design direction. Item 12 stays OPEN as the integration row.*

**Model: Default (Opus 5.5); independent review. Lane C2. Waits on 197 (BridgeLink.swift) and home-server item 107 (landed locally 28e5653; owed: make bridge-install).**

## What is fixed

1. For a bridge job, the Tasks detail shows what the bridge's `result` reports: the commits, the diff stat and the independent gate word (passed, failed, not run, with its reason). The chat keeps one quiet task line; the line's word follows the gate word, in the words items 192 and 194 settled.
2. A Close action in Tasks calls the bridge's `close`. A refusal shows the bridge's reason (for example uncommitted work) and closes nothing.
3. Jobs started the old way are unchanged.

## Files it owns

To be fixed at claim time from the code then on main; expected: Kessik/Features/Assistant/BridgeLink.swift, Kessik/Features/Assistant/TaskThreadView.swift, Kessik/Features/Assistant/JobActivitySheet.swift, Kessik/Features/Assistant/AssistantModels.swift, KessikTests/BridgeTests.swift

## Done when

The Kessik gates are green. Tests against recorded `result` and `close` JSON printed by the bridge's own code: each gate word maps to one line word; a refused close shows its reason and changes no state; an old-path job never calls `result` or `close`.
