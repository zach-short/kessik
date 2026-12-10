# 98. Clean up chat cards after the owner moves on, and never fail silently

*Opened 2026-12-10, from sections 4 and 5 of `docs/design/reference-observation-2026-12-10.md`. It carries the reference behaviors for the chat cards, because item 78 owns `ChatCardView.swift` and is in flight.*

**Model: Mechanical (Sonnet 5.5). Lane AR. Waits on 78.**

## Who you are and what to read first

You are the builder of item 98 on the Kessik board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`). You have not seen the conversation that produced this item, so this file carries what you need. The design document is the source; this file restates what you need from it, so the document is a second reference, not a first one.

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

In the reference app the history cleans itself: once the person moves on, a card drops its "Not now" button and keeps only its main action. A success is quiet: the button becomes a check, with no toast. And the one bad moment the owner saw was an Add that failed with no error, so they tapped again. Kessik's chat cards (item 78) get the same clean-up and the same rule that nothing fails silently.

## What is fixed

Read these before changing anything. Do not relitigate them.

- A card is "passed" when a newer message exists in the same topic. A passed card hides its secondary action (for example "Not now" or "Hide") with `Theme.Motion.fade` and keeps its primary action, which grows to the card's full width with `Theme.Motion.standard`. A card whose action is done shows its done state, not its buttons.
- Quiet success: when a card action succeeds, its button turns into a check (`checkmark`, `.symbolEffect(.bounce, value:)`) with `.sensoryFeedback(.success, trigger:)` behind the haptics setting, and the card's state line changes. No toast.
- No silent failure: while an action runs, its button shows a small `ProgressView` inside the capsule and keeps its width. On failure the button comes back, a line under it in `Theme.danger` says what failed in plain words ("Could not save the draft."), a "Try again" button sits beside it, and `.sensoryFeedback(.error, trigger:)` fires. A retry sends the same request once; a double tap sends once.
- A signed approval stays a signed tap. Nothing here approves anything, and a passed card never loses an approval button that the owner still needs: an approval card is never "passed" while its job waits for the owner.
- Kessik Home keeps no terminal button on a card; a job's terminal is a quiet link in its detail (item 95).

## Files it owns

Paths are relative to `/Users/zachshort/Developer/zach-short/kessik`.

- `Kessik/Features/Assistant/ChatCardView.swift`
- `KessikTests/ChatCardTests.swift`

Both files were made by item 78 (`IN FLIGHT`). No other open row names them.

Before you start, check these paths against every `IN FLIGHT` row on this board (`/Users/zachshort/Developer/zach-short/kessik/PASSOFF.md`) and on the other board (/Users/zachshort/Developer/home-server/passoff/README.md). Two items that name the same file never run at the same time, whatever their lanes say. If the change needs a file that is not on this list, stop and say so in the hand-back.

## Do these, in order

1. Check your own model against the tier above (Mechanical (Sonnet 5.5)). If it differs, stop and say so. Confirm item 78 is `DONE` or `COMMITTED`; if not, stop.
2. Read item 78's close-out and `ChatCardView.swift`. List each card kind and its primary and secondary actions in the close-out.
3. Add the passed state and test it: a card with a newer message hides its secondary action; an approval card that waits is never passed.
4. Add the running, success and failure states and test them: one tap sends once; a failure shows the line and Try again; a retry sends once.
5. Run the app and check each card kind in both states.

## Ask before building

Nothing.

## Not in scope, whoever asks

- New card kinds, or the server side of any card.
- The quick-reply chips (item 73).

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

## Close-out, 2026-12-10

Built on 2026-12-10 by Sonnet 5.5 (the assigned Mechanical tier), on branch `row-98-build`, from main at b22eef6. Not merged, not pushed.

### What each card kind offers today (item 78)

All four kinds (jobs, drafts, facts, health) are read-only. Each has one navigation row, See all, and an error state with Try again that reloads the read. None has a primary or a secondary action that changes data, and item 78 fixed that on purpose (no approve, send or delete on a card). The brief assumes cards with "Not now" and an action button, so this row builds the machinery and leaves the four existing cards unchanged. No new card kind was added.

### What changed

- `ChatCardView.swift`: `ChatCardAction` (title, plain failure sentence, one async request), `ChatCardActions` (primary, optional secondary `CalmAction`, `newerMessageExists`, `waitsForOwner`, `doneLine`), `ChatCardRules` (a card is passed when a newer message exists in its topic and no approval waits for the owner), `ChatCardActionModel` (idle, running, done, failed; a tap while running or done sends nothing; `retry()` sends the same request once; counters for the haptics), and `ChatCardActionBar`.
- The bar: the primary capsule keeps one width in every state (hidden label plus a small `ProgressView` while it runs, a `checkmark` with `.symbolEffect(.bounce, value:)` when done). A done state line replaces the secondary button. A failure shows a `Theme.danger` line ("Could not save the draft.") with a Try again button and the `.error` haptic; success plays `.success`. Both haptics sit behind the haptics setting. A passed card fades its secondary with `Theme.Motion.fade` and the primary grows with `Theme.Motion.standard`; Reduce Motion drops both animations. At accessibility sizes the buttons and the failure row stack.
- `ChatCardView` takes an optional `actions` and shows the bar under See all when the card is ready. With nil (every card today) nothing changes.
- `ChatCardTests.swift`: five new tests: passed rules (an approval that waits is never passed), one tap and a double tap send once, a failure shows the plain line and a double retry sends once, a retry that succeeds ends done, and a render of the bar in six states at the default size and at AX5.

### Gates

Kessik scheme: exit 65, one failure, `ImageUploadTests.testOtherImagesBecomeJPEG` only. Kessik Home scheme: exit 0. `scripts/check-public.sh`: clean (generic half only).

### Owed

- Wiring. `ChatView.swift` is not owned by this row and no card has an action, so nothing passes `actions` yet. The row that adds the first actionable card (or item 95) sets `newerMessageExists` with `ChatCardRules.newerMessageExists(cardMessageID:topicMessageIDs:)` and `waitsForOwner` from the job status.
- Simulator pass. Because the bar is not reachable in the app, it was checked with rendered pictures only (dark mode, default size and AX5; idle, passed, waiting, running, done, failed), from the render test with `TEST_RUNNER_CHAT_CARD_RENDER_DIR` set, files `chat-card-action-<state>-<default|ax5>.png`. Light mode, Reduce Motion on and live motion and haptics are not seen.
