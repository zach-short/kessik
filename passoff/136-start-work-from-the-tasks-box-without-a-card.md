# 136. Start work from the Tasks box at once, without a hand-off card

*Opened 2026-12-11, from the owner's message of that day: on the Tasks tab, a typed message should start a task at once, and not go to the main chat.*

**Model: Default (Opus 5.5), with a Deep review. Lane CB. Waits on home-server item 228. Scope first.**

## Who you are and what to read first

You pick up item 136 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). Read, in this order: this file; `Kessik/App/Shell.swift` (`composerBox`, `ShellTab.tabAfterSend`); `Kessik/Features/Assistant/TasksView.swift` (`add`, the `outbox.taskDraft` hand-off); `Kessik/Features/Assistant/ChatView.swift` (`start(_:)`, how an approved card starts a direct job); `Kessik/Features/Assistant/JobStart.swift`; the home-server item 228 file.

Rules: work in your own worktree; files have no em dashes, no contractions, no emojis and straight quotes; the repo is public, so no personal names or private data; stage files by name; no Co-Authored-By trailer.

## Why this exists

The owner wants the agent to act as their extension. On the Tasks tab, the words the owner types are the request and the approval at once. A card to approve their own words is clutter.

## What is fixed

- Since 2026-12-11 the shell's box on the Tasks tab adds a task note (`task-add`) and the page stays on Tasks. This item replaces the note with started work.
- A direct job starts today only from a card the owner approved (`AssistantLink.Approved`). Starting without a card changes that rule, so the mini must accept it: home-server item 228 adds a verb that starts a job from the owner's own typed request, with the repo and tier the mini chooses, and the same deny rules, sandbox and hooks as item 123.
- Voice never approves, and a quick-reply chip never approves. Only text the owner typed and sent from this box counts.
- When the Tasks tab shows one project, that project is the repo. On Everything, the mini picks the repo, or asks in the task thread when no repo fits.

## Do these, in order

1. Scope: write `docs/incomplete/tasks-box-start/SCOPE.md` with the flow, the failure cases (no Mac, no repo fits, the mini refuses) and the test list. Stop for the owner's answer to the call below.
2. Build the app side on the item 228 verb: the send makes a task line at once in the Working state, then follows the job.
3. Tests: the send from Tasks never goes to the chat outbox; voice input on Tasks fills the box but never sends by itself.

## Ask before building

- **owner's call**: does a send from Everything start work at once with the repo the mini picks, or does it ask first? Either answer may be no.

## Not in scope, whoever asks

The chat tab's send, the approval card itself, and the job settings of item 123.

## Hand back

Gates: `xcodegen generate`; `xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation` (green is exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing); the same with `-scheme 'Kessik Home'` (exit 0); `scripts/check-public.sh` (clean). Append a close-out section and commit your files by name.
