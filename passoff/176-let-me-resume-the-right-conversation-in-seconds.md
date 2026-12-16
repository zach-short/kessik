# 176. Let me resume the right conversation in seconds

> **Claimed `IN FLIGHT` 2026-12-15.**

Opened 2026-12-15 for the Kessik Dream Big run.

**Model: Default (Opus 5.5). Lane DA. Waits on 171.**

Read `HANDOFF.md`, the current board and `docs/design/design-system.md`. Use your assigned worktree. The coordinator owns the board and ledger. Respect existing approvals, tests, privacy, file reservations and holds.

## Why this exists

A week later I remember a decision but neither the chat title nor the project spelling. Several conversations share the same opening words.

## What is fixed

Find the relevant accessible conversation from partial recollection and make the match clear before I open it. Keep deleted chats, unrelated accounts and stale results out of view.

## Outcome and proof

Measure time and wrong opens to resume the right thread. Compare near matches, duplicated titles, no match, a deletion during search and a switch between users.

The stretch goes further. Return to the exact decision through a single search in a large history with no manual scrolling through the archive.

Choose the method. Verify the gap before editing. If the current version already delivers the outcome, show the evidence and avoid a redundant change. Freeze the workload, tests, quality and scoring. Time the baseline and each attempt. Set the stretch target after baseline and before tuning. Consider 10x or 100x less human effort where a ratio is meaningful. Keep expected answers hidden. Show that a plausible failure scores worse and use unseen cases for claims of generality. A shortcut ends tuning against that score.

For optional tuning, apply `~/.claude/reference/outcome-first.md`. Share one counter, deadline, usage cap and verification reserve across workers and retries. Stop at the first verified target, six candidates, two consecutive attempts without a verified gain, a hold or the reserve. Honor tighter caps. Repeat the best result under the original conditions. On a miss, allow one bounded challenge to the floor or ceiling. Require independent confirmation of the assumptions and calculation. Otherwise report "unproven", the gap, stop reason and next test. Never restart a stopped search. A missed stretch alone cannot block acceptance.

## Boundaries

Use disposable examples. No real jobs, personal records, external sends, spending, deployments, default model changes or approval changes. Preserve frozen comparisons. Report any conflict to the coordinator.

## Files it owns

Kessik/Features/Assistant/EarlierChatsView.swift, Kessik/Features/Assistant/ChatDrawer.swift, Kessik/Features/Assistant/ChatView.swift, KessikTests/ChatTabTests.swift

## Hand back

Run `xcodegen generate`, `scripts/check-public.sh` and `xcodebuild test -scheme "Kessik Home" -destination "platform=iOS Simulator,name=iPhone 17" -skipPackagePluginValidation -skipMacroValidation`. Also run the Kessik scheme for shared code. Use the shared Xcode slot. Run `git diff --check`. Report the observed result, limits and what the owner can verify. Keep raw evidence private. Commit only your named work and permitted close-out. Leave landing to the coordinator.

## Close-out, 2026-12-15

**Gap verified before editing.** Earlier chats searched the titles only, as one phrase
(`ChatList.recents`). It never read a message, matched no misspelling and showed only the
title and last line, so chats with the same title looked identical. The page kept its list across a
change of Mac or login, since `.task` ran once with no account key. A late reply from the old
account could fill it. A failed delete restored a copy taken before the delete, so a chat deleted
meanwhile could come back. ChatDrawer and ChatView needed no change for this outcome.

**What changed.** Only `EarlierChatsView.swift` and `ChatTabTests.swift` changed.
`ChatRecall` searches the title and the messages of each listed chat. It ignores case and accents,
accepts the start of a word and allows one slip from five letters or two from eight. Filler words
are dropped. With three or more words, one may be missing, and the row says which. The chat whose
single message holds the most words comes first. A tied message beats the title, because titles
repeat. Each result shows the matched line with the words in bold, who said it and when, and any
near spelling such as "kesik" matched "kessik". `EarlierChatsModel` keeps the list, the messages read
and the deletes for one Mac and login. It drops a reply for another account, clears everything on
a switch and keeps a confirmed delete out after a later list still names it. It ignores messages
read before the chat changed. Messages are read once a word is typed, one chat at a time, newest
chat first. Each chat contributes its newest four `conv` pages (600 messages). A status line says
how many chats have been read and which could not be read.

**Measured (frozen bench in ChatTabTests, simulator Debug).** Fourteen recollections were frozen
before any search code: twelve with a hidden target and two with no match. The owner model types
once and opens rows from the top. Without a listed target, the owner opens the archive newest first.
Modeled time is 5 s to type plus 13.5 s for each row read and opened.

| History | Search | Found | First row | Wrong opens | Leaks | False hits | Modeled | Compute |
|---|---|---|---|---|---|---|---|---|
| 60 own chats | before | 1/12 | 0 | 584 | 0 | 0 | 8171 s | 3882 ms |
| 60 own chats | after | 12/12 | 12 | 0 | 0 | 0 | 232 s | 4 ms a query |
| 492 own chats | before | 1/12 | 0 | 5384 | 0 | 0 | 72971 s | 27848 ms (about 2 s a call) |
| 492 own chats | after | 12/12 | 12 | 0 | 0 | 0 | 232 s | 34 ms a query |

Unseen recollections were frozen in scratch before the code (sha256 fbfbe5db...6644) and first run
after tuning stopped. The set has ten targets and one no-match. The result was 10/10 on the first
row, 0 wrong opens, 0 leaks and 0 false hits on both histories. This includes "four dollars teams",
where the text says "4 dollars" and "four" is reported as not found.
The stretch target, 12/12 first row with 0 wrong opens, 0 leaks and under 250 ms on 492 chats, was
met by candidate 1 of 6, so tuning stopped there.

**Mutation checks.** All three were applied together, and each failed its own test. With a deleted chat
still listed, `testDeletedChatLeavesTheResultsAndStaysOut` failed and the bench counted 2 leaks.
Accepting another login's list failed `testAnotherLoginNeverShows`. Keeping stale messages
failed `testStaleResultsDropWhenTheHistoryChanges`.

**Owed and not verified.** No real mini or device was used. The network cost of reading every chat's pages is
unmeasured: N chats take up to 4 `conv` calls each. Results are recomputed on every view update.
200 chats of 150 messages took 314 ms per search in the simulator, so typing could lag on very large
histories. The next test is to time it on the phone, then memoize by query and model revision.
Opening a result lands at the end of the chat, not at the matched message. Jumping there needs
ChatTabState in ChatDrawer.swift, which was left untouched because of the parallel edit. "4" and
"four" do not match. `scripts/check-public.sh` ran only its generic half because
Config/personal-words.txt is absent in this worktree.

### Sign-off, 2026-12-15 (autopilot run docs/incomplete/autopilot-2026-12-15)
- Builder: Opus 5.5, medium (row-176-build). Auditor: none, by the owner's order of 2026-12-15 20:26 EST (Default rows land on their gates). Relay passes: 0. Fix rounds: 0.
- Verdict: gates green (Kessik Home 547 tests, 1 skipped, 0 failures; Kessik build succeeded). Frozen 12 recollections on 492 chats: found 1/12 -> 12/12, all on the first row; wrong opens 5384 -> 0; modelled time 72971 -> 232 s; 34 ms per query. Unseen 11: 10/10 targets first, 0 wrong, 0 leaks, 0 false hits. Three mutants each fail.
- Coordinator decision: opening a result at the matched message is a follow-up (needs Kessik/Features/Assistant/ChatDrawer.swift, which has another session's uncommitted edit).
- Open: message-page reads per chat not measured; typing may lag in a very large history (314 ms for 200 chats of 150 messages in the simulator); "4" and "four" do not match.
- Not verified: no phone or mini test; no independent review.
