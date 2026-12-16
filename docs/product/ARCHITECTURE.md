# Architecture assessment and reuse decisions

2026-12-16. Source review and focused offline tests. This report recommends a direction. It does not authorize an import, installation, migration, account change, release or live experiment.

## Decision

Replace the Mac path that prepares prompts for Terminal. Replace the Reach interpreter that recognizes a small set of requests. Keep the phone, the useful native Mac controls and the host's evidence and permission checks. Start one piece of design from scratch. Define the rules that tie a person's goal, the worker's activity, their corrections and the verified result to the same task across devices. First try expressing those rules in an existing execution system.

The failure is visible at the boundaries. The Mac can prepare a workflow while the phone tracks a different kind of job. A task discussion can answer a question without steering a worker. Reach can verify a draft in a test page yet cannot open a browser that is closed. Adding another model above those paths would leave the person responsible for the same handoffs.

### What a new installation needs

| Capability | Needed by the first Mac user | Optional or later |
|---|---|---|
| Conversation and work | One enabled worker, one project, a place to keep the task, a way to intervene and a check of the result | Multiple subscriptions, a separate planning model and a visual workflow editor |
| Hosting | One authorized computer with local access to the project | An always available mini, remote relay or an iPhone |
| Computer use | No desktop access for an ordinary code task | Reach with separate permission when the task calls for computer control |
| Developer operations | Safe isolation for concurrent writes and a way to serialize scarce resources | wk acceleration, a team dashboard, automatic landing and agent status extensions |
| Configuration | Product defaults and explicit project rights | personal-config, custom shell hooks, privately installed skills and an existing personal library |
| Learning | Preserve observed evidence and the owner's corrections | Model contests, automatic switching and proactive work after validation |

Do not make a second cloud subscription a condition for safe routine work. A task requiring an independent reviewer still waits for an eligible reviewer. Provider loss also affects unattended workflows and any decisions stored only in provider history. Before retiring a provider, identify those records, retain only authorized decisions in the correct store and test a fresh session with that provider unavailable. Keep raw private history out of the product repository.

## What the evidence covers

The Kessik baseline is `70973a0` on main. Branch names below are snapshots, including local-only work. Read the named revision before reusing a finding. Newer checkouts can differ. This is a review of source, test results and selected local replays. No live account, phone, provider, installation or current server state was tested here.

| Direct check | Observation | Implication |
|---|---|---|
| Six local suites under [Tools/team](../../Tools/team/) | 64 test methods passed. | Protected behavior remains useful. These are selected checks. |
| Separate [progress challenge](../../Tools/team/test_progress_claims.py) on the same checkout | 14/14 supported answers, 7/14 useful, zero unsupported claims. The trusting control had eight false claims. | Blanket caution can pass factual checks while losing the question. Require both support and usefulness. |
| Fresh archive of `wk/91502` at `34d06e4`, offline evaluator | 74 tests passed. Freeze checks reported intact. | This qualifies the replay behavior tested. It says nothing about real computer control. |

Reproduce from the named Kessik revisions. The challenge reports cases outside the unit assertions. Preserve that separation.

~~~sh
(cd Tools/team && python3 -B -m unittest test_project_scope test_progress_claims test_resume_context test_specialist_recovery test_plan_transfer test_evidence)
(cd Tools/team && python3 -B test_progress_claims.py team.py)
~~~

In an isolated copy of `34d06e4`, run `python3 -I -B -m unittest discover -s Tools/ReachChallenge -p 'test_*.py'`. Keep private grading material out of the candidate. A future independent trial needs fresh cases.

## Mac and T3 Code

[Mac on main](../../Mac/README.md) has a sample workspace, local window search and a narrow click demonstration. The active development line is different. At `codex/kessik-01-mac` revision `6e66334`, inspect `Mac/WorkflowDesk.swift`, `Workflow.swift`, `WorkIndex.swift`, `Handoff.swift`, `MiniService.swift`, `ProcessReceipt.swift` and `TRIAL.md`. The older paired client at `09f62d7` belongs to this development history. Do not start a second implementation from it.

The newer client stores workflows, resolves ambiguous checkout names, keeps pending edits and separates a process result from an observed file check. It can ask a local question. Its main workflow still asks the person to review a handoff and type a second command in Terminal. Browsing can cancel an unfinished draft. Its local failed-check records do not become shared phone results. A separate thread trial recorded one live Claude query-plan result. Neither a single query nor a synthetic provider fixture proves routing quality. An untracked chat experiment in the inspected worktree is outside the commit. Preserve it and inspect its current state before assigning overlapping work.

**Recommendation.** Start the next Mac comparison with a narrow T3-derived desktop and server candidate. Keep the Swift client as a control and migration source. Reuse its checkout identity, pending-edit protection, paired selection behavior and receipt tests. Retire the manual handoff as the primary experience once the replacement passes. Keep terminal access optional.

### Why this candidate merits the first trial

I inspected [T3 Code source at 6e0367dc](https://github.com/pingdotgg/t3code/tree/6e0367dc041c7798019c52f6d462738c913209e6). It already contains several of the expensive parts that Kessik needs.

| Inspected source at that revision | Reuse candidate | What remains to prove |
|---|---|---|
| [Orchestration](https://github.com/pingdotgg/t3code/tree/6e0367dc041c7798019c52f6d462738c913209e6/apps/server/src/orchestration-v2), especially Orchestrator, CommandReceiptStore, EffectOutbox and ProviderTurnControlService | Thread-bound command receipts, recovery, interruption and steering. | A lost reply or restart cannot repeat an external effect. Acknowledgement cannot imply completion. |
| [Drivers](https://github.com/pingdotgg/t3code/tree/6e0367dc041c7798019c52f6d462738c913209e6/apps/server/src/provider/Drivers) and ProviderAdapterRegistry | Claude, Codex and Antigravity drivers, usage readers and per-instance capabilities. | Actual access, version, permitted data, effort, limits and recovery vary. A driver proves no particular subscription works. |
| [DelegatedTaskQuestionReactor](https://github.com/pingdotgg/t3code/blob/6e0367dc041c7798019c52f6d462738c913209e6/apps/server/src/orchestration-v2/DelegatedTaskQuestionReactor.ts) | Wake the parent when a child has a question. | Separate advice from authorization. Never let a parent model answer a reserved owner decision. |
| [Workspace components](https://github.com/pingdotgg/t3code/tree/6e0367dc041c7798019c52f6d462738c913209e6/apps/web/src/components) and [workflows](https://github.com/pingdotgg/t3code/tree/6e0367dc041c7798019c52f6d462738c913209e6/apps/server/src/workflows) | Composer, projects, preview, diff, terminal, workflow store and runtime. | A simple request must work without a workflow editor. Confirm native interaction quality and acceptable startup and idle cost. |

A full fork also brings a web client, desktop host, mobile clients, server, update paths, remote connections and a large release surface. Adopting two task engines or two phone apps would consume the savings. Limit the initial comparison to what the developer actually touches. Prefer a maintained upstream boundary over scattered edits to a large coordinator. Track upstream revision and local differences. Use Kessik identity and preserve required notices. See the [license](https://github.com/pingdotgg/t3code/blob/6e0367dc041c7798019c52f6d462738c913209e6/LICENSE) and [fork guidance](https://github.com/pingdotgg/t3code#trademarks-and-forks).

Reject a wholesale fork if ordinary work needs a second task ledger, if policy can be bypassed or if maintaining equivalent behavior requires extensive unrelated changes. In that case test native presentation against the retained execution boundary. A green comparison requires actual use, including restart and correction. No fork decision is final on source inspection alone.

## Reach and Freefall

Reach lives on `codex/kessik-03-reach` at `38e80cb` under `Mac/Reach/`. Inspect `Main.swift`, `UI/Bar.swift`, `UI/Voice.swift`, `UI/ChromeSwitch.swift`, `Engine.swift`, `Operator/` and `FreefallUpdate.md`. The checkout also had local signing and build documentation work. Separate it from committed behavior.

The bar, editable local dictation, source preview, target recheck, manual takeover, draft read-back and pending-work cancellation are valuable. The confirmed Chrome switch requires an already running app. The engine enumerates four products and uses a bounded vocabulary. A disposable guide with controlled fields is the strongest demonstrated draft path. Timing a prepared guide excludes part of the user's wait. The prior update borrowed ideas from Freefall. It did not establish a general desktop operator.

Inspect [Freefall](https://github.com/walidboulanouar/freefall) at local revision `9f629e494186bab87a19731037c3d03981a15d91`. Its [Python runtime](https://github.com/walidboulanouar/freefall/tree/9f629e494186bab87a19731037c3d03981a15d91/src/freefall) separates capture, a streaming planner in `brain/loop.py`, command execution in `act/executor.py`, focus and interruption handling, and checks in `safety/gate.py`, `egress.py` and `killswitch.py`. The Swift client and the service protocol are useful references. The project includes multiple provider paths and demos. Check the [source license](https://github.com/walidboulanouar/freefall/blob/9f629e494186bab87a19731037c3d03981a15d91/LICENSE) before carrying code.

**Recommendation.** Keep the native Reach entry point. Compare the reusable observation, planning and action loop against today's interpreter. Replace the interpreter as the general path. Retain narrow verified actions as optional skills. Keep demonstrations in diagnostics. Never run two input controllers simultaneously. Reuse of a planner does not grant access to screens, audio, cloud endpoints, credentials or the current desktop. Verify cancellation below inference and check outcomes independently. If the runtime cannot stay within those limits, reuse smaller components. Include packaging, model availability and permissions in the verdict.

The decisive tests are a closed browser, a destination the operator has never seen, a change of mind mid-action and loss of permission. Report wrong target, false success, needless stop and verified completion before time. Compare equivalent clocks. There is no measured Skydive parity.

## Native iPhone and the host

| Subsystem | Evidence and judgment |
|---|---|
| Phone UI | Keep [TaskLine](../../Kessik/Features/Assistant/TaskLine.swift), [TaskDiscussion](../../Kessik/Features/Assistant/TaskDiscussion.swift), [TideHome](../../Kessik/Features/Assistant/TideHome.swift), native editing, protected drafts, read-only retry and stable identity checks. Rework the default navigation, question visibility and cross-device review. Keep terminal and sessions as advanced tools. |
| Launch and reply | [JobStart](../../Kessik/Features/Assistant/JobStart.swift) constructs Claude arguments. [BridgeLink](../../Kessik/Features/Assistant/BridgeLink.swift) carries signed operations. [QuestionCardView](../../Kessik/Features/Assistant/QuestionCardView.swift) distinguishes bridge and pane routes. [Settings](../../Kessik/Features/Settings/SettingsView.swift) defaults bridge start off. Preserve existing approvals. Replace provider-specific launch logic in views as each equivalent host operation proves itself. |
| Host execution | At home-server `ca15dbe`, inspect `bridge/start.py`, `admission.py`, `worktree.py`, `decide.py`, `signature.py`, `result.py` and `close.py`. Keep isolated jobs, policy floors, signed requests, expiry, controlled replies and independent result checks. Separate common resource checks from provider-specific admission. |
| Portability | A fixed model list, Claude usage dependency and version-sensitive pane replies in `bridge/reply.py` bind the path to one provider. A missing reading can refuse starts. Adapt these as a legacy connector. An unavailable Claude account should affect only routes that require it. Preserve refusals and existing repository exclusions. |
| Conversation | `agent/assistant/project_memory.py` binds explicit memories to a checkout and uses them to order project choices. `task_dialogue.py` retains 20 exchanges. `task_status.py` limits what the last event proves. `turn_delivery.py` separates reading from retry. Keep those protections. Expand project identity beyond one folder. A discussion must never turn into worker input implicitly. |
| Local intelligence | [Tools/team](../../Tools/team/README.md) is advisory. Its progress challenge turned a question about three seven-minute attempts into an unverifiable job status. Preserve evidence checks for factual work claims. Replace broad language filters as the general conversation gate. Test a useful answer and a false claim on nearly identical words. Keep a single direct route available. |
| Remote control | Retain the existing [Remote helper](../../Remote/) for explicit manual input where useful. A person taking control must suspend Reach. Do not add a second autonomous driver. Keep private Home services out of the shareable edition. |

A board entry does not establish deployment. In this snapshot phone items 195 and 196 were committed, 197 was in flight and 198 was open. Host items 107 through 109 are present in source. The matcher remains a shadow check. Host item 232 had separate work. Refresh both boards and live revision evidence before acting. Do not activate an unverified route to simplify a demonstration.

## Development tools and personal configuration

| Tool and inspected revision | Keep | Change or retire |
|---|---|---|
| wk `9542b24` | Keep warm worktrees for trusted local development, machine resource slots and conservative cleanup. See `internal/clone/clone_darwin.go`, `internal/slot/queue.go` and `internal/wk/gc.go`. | Optional host integration. The Mac-specific clone optimization cannot be a user prerequisite. The local Kessik configuration does not enable leases or queued landing. Do not depend on them. Slot machinery can fail open, so it cannot enforce spending or permission policy. |
| personal-config `3c9671f` | Keep setup, preview, backup, undo and adaptation handling. See `src/lib/write-plan.ts`, `src/render/repo.ts`, `src/commands/upgrade.ts` and `fold.ts`. | Development setup only. Do not ship personal answers, run a questionnaire at every task or regenerate product decisions from templates. The local, untracked `docs/AGENT-PRACTICES.md` still describes itself as unadapted. A fresh checkout lacks that file. Do not treat it as the product plan. |
| claude-home `43629f4` | Keep outcome-first briefs, scoped reviews, frozen checks, agent profiles, usage tools and the shared sweep rules. | Move portable behavior into product requirements. Keep provider skills as optional integrations. The builder, auditor and scout omit normal project context. A coordinator must include the goal and limits inline. Model tier names in existing tasks remain binding until revised by the owner. |
| Private library and host preferences | Keep private policy, approved preferences, account access, machine inventory and personal context in controlled stores. | Reference a scoped, authorized export. Do not expose private records in public configuration, prompts or product defaults. Remove dependence on personal paths, fixed repository names and installed tools from a new-user experience. |
| [Performance observer](../../Tools/Performance/README.md) | Preserve independent observation of local Claude and Codex events and separate trial results. | Add evidence of actual acceptance, failed attempts, worker links, provider version and later defects before adaptive routing. A raw token sum mixes cached and fresh work. Preserve those parts and show quota, money and time separately. Never let the evaluated worker edit its score. |

A warm worktree shares Git metadata. The host chose an independent job clone to protect that boundary. Keep this distinction even if a foundation offers automatic worktrees. One system owns a given checkout. Do not run two cleanup services over the same files.

### Outstanding work worth preserving

| Evidence | Use and limit |
|---|---|
| `wk/91504` at `f2eedc0` and `wk/91505` at `caa1e23` | Home briefing and independent review. The Home recheck produced no scored result. The Mac navigation check at `6dd2074` covered two local clients with substitute peers. Reuse the cases. Treat older findings as revision-specific. |
| `wk/91506` at `5eecfc4` | Broad comment cleanup is separate from the product transition. Avoid mixing it into a behavior comparison. Preserve directives, notices and the original work. |
| Platform research, continuity branch `a775b52` after `4a35720` | A simulator request survived process loss through a loopback service on a special screen. The host knew the fixed Notes answer. Reuse the ticket and receipt cases on ordinary Chat, with an arbitrary reply, account switch and host restart. Exercise later queued items beyond the earlier 16-entry recovery scan. |
| Prior visual experiment | None of four readers met both original limits. Preserve Standard comparisons and separate unseen cases. Use approved state and frame evidence for visual regression. New screenshots need their own approval. Do not activate an old model checker. |
| Provider portability `4df84d1`, context efficiency `32dbc34`, competition `f7bf926` in the tooling repository | Preserve the inventory, cost breakdown, fixed workloads and hidden grading. These are separate research branches. Verify actual artifacts before reuse. The competition overview names result and limitation files absent at this revision. A prototype, estimate or missing baseline cannot choose the production provider. |

## One authority for each fact

This is a proposed division of responsibility. Reuse equivalent mechanisms when they already exist. Keep private and shareable records in their own stores.

| Fact | Proposed owner | Consumers and constraints |
|---|---|---|
| Goal, project, selected host, current revision and task events | One authorized execution host for that task, local Mac or paired host | Clients cache views and submit requests. No second scheduler may dispatch the same task. Host transfer requires a reconciled checkpoint and a new owner. |
| Approval and permission policy | Trusted host policy plus the authorized person's decision | Scope approval to the exact operation, account, target and revision. Expired or changed requests require a fresh decision. |
| Worker session | Replaceable provider connection | The connection can report attempts and questions. It cannot certify acceptance or broaden rights. |
| Verified result and feedback | Host record linked to observed output and artifact revision | A preview, a failed check, a review and release each have their own evidence. Keep feedback attached through provider changes. |
| Personal and project memory | User-controlled stores separated by privacy class | Only approved projections leave their boundary. Keep a decision's source, scope, author, expiry and what it replaces. |
| Performance | Independent observer and evaluation records | Missing or stale observations remain unknown. Separate simulation, wall clock and live operation. |

The first integration should answer one question: can the candidate execution system own the task while the existing host enforces rights and independently verifies results? If two independent queues can act on the same request, the design fails. Model planning never resolves split ownership.

### How to retire a path

Give new work one execution owner. Keep existing in-flight work on its original path through completion or explicit transfer. Compare candidate reads against the originals without duplicating writes. Confirm that a reconnect, an old client and a provider change cannot create duplicate effects. Preserve readable history and a reversible return to the previous route. Retire the old primary path only after these conditions hold. Keep a legacy tool available where it still has a separate user purpose.
