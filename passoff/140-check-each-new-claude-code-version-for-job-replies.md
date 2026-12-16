# 140. Check each new Claude Code version for job replies, and close the item 113 gate gaps

> **Claimed `IN FLIGHT` 2026-12-16.**

*Opened 2026-12-11 by the Kessik coordinator session, from the Deep review 3 findings of item 113.*

**Model: Default (Opus 5.5); Deep review. Lane CF. Waits on nothing.**

## Why this exists

Item 113 sends a reply to a job only on a Claude Code version whose key table was checked (P11). Claude Code updates about once a day, and each new version turns replies off until a person runs P11 and adds it to the list in `Kessik/Features/Assistant/JobReply.swift` and `scripts/job-reply/job-reply.pl`.

## What is fixed

1. A script, `scripts/job-reply/p11.sh`, runs the P11 pass on the installed version in a scratch clone of `~/Developer/sandbox/kessik-test` with the haiku model, saves the screens as fixtures, and prints whether the key table matches the last listed version. It never adds a version by itself: a match prints the one-line change for a person or a reviewed row to make.
2. The gate gaps from item 113 Deep review 3: a case for a version with extra text (N2), a case for a screen change above the box after the clear (N3), script cases for leading white space and a non-ASCII digit (N4), and the Swift leading-character check on the first code point (N1). Each with a mutant that the gate catches.

## Files it owns

Kessik/Features/Assistant/JobReply.swift, KessikTests/JobReplyTests.swift, scripts/job-reply/, scripts/check-job-reply.sh

## Hand back

The four Kessik gates as in item 135, plus `scripts/check-job-reply.sh`. Append a close-out section and commit your files by name.
