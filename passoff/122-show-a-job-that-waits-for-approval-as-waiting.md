# 122. Show a job that waits for approval as waiting, not working

*Opened 2026-12-10, from the owner's screenshot during proof P13 of item 111: job 6 stopped at "Do you want to proceed?" in tmux, and its card in the chat still said "Working in kessik-test".*

**Model: Default (Opus 5.5). Lane BP. Waits on nothing.**

## Who you are and what to read first

You are the builder of item 122 on the Kessik board (`PASSOFF.md`). Read `passoff/111-start-the-app-s-direct-jobs-in-the-asking.md` (its proof P13 section), then `Kessik/Features/Assistant/JobStart.swift` (the four job event hooks: `UserPromptSubmit` working, `Stop`, `Notification` with matcher `permission_prompt` as `needs`, `SessionEnd`), then the card views that show the job state (`HandoffCardView.swift`, `ChatCardView.swift`, `AssistantStyle.swift`) and the code that reads job events. The event side on the Mac is in home-server (`/Users/zachshort/Developer/home-server`, read only): the `job-event` hook and the events daemon.

Session rules, restated here because this prompt may be pasted alone:
- Files: no em dashes, no contractions, no emojis, straight quotes. Public repo: no personal names or private data.
- Commit only your own files, by name. Never add a Co-Authored-By trailer or a "Generated with" line.
- No model ever approves a permission prompt. No sudo; never type a password. Never start a real job.

## Why this exists

The owner wants one look at the chat to say what needs them. A job that waits for their approval and shows "Working" hides the one thing they must act on, and the job sits idle.

## What is fixed

- Find the cause first, and write it in the close-out with evidence: the `Notification` hook did not fire for this prompt (for example the matcher or the notification type in manual mode or under `--remote-control`), or it fired and the event did not reach the card, or the card does not show `needs`.
- A job that waits for a permission answer shows a waiting state on its card ("Needs you" or the house word for it), and returns to working when the job goes on.
- If the cause is on the Mac side (the hook script or the events daemon in home-server), stop and report it with the fix for a home-server row; do not write home-server files.

## Do these, in order

1. Check your own model against the header line. If they differ, stop and say so.
2. Find the cause. A proof run is allowed: `claude -p` is not enough, because the prompt is interactive. Read the Claude Code hooks docs for the `Notification` event and its types, through Context7 if present, otherwise the installed package or the docs site.
3. Fix the Kessik side, with a test that a `needs` event shows the waiting state.

## Not in scope

- Answering the job from the phone (item 113). Home-server files.

## Files it owns

Kessik/Features/Assistant/JobStart.swift, Kessik/Features/Assistant/HandoffCardView.swift, Kessik/Features/Assistant/AssistantStyle.swift, KessikTests/AssistantTests.swift

## Hand back

```sh
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
xcodebuild test -scheme 'Kessik Home' -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
scripts/check-public.sh
```
Green: exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing; exit 0; clean. The owner checks on the phone: the next job that asks shows the waiting state. Append a `## Close-out, <date>` section to this file.
