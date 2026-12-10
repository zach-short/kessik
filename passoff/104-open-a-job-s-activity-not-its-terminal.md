# 104. Open a job's activity, not its terminal

*Opened 2026-12-10, from the owner's report of the same day.*

**Model: Mechanical (Sonnet 5.5). Lane AX. Waits on 95.**

## Who you are and what to read first

You are the builder of item 104 on the Kessik board (`PASSOFF.md`). Read item 95's file in full (`passoff/95-make-kessik-home-chat-first-sessions-one-level.md`, with its close-out and fix round): it built `AgentActivityView` (full and compact forms) with the quiet "Open the terminal" link, and left the full form with no caller. Then read `Kessik/Features/Assistant/JobsView.swift` (the `fullScreenCover` near line 86 that opens `TerminalScreen` on a job tap) and `Kessik/Features/Assistant/ChatView.swift` (`open(job:)`, which makes the `SessionLaunch` for the same cover).

Session rules, restated here because this prompt may be pasted alone:
- Files: no em dashes, no contractions, no emojis, straight quotes. Public repo: no personal names or private data. `Theme` tokens for every color, space and radius.
- Commit only your own files, by name. Never add a Co-Authored-By trailer or a "Generated with" line. Do not edit `PASSOFF.md` or `HANDOFF.md`.
- No model ever approves a permission prompt. Nothing in this item starts, approves or pushes a job.

## Why this exists

The owner said on 2026-12-10: "i dont like that when i click on a job it takes me to the terminal for that session. weve discussed this." The decision (design section 1, and item 95) is that a job opens its activity, and the terminal is one quiet link inside it. Today a tap on a job in the Work tab, and on a job card in the chat, still opens the full-screen terminal. On a finished job the terminal then fails with "can't find session" and a "connection was lost" sheet.

## What is fixed

- A tap on a job (a row in the Work tab list, the job card in the chat) opens a sheet with `AgentActivityView` in its full form: the state line, the current step and the quiet "Open the terminal" link. The sheet uses the shell's sheet look from item 84 (drag indicator, swipe to close, no Done button).
- "Open the terminal" shows only when the job's tmux session can exist: the job is running or waiting, and has a session name. For a finished or failed job it does not show. A tap on it opens the existing `TerminalScreen` cover, as today.
- The terminal is never the first thing a job tap opens.
- This is the bridge until the task sheet (item 72) and the thread (item 93) land; they replace the sheet's content, not this routing. Say so in a code comment.

## Do these, in order

1. A new `Kessik/Features/Assistant/JobActivitySheet.swift`: the sheet around the full form, taking the job and an `onOpenTerminal` closure.
2. `JobsView.swift`: a row tap presents the sheet; the terminal cover opens only from the sheet's link.
3. `ChatView.swift`: the job card tap presents the same sheet; `open(job:)` stays for the link.
4. Tests in a new `KessikTests/JobActivitySheetTests.swift` (add it to the `excludes` of `KessikTests` and the `includes` of `KessikHomeTests` in `project.yml`): the link shows for a running job with a session and not for a done or failed job; a tap target routes to the sheet, not the cover, where that can be tested as a value.
5. Simulator screenshots: the Work tab with a job tapped, and a chat job card tapped, saved under `/private/tmp/claude-503/s/573776725330/scratchpad/shots/row-104-*.png`. If no job data exists in the simulator, use a preview or a test fixture and say so.

## Not in scope

- The task sheet (item 72), the thread (item 93), the job's steps and results (not in the model yet), `Shell.swift`, `AssistantView.swift`.

## Files it owns

Kessik/Features/Assistant/JobActivitySheet.swift, Kessik/Features/Assistant/JobsView.swift, Kessik/Features/Assistant/ChatView.swift, KessikTests/JobActivitySheetTests.swift, project.yml

## Hand back

```sh
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
xcodebuild test -scheme 'Kessik Home' -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
scripts/check-public.sh
```
Green: exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing; exit 0; clean. Append a `## Close-out, <date>` section to this file.

## Owner report, 2026-12-10 (a chat page)

On a device build, an open chat page (`ChatView`, pushed from the Chat tab) shows its system navigation bar under the shell's floating buttons: the chat title ("What kind of car do I drive" in the owner's screenshot) draws behind the center and right buttons, and the back chevron behind the menu button. This item owns `ChatView.swift`, so it fixes it the same way item 101 fixes `AssistantView`: hide the system navigation bar on the chat page in the shell, show the title in the page below the floating buttons (one line, truncated), and keep the way back (the edge swipe on a pushed page, item 84, and the shell's back control if one exists). Take a screenshot of an open chat's top and confirm nothing draws under the floating buttons.
