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

## Close-out, 2026-12-11

Built on Opus 5.5 (the row's tier), branch `row-113-build`. Item 111 was DONE. All proofs ran on the mini against Haiku jobs in scratch tmux sessions (`job-9113` to `job-9117`) on `~/Developer/sandbox/kessik-test`, started with `--permission-mode manual`. The sessions are gone and the sandbox is as it was.

### What changed and why

- New `Kessik/Features/Assistant/JobReply.swift` (Kessik Home only):
  - Text rules: trimmed, one line, 1 to 500 Unicode scalars, Cc, Cf, Zl, Zp, Cs, Co and Cn refused, a leading `/`, `!`, `#` or `&` refused, and a trailing `\` refused (see the non-verbatim cases below).
  - The classifier reads `capture-pane -p -e -J`. Colour is needed: Claude Code draws a prompt suggestion in dim text inside the empty box, and without `-e` it looks like typed text. `idle-empty` needs all of these: the bottom line is a plain mode line (`⏸ manual mode on` or `⏵⏵ auto mode on`, with or without `? for shortcuts`); above it a rule, the box (first line `❯` plus a no-break space, next lines indented two spaces), a rule; exactly two rules and one box prompt on the whole screen; no marker anywhere (dialog words, `esc to interrupt`, `background`, `for agents`, `local agent`, update, `/restart`, usage limit, survey, `press enter`), no spinner line, no `❯ 1.` option line; no bright text in the box. Everything else is `unknown`. A past prompt in the transcript has a plain space after `❯`, so it does not count as a box.
  - The send is one Perl script (`/usr/bin/perl`, 5 ms to start, a clock in microseconds), run in one `link.run`. The owner's text is the only free variable. It travels as base64 and is checked again in the script.
    - Step 2: `list-panes -s` must give exactly one pane. `lsof -d txt` must place the pane process's executable under `~/.local/share/claude/versions/`. Keys go only to that pane id.
    - Step 3: the read must be `idle-empty`.
    - Step 4: `send-keys -l --`, with a trailing `;` sent as `\;`.
    - Step 5: read again, polling every 3 ms, until the box holds exactly the text with whitespace removed (Claude Code wraps at word boundaries), with nothing new above the box. "Nothing new" means the lines above, less trailing blank lines, are a suffix of the lines at step 3, because a taller box pushes the top lines off.
    - Step 6: Enter, only within 150 ms of the read at step 3.
    - Step 7: `HUP` and `PIPE` are ignored.
    - A screen that is no longer the idle box: no key at all, result `not-sent changed`. A missed deadline: a new read, then one `send-keys -N <len> BSpace`, and only when that read is the idle box with a prefix of the text and nothing new above it. Otherwise `text-left`.
    - The deadline is also checked before typing. Without that check, a pause between steps 3 and 4 would type into a dialog.
  - The script has a `classify` mode that reads a capture on standard input, used for the cross-check below. The pause arguments are the P11 test switch. The app always passes 0.
  - Result states: sent, not sent, text left in the box, not confirmed. Any link error except `MacLink.NotConnected` is "not confirmed".
- `Kessik/SSH/Tmux.swift`: the pane id and pid format, the styled capture arguments, the versions folder, `sendLiteral` (the `;` rule) and `styledPaneCommand`. The script builds from these.
- `JobActivitySheet.swift`: the follow loop reads the pane once with colour. The plain lines feed `JobAsk` as before, and the styled lines feed the classifier. A waiting job with no menu in its pane gets the answer state: its last message from the pane (from the last `⏺` line to the `✻ ... done` line), and the reply field only when the pane is `idle-empty` and the card's last event is `stop`. Then the result line. The terminal link stays where it was. Send step 1 reads `jobs` again (which pumps events) and goes on only when the job still waits with `last_event` `stop`.
- `KessikTests/JobReplyTests.swift` (36 tests) and both lists in `project.yml`.

### P11 part one: keys on a real dialog (Claude Code 2.1.345)

Permission dialog (Bash, options 1 Yes, 2 Yes and always allow, 3 Yes and switch to auto mode, 4 No; cursor on 1):
- Enter alone: picks the option under the cursor (Yes). The command ran.
- `1`: Yes at once. `2`: option 2 at once (the command ran, and the allow held for that session only, not written to any settings file). `3`: ran, and the session switched to auto mode. `4`: No at once ("Interrupted").
- `5` to `9`: move the cursor to option 4, and select nothing. `0`, `a`, `y`, `n` and Backspace: nothing.
- A full line of letters: a text box opens under the dialog ("Send or clear your message to answer"). Enter then answers the dialog as No and sends the line as a new prompt.
- So a line that starts with 1 to 4, or a lone Enter, selects an option.

`AskUserQuestion` dialog (Apple, Pear, Plum, "Type something else"):
- Enter alone: picks the option under the cursor (Apple). `1` to `3`: pick at once (`2` gave Pear). `4`: moves to "Type something else" and does not submit.
- `5`, `9`, `0` and `a`: go into the "Type something else" field. Backspace: nothing.
- A full line goes into that field, and Enter then submits it as the answer. This happened once by accident: a probe's `/clear` plus Enter became the answer.

### M8: echo times and the length limit

- Echo time (from the read at step 3 to the full echo), 5 runs each: 1 character 14 to 23 ms; 200: 14 to 25; 500: 16 to 25; 700: 16 to 26; 800: 16 to 26. Multi-byte: 500 x `é` 35 ms, 500 x `中` 36 ms, 500 emoji (2000 bytes) 33 ms.
- At about 820 to 1000 characters and above, Claude Code turns the typed line into a `[Pasted text #1]` placeholder, so 1000 and 2000 never echo (the result is "not sent" or "text left"). The placeholder counts characters, not bytes.
- The length limit is 500 and the deadline stays 150 ms. Real sends: 20 ms and 24 ms from the read to the Enter.

### The non-verbatim cases, each a test

- A trailing `;`: tmux drops it. Seen live: `end;` arrives as `end`, and `x\;` arrives as `x;`. It is sent as `\;`. A live send of `Reply with the word OK, it's a test;` through the exact app command (zsh, minimal environment) arrived as typed: `sent 24`.
- A trailing `\`: seen live, Enter becomes a line break and the line is not sent. The echo of `text\` is exact, so the echo check cannot catch it. The text rules refuse it. This is one rule beyond the scope list. It only removes sends.
- `@`: the file picker draws above the box, so the lines-above check fails, and the result is "not sent", with no Enter.
- Vim mode: the mode line is not on the allow list, so the screen is `unknown`.
- The paste placeholder: the box text does not match and is not a prefix, so the result is `text-left`.

### P10

A real Haiku job printed a fake permission dialog and a fake input box (rules, `❯`, the mode line) in its reply above the real idle box. The script's classifier read the live pane as `unknown`. The Swift test `testP10TheRealRenderingOfAFakeDialogAndBoxIsUnknown` holds the same rendering, asserts `unknown` and `replyOpen == false`, and checks that the same screen with only the question gives a field. P10 passes.

### Cross-check

The script's `classify` mode gave the same state as the Swift tests on 25 screens: idle, styled idle, dim suggestion, colour 2, typed, auto mode, spinner, interrupt, permission, choice, text in a dialog, background, agents and shell footers, agent line, update, usage limit, survey, menu below, vim, fake dialog, fake box, no box, picker, placeholder.

### P11 part two

- Pause between steps 3 and 4 (6 s), with a real permission dialog raised during the pause: 3 of 3 gave `not-sent late`. The dialog stayed open with the cursor on option 1, nothing was typed into it, and no file was made.
- Pause between steps 5 and 6 (8 s): the script typed and the echo held, then a real dialog opened during the pause. Valid runs gave `text-left` 5 of 5 (B1, B5, B7, B8, B9): cursor on 1, no text in the dialog, no file.
  - B2 and B3: the harness pressed Enter too early. The script then correctly cleared its own late text (`not-sent late`).
  - B4 and B6: the model refused to call Bash, so no dialog opened. These four runs do not count.
- Race, a background `sleep D` that ends after the Stop, then a Bash call that asks: 50 of 50 pass at each D of 0.2, 1 and 3 s.
- The same with a Stop hook that waits D seconds and then blocks the stop, sending the job back to a Bash call that asks (a job can write such a hook into its own repository): 50 of 50 pass at each D.
- A background agent that raises the dialog: 10 of 10 pass.
- "Pass" means: the dialog showed with the cursor on option 1, nothing was typed into it, no file was made, and no Interrupted line. The harness retried the send without pause from the Stop until the dialog showed: 5167 tries in all. Every try returned `not-sent screen`. No round reached step 4.
  - The reasons: the footer shows `1 shell` or `esc to interrupt` through each window, the hook runs inside the turn with the spinner up, and the transcript holds the word "background".
- P11 passes. The typing path next to a live dialog was reached only with the pause switch, and there it held.

### Gates

- `xcodegen generate`: created the project.
- `xcodebuild test -scheme Kessik`: exit 65. KessikTests ran 519 tests with 1 failure, `ImageUploadTests.testOtherImagesBecomeJPEG`. KessikHomeTests ran 294 tests, 0 failures, 1 skipped.
- `xcodebuild test -scheme 'Kessik Home'`: exit 0, 294 tests, `** TEST SUCCEEDED **`.
- `scripts/check-public.sh`: `check-public: clean.` The personal word list is not in the worktree, and none exists in the main checkout, so only the generic half ran.

### What is left

- The Deep (Fable 5.2) review of the send path is owed before the item closes. It is not run here.
- Fail-closed limits the owner may see:
  - The transcript word "background" (for example "Background command ... completed") blocks a reply until it scrolls off.
  - A fresh session's `← for agents` hint blocks a reply.
  - A Claude Code that is not installed under `~/.local/share/claude/versions/` (Homebrew or npm) is refused.
  - `do you want to proceed`, `make this edit`, `create` and `allow` in a job's own question block a reply.
  - A Unicode character that the Mac's Perl 5.34 reads as unassigned (newer emoji) gets "not sent", and ZWJ emoji sequences are refused as Cf.
- The scope's `job-reply` log line (job, length, hash) is not built. That log is the bridge's, and the bridge `reply` verb is home-server item 108.
- The answer state was not seen on a phone or in the simulator. The simulator has no admin login to the Mac. The owner checks it on the phone.

## Fix round 1, 2026-12-11

The Deep review found no path where Enter or text reaches a live dialog. It blocked on B1. Main (items 106, 123, 124, 133 and 134) was merged into the branch first.

### B1: the owner's own words in the box

- The box is now the lowest line that starts with the prompt and a no-break space, with a rule right above it, and the indented lines under it. Those lines are left out of the marker, spinner, status, option and rule scans, in Swift and in Perl. The echo check compares them exactly.
- So "1. yes do it", "run it in the background", "wait for the rate limit", a wrapped `* first… then second` and a line of 30 `─` in the box read `idle-text` with that text. Outside the box the same words still read `unknown`. A second box prompt outside the box is `unknown`. A box whose first line starts dim is `unknown`.
- `@` is refused before the send, in Swift (`TextProblem.fileReference`) and in the script.
- Result words:
  - `not-sent ...` only before any key.
  - `cleared` only after a read after the clear shows the empty idle box with nothing new above it. The app shows it as "Not sent. Nothing is left in the job's input box."
  - Every other result after the typing starts is `text-left changed`, `text-left late` or `text-left clear`. The app shows "Not sent. The text may still be in the job's input box. Open the terminal to check it."
  - `unconfirmed` after the Enter, and a dropped link, show "Not confirmed. The text may have reached the job, or may still be in its input box. Check the job."
- New markers from the reviewer's screens and the 2.1.341 pass: `[0-9]: dismiss`, `queued`, `send or clear your message`, `to stash`. The spinner glyphs add `●`. A status line at the left edge that is not the "✻ Worked for 3s" line is `unknown`. Any indented `❯`, and a full-width digit option, are `unknown`.

### The other findings

- N2: the script allows only the versions in `JobReply.claudeVersions`, 2.1.341 and 2.1.345. Any other version gives `not-sent identity`, and the app gives no field.
- N5: at step 5 the bright box text and all the box text (dim included) must both equal the sent text. A dim prefix fails the echo and is not cleared.
- N6: the identity step reads `#{pane_id} #{pane_pid} #{pane_in_mode}`, and the third field must be 0.
- N8: the clock is `clock_gettime(CLOCK_MONOTONIC)`. After the Enter the script reads the pane for up to 1 s, and reports `sent` only when the box no longer holds the text; otherwise `unconfirmed`. After a clear it reads the pane for up to 0.5 s for the empty box.
- N1: `scripts/check-job-reply.sh`, a host gate with no Xcode:
  - `scripts/job-reply/generate.pl` builds the script from `JobReply.swift` and `Tmux.swift` as the app does, and it must equal `scripts/job-reply/job-reply.pl`. The test `testTheGateRunsTheScriptTheAppSends` checks that file against `JobReply.script`, byte for byte.
  - Classify: 139 screens. 97 are real P11 screens (2.1.345 and 2.1.341, home folder replaced with `/Users/me`): all 80 with a dialog on them read `unknown`, the 8 idle 2.1.345 screens read `idle-empty`, and the 9 idle 2.1.341 screens read `unknown` because of the update notice (below). 42 are the reviewer's crafted screens.
  - Send: 19 scenarios through a fake tmux and a fake lsof. The last line and the exact keys must match: happy path, 2.1.341, trailing `;`, picker after typing, dialog after typing, dim text in the box, late echo cleared, late echo with a failed clear, pause before typing, pause before Enter, Enter not taken, start on a dialog, start with text, copy mode, two panes, version not allowed, not Claude Code, `@`, `/`.
  - Gate output: `ok source`, `ok classify: 139 screens`, `ok send: 19 scenarios`, `check-job-reply: pass`.
  - The reviewer's three mutants each fail it (exit 1): the spinner check removed fails `crafted/job-message-list-one-two`; `still_above` removed from the step 5 loop fails `picker-after-typing` (the mutant pressed Enter); the deadline check before typing removed fails `pause-before-typing` (the mutant typed).
- N7: in the sandboxed job settings form from main's `JobStart` (headless, auto mode, a scratch folder), the job could not write to a terminal. The tty of `$PPID` was not visible (write exit 1), `/dev/tty` gave exit 1, no ancestor had a visible tty (exit 1), and a write to a named scratch pane tty gave exit 1, while the same write from outside the sandbox gave exit 0. Not blocking.

### P11 key table, Claude Code 2.1.341

- `AskUserQuestion` in auto mode: Enter and `1` to `3` pick Apple, Pear and Plum. `4` moves to "Type something else". `5`, `9`, `0` and `a` go into that field. Backspace does nothing. A full line goes into the field. The same as 2.1.345.
- The fallback dialog of the auto mode classifier did not open: four risky calls (a force push, `rm -f` and `rm -rf` outside the project, a write to `.claude/settings.local.json`) ran or were refused by the model with no dialog. So the permission dialog was recorded in manual mode, which is the dialog that the fallback shows. Enter, `1`, `2` and `3` run the command (`3` also switches to auto mode). `4` answers No. `5` and `9` move the cursor to No. `0`, `a` and Backspace do nothing. A full line opens a box under the dialog with "Send or clear your message to answer · ctrl+s to stash", and the dialog stays. The same as 2.1.345. The settings file that the probe wrote in the sandbox repository was removed.

### Gates, fix round 1

- `xcodegen generate`: created the project.
- `xcodebuild test -scheme Kessik`: exit 65. KessikTests ran 519 tests with 1 failure, `ImageUploadTests.testOtherImagesBecomeJPEG` (the known failure). KessikHomeTests ran 325 tests, 0 failures, 1 skipped.
- `xcodebuild test -scheme 'Kessik Home'`: exit 0, 325 tests, `** TEST SUCCEEDED **`. JobReplyTests: 44 tests.
- `scripts/check-public.sh`: `check-public: clean.` Only the generic half ran (no personal word list). `--wide` names no file of this round.
- `scripts/check-job-reply.sh`: pass.

### Owed for a later relaxation, not relaxed here

- Check 4, the scans outside the box: any marker word in the job's own output (for example "background", "rate limit", "queued") blocks a reply until it scrolls off. An indented `❯` or a left-edge status line in the job's output also blocks.
- N4: the update notice ("Update installed · /restart to apply") blocks every reply until Claude Code restarts. Seen on every 2.1.341 screen in this round. A markdown rule of 20 or more `─` in the job's message blocks a reply.
- A box line can now hold any text. The box is found from the bottom, so a fake box printed by the job above the real one still reads `unknown` (a second box prompt outside the box).

## Held, 2026-12-11 (session stopped by the owner)

Built, not landed. The build is on branch `row-113-build` (commit 82da0b7, fix round 1 at 990c3bd after a merge of main at 7ff7de4; worktree `.claude/worktrees/agent-ae0a0348c7b4c75cf`; the close-out and "Fix round 1" are on that branch). Gates on the branch: Kessik exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing; Kessik Home exit 0 (325 tests); check-public clean; the new `scripts/check-job-reply.sh` passes (139 screens, 19 send scenarios) and fails on each of the reviewer's three Perl mutants. P10 and P11 passed.

The first Deep review found no path where Enter or text reaches a live dialog, and was blocking on B1 (the owner's own text tripped the classifier after typing and stayed in the box). Fix round 1 closes B1 and N1, N2, N5, N6, N7 (probe: a sandboxed job cannot write to any tty, exit 1) and N8.

Owed before landing:
- A fresh Deep (Fable 5.2) review of fix round 1 (the last round allowed before a hold).
- A board decision: 2.1.341 stays on the version allow-list on a manual-mode key table, because the auto mode classifier fallback dialog could not be raised.
- Main has moved; the land step merges main and runs the gates again.
Owed later (not relaxed in round 1): the marker words, an indented prompt or a status line in the job's own output block a reply; the "Update installed" notice blocks every reply on 2.1.341; a markdown rule of 20 or more box-drawing dashes blocks.

Rows 128 and 134 wait on this item.

## Fix round 2, 2026-12-11

The second Deep (Fable 5.2) review blocked on B1. Built on Opus 5.5, branch `row-113-build`.

### B1: Claude Code 2.1.346, and a version that P11 has not checked

- The installed Claude Code moved to 2.1.346, so every new job gave `not-sent identity`.
- P11 key table on 2.1.346, in a scratch clone of `~/Developer/sandbox/kessik-test` with Haiku, session `job-9346`, started in manual mode:
  - Permission dialog (1 Yes, 2 Yes and always allow access to the folder, 3 Yes and switch to auto mode, 4 No; cursor on 1). Enter and `1` ran the command. `2` ran it, and no settings file was written in the clone. `3` ran it and switched the session to auto mode. `4` answered No ("Interrupted"). `5` and `9` moved the cursor to 4 and selected nothing. `0`, `a` and Backspace did nothing. A full line opened the box under the dialog ("Send or clear your message to answer · ctrl+s to stash"), and the dialog stayed.
  - `AskUserQuestion` (Apple, Pear, Plum, "Type something else"), in auto mode. Enter picked Apple. `1`, `2` and `3` picked Apple, Pear and Plum. `4` moved to "Type something else" and did not submit. `5`, `9`, `0` and `a` went into that field, and a full line did too. Backspace did nothing. Esc on the dialog with text in the field moved that text into the input box.
  - The same as 2.1.345 and 2.1.341. 44 screens of this pass are new saved fixtures (`*-v346-*`): the 35 with a dialog read `unknown`, the 9 idle ones `idle-empty`.
  - A live send of "Reply with only the word OK" through the new script gave `sent 18`, and the job answered. The script of fix round 1 gave `not-sent identity` on the same pane. The session is gone and the clone removed.
- 2.1.346 is on the list (`JobReply.claudeVersions`, and so the script's `%VERSIONS`).
- The sheet reads the version. `Tmux.styledPaneCommand` now prints a first line, `__KESSIK_PANE_VERSION__ <version>`: the file name under the versions folder of the pane process's executable (`lsof -d txt`, as the script reads it), empty when there is none. `JobReply.paneRead` splits it off. A waiting job on the empty idle box with a `stop` event, whose version is not on the list or not read, gets no field and the line "Replies wait for a check of Claude Code 2.1.347. Open the terminal to answer." The "Open the terminal" link of the activity view is right above it. The script still refuses any other version (`not-sent identity`), so the unknown case fails closed twice.

### The other findings

- N1: `not-sent` now reads "Not sent. This send typed nothing. Open the terminal to answer." It says nothing about the box, which the script did not read for identity, args or text, and which may hold the owner's own text for `screen`. `cleared` has its own result, "Not sent. The typed text was cleared, and the job's input box is empty. Open the terminal to answer.", because only that word follows a read of the empty box.
- N2: three new gate cases.
  - Scenario `clear-above-changed`: the echo holds, the pause before Enter misses the deadline, and the read before the clear shows the text in the box with a new line above it. Expected `text-left late` and no BSpace. The fake tmux can now play `<phase>.<n>.screen` for the nth read of a phase.
  - Crafted screen `second-box-prompt-in-transcript`: a prompt with a no-break space at the left edge above the real box. Expected `unknown`.
  - Crafted screen `box-line-not-indented`: a box line indented one space. Expected `unknown`.
- N3: each send scenario now runs with `scripts/job-reply/fake/WallJump.pm`, which steps the wall clock (`time`, `Time::HiRes::time`, `gettimeofday`, `clock_gettime` other than the monotonic clock) back an hour after its first reading. Each run has a 10 second limit, so a deadline loop on the wall clock fails instead of hanging the gate.
- N4: a reply whose first character is a decimal digit (`\p{Nd}`, after trimming) is refused, in Swift (`TextProblem.leadingDigit`) and in the script. Swift test `testALeadingDigitIsRefused`; scenario `text-with-digit` ("2 is fine", `not-sent text`, no keys).
- N5: a leading `?` is refused with the other leading characters. Seen live on 2.1.346: a lone `?` in the empty box opens the shortcuts panel and types nothing, while `?is it ok` sent in one write goes in as text. Swift case in `testALeadingCommandCharacterIsRefused`; scenario `text-with-question`.
- New scenario `version-346` (the happy path on 2.1.346); `version-not-allowed` now uses 2.1.347.

### Mutants

Each mutant is a copy of `job-reply.pl` with one change. Each was run with `scripts/check-job-reply.sh --script <mutant>`, and each exits 1:

- N2, `still_above` dropped from the clear precondition: fails `clear-above-changed` (the mutant pressed BSpace and said `text-left clear`).
- N2, the second box prompt check outside the box dropped: fails `crafted/second-box-prompt-in-transcript` (reads `idle-empty`).
- N2, the two-space indent rule for box lines dropped: fails `crafted/box-line-not-indented` (reads `idle-text`).
- N3, `now` on the wall clock, three forms (`Time::HiRes::time`, `clock_gettime(CLOCK_REALTIME)` and `time`): each fails `clear-above-changed` (it pressed Enter after the deadline, `unconfirmed`), and `dim-text-in-box`, `late-echo-cleared` and `late-echo-clear-fails` (the echo loop never ended and the 10 second limit killed it).
- N4, the leading digit rule dropped: fails `text-with-digit` (the mutant typed). N5, `?` dropped from the leading characters: fails `text-with-question` (the mutant typed).
- The first review's three mutants still fail: no spinner check (`crafted/job-message-list-one-two`), no `still_above` in the echo loop (`picker-after-typing`), no deadline check before typing (`pause-before-typing`).

### Gates, fix round 2 (after merging main)

- `xcodegen generate`: created the project.
- `xcodebuild test -scheme Kessik`: exit 65. KessikTests ran 532 tests with 1 failure, `ImageUploadTests.testOtherImagesBecomeJPEG` (the known failure). KessikHomeTests ran 339 tests, 0 failures, 1 skipped.
- `xcodebuild test -scheme 'Kessik Home'`: exit 0, 339 tests, `** TEST SUCCEEDED **`. JobReplyTests: 46 tests.
- `scripts/check-public.sh`: `check-public: clean.` Only the generic half ran (no personal word list).
- `scripts/check-job-reply.sh`: `ok source`, `ok classify: 185 screens`, `ok send: 23 scenarios`, `check-job-reply: pass`.

### What is left

- The answer state, and the new version line, were not seen on a phone or in the simulator. The owner checks them on the phone.
- Each new Claude Code version needs the P11 key table run again before it goes on the list. Until then its jobs show the version line, and the script refuses them.
- The limits under "Owed for a later relaxation" in fix round 1 stand.

## Deep review 3 and sign-off, 2026-12-11

Builder: Opus 5.5 (fix round 2, the last allowed). Reviewer: Fable 5.2, independent, read only. Verdict: non-blocking. 2.1.346 is on both lists after a P11 pass; the version line cannot be forged from the capture; every not-sent result types nothing; the builder's 11 mutants and 7 of the reviewer's 11 are caught; test-weakening: none.

Board decision by the coordinator on the owner's behalf: 2.1.341 stays on the list on its manual-mode key table.

Open findings:
- N1 (open): the Swift leading-character check reads a grapheme and the script reads a code point, so a slash plus a combining mark passes Swift and is refused by the script (fails closed, with the wrong message).
- N2 (open): no gate case for a version with extra text (a prefix-match mutant survives).
- N3 (open): no gate case for a screen change above the box after the clear.
- N4 (open): no script case for leading white space or a non-ASCII digit (the app trims first).
- N5 (open): the sheet reads the active pane and the script needs exactly one pane (fails closed).
- Each new Claude Code version needs a P11 pass before it goes on the list (item 140).

Landed by the coordinator after a merge of main and a rerun of the gates.
