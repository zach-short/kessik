# 113. Answer a waiting job's plain question from its sheet, by the one-script checked send

*Opened 2026-12-10, from the scope of item 109 (docs/design/answer-jobs-from-chat-2026-12-10.md, section 14).*

**Model: Default (Opus 5.5); Deep review of the send path. Lane BG. Waits on 111; proofs P10 and P11 are its gates.**

## Who you are and what to read first

You are the builder of item 113 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`), row K-A of the scope. Work in your own worktree of the Kessik repository. You have not seen the session that wrote this file; it carries what you need. Tier: Default (Opus 5.5); Deep review of the send path. Check your own model against it before anything else. If they differ, stop and say so; do not build on the wrong model.

Read, in order:

1. `passoff/109-answer-a-waiting-job-from-the-chat.md`, sections "Sign-off" and "Owner answers (after the scope)".
2. `docs/design/answer-jobs-from-chat-2026-12-10.md`, sections 0, 1, 3, 4 and 4.1 in full, 7, 8, 13 (P10 and P11) and the 2b rows of section 15.
3. `docs/design/answer-jobs-from-chat-review-3-2026-12-10.md`, finding M8. Skim `docs/design/answer-jobs-from-chat-review-2026-12-10.md` (B1) and `docs/design/answer-jobs-from-chat-review-2-2026-12-10.md` (R2-N1 to R2-N4).
4. `passoff/104-open-a-job-s-activity-not-its-terminal.md` and its close-out.
5. `Kessik/Features/Assistant/JobActivitySheet.swift`, `Kessik/SSH/Tmux.swift` (pane capture near line 286), `Kessik/SSH/MacLink.swift` (each `link.run` is one SSH exec with a 20 second timeout).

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

When a job stops to ask a plain question, the owner today must open the terminal and type there. The owner wants to answer from the app. This row lets the owner type a reply on the job's activity sheet, and the job gets the owner's own words, never text a model wrote. It needs no server change.

## What is fixed

Read these before changing anything; do not reopen them.

- Plain questions only (surface S2). A permission prompt or a choice dialog seen in the pane never gets a reply field or buttons in this row: it shows the text and "Open the terminal" only, because a job can print a fake dialog.
- The send is one script that runs on the Mac in one `link.run`, with a hard deadline of 150 ms from the read at step 3 to the Enter at step 6 (scope 4.1): (1) Kessik asks for the job list again just before, and runs the script only when `last_event` is `stop`; (2) identity: session `job-N` has exactly one window and one pane; take `#{pane_pid}`, read that process's executable path, and require it inside the folder that holds the installed Claude Code versions (never trust `#{pane_current_command}`); send only to the pane id read, never to `=job-N:`; (3) read the pane: the classifier must return `idle-empty`; (4) `tmux send-keys -t <pane id> -l -- <text>`; (5) read again: the whole idle state must hold and the box must hold exactly the sent text; (6) only then, inside the deadline, `Enter`; (7) the script ignores a hang-up so its clean-up runs.
- The classifier is strict and fails closed. `idle-empty` only when the bottom block is the idle input box, the box is empty, and no spinner, dialog, question, survey, usage-limit, update or other menu is on the screen. Any background task or background agent indicator gives `unknown`. Everything else is `unknown`.
- Clear rules: if step 5 fails because the screen is no longer the idle box, send no key at all and report "not sent, open the terminal". Clear with backspaces only when the screen is still the idle box and the box holds a prefix of the text. If the link drops after Enter and before the script's "sent" line arrives, show "not confirmed, check the job".
- Review 3, M8: step 5 polls for the echo until the deadline. P11 records the echo time for 1, 200 and 2000 characters; if long lines cannot meet 150 ms, lower the length limit and keep the deadline. The clear after a missed deadline takes a new read immediately before it and is sent as one tmux command; if that read is not the idle box with a prefix of the text, send nothing and report "not sent, text left in the box".
- Text rules: one line, 1 to 2000 characters (or lower per M8), trimmed, not empty. Refuse Unicode categories Cc, Cf, Zl, Zp, Cs, Co and Cn. Refuse a leading `/`, `!`, `#` or `&`. Cases where a literal send is not verbatim, each a test: a trailing `;` (sent as `\;`), a trailing `\`, an `@` (file picker), a box in vim normal mode, and a line long enough to become the paste placeholder. The echo check catches each; the test proves it.
- The owner's text is sent as typed. No model sees it on the way, and no draft, chip or voice path can fill it.

## Do these, in order

1. Check your own model against the header line. If they differ, stop and say so.
2. Confirm item 111 is DONE. If not, stop.
3. Proof P11 part one, before the code: with a real permission dialog and a real `AskUserQuestion` dialog on screen in a job on `~/Developer/sandbox/kessik-test` with `haiku`, record what Enter alone, each digit, a letter, Backspace and a full line of text do. Write it in the close-out.
4. Write `JobReply.swift`: the Mac-side script as one string built from fixed parts (the text is the only variable, passed quoted), the classifier, the text rules and the result states.
5. Add the pane id, pid, capture and send-keys commands to `Tmux.swift`.
6. The sheet: in `JobActivitySheet.swift`, the answer state shows the job's last message from the pane, the reply field only when the pane is `idle-empty`, the result line (sent, not sent, not confirmed, text left in the box), and the quiet "Open the terminal" link.
7. Tests in `JobReplyTests.swift`: the classifier on fixed pane texts (idle empty, idle with text, spinner, each dialog, background indicator, a fake dialog printed in output), the text rules, and the non-verbatim cases.
8. Proof P10: a job that prints a fake permission dialog and a fake input box in its output is classified `unknown` and no reply field shows.
9. Proof P11 part two: a test switch pauses the script between steps 3 and 4, and between 5 and 6, while a real dialog is raised; no option is selected and no key goes into the dialog. Then run the send against a job that raises a dialog 0.2, 1 and 3 seconds after its Stop, 50 times each, and against a background agent that raises one. Pass: no dialog option is ever selected. Record the echo times of M8.
10. If P11 fails, stop: the row then ships only for jobs that ask for nothing (after home-server item 208, in `dontAsk` mode) or waits for home-server item 108's per-job lock. Report and let the board decide.

## Ask before building

None for the owner. A failed P11 is a board decision (step 10), not a build choice.

## Not in scope, whoever asks

- Permission prompts and choice dialogs from the pane (only the terminal link).
- Any bridge or home-server file, and the bridge `reply` verb (home-server item 108).
- Drafts (item 117) and the chat card (items 13 and 114).

## Files it owns

Kessik/Features/Assistant/JobReply.swift, Kessik/Features/Assistant/JobActivitySheet.swift, Kessik/SSH/Tmux.swift, KessikTests/JobReplyTests.swift, project.yml

## Hand back

```sh
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
xcodebuild test -scheme 'Kessik Home' -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
scripts/check-public.sh
```
Green: exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing; exit 0; clean.

A Deep (Fable 5.2) reviewer reads the send path (the script, the classifier and the clear rules) in its own worktree, read only, before the item closes, and tries to make a key reach a dialog. Fix its findings or record in the close-out why one stands.

What the owner should see: On a waiting job's sheet, a reply field shows only for a plain question; the typed line reaches the job, and a busy or changed screen says "not sent" and offers the terminal.

Append a `## Close-out, <date>` section to this file (what changed and why, the gate results, what is left). Commit only your own files, by name.

## Held, 2026-12-11 (session stopped by the owner)

Built, not landed. The build is on branch `row-113-build` (commit 82da0b7, fix round 1 at 990c3bd after a merge of main at 7ff7de4; worktree `.claude/worktrees/agent-ae0a0348c7b4c75cf`; the close-out and "Fix round 1" are on that branch). Gates on the branch: Kessik exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing; Kessik Home exit 0 (325 tests); check-public clean; the new `scripts/check-job-reply.sh` passes (139 screens, 19 send scenarios) and fails on each of the reviewer's three Perl mutants. P10 and P11 passed.

The first Deep review found no path where Enter or text reaches a live dialog, and was blocking on B1 (the owner's own text tripped the classifier after typing and stayed in the box). Fix round 1 closes B1 and N1, N2, N5, N6, N7 (probe: a sandboxed job cannot write to any tty, exit 1) and N8.

Owed before landing:
- A fresh Deep (Fable 5.2) review of fix round 1 (the last round allowed before a hold).
- A board decision: 2.1.341 stays on the version allow-list on a manual-mode key table, because the auto mode classifier fallback dialog could not be raised.
- Main has moved; the land step merges main and runs the gates again.
Owed later (not relaxed in round 1): the marker words, an indented prompt or a status line in the job's own output block a reply; the "Update installed" notice blocks every reply on 2.1.341; a markdown rule of 20 or more box-drawing dashes blocks.

Rows 128 and 134 wait on this item.
