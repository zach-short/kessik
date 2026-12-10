# 99. Give the agent mark a pose for each kind of work

*Opened 2026-12-10, from section 5 of `docs/design/reference-observation-2026-12-10.md`. It carries the reference behavior for the agent marks, because item 91 owns the mark files and is in flight.*

**Model: Mechanical (Sonnet 5.5). Lane AM. Waits on 91, 73.**

## Who you are and what to read first

You are the builder of item 99 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The design document is the source; this file restates what you need from it, so the document is a second reference, not a first one.

Read these first, in this order:

1. This file, all of it.
2. `/Users/zachshort/Developer/zach-short/kessik/docs/design/reference-observation-2026-12-10.md`: section 1 (Kessik Home is chat-first, revised 2026-12-10) and the sections named in "Why this exists".
3. The files in "Files it owns" below, and the close-outs of the items in "Waits on".
4. `~/.claude/rules/model-routing.md` (the tier table) and `~/.claude/reference/writing-style.md` (the rules for any document you write).

Session rules, restated here because this prompt may be pasted alone:

- Write files in plain text: no em dashes, no contractions, no emojis, straight quotes.
- Stage files by name. Never `git add -A`. No `Co-Authored-By` trailer and no "Generated with" line.
- Commit and push when the gate is green. Kessik pushes to `origin main`. Ask the owner first only for a force push, a history rewrite or a deletion git cannot undo.
- Work in your own worktree of the Kessik repository, made the normal way (`wk` where `~/.wk/kessik.toml` exists, with plain `git worktree add` otherwise). Do not install dependencies or copy env files in a worktree that `wk` made.
- No sudo from the session, and never type a password. A step that needs root is a command the owner runs; print it.
- The `agent` user never gets access to the owner's home folder or the owner's tmux server.
- Mail, calendar, messages and facts stay on the mini and go only to local models. A cloud model never reads them.
- No model ever approves a permission prompt. Voice never approves. A quick-reply chip never approves.
- The Kessik repository is public: no personal names, addresses, school, employer, client or project names, and no private data in code, tests, fixtures, strings or docs. No other product's name, logo or copied visuals anywhere in the app. Use `Theme` tokens for every color, space and radius.
- Do not edit the board (`PASSOFF.md` or `passoff/README.md`) or `HANDOFF.md`; only the session that runs the board writes them.

## Why this exists

In the reference app the brand mark at the top changes with the work: one shape while it thinks, another while it searches, a plain dot while the person types. The person always knows what kind of work is going on. Kessik's agent marks (item 91) have one working state; this row gives that state a pose per kind of work, from the same fixed label ids that the activity pill of item 73 shows.

## What is fixed

Read these before changing anything. Do not relitigate them.

- The kinds are the activity label ids of home-server item 184 (fixed text per tool, never model text): thinking, mail, calendar, memory, files, jobs, and working for anything else. An unknown id is working.
- A kind changes the working pose only, through the existing `pose` values of item 91, not new drawings: thinking keeps item 91's working loop; mail and files add a scan (the eyes move left to right over 0.9 s); calendar adds a short tick (the mouth steps once per 0.6 s); memory adds a slow nod (lift 2 pt over 1.2 s); jobs keeps the busy loop at 0.7 s. Each mark style maps these to its own pose values; write the mapping as one table in `AgentMarkStyles.swift`.
- A new attentive pose while the composer has focus and the agent is idle: eyes open wide, the mouth flat, no breath. It is an input to `AgentMood.resolve` (a plain `Bool`), below every other state in the priority order except idle.
- `AgentMood.resolve` takes the label id as an optional plain value, so it still builds in the public edition, which passes the public agent's activity words through the same small set or nil.
- The VoiceOver label adds the activity words ("Working. Searching your mail."). No new announcement: a change of kind does not post one.
- Reduce Motion: each kind shows the working still pose with the activity icon of item 73 under the mark.
- A change of kind animates with `.spring(duration: 0.5, bounce: 0.25)` as other pose changes do, and gives no haptic.

## Files it owns

Paths are relative to `/Users/zachshort/Developer/zach-short/kessik`.

- `Kessik/Components/AgentMark.swift`
- `Kessik/Components/AgentMarkStyles.swift`
- `Kessik/App/AgentMood.swift`
- `KessikTests/AgentMarkTests.swift`

All four were made by item 91 (`IN FLIGHT`). No other open row names them.

Before you start, check these paths against every `IN FLIGHT` row on this board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`) and on the other board (/Users/zachshort/Developer/home-server/passoff/README.md). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Do these, in order

1. Check your own model against the tier above (Mechanical (Sonnet 5.5)). If it differs, stop and say so. Confirm items 91 and 73 are `DONE` or `COMMITTED`; if not, stop.
2. Read item 91's close-out, the pose model and the label ids that item 73 reads.
3. Add the kind input and the attentive input to `AgentMood.resolve`, with tests for the priority order and the unknown id first.
4. Add the pose mapping for each style.
5. Run the app and watch each mark through a turn that reads mail and one that checks the calendar, with Reduce Motion off and on.

## Ask before building

Nothing.

## Not in scope, whoever asks

- Wiring the mark into other screens (rows 84, 86, 87, 63, 70 and 90 do that).
- New mark styles or new states.

## Hand back

Gate, from the repository root:

```sh
cd /Users/zachshort/Developer/zach-short/kessik
xcodegen generate
xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
xcodebuild build -scheme 'Kessik Home' -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation
scripts/check-public.sh
```

Green means: the test run exits 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing, the Home build exits 0, and `check-public.sh` is clean. One xcodebuild at a time on this Mac: wait with `until ! pgrep -x xcodebuild >/dev/null; do sleep 20; done`.

Also run the app in the simulator and look at what you changed; the gate does not show motion or feel. Take simulator screenshots at the default text size and at AX5 (the largest accessibility size), with Reduce Motion off and on, in dark and light mode, of every screen you changed, and name them in the close-out.

Hand back: append a `## Close-out, <date>` section to this file (done when, which model, which branch, what changed and why, what is now fixed, new files, what is still owed). Commit only your own files, by name, with a message that names the change. Then tell the board runner the row is done; do not edit `/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md` yourself.
