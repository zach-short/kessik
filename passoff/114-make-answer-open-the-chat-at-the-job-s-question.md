# 114. Make Answer open the chat at the job's question

*Opened 2026-12-10, from the scope of item 109 (docs/design/answer-jobs-from-chat-2026-12-10.md, section 14).*

**Model: Mechanical (Sonnet 5.5). Lane BH. Waits on 113, 13.**

## Who you are and what to read first

You are the builder of item 114 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`), row K-B of the scope. Work in your own worktree of the Kessik repository. You have not seen the session that wrote this file; it carries what you need. Tier: Mechanical (Sonnet 5.5). Check your own model against it before anything else. If they differ, stop and say so; do not build on the wrong model.

Read, in order:

1. `passoff/109-answer-a-waiting-job-from-the-chat.md`, sections "Sign-off" and "Owner answers (after the scope)".
2. `docs/design/answer-jobs-from-chat-2026-12-10.md`, section 8 (what "Answer" does and what the activity sheet shows) and section 3 (card contents).
3. Item 113's close-out and item 13's close-out (the question card).
4. `Kessik/Features/Assistant/HandoffCardView.swift` (the Answer button near line 158 on 2026-12-10), `Kessik/Features/Assistant/JobActivitySheet.swift`, `Kessik/Features/Assistant/ChatView.swift`.

Session rules, restated here because this prompt may be pasted alone:
- Files: no em dashes, no contractions, no emojis, straight quotes.
- Public repository: no personal names and no private data. Say "the owner".
- Commit only your own files, by name. Never add a Co-Authored-By trailer or a "Generated with" line.
- No model ever approves a permission prompt. Voice never approves. A quick-reply chip never approves.
- No sudo. Never type a password. A step that needs root is a command the owner runs; print it, do not run it.
- Email, calendar, messages, facts and uploaded files stay on the mini and go only to local models.
- Money never becomes autonomous. Passwords and sudo go only through the narrow paths (owner answer Q-A): named root commands through the root broker, a password manager hand-off the owner approves per item on the phone, scoped tokens per service. No general password or sudo power.
- Stakes: the paid projects are listed in the "Stakes" section of `~/Developer/zach-short/library/projects.md`; every other project is a passion project, and a project not on the list counts as paid. Do not copy project names from that list into a public file.
- Do not edit `PASSOFF.md` or `HANDOFF.md`.

## Why this exists

The owner wants to answer a job in the chat, not in a sheet or a terminal. Once item 13 draws a question card in the chat, the Answer button on a waiting job card should take the owner straight to that card.

## What is fixed

Read these before changing anything; do not reopen them.

- Answer on a waiting job card scrolls the chat to that job's question card and focuses its reply field, with a "Replying to job N" pill above the composer and an x to leave.
- If the chat has no question card for the job yet, Answer inserts the card at the end of the chat.
- The activity sheet shows the state line ("Waits for your answer", "Asks for permission", "Working"), the question in at most 4 lines with "Answer in chat", for a permission prompt the tool and command in one line, and the quiet terminal link. Answer never opens the terminal.
- The reply still goes by the owner's own text or choice only (scope section 4). This row changes navigation, not the send path.

## Do these, in order

1. Check your own model against the header line. If they differ, stop and say so.
2. Confirm items 113 and 13 are DONE. If not, stop.
3. Wire Answer to the scroll and focus, with the pill.
4. Insert the card when none exists.
5. Update the activity sheet lines.
6. Tests for the scroll target and the inserted card.

## Ask before building

None.

## Not in scope, whoever asks

- The send path, the classifier and the card's controls.
- Any home-server file.

## Files it owns

Kessik/Features/Assistant/ChatView.swift, Kessik/Features/Assistant/HandoffCardView.swift, Kessik/Features/Assistant/JobActivitySheet.swift, KessikTests/AnswerJumpTests.swift

## Hand back

```sh
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
xcodebuild test -scheme 'Kessik Home' -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
scripts/check-public.sh
```
Green: exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing; exit 0; clean.

What the owner should see: Answer on a waiting job opens the chat at that job's question with the reply field focused.

Append a `## Close-out, <date>` section to this file (what changed and why, the gate results, what is left). Commit only your own files, by name.
