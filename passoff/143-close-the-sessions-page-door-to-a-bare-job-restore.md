# 143. Close the Sessions page door to a bare job restore, and report restores truly

*Opened 2026-12-11 by the Kessik coordinator session, from the item 142 Deep review.*

**Model: Default (Opus 5.5); Deep review. Lane CH. Waits on nothing.**

## The problem

Item 142 made a job restore from the Jobs page keep its job rules. The Sessions page has a second door: `Kessik/Features/Sessions/SessionsView.swift:411-415` restores any archived session with a bare `--resume`, job sessions included (callers at lines 233, 256, 573, 598, the "From the assistant" group, and line 400, Undo after archiving a live `job-N`). A job restored there gets the owner's settings, no sandbox and the owner's allow list. Also, in `Kessik/Features/Assistant/JobsView.swift` near line 279, `Tmux.parseStart(out) != nil` counts exitedAtOnce, noTmux and alreadyRunning as a restore and forgets the archive entry, and the "Job restored" toast (lines 251 and 289 to 291) shows even when the session was refused.

## What is fixed

1. A `job-N` session restored from the Sessions page goes through `JobStart.restoreArguments` (item 142), or is refused with a plain line that points to the Jobs page. It never runs bare.
2. JobsView counts a restore only on a real start; the other results keep the archive entry and say what happened, as SessionsView.swift:416-424 does.
3. The toast shows only for a restore that started.
4. The refusal tests assert the reason, not only that something throws.

## Files it owns

Kessik/Features/Sessions/SessionsView.swift, Kessik/Features/Assistant/JobsView.swift, KessikTests/AssistantTests.swift

## Hand back

The four Kessik gates as in item 135. Append a close-out section and commit your files by name.
