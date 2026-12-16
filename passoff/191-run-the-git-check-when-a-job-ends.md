# 191. Run the git check when a job ends, and hold the review on a finding

> **Claimed `IN FLIGHT` 2026-12-16.**

*Opened 2026-12-16 by the autopilot coordinator, from the follow-ups of item 141 and its Deep review.*

**Model: Default (Opus 5.5). Lane DP. Waits on 128 (it holds ChatView.swift and Shell.swift).**

## Why this exists

Item 141 (cf237f0) added deny rules and a read-only detector, `JobGitGuard`, that lists git metadata a job planted. Nothing calls the detector yet, so after a job the owner gets no warning before running git in that folder. Item 141's case-form probe showed the permission check refuses `.GIT`; whether the sandbox alone refuses it is not established, so the check after the job is the cover for that gap.

## What is fixed

- When a job's work can first be verified (`TaskRules.canVerify(job)`, Kessik/App/Shell.swift near line 1124), Kessik calls `JobGitGuard.check(path: job.path, since: start, link:)` once per job end and posts `JobGitGuard.summary(...)` to the job's chat whenever it returns text, including when the check did not run or did not finish.
- Kessik records a start time for each job it starts (ChatView.swift near line 1693). Take it from a Mac-side time for the job minus two minutes, never the phone clock. Without a start time, pass nil and accept the slower full read.
- A finding holds the job's review step until the owner has looked (owner's decision pending; coordinator's recommendation: hold). If the owner chooses "warn only", the same code shows the warning without the hold.

## Files it owns

Kessik/App/Shell.swift, Kessik/Features/Assistant/ChatView.swift, Kessik/Features/Assistant/AssistantModels.swift, KessikTests/AssistantTests.swift

## Done when

The Kessik gates are green. Tests: a finished job with planted metadata posts the warning once and holds review; a clean job posts nothing; a check that did not run posts its own warning; a job with no start time still runs the full read. A mutant that skips the call or posts nothing on "did not run" fails a test.
