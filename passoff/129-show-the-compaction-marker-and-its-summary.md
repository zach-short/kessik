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
