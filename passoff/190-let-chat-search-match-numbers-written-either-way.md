# 190. Let chat search match numbers written either way

*Opened 2026-12-16 by the autopilot coordinator, from a row 176 finding (2026-12-15) that a read-only check confirmed on main at 721da94.*

**Model: Mechanical (Sonnet 5.5). Lane DO. Waits on nothing.**

> **Claimed `IN FLIGHT` 2026-12-16.**

## Why this exists

The owner finds an earlier chat by what they remember of it. ChatRecall in Kessik/Features/Assistant/EarlierChatsView.swift (about lines 382 and 405-412) folds case and diacritics and allows near spellings, but "4" does not match "four", "2nd" does not match "second", and "twelve" does not match "12". A remembered number is often the most distinctive word.

## What is fixed

A query number matches the same number written as a word or as digits, both ways, for cardinals 0 to 100 and the ordinals first to thirty-first (with "1st" forms). Ranking stays as row 176 left it for queries without numbers. No new false hits for queries without numbers.

## Files it owns

Kessik/Features/Assistant/EarlierChatsView.swift, KessikTests/ChatTabTests.swift (where the ChatRecall tests live).

## Done when

The Kessik gates are green. Row 176's frozen 12 recollections still score 12/12 first row with 0 wrong opens. A new frozen set of at least 15 number queries (digits to words, words to digits, ordinals) scored on main and after; an unseen set written after the method is frozen; a mutant (number matching off, or one direction only) fails tests. Not in scope: opening a result at the matched message (needs ChatView.swift).

## Close-out, 2026-12-16

Builder: Sonnet 5.5 (row-190-build), simulator lane 1.

**Found already present:** nothing. ChatRecall (EarlierChatsView.swift) matched typed words only as the same
spelling, a word start or a near spelling; "4" never met "four".

**What changed (EarlierChatsView.swift, ChatRecall):**
- A number table: cardinals 0 to 100 and ordinals first to thirty-first, as words, digits and "1st" forms,
  each reduced to a key ("c4" cardinal, "o4" ordinal). "4" meets "four", "4th" meets "fourth", "4" never
  meets "fourth". "twenty one" and "one hundred" are read as one word.
- A typed number matches only a whole number token, written either way. It no longer matches by word
  start or near spelling, so "4" is not the 4 in "v4.2", "24", "42nd" or "fourteen".
- The word splitter keeps a point, comma or colon between two digits inside the word ("4.2", "15:30"), so a
  version, a decimal or a time is one token and its digits are not numbers of their own.
- A typed word of five or more letters that is one slip from exactly one number word is read as that
  number ("fouth" is fourth), and ranks as a near match. "for" is three letters: never "four".
- Queries without a number word or digit token take the old path unchanged (row 176: 12/12 and 10/10 unseen,
  0 wrong opens, 0 leaks, 0 false hits, 5 ms a query at 48 fillers and 39 ms at 480, as before).

**Measured (ChatRecallNumberBench in ChatTabTests: 13 target chats and 14 chats holding the same numbers inside
other tokens). Frozen set of 20 queries (history and queries sha256 52d0b202...3ff91):**
| | found | first row | wrong opens |
| main | 16/20 | 10/20 | 8 |
| after | 20/20 | 20/20 | 0 |
Unseen set of 15 (written after the method was frozen, before its first run): 14 targets, 14 first row. The
15th is a negative ("fourth deploy atlas", no chat holds "fourth") that still lists 5 chats, because with
three words one may be missing (row 176's rule, unchanged). Not run on main (unseen scored after only).
One tuning step, after the first frozen run: "15 minutes tern" put a chat with "15:30" first, so a colon
between digits joins a token like a point. That was the only attempt; 19/20 became 20/20.
**Mutants** (ChatRecallNumberTests, 5 tests each): number matching off 8 failures; digits-to-words only 3;
substring digit match 9. The file was restored to the committed version after each.

**Known limits:** a near-number reading can fire on a real word one slip from a number word ("threw" for
three, "tenet" for tenth); it ranks as a near match only. A date such as 2026-12-05 still holds tokens 12 and
05 (05 is not a number), so "12" matches it. Opening a result at the matched message is not in scope.

Sign-off, 2026-12-16. Builder: Sonnet 5.5 (Mechanical, board tier), effort medium, branch row-190-build, commit b3aa62c, one resume after a session restart, no fix rounds. Risk: standard. Review: builder evidence plus the coordinator's check; no independent auditor. test-weakening.py: none. Number queries: first row 10/20 -> 20/20, wrong opens 8 -> 0; row 176 frozen 12/12 kept; unseen 14/14. Open: near-number readings of real words rank as near matches; dates still split.
