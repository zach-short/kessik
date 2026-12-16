# Kessik Mac build plan

## The first useful run

I start a group of changes on the Mac and close the window. On my phone I can see what finished, what evidence supports it and what needs my decision. I answer one question. When I return to the Mac, I can try one version, ask about a result and request changes without repeating the original brief.

This is planned work. Keep the [shared task test](README.md#next-integration) first. The mini owns the task record and enforces project policy. The Mac and phone show the same work. Closing a model session must never lose a decision.

## Delivery order

Extend the Mac workflow rows in [PASSOFF.md](../PASSOFF.md). Keep their existing dependencies, reservations and approval requirements. The work below adds no authority to start jobs, change providers, spend money or deploy.

| Existing row | What the user gains | Evidence required |
|---|---|---|
| 165, reuse a workflow | Open the same workflow in a second project and see its actual scope, checkout, permissions and review rules before launch. | A saved workflow cannot carry a private record, authorization or task into another project. |
| 170, manage remaining capacity | See what can run now, what must wait and which budget limits apply. Pause all new dispatch from either device. | Missing readings stay unknown. Enforce fixed caps when required. A pause or exhausted cap survives restart and does not erase pending work. |
| 175, compare routes | Choose direct execution or a manager and specialists. Inspect the model, effort, allowed context and fallback for each role. | Changing engines preserves the task, original limits and required reviews. An unavailable route cannot silently send data elsewhere. |
| 180, recover the queue | Resume after a disconnect without guessing whether an action already happened. | Deliver a return twice, lose an acknowledgement and restart during a hold. Show one result, no duplicate effect and no automatic release of the hold. |

## Move routine coordination into Kessik

First replay a recorded sequence with disposable data and no live dispatch. Then compare proposed decisions with the active coordinator in read-only mode. Give the service control of each operation only after its decisions agree with the approved rules and the owner authorizes the change. Keep one active writer. A failed trial must leave the current coordinator able to resume.

### Schedule and recover work

Kessik tracks dependencies, claims, file conflicts, resource slots, deadlines and remaining allowances. A held row blocks its dependents while independent work continues. The service records each decision and return once, even between Git commits. Routine updates can share a commit. Publish reservations before another worker relies on them.

Prove recovery by stopping between a worker return and the next published checkpoint. Reconcile the last confirmed effect before any retry. A stale client, duplicate event or delayed worker must never start a second job, release another worker's claim or clear a hold.

### Run checks and preserve evidence

Let the Mac show live status from the runner without asking a model to poll. Attach the result to the exact candidate, inputs, command and environment. Preserve full evidence locally. Show the relevant failure and a link to the log. A missing result stays unverified.

Reuse a result only when its inputs still match and the project permits reuse. Keep mandatory landing checks and independent review. Test a changed dependency, a stale success, an unrelated build failure and a test that passes without reaching the behavior it claims to cover. None may qualify a broken candidate.

### Keep judgment with the right worker

Give the next worker the decision needed, original acceptance criteria, changed facts, open risks, evidence and remaining limits. Preserve access to authorized history. Compare retaining a worker with a fresh handoff on the same repair. Count repeated discovery and missed constraints. Do not reset the search budget or change effort simply because a conversation grew.

Keep required reviewers independent. Ask them to examine related failure cases together. A repair reopens the affected checks and any new risk. Keep the same candidate through owner review. A question about a result never authorizes another edit.

## Prove the change saves work

Extend the [independent recorder](../Tools/Performance/README.md) to associate each outcome with its coordinator, workers, checks, reviews, repairs and final disposition. Preserve unknown or incomplete attribution. Keep private content out of reports. Agents under evaluation cannot edit the observations or award themselves a pass.

Compare matched work with fixed starting revisions, tasks, checks, models and effort. Include a routine change and a difficult repair. Use unseen cases and keep expected answers separate. Start with one workflow change at a time. A replay can establish correct scheduling. Only measured model runs can establish token savings.

1. Compare quality first. Include first-pass acceptance, missed blockers, owner corrections and regressions at 7 and 30 days. Keep later outcomes pending until observed. Reject a saving that weakens verification.
2. Compare total tokens per accepted outcome, including held work, handoffs and repairs. Show input, output, cache reads and writes separately. Report provider allowance from its own reading only.
3. Compare elapsed time from the first request through acceptance. Count concurrent work once. Show queue delay and time waiting for the owner separately.

Keep both the original and trial results. An unmatched workload or incomplete record leaves the comparison undecided. Preserve the shared tuning limits and the best verified candidate.
