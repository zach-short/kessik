# 62. Make the Sessions sheet grouped by state across all saved Macs, with Earlier, Computers, Check again and Add a Mac

*Opened 2026-12-10, from design row D4 of docs/design/duet-gap-2026-12-10.md (Kessik repo).*

**Model: Mechanical (Sonnet 5.5). Lane U. Waits on 60, 61.**

## Who you are and what to read first

You are the builder of item 62 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The work happens in `/Users/zachshort/Developer/zach-short/kessik`. The board row and this file are the ask; the close-out section you add at the end is the record.

Read these first, in this order:

1. This file, all of it.
2. `/Users/zachshort/Developer/zach-short/kessik/docs/design/duet-gap-2026-12-10.md`, section 5.6 (the Sessions sheet), and the "Answers" section at the end. Every owner's call in that design is answered, and the answers are binding. Do not reopen them.
3. `Kessik/Features/Sessions/SessionsView.swift` (the list today), `MacMenu.swift`, and the close-out of item 61 (the state model).
4. `Kessik/Features/Onboarding/OnboardingFlow.swift`, `TailscaleSetup.swift` and `Kessik/Components/StepFlow.swift` (the step flow Add a Mac reuses; read only).
5. `~/.claude/rules/model-routing.md` (the tier table) and `~/.claude/reference/writing-style.md` (the rules for any document you write).

Session rules, restated here because this prompt may be pasted alone:

- Write files in plain text: no em dashes, no contractions, no emojis, straight quotes.
- Stage files by name. Never `git add -A`. No `Co-Authored-By` trailer and no "Generated with" line.
- Commit and push when the gate is green. Kessik pushes to `origin main`. Ask Zach first only for a force push, a history rewrite or a deletion git cannot undo.
- Work in your own worktree of the Kessik repository, made the normal way (`wk` where `~/.wk/kessik.toml` exists, with plain `git worktree add` otherwise). Do not install dependencies or copy env files in a worktree that `wk` made.
- No sudo from the session, and never type a password. A step that needs root is a command Zach runs; print it.
- The `agent` user never gets access to Zach's home folder or Zach's tmux server.
- Mail, calendar, messages and facts stay on the mini and go only to local models. A cloud model never reads them.
- No model ever approves a permission prompt. Voice never approves. A quick-reply chip never approves.
- The Kessik repository is public: no personal names, addresses, school, employer, client or project names, and no private data in code, tests, fixtures, strings or docs. No other product's name, logo or copied visuals anywhere in the app. Use `Theme` tokens for every color, space and radius.
- Do not edit the board (`PASSOFF.md` or `passoff/README.md`) or `HANDOFF.md`; only the session that runs the board writes them.

## Why this exists

The sessions list shows one Mac and no state. Zach has two Macs and wants one list: what needs him, what works, what waits for his turn, and which Macs answer. Kessik's strength over a cloud agent is that every tmux session on every Mac shows, reached directly over SSH and Tailscale with no desktop app running.

## What is fixed

Read these before changing anything. Do not relitigate them.

- Section 5.6 is the spec. Header: title, close at the left, refresh at the right, one status sentence under the title ("6 sessions on 2 Macs. 1 needs you."). A pill button "New session" opens the folder picker with a Mac choice when more than one Mac is saved.
- Groups in this order: Needs input, Working (a small spinner in the accent), Your turn (a "Ready for review" capsule when a job ended with a passing gate and commits), Shells (tmux sessions that are not Claude), Earlier (archived sessions, and sessions on a Mac that does not answer, marked "Mac not reachable"; a tap on an archived one restores it as today).
- Each row: an icon well, the title (the session name, or the job's repo and task line for a job), and a muted line such as "Stopped 7 min ago · mini". The Mac name is the short name Zach gave it, never an address.
- Computers: one row per saved Mac with the name, "Checked 2 min ago", and one state line: "Reachable", "Asleep or off the network", or "Tailscale is off on this phone". Under the card: "Checked just now · Check again". A tap opens Edit Mac. Then a Remote row (the trackpad for the active Mac).
- Add a Mac: a pill button that opens the existing step flow: "Do this at the Mac you want to add", turn on Remote Login, join Tailscale, then "Look for my Mac", which scans the tailnet and the local network as Edit Mac does today. No desktop app is needed on the Mac. Reuse the step flow without changing `OnboardingFlow.swift` (row 26 owns it).
- One list across all saved Macs: the sheet lists each saved Mac in turn with one short SSH command each. A Mac that does not answer is one muted line ("MacBook did not answer."), never an error.
- Answer 4: your Macs only. There is no "In the cloud" section.
- Public edition: this screen is the Sessions tab (item 60 hosts it). It must compile without the Assistant, so the job badge and job title come in through an optional provider that the Home edition fills; the public edition shows no badge.
- State per session comes from item 61. Channel filtering is item 63's job; leave the list unfiltered and take a channel filter as an optional parameter.

## Files it owns

Paths are relative to `/Users/zachshort/Developer/zach-short/kessik`.

- `Kessik/Features/Sessions/SessionsView.swift`
- `Kessik/Features/Sessions/SessionsSheet.swift`
- `Kessik/Features/Sessions/SessionRow.swift`
- `Kessik/Features/Sessions/ComputersCard.swift`

Before you start, check these paths against every `IN FLIGHT` row on this board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`) and on the other board (`/Users/zachshort/Developer/home-server/passoff/README.md`). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Do these, in order

1. Check your own model against the tier above (Mechanical (Sonnet 5.5)). If it differs, stop and say so; do not build on the wrong model. Confirm each item in "Waits on" is `DONE` or `COMMITTED` on its board; if one is not, stop.
2. Read the files in the read list and item 61's close-out.
3. Build `SessionRow` for the row layout, and `SessionsSheet` for the grouped list with the status sentence, the New session button and the refresh.
4. Group the sessions by state with the order above. Sessions with unknown state go to Your turn without a badge. Shells are tmux sessions that are not Claude.
5. Query every saved Mac in turn (not in parallel on the same SSH connection), with a short timeout. A Mac that fails is one muted line and its previously known sessions move to Earlier with "Mac not reachable".
6. Build `ComputersCard`: per-Mac state lines, the checked-ago time, Check again, a tap to Edit Mac, the Remote row, and the Add a Mac button wired to the existing step flow.
7. Keep today's `SessionsView.swift` as the host (the public Sessions tab and the Home sheet both use `SessionsSheet`). Keep archive restore and the New session folder picker working.
8. Take screenshots with two Macs, one of them offline, at the default size and AX5, in both editions. Check the Add a Mac flow ends at the same place as today.

## Ask before building

Nothing. Answer 4 settled cloud sessions.

## Not in scope, whoever asks

- Cloud sessions of any kind (answer 4).
- Any change to `OnboardingFlow.swift` (row 26), `TailscaleSetup.swift` or the step flow components.
- Channel scoping of the list (item 63), and the bridge jobs read itself (the job badge provider is filled by a later Home-only change if it does not exist yet; say so in the close-out).
- The state reading (item 61).

## Hand back

Gate, from the repository root:

```sh
cd /Users/zachshort/Developer/zach-short/kessik
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
```
Green means only `ImageUploadTests.testOtherImagesBecomeJPEG` fails.

Simulator screenshots at the default text size and at AX5, in both editions where the screen exists in both. The design's gate: the Kessik gate; screenshots with two Macs, one offline; Add a Mac reuses the step flow without changing `OnboardingFlow.swift`.

Hand back: append a `## Close-out, <date>` section to this file (done when, which model, which branch, what changed and why, what is now fixed, new files, what is still owed). Commit only your own files, by name, with a message that names the change. Then tell the board runner the row is done; do not edit `/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md` yourself.
