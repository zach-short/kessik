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

## Close-out, 2026-12-11

Builder: Opus 5.5, branch row-143-build, base main 66c8739. JobStart.swift and SessionsSheet.swift unchanged (the "From the assistant" row in SessionsSheet.swift calls the same `restore` action, so it is covered).

1. Sessions page. Every restore (the Archived sessions sheet, the Earlier row, and Undo after archiving) now goes through `SessionRestore.plan`. A plain session gets `--resume <id>` or nothing, as before. A `job-N` session (`^job-[0-9]+$`) in Kessik Home reads the assistant's `jobs` and `archived-jobs` lists and the Mac's repo list (`JobStart.reposCommand`), then runs `JobStart.restoreArguments`. Any part that cannot be read, a Sessions login that is not the active Mac, no job with that session, or a `Rejected` from item 142 refuses it with "Could not restore job-N here: <reason>. Restore it from Jobs, Archived jobs, so it keeps its job rules." The public app has no assistant, so it always refuses a job session. No bare fallback for a job name.
2. Jobs page. `JobRestoreOutcome` maps each `Tmux.parseStart` result: started and needsTrust forget the archive entry (as the Sessions page does); alreadyRunning, exitedAtOnce, noTmux and nil keep it and add a line to the error notice. A job with no saved session, or a Mac that does not answer over the Sessions login, also adds a line.
3. Toast. `JobRestoreOutcome.toast` names only the jobs whose session started and shows nothing when none did. Undo still takes back every job record the assistant restored.
4. Tests. The item 142 refusal test asserts each reason. New: the Sessions page job plan (built arguments, and seven refusal reasons plus the repo list one), the plain plan (names that are not jobs), every parseStart outcome, and the toast.

Gates: `xcodegen generate`; Kessik exit 65 with only `ImageUploadTests.testOtherImagesBecomeJPEG` failing; Kessik Home exit 0 (352 tests, 1 skipped); `scripts/check-public.sh` clean. No claude or tmux session was started.

Open: a job restored from the Sessions page leaves its assistant job record where it was (archived or not); only the Jobs page moves the record.

## Deep review and sign-off, 2026-12-11

Builder: Opus 5.5, branch row-143-build. No relay passes, no fix rounds. Reviewer: Fable 5.2, independent, read only. Verdict: non-blocking. No path restores a job-N session with a bare `--resume`; every Sessions page caller goes through one restore; the active Mac, name and folder must match before a job record is used; Undo runs no tmux command; test-weakening: none, and the changed refusal test asserts exact reasons.

Open findings:
- A (open): the Undo comment in JobsView.swift (lines 117, 247, 301) is untrue; Undo moves only the assistant's record back, not the session. Older than this item.
- B (open): a job-N session already waiting at the trust question counts as started.
- C (open): when no session starts, the record already moved to Jobs and there is no Undo.
- D (open): the public app's refusal names the Jobs page, which the public app does not have.
- E (open): a job session renamed in tmux restores bare (needs a rename and an owner archive and restore).
- F (open): the name test lacks job-012, trailing white space, Job-12 and Unicode digit cases.
- G (open): after a Sessions page restore, the Jobs page says the job has no saved session.

Landed on main by fast-forward, base unmoved, gates as the builder ran them.
