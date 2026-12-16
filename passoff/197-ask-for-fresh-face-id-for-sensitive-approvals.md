# 197. Ask for fresh Face ID for sensitive approvals, and make it a setting

> **Claimed `IN FLIGHT` 2026-12-16.**

*Opened 2026-12-16 by the autopilot coordinator from the owner's decision 4 of 2026-12-16.*

**Model: Default (Opus 5.5); Deep review (who may sign what). Lane C2. Waits on 196 and 199 (shared files).**

## Owner decision

"Reuse existing authentication for routine approvals. Require fresh authentication for sensitive actions. Keep authentication preferences configurable."

## What is fixed

1. Every signed approval goes through one rule that names it routine or sensitive. Routine signs with the app unlock when its context opens the key (item 132, today's behavior). Sensitive always asks for Face ID for that one signature, even with the app unlocked.
2. Recommended default, which the builder may adjust with a stated reason: sensitive are `permission-allow`, `release`, `upload`, `revert`, `breaker-off` and every level 4 kind (`fill-credential`, `send-message`, `delete`, `spend`); routine are the starts, `plan`, `answer-choice`, `retry`, `stop`, `close-session` and `permission-deny`.
3. A setting in Settings lets the owner choose: "Sensitive approvals" (default), "Every approval" or "Only when the app is locked" (today's behavior). The setting can only make the phone ask more often than the bridge requires; it never removes the signature.
4. The prompt text names the action and its target in plain words.

## Files it owns

Kessik/Features/Assistant/BridgeLink.swift, Kessik/Features/Assistant/AssistantModels.swift, Kessik/Features/Settings/SettingsView.swift, Kessik/App/AgentSurface.swift, KessikTests/BridgeTests.swift

## Done when

The Kessik gates are green. Tests through the existing `KeySignAccess` seam: with the app unlocked, a routine kind signs with no prompt and a sensitive kind prompts once; "Every approval" prompts for every kind; the setting is in the agent registry as a deny entry. Mutants: a sensitive kind treated as routine, the setting ignored, each fail a test.
