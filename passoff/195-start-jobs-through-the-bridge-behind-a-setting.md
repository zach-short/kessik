# 195. Start jobs through the bridge, behind a setting that ships off

> **Claimed `IN FLIGHT` 2026-12-16.**

*Opened 2026-12-16 by the autopilot coordinator as a child of item 12, after a reconciliation of items 12 and 13 against main (12a692b). Item 12 stays OPEN as the integration row for the job card, results and close, which wait on home-server item 107.*

**Model: Default (Opus 5.5); independent review (significant risk). Lane C2. Waits on: home-server items 101, 106 (both landed), 108 (landed on home-server main 2430b9b, locally).**

## Why this exists

Every job the owner approves in the chat is still started by Kessik building a tmux command itself (`ChatView.approve` near :2021 and `start` near :2103-2126, `JobStart.claudeArguments` near :2112). Design 2.8 (docs/design/calm-workflow-2026-12-10.md) moves the start to the bridge on the mini: `bridge start` makes a clone on a `job/N` branch, installs the question and permission hooks of home-server item 108 and the stop hook of item 107, and leaves the main checkout untouched (live proof P5, 2026-12-16: job 21). Until Kessik starts jobs that way, none of the bridge's safety and question paths reach the owner's real jobs.

The bridge client already exists: `BridgeLink` (BridgeLink.swift:255-273: `previewStart`, signed `startTestJob`, verb `start`), used only by the test job sheet (item 144, TestJobStartSheet.swift).

## What is fixed

1. A new setting, "Start jobs through the bridge", default OFF, in Settings (with a `deny`-class entry in the AgentSurface registry, so the agent cannot change it). With it OFF, the current start path is unchanged byte for byte in behaviour.
2. With it ON, Approve calls `bridge start-preview` and then the signed `bridge start` for the approved card (the same signing as the test job), and the card and the task line follow the job the bridge started (its tmux session name and clone path come from the bridge's reply). `JobStart.check` and the second-layer checks run as now, before the start. Items 140, 141, 191, 193 and 194 keep working: the job folder for the git check is the clone path the bridge returns.
3. A bridge refusal (breaker on, disk below 10 GB, folder not trusted, a signature refused) shows the bridge's own reason on the card and starts nothing. Kessik never falls back to the old path silently.
4. The tmux-building and home-agent code in JobStart.swift stays (the OFF path uses it). Its removal is a later row, after the owner has used the ON path.

## Files it owns

Kessik/Features/Assistant/ChatView.swift, Kessik/Features/Assistant/BridgeLink.swift, Kessik/Features/Assistant/AssistantModels.swift, Kessik/Features/Assistant/JobStart.swift, Kessik/Features/Settings/SettingsView.swift, Kessik/App/AgentSurface.swift, KessikTests/BridgeTests.swift

## Done when

The Kessik gates are green. Tests: with the setting OFF the start path makes the same calls as before (a recorded-call test); with it ON, Approve makes exactly start-preview then a signed start for that card and nothing else, follows the returned session, and a refusal starts nothing and shows the reason; the setting is OFF by default and the agent registry marks it `deny`. Mutants: default ON, a fallback to the old path on refusal, an unsigned start, each fail a test. A live start through the installed bridge in ~/Developer/sandbox/kessik-test is owed to the owner (it needs the phone's approval key).

## Owner decisions this row does not take

- Whether to turn the setting on, and when to retire the old path.
- From the reconciliation: item 12's "one card that updates in place in the chat" against the primary-thread design (item 126: job detail lives in the Tasks tab, the chat keeps a task line); item 13's automatic "Answered for you" lines against the 2026-12-16 rule that the Answer pill appears only after a tap; and signed Allow and Deny in the app against item 113's choice of no buttons for permission prompts.
