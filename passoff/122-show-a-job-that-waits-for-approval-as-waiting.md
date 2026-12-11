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

## Close-out, 2026-12-10

Built on Opus 5.5 (the header model), branch `row-122-build`.

### Cause, with evidence

The hook fired and the event reached the Mac in seconds. The card did not read it.

- The hook fired. Job 6's spool holds `job-6-1796959203-working.json` and `job-6-1796959213-needs.json`: the `needs` file came 10 seconds after `working`, when the pane showed "Do you want to proceed?". The `permission_prompt` matcher works in manual mode and under `--remote-control`. The session file of job 6 also says `"status":"waiting","waitingFor":"permission prompt"`.
- The event reached the assistant. launchd runs `cli.py events` on a change in the spool (`WatchPaths`, throttle 5 seconds), and `pump` maps `needs` to `waiting`. The assistant answered "Job 6 is waiting." in the same chat at 22:24.
- The card did not follow. A job card in the chat is the `card` field of a chat message. The chat reads it only when the chat loads, on pull to refresh, and after Approve. The reply poll after a new message adds only new messages, so the old card kept "started" ("Working in kessik-test") until a later full load. That is the delay of a few minutes. `JobLook` already mapped `waiting` to "Needs you".

### What changed

- `JobFollow.swift` (new): while a job starts, works or waits, the card and the job sheet read the card again every 3 seconds with the read-only `card` verb. While it works or waits, they also read its pane (`tmux capture-pane`, read only) over the admin login. A pane that shows a numbered menu makes a working job show "Needs you" at once, before the event lands. Neither read changes anything.
- `JobAsk` (in `JobFollow.swift`): what the job asks, from the lines between the rule and option 1 of the menu. Box lines join into one command.
- `HandoffCardView.swift`: the card uses the newest read. A waiting card shows one line under the state, such as "Job 6 asks: run printf ... >> README.md ...?", or "Waiting for your answer in the terminal" when the pane cannot be read. Its button is now "Open" (it opens the job sheet). Nothing on the card answers the job.
- `JobActivitySheet.swift`: the sheet follows the job too. For a waiting job it shows what the job asks, or "Waiting for your answer in the terminal", and keeps "Open the terminal".
- `AgentActivityView.swift`: the raw event words (`started`, `working`, `stop`, `needs`, `end`) no longer show as the step line. The state word already says them.
- `JobStart.swift`: a `PostToolUse` hook with no matcher reports `working`. After the owner answers, the tool runs, so the card goes back to working. Before, a job stayed waiting until its next prompt. Only jobs started after this build have it.
- `ClaudeMenu.swift`: the menu hint check ignores case. Claude Code 2.1.345 writes "tab to amend · esc to cancel" in lower case, so the Reader found no menu and did not show the question. "esc to interrupt" is still not a hint.
- Tests: `AssistantTests` (the job 6 pane gives the ask, a `needs` read shows "Needs you", the hooks report waiting and working) and `ReaderTranscriptTests` (the lower-case hint).

### Owner points of 22:22 to 22:25

1. Reader of job 6. The missing question had the cause above (lower-case hint), now fixed. "Could not read the newest messages" was not reproduced: the Reader's read command, run on the Mac against job 6 as a fresh read and as a next read, exits 0 in milliseconds with the 5 message lines (about 10 KB). The line shows only when the phone's exec channel throws (a timeout of 15 seconds, a dropped channel or a non-zero exit). The cause is on the phone's connection, not in the command or the transcript. If it comes back, a follow-up row should show the error under the line.
2. A waiting job in the agent chat. The card now carries "Job N asks: ..." with Open, inside the chat, within seconds. A real line from the agent (a chat message under the card), and an Open that goes straight to the terminal at the question, need `ChatView.swift` (the open of a job's terminal is private there) and, for a message, `AssistantModels.swift` and the assistant on the Mac. Both files belong to item 105, so that part waits for 105. What it needs: in `ChatView`, pass `open(job:)` to `HandoffCardView` as a second action, so "Open" goes to the terminal; for an agent line, a home-server change in which `pump` writes one assistant message ("Job N needs your answer.") into the job's chat on a `needs` event, which then shows with no Kessik change. No approve control, per items 113 and the autonomy rows.

### Home-server

No fix is needed for this item. Optional, for a home-server row: the agent chat line above, made by `pump` on a `needs` event.

### Gates

`xcodegen generate`; `Kessik`: exit 65, 485 tests, only `ImageUploadTests.testOtherImagesBecomeJPEG` failed; `Kessik Home`: exit 0, 188 tests, 0 failures; `scripts/check-public.sh`: clean (generic half; no personal words file in the worktree).

### Fix round, 2026-12-10

Audit findings 3 to 6, fixed on `row-122-build` after `git merge main`:

- 3. The follow loop (card and sheet) runs only while the app is active (`scenePhase == .active`). `JobFollow.Schedule` reads every 3 seconds; a failed read waits 6, then 12 seconds, and the third miss in a row stops the loop, as the chat's reply poll does. A timeout of the card read or of the pane read stops the loop at once, because `MacLink.run` (and `AssistantLink.call`) drop the shared login on a timeout. A loop also stops after 30 minutes with no change of status. A stopped loop starts again when the view appears, when the chat's card changes (a pull to refresh that brings a new card), or when the app becomes active. A pull to refresh that brings the same card does not start it again: that needs a hook in `ChatView.swift` (item 105).
- 4. One loop per job: `JobFollowers` holds the jobs whose sheet is up, and the card of that job pauses its loop until the sheet closes.
- 5. The ask text is cut to 300 characters with an ellipsis after the line cut (`JobFollow.capped`, used by `JobAsk.summary`, `JobAsk.text` and `AgentActivity.step`).
- 6. A failed pane read clears the old ask when the card read says the job no longer waits.

Tests: the backoff and the stop after three misses, the stop on a timeout, the 30 minute stop, the one-loop rule, and the 300 cap (`AssistantTests`).

Findings 1 (the order of two events with the same second) and 2 (the spool is never pruned) are home-server items and are not fixed here.

Gates after the fix round: `xcodegen generate`; `Kessik`: exit 65, 485 tests, only `ImageUploadTests.testOtherImagesBecomeJPEG` failed; `Kessik Home`: exit 0, 216 tests, 0 failures; `scripts/check-public.sh`: clean.

## Sign-off, 2026-12-11

Builder Opus 5.5 on `row-122-build` (fix round af7cda2). Default audit: non-blocking; findings 3 to 6 fixed in one round with tests; findings 1 and 2 went to home-server item 224 (DONE). Gates on the branch after merging main: Kessik exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing (485 tests), Kessik Home exit 0 (216 tests), check-public clean. Landed on main by merge; main had gained only board files since that gated merge, so the gates were not run again. Open: a pull to refresh restarts the follow loop only when the card changed (a hook in ChatView.swift, owned by item 105 and now 127).
