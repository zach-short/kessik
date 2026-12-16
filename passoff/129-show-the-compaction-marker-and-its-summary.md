# 129. Show the compaction marker and its summary

> **Claimed `IN FLIGHT` 2026-12-16.**

*Opened 2026-12-10 from the item 125 scope (`docs/design/primary-thread-and-task-threads-2026-12-10.md`). The owner asked to start the new UI at once.*

**Model: Mechanical (Sonnet 5.5). Lane BU. Waits on 128, home-server 220.**

Design input: `docs/design/primary-thread-and-task-threads-2026-12-10.md` sections 5.4 and 10.2 (row 129). A full prompt is written before the build.

## Note, 2026-12-10 (from the Deep review of home-server item 220)

Verbs: `compactions <conv> [{"after"?, "before"?}]` gives records with id, conv, topic, first, last, final, tainted, chars, created_at and updated_at, newest first, at most 200, and no text. `after` and `before` filter on `last`. `compaction <id>` gives one record with its text.
- Draw the marker below message `last` of a record. A running record (`final` false) moves its `last` and `updated_at`: fetch the records again after each reply.
- Every ended topic gets a final record. The scope (5.4) describes one divider: draw only the newest record's marker, with older ones reachable from its sheet.
- A record with `tainted: true` is not read by a clean topic. For such a record, the words "The agent keeps a summary of the messages above" are not true for the current topic: draw no marker for a tainted record when the open topic is clean.
- `chars` 0 means the model kept nothing: hide the marker.
- The text of `compaction <id>` can hold words that come from mail. Show it in a read-only sheet only. Never copy it into a send, a card or a log.
- The raw window after a summary is 13 to 24 messages, not 24. Do not show a count that assumes 24.
- `compactions` also works for a soft-deleted chat, as `conv` does.

## Close-out, 2026-12-16

**Built (branch row-129-build).** `AssistantModels.swift`: verbs `compactions` and `compaction` added to `AssistantRequest.verbs`; `Assistant.Compaction` (unknown fields ignored, missing `tainted` reads true, a malformed record is dropped, not fatal), `AssistantReply.Compactions`, `AssistantReply.OneCompaction`, and the pure `CompactionMarker` (newest by id, `chars` 0 hides with no fallback to an older record, tainted newest hides when the open topic is clean, hides when message `last` is not on screen, sits below the highest loaded id at or under `last`). `ChatView.swift`: the marker under the row that holds `last`; records read through the same `assistant.call` path as `conv`, again on each change of chat, newest message, turn state; `CompactionSheet` (plain `Text(verbatim:)`, no selection, no copy, no send, no log; older records listed in the sheet; no message count); DEBUG sample records.
**Reconcile.** The verbs were reachable by the existing `assistant.call(... "conv" ...)` path; only the verb allow-list needed the two names. The reply shapes `{"compactions": [...]}` and `{"compaction": {...}}` are my reading of the Deep review note; the home-server source was not found, so they are unverified against the mini (the decoder also accepts a bare record).
**Gates (lane 1).** xcodegen ok; check-public clean; `Kessik Home` suite 615 tests, 1 skipped, 0 failures; `build -scheme Kessik` succeeded (before the last DEBUG-only sample flag; `Kessik Home` build after it succeeded); `git diff --check` clean.
**Screenshots (scratchpad).** 129-marker.png, 129-sheet.png (sample data, launch args `-KessikUITest -KessikFixture drawerPages [-KessikSampleCompactionSheet]`).
**Owed.** The tests: this row owns no test file and cannot add one without `project.yml` (item 108). Ready file: scratchpad 129-CompactionMarkerTests.swift (17 tests). It needs `KessikTests/CompactionMarkerTests.swift` plus a line in the KessikTests excludes and KessikHomeTests includes. Checked only in a standalone swiftc harness (17 of 17 pass; mutants "ignore taint", "not the newest record", "ignore chars" each fail one test); not run under XCTest. Not verified against a real mini or a real running record.

Sign-off, 2026-12-16. Builder: Sonnet 5.5 (Mechanical, board tier), effort medium, branch row-129-build, 3054752 plus tests 199f567. Risk: standard (read-only display; summary text shown only in a read-only sheet). Review: builder evidence plus the coordinator's check; no independent auditor. test-weakening.py: none (coordinator). Not verified: a real mini, a moving running record, the open-topic taint signal (item 225).
