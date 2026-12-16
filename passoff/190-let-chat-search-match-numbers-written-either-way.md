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
