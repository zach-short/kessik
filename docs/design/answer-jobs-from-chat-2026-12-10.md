# Answer a waiting job from the chat, and learned autonomy: scope for item 109

*Written 2026-12-10 for Kessik board item 109 (lane BC) on Opus 5.5, the board tier. Scope only: no code. One document covers both parts of the item (the item file allows this in place of a second file `learned-autonomy-2026-12-10.md`). A Deep review of this scope follows.*

Short names, as in `calm-workflow-2026-12-10.md`: HS is the home-server repository, K is this repository, LIB is the library, CH is claude-home. Line references were read on 2026-12-10: K at commit 15f7a6e, HS at 3380dc1. "Today" means those commits.

Sources for Claude Code facts. The Context7 tool is not present in this session (a tool search for it found nothing). Flags were checked with the installed `claude --help`, version 2.1.345, on the Mac that wrote this document. Hook behaviour (PermissionRequest, PreToolUse with `updatedInput`, Stop with `last_assistant_message`) is taken from `calm-workflow-2026-12-10.md` section 2.3, which cites the official docs at version 2.1.341; it was not checked again here. A claim that needs a live check has a proof step in section 13.

## 0. The answer in one page

The owner wants to talk only to the home agent. The agent shows what a waiting job asks, carries the owner's answer to it, and in time acts alone where it has earned trust for one project and one kind of action. The design below does this without a model ever being the thing that approves.

1. **Six roles, one actor.** Hooks *perceive* (the job's question or prompt, by structure). The local model *predicts* (in shadow, index only). The bridge *decides* (deterministic policy, floors in code). Kessik *consents* (the owner's tap, Face ID where needed, Secure Enclave signature). The bridge alone *acts*. A hash-chained ledger in the bridge *records*. The agent is the face the owner talks to; the bridge is the hand.
2. **The owner's words reach the job from Kessik, not from the model.** A plain reply, a choice and a permission decision travel from Kessik to the bridge (or, in the first row, to tmux) over the admin login. The model never sits on that path, so the job receives the owner's own text or the owner's own choice (question 2).
3. **Permission prompts are learned as rules, not answered by a model.** Each owner decision on a prompt is a data point for one (project, action class). When a class has earned trust, the owner promotes it once with Face ID, and the bridge writes it as a Claude Code allow rule into that project's job settings at the next start. Claude Code then allows it itself. No model returns `allow` at any time (questions 3, 8, 9).
4. **Measured agreement, not a streak.** A class turns on when the Wilson lower bound of agreement passes a threshold set by the class's risk, over enough cases and days. The current design's "10 of 10" has a lower bound of 0.72; the proposed gates need about 0.87 to 0.90 (question 8).
5. **One rule for evidence.** Evidence the owner signed (decisions in Kessik) can raise autonomy. Evidence that anyone else can write (mail, job output, board files, git history) can only lower it. So a prompt injection can make the agent more careful, never more powerful.
6. **Never autonomous, in code:** money, credentials, root, sending a message as the owner, deleting what git cannot restore, changes to keys, policy or permissions, the promotion of autonomy itself, and store submission for a paid project. Store submission for a passion project may become autonomous, with a quiet window to cancel (question 10, owner answers).
7. **Passwords and sudo stay narrow.** This is the owner's call. The recommendation is the three narrow paths (named root commands through the root-owned export, password manager hand-off per item, scoped tokens per service), never a general power (question 10).
8. **The smallest first row** (K-A, section 14) lets the owner answer a waiting job's plain question from the job sheet in Kessik, with no server change: Kessik reads the job's pane over its admin login and sends the owner's typed line with `tmux send-keys -l`, only when the job waits at its input box. Permission prompts in that row only open the terminal.

## 1. What exists today (ground truth)

| Topic | What the code does today | Where |
|---|---|---|
| Who starts jobs | Kessik builds the tmux command itself over the admin login and starts `claude --remote-control job-N --model <m> --settings <hooks JSON> -- <task>` in the repository folder. The bridge `start` verb exists but the CLI does not route to it yet. | K `Kessik/Features/Assistant/JobStart.swift:18-20`, `ChatView.swift:345-358`; HS `bridge/cli.py:33`, `:101-102` (start is "item 106", not wired; HS item 173 wires it) |
| Permission mode of those jobs | The Kessik start passes no `--permission-mode` and no deny list, so a job takes the user settings' mode and every user allow rule. The user settings on the Mac that wrote this document set no `defaultMode` and hold push and release allow rules. `calm-workflow` section 11 records that a terminal session starts in auto mode on 2.1.283 and later, where a model classifier approves prompts. | K `JobStart.swift:18-20`, `:43-57`; `calm-workflow-2026-12-10.md:652` |
| Bridge start (not wired) | Fixed safety template, `--permission-mode default`, `--strict-mcp-config`, `--no-chrome`, a clone per job at `~/Developer/sandbox/jobs/job-N`. Allow list may hold only the two Context7 tools. | HS `bridge/start.py:38-40`, `:402-408`, `:416-454`, `:579-605` |
| Job events | The hook drops `{job, kind, ts}` and throws the hook input away, so neither the question text nor the last message is kept. Kinds: stop, needs, working, end. | HS `agent/assistant/job-event.sh:8-15` |
| Job state | `stop` and `needs` both map to status `waiting`; `last_event` keeps which one. | HS `agent/assistant/jobs.py:19`, `:90` |
| The "Answer" button | A waiting job card shows one Answer button; since item 104 it opens the activity sheet, whose quiet link opens the terminal only while the job runs or waits. | K `HandoffCardView.swift:158-159`; `JobActivitySheet.swift:41`, `:51`; item 104 close-out |
| Pane reading | Kessik already reads panes with `tmux capture-pane` (trust prompt at start, session state fallback of item 61). | K `Kessik/SSH/Tmux.swift:138-151`, `:286` |
| Questions and permission hooks | Designed (calm-workflow 2.5), not built: HS item 108 (`job-ask`, decisions, `reply`), HS item 109 (matcher, shadow), K item 13 (question card). | HS `passoff/README.md` rows 108, 109; K `PASSOFF.md` row 13 |
| Agent answers in the spool | Parsed with an exact key set; an answer that names a permission request trips the breaker; a valid answer is only logged ("deciding is item 108"). An odd pending file counts as a permission request. | HS `bridge/spool.py:144-193`; `bridge/daemon.py:226-233` |
| Kinds and levels | A fixed list in code with floors; the policy file can only raise a level. `upload` has floor 3, `fill-credential`, `send-message`, `delete`, `spend` floor 4. The owner's own `permission-allow`, `permission-deny` and `breaker-off` are fixed at level 3. | HS `bridge/kinds.py:20-41`; `bridge/policy.py:47-55` |
| Repository tier | own, shared or team, from `projects.md` on the library's origin main, matched by folder identity. No column says passion or paid. | HS `bridge/policy.py:248-262`; LIB `projects.md` (Tier column), `autonomy.md:12-40` |
| Signatures | ECDSA P-256 from the phone's Secure Enclave over (kind, target, nonce, time), bound to the Mac's hardware id, keys pinned in a root-owned file, nonces single use, 5 minute window. Every signature uses the Face ID key (owner decision 10); the tap key is being retired. | HS `bridge/signature.py:1-40`, `:372-409`; K `BridgeLink.swift:53-62`; K `PASSOFF.md` row 102 |
| Audit | One JSON line per bridge action, no secret values, rotated at 5 MB, never pruned by age. | HS `bridge/owned.py:113-127` |
| Breaker | Fails closed (missing file reads as on); trips on a canary hit, two rejected spool files in 10 minutes, an agent answer for a permission request, a bridge error. Off needs a signature. | HS `bridge/breaker.py:1-9`, `:28-40` |
| Taint | Every read tool taints its topic; a tainted topic loses `remember` and `propose_handoff`; `job_output` taint always removes `remember`. A choice chip may never approve. | HS `agent/assistant/brain.py:41-43`, `:47-50`, `:88-92` |
| Clean-room writer | The only code that writes text for Claude: one local call with no tools, facts, history or tool results. | HS `agent/assistant/cleanroom.py:1-13` |
| Learning today | Design only: 3 approvals on 3 days move a (kind, repo) from level 3 to 2; 10 of 10 matches turn a question kind on; a rule expires after 90 days. | `calm-workflow-2026-12-10.md:273`, `:306-308`; HS row 135 |
| Root | The phone is the sudo broker (K row 36, held); root runs only a copy of the approved commit from a root-only folder (HS decision 14, row 158, held). | `calm-workflow-2026-12-10.md:527-547`; HS `passoff/158-*.md:23` |

### 1.1 Findings that change the plan

- **F1. Jobs started by Kessik today do not have the bridge's safety settings.** The direct path (`JobStart.swift:18-20`) sets no permission mode and no deny rules, so if the mini's Claude Code starts terminal sessions in auto mode (as section 11 of the calm design records), a model classifier already approves prompts in those jobs, and every job inherits the user allow list (push and release rules among them). That is the opposite of the binding rule. Row K-0 (section 14) passes `--permission-mode default` on that path now; it is one line and needs nothing else. The real fix is the bridge start (HS 173, then K 12).
- **F2. `default` is not a listed permission mode in 2.1.345.** `claude --help` lists `acceptEdits`, `auto`, `bypassPermissions`, `manual`, `dontAsk`, `plan`. A test on 2.1.345 showed that `--permission-mode default` is still accepted (a bogus value is refused with the list), so `bridge/start.py:586` works, but the documented name is now `manual`. The template check (`start.py:429`) and the start command should accept the documented name when the docs confirm the rename (proof P8).
- **F3. `--setting-sources` exists** (`claude --help`: "Comma-separated list of setting sources to load (user, project, local)"). `calm-workflow` 2.3 records that `--settings` cannot remove a user allow rule, so every job inherits the user allow list. Starting a job without the `user` source removes that inheritance at the root. Proof P7 confirms it in an interactive session.
- **F4. The job event throws the question away** (`job-event.sh:8`). Today nothing on the mini knows what a waiting job asks, except the pane. The structured path needs HS 108's hook programs; the first row reads the pane.
- **F5. "10 of 10" is weak evidence.** Its 95 percent Wilson lower bound is 0.722 (computed: 20 of 20 gives 0.839, 35 of 35 gives 0.901, 59 of 60 gives 0.911). Question 8 replaces it with risk-graded gates.
- **F6. Every signature already needs Face ID** (owner decision 10, K row 102, HS row 199). So "a tap" in this document means "a tap and Face ID" whenever a signature is involved. Question 3 says where no signature is needed at all.

## 2. The shape of the system

### 2.1 Roles

| Role | Who | Sees | May do | May never do |
|---|---|---|---|---|
| Perceive | Hook programs in the job (HS 108), as the owner, outside the sandbox | The hook input (question, tool and its input) | Write the full input to the bridge's private state; write a public question file for choices | Decide anything |
| Predict | The agent (user `agent`, local models) | The question and shareable preferences only (calm 2.5); never permission requests | Write an index-only prediction file | Write text that reaches a job; see the owner's answer before predicting |
| Decide | The bridge (as the owner, LaunchAgent) | Its own ledger, the policy, the signed promotions | Compute the level of an act from code floors, policy and learned state | Lower a floor; read model text as a decision |
| Consent | Kessik, with the owner | The card the bridge data draws | Sign (Face ID) a permission allow, a promotion, a release | Be driven by model text: card labels come from bridge data |
| Act | The bridge | | Send a decision to a hook, a fixed command to a pane, start, land, release, upload | Act on an unsigned request at level 3 or more |
| Record | The bridge ledger (`ledger.db` in the 0700 state folder) | Every request, prediction, decision and outcome | Append | Be written by the agent or a job (the folder is in every job's `denyRead`, `start.py:92`, `:115`) |

### 2.2 Four surfaces where the owner answers a job

| Surface | Example | How it is answered for the owner today | Path after this scope | Can become autonomous |
|---|---|---|---|---|
| S1. Choice question (`AskUserQuestion`) | "SwiftUI or UIKit?" | In the terminal | Card with the options; tap sends the index to the bridge, the PreToolUse hook returns it (calm 2.5) | Yes: the matcher's index, after its class passes the gate |
| S2. Plain question in Claude's reply | "Should I also update the tests?" | In the terminal | Card with the last message; the owner's typed line reaches the pane with `send-keys -l` | No. Only an owner-adopted draft (question 4) |
| S3. Permission prompt | "Bash: xcodebuild test ..." | In the terminal | Card with the tool and its exact input from the hook; Allow (Face ID) or Deny | Only as a learned allow rule applied at the next job start (question 9) |
| S4. Bridge action after the job | Land, push, release, store upload | A signed tap | Same card flow | Yes, per (project, kind), within the floors and the never list |

### 2.3 The evidence rule

> Evidence that carries the owner's signature may raise autonomy. Evidence that any other party can write may only lower it.

Signed evidence: the bridge ledger's decisions with a verified signature (`signature.py:408`), and the owner's unsigned taps that only stop or deny. Unsigned evidence: mail, board files and git history (jobs commit as the owner, so authorship proves nothing), job output, the agent's own store. The rule is enforced by type: an unsigned signal enters the trust computation only through a fixed list of "hold" and "freeze" effects, and the computation has no code path that turns a signal into a promotion.

## 3. Question 1: how the mini reads what a waiting job asks

| Option | How | Strength | Weakness |
|---|---|---|---|
| 1a. Hooks (HS 108) | PreToolUse on `AskUserQuestion` writes the questions; PermissionRequest writes the tool and its input; the Stop hook keeps `last_assistant_message` in the bridge's private state | Structured, exact, no screen parsing; the permission card can show the exact command | Needs HS 108, which waits on HS 106 (done) and HS 173 (open, waits on owner steps) |
| 1b. Pane reading (Kessik) | `tmux capture-pane -p -J -S -80 -t =job-N:` over the admin login, ANSI removed, the bottom block classified as input box, permission dialog or unknown | Works with every job running today; no server change; the same view the owner gets in the terminal | Screen text; a job can print text that looks like a dialog |
| 1c. Transcript file | Read the session's JSONL under `~/.claude/projects/` | Full history | Format is not a public contract; the transcript can hold anything the job read |

**Recommendation: 1b now for plain questions only (row K-A), 1a as the lasting path (HS 108, K 13), never 1c.** In 1b the classifier fails closed: it offers a reply field only when the job's `last_event` is `stop` (not `needs`, `jobs.py:90`) and the bottom lines of the pane match Claude Code's idle input box; in every other case the sheet shows the text and the terminal link only. A permission dialog seen in the pane never gets buttons in 1b, because a job can print a fake dialog whose option order differs.

How it shows in the chat. The question is a card that Kessik draws from bridge or pane data, never a message that the model writes. The model may say one line ("Job 12 asks you a question") and attach the job reference, as item 187's `View:` line does (HS `brain.py:52`). Card contents:

- S1: the question text, the options as rows, a reply field ("Other").
- S2: the last message of the job (bridge private state in 1a; pane block in 1b), a reply field, "Open the terminal".
- S3: the tool name, the exact command or path from the hook input in monospace, the working folder, Allow, Deny, "Answer on the Mac". No "do not ask again" option (question 3).

The agent reads the question only if the owner asks it about the job, and then the topic takes `job_output` taint (calm 2.2), so `remember` and `propose_handoff` leave the topic (`brain.py:88-92`).

## 4. Question 2: how the owner's reply reaches the job

The line that holds: the job receives the owner's own words or the owner's own choice, never text the model wrote.

| Option | Path | Holds the line | Verdict |
|---|---|---|---|
| 2a. Agent relays | The owner types in the chat; the agent passes the text to the bridge | No. The model sits on the path and can change the text; an injection in the topic can rewrite it | Rejected |
| 2b. Fixed verb, verbatim text | Kessik sends the owner's composer text to `bridge reply` (or, in K-A, to tmux) over the admin login; the agent gets a copy for context | Yes. The model never touches the bytes | Recommended for S2 |
| 2c. Fixed verb, option index only | Kessik sends `{request_id, option}`; the bridge maps the index to the label from its own private copy of the hook input | Yes, and stronger: no free text at all | Recommended for S1 and S3 |

**Recommendation: 2c for choices and permission prompts, 2b for plain questions, 2a never.** Rules for the 2b verb (they apply to K-A's direct send and to HS 108's `reply`):

- Only while the job waits at its input box: `last_event` is `stop`, no permission request is pending for the job, and the pane's bottom block is the idle input box, read again just before the send.
- One line, 1 to 2000 characters, no control characters, no ESC. A leading `/`, `!` or `#` is refused (slash command, bash mode, memory), with the one exception of HS 202's fixed `/model` verb, which is its own verb.
- `tmux send-keys -t =job-N: -l -- <text>`, then `Enter` as a second call. Never a key name in the text path.
- Logged as `job-reply` with the job, the length and a hash, never the text (the bridge log keeps no content, `owned.py:113-115`).

Signature. A plain reply and a choice index need no signature. The party that could forge one would need the admin login or the owner's tmux socket, which already allows typing into the pane; a signature adds no barrier there, and the sandboxed job cannot reach either (`start.py` template: `allowUnsandboxedCommands` false, network off). Calm 2.4 reaches the same answer for choices.

## 5. Question 3: permission prompts

The binding rule: the agent never approves on its own, and a chip never approves.

**Recommendation.** The permission card (S3) is drawn by Kessik from the bridge's private copy of the hook input (calm 2.4: permission requests never enter the shared spool, so the agent never sees them). Its controls:

| Control | Effect | Signature |
|---|---|---|
| Allow | The bridge returns `allow` for this one request | Yes: kind `permission-allow`, target `job-N:<request id>:<sha256 of tool input, first 16 hex>`, Face ID (level 3, `kinds.py:38`). Binding the hash means a signature cannot approve a different command under the same request id |
| Deny | The bridge returns `deny` with reason "The owner denied this." | **Recommended: no signature.** A forged deny only stops one call, as `breaker on` only stops things (`bridge/cli.py:83-84`). Today `permission-deny` is fixed at level 3 (`kinds.py:39`); HS 108 lowers it |
| Answer on the Mac | Releases the hook with no decision; the dialog shows in the pane | No |
| Allow, and learn this | Allow once (signed), and add the request's class to the candidate list of that project (question 8) | Same as Allow; learning is a separate, later signed promotion |

Never offered: Claude Code's "do not ask again" choice. It writes a user-level allow rule that every later job inherits (`calm-workflow-2026-12-10.md:653`). Lasting allows only come from the learned rules of question 9, per project, applied by the bridge.

Which prompts still need Face ID: every Allow, every promotion of a class, every release and upload while it is not autonomous, breaker off, and every level 4 act. No Face ID: Deny, Stop, a choice index, a plain reply, opening a place.

Voice never approves, and a quick-reply chip never approves: the Allow control is a card button drawn from bridge data, and its Face ID prompt is on the phone. In voice mode the card stays on screen (K row 70).

## 6. Question 4: may the agent draft a free-text reply for the owner to edit and send?

| Option | Effect on the line "never text the model wrote" | Privacy |
|---|---|---|
| 4a. No drafts | Holds exactly | No risk |
| 4b. Draft in the composer, the owner edits or adopts, then sends | Holds in the sense that matters: the job gets only text the owner chose to send; the ledger records "drafted, edited" or "drafted, sent as is" | A main-model draft could copy a fact or mail into a cloud job |
| 4c. Draft by the clean-room writer, shown above the composer; a tap copies it into the composer | Same as 4b, and the owner sees the draft before it is in the field | The writer sees only the job's question and the shareable preferences (`cleanroom.py:1-7`), so no fact, mail or calendar text can enter the job |

**Recommendation: 4c, in untainted topics only, after HS 108.** The draft passes `check_task`-style rules, `personal_warnings` and the canary scan, as task text does. The Send button sends whatever is in the composer, so the owner's tap is the adoption. A drafted reply never counts as agreement evidence for any class (a draft is the model's text, not the owner's decision). A draft is never sent by a timer, by voice or by a chip.

## 7. Question 5: can a tainted chat carry a job answer?

**Recommendation: yes for the owner's own words and choices; no for anything the model writes.** In a topic tainted by mail, calendar, a shared file or job output:

- The question card shows and works: its controls send the owner's choice (2c) or the owner's typed text (2b), and the card is drawn from bridge data, so the taint cannot reach the job through it.
- No draft (question 4), no suggestion chip that holds an answer, no `Choices:` line about the job.
- The matcher never runs inside a chat topic in any case: it is its own call with the question and the shareable preferences only (calm 2.5).
- A reply that the owner typed in a tainted topic is marked `tainted_topic: true` in the ledger. It still counts as the owner's decision, because the owner typed it.

The risk this leaves: a mail can persuade the owner, as any text can. The card shows the job's own question next to the reply field, so the owner answers the job, not the mail.

## 8. Question 6: what "Answer" does, and what the activity sheet shows

**Recommendation.**

- "Answer" on a waiting job card scrolls the chat to that job's question card and focuses its reply field, with a "Replying to job N" pill above the composer and an x to leave. If the chat has no question card for the job yet (structured path not built, or the job asked before the chat loaded), it inserts the card at the end of the chat.
- Before HS 108 lands, "Answer" opens the activity sheet in its answer state (row K-A): the job's last message from the pane, the reply field when the pane state allows one, and the quiet "Open the terminal" link.
- The activity sheet shows: the state line ("Waits for your answer", "Asks for permission", "Working"); the question in at most 4 lines with "Answer in chat"; for a permission prompt, the tool and command in one line; the last autonomous act on this job, if any, with Undo where one exists; and the quiet terminal link. This answers item 104's open question: "Answer" does not open the terminal.

## 9. Question 7: rows

Section 14 lists them, with tiers, files and waits, the notes for existing rows, and the smallest first row.

## 10. Question 8: the learned-judgment model

### 10.1 Records

The bridge keeps one SQLite file in its state folder, `ledger.db` (mode 0600, in the folder that every job's sandbox denies, `start.py:92`, `:115`). Append-only tables; each row carries `prev_hash` and `hash` (SHA-256 over the row and the previous hash), so a changed or removed row is visible. The bridge log stays as the plain line log.

| Table | One row per | Key fields |
|---|---|---|
| `requests` | Question, prompt or bridge act that needs a decision | `id`, `job`, `project` (main checkout folder id, as `policy.tier_at`), `surface` (S1 to S4), `class`, `input_hash`, `opened_at`, `taint` (of the chat topic, when the card was shown in one) |
| `predictions` | Predictor output for a request | `request_id`, `predictor` (`matcher`, `rule`, `policy`), `predictor_version`, `answer` (index, allow or deny, act or hold), `made_at`. Accepted only while the request is open and before any decision row exists for it |
| `decisions` | Who decided | `request_id`, `actor` (`owner`, `rule`, `autonomy`), `answer`, `key_fingerprint` and `nonce` when signed, `decided_at`, `latency_s` |
| `outcomes` | Later truth about a decision | `request_id`, `kind` (`kept`, `undone`, `corrected`, `reverted`, `gate_failed`), `at`, `source` (`owner` signed, `bridge` computed) |
| `autonomy` | State changes of one (project, class) | `project`, `class`, `state` (`off`, `shadow`, `on`, `frozen`), `reason`, `stats` (n, agreed, lower bound, days), `signature` for a promotion |
| `signals` | Caution signal from unsigned evidence | `project`, `signal` (fixed list), `source` (`mail`, `board`, `git`, `job`), `effect` (`hold`, `freeze`), `at`, `expires_at` |

Commit before reveal. A prediction counts only when its row was written before the decision row for the same request. The agent never sees the owner's answer before it predicts, because predictions for a request are refused once it is decided. This closes the obvious way to fake agreement.

### 10.2 Action classes

A fixed taxonomy in code (`bridge/classes.py`), like `kinds.py`: the data can never add a class. A deterministic classifier maps each request to one class; anything it cannot place is `other`, and `other` never becomes autonomous.

| Surface | Classes (first set) |
|---|---|
| S1 choice | `choice` (per project; later split by the preamble's question tags) |
| S3 permission | `edit-worktree`, `read-outside`, `bash-build`, `bash-test`, `bash-git-local` (add, commit, branch in the clone), `bash-package` (dependency install), `web-fetch` (per domain), `mcp-context7`, `bash-other`, `other` |
| S4 bridge kinds | The kinds in `kinds.py:20-35`: `start-reference`, `start-freetext`, `retry`, `plan`, `stop`, `close-session`, `revert`, `release`, `upload`, plus `land` and `push` when HS 143 adds them |
| S2 plain reply | None: free text is never a class |

The Bash classifier parses the command with a shell lexer and classifies only a single simple command whose program is on a fixed list (`xcodebuild`, `swift`, `make <gate target>`, `npm test`, `git add`, `git commit` and so on). A pipe, `;`, `&&`, a subshell, a redirect to a path outside the clone, `bash -c`, `env`, `xargs` or a variable expansion makes it `bash-other`. Calm 2.3 records why: a Bash rule is not a boundary (`git -C . push` passes a `git push *` deny).

### 10.3 Predictors and shadow mode

| Surface | Predictor | Why |
|---|---|---|
| S1 | The local matcher of HS 109: question and shareable preferences in, `{q, option, preference}` out, grammar-constrained | Needs language; index-only output keeps text off the path |
| S3 | The candidate rule: "would the class's allow rule have allowed this request?" Deterministic, no model | The decision is a policy fact, not language; no model sees a permission request (A5) |
| S4 | A fixed check per kind: gate passed (HS 107), `main_moved` false, diff stat under the class limit, no caution signal | Deterministic and explainable |

Shadow is the default state of every class. In shadow the predictor writes its prediction and the owner decides. Agreement is exact match: same option index (S1), same allow or deny (S3), same act or hold (S4). An owner decision that is later undone or corrected (an `outcomes` row) counts as a disagreement for the class that acted.

### 10.4 The gate that turns a class on

Risk grades, fixed per class in code:

| Grade | Classes | Cases (window of the last 60) | Distinct days | Wilson 95 percent lower bound | Other conditions |
|---|---|---|---|---|---|
| R1, reversible inside the job | `choice`, `edit-worktree`, `bash-build`, `bash-test`, `bash-git-local`, `mcp-context7` | at least 25 | 5 | 0.85 (25 of 25 gives 0.867) | none |
| R2, reversible with work | `bash-package`, `web-fetch` (per domain), `retry`, `start-reference`, `land`, `push` (own tier), `release` (passion) | at least 35 | 10 | 0.90 (35 of 35 gives 0.901; 59 of 60 gives 0.911) | no `undone` or `reverted` outcome in the window |
| R3, hard to undo | `upload` for a passion project | at least 10 owner approvals with no edit | 10 | not used | hard preconditions (gate passed, version raised, release notes present, the TestFlight build of the same commit exists) and a quiet window before the act (question 10) |
| Never | section 12.1 | | | | no path in code |

When a class passes, the bridge does not turn it on by itself. It raises a proposal through the proposals queue (HS 135, K 35): "Allow `bash-test` without asking in this project: 31 of 31 agreed over 9 days." The owner accepts with Face ID. **Owner's call (Q-B in section 12.3)** decides whether this tap stays.

Demotion is automatic and immediate, with no tap: one disagreement on an autonomous act (the owner undoes or corrects it), one `reverted` or `gate_failed` outcome, one caution signal with effect `freeze`, a breaker trip, or 90 days with no case. The class goes to `shadow` (or `frozen` for a signal), its window restarts, and the agent says so in one chat line.

Versioning. Each prediction stores `predictor_version` (model file hash, prompt hash, preference set hash). A new version starts its own count; the old version's record stays for audit. A replay check runs a new matcher version over the stored S1 requests offline before it may predict live, and reports the agreement it would have had.

Limits that hold even when a class is on: at most 3 autonomous answers per job (calm 2.5), at most 20 autonomous acts per day across all projects, no autonomous act while the breaker is on, and none for a project with an open owner's-call question on its board (section 10.5).

Pooling. A new project starts with no autonomy in any class. Its tier and stakes give its prior only as a cap: a `team` project can never pass `land` or `push`; a `shared` project follows `autonomy.md:25-35`. The design does not borrow agreement from one project to another, because the owner said trust differs by project.

### 10.5 Evidence sources and the privacy boundary

| Source | What it gives | Who reads it | Can raise autonomy | Privacy |
|---|---|---|---|---|
| The bridge ledger | Owner decisions, signed; outcomes | Bridge | Yes (the only one) | Holds hashes, classes and indexes, never prompt or reply text |
| Kessik chat decisions | Card approvals, rejections, tier edits (`jobs.py:22-52`) | Agent store, exported as counts per repo to the bridge | No, until they flow through signed bridge verbs (K 12 moves starts there) | Counts only cross users |
| Git history | Per project: job commits landed without an owner change in 48 hours, reverts of job commits, gate failures, the owner's commits on files a job just changed | Bridge, from the main checkouts, read only | No: `reverted` and `corrected` outcomes and `hold` signals only | Code metadata, stays on the mini |
| Board items | Open owner's-call questions, HELD rows, "SETTLED AS NO" for the project | Bridge, from the pushed board files | No: an open owner's call on a project gives `hold` on `choice` for that project. This is how "a project whose design direction is still open needs the owner" becomes data | Board text is public in some repositories; no content is stored, only the count |
| Mail | Signals such as a store rejection, a customer report, a payment notice, a security report, named to a project from a fixed list | The agent, with the local model only, in a call with no tools; output is a fixed enum per project | No: only `hold` or `freeze`, and a `paid` stakes suggestion | Mail text never leaves the agent user; the bridge gets `{project, signal}` from an enum through the spool with the exact-key rules of `spool.py` |
| The owner's own Claude Code sessions | How the owner answers prompts in the terminal | Not used in this scope | | The transcript format is not a public contract and holds whatever a session read (not verified) |
| `autonomy.md`, `projects.md` | Tier, and a new Stakes column | Bridge, from the library's origin main | Caps only | Already the source of tiers |

Mail goes only to local models, as the session rules require: the signal call runs on the mini's own model server, and its output carries no text.

## 11. Question 9: Claude Code's own controls first

Checked with `claude --help`, version 2.1.345 (Context7 not present):

| Control | What it gives | Use here |
|---|---|---|
| `--permission-mode` | `acceptEdits`, `auto`, `bypassPermissions`, `manual`, `dontAsk`, `plan` (and `default`, accepted, not listed, F2) | `default` or `manual` for every job. `acceptEdits` for projects where `edit-worktree` is on (the clone is disposable, `start.py:31-35`). `dontAsk` for unattended runs after proof P6: anything not allowed is refused instead of asked, so the job never waits. Never `auto` (a model classifier approves, against the binding rule; calm section 11 disables it) and never `bypassPermissions` |
| `permissions.allow` in `--settings`, or `--allowedTools` | Tool rules that need no prompt | The learned rules: the bridge maps each promoted class to its fixed rule strings in code (`bash-test` in a Swift project becomes `Bash(xcodebuild test *)` and `Bash(swift test *)`), never a rule from data |
| `permissions.deny`, `--disallowedTools` | Rules that always refuse | The template's deny list stays (`start.py:416-454`); a deny beats any allow |
| `--setting-sources` | Which settings files load (user, project, local) | Start jobs without `user`, so the only allows are the template's and the learned ones (F3, proof P7) |
| `--tools`, `--restricted` | Which built-in tools exist | Not needed for build jobs; `--restricted` fits a read-only `plan` job later |
| `--effort` | Thinking level | HS 201, unchanged |
| Hooks: PermissionRequest, PreToolUse | Decide a prompt from outside | The owner's live answers (HS 108). Never a model's |

**Recommendation: autonomy for permission prompts is only ever a start-time setting.** The order of preference is: (1) a learned allow rule in the job's settings at start; (2) the owner's live answer through the hook card; (3) the owner in the terminal. A model answering a live permission prompt is not on the list. This keeps the review rule A5 literally true: no model returns `allow`; Claude Code applies a static rule that the owner promoted with Face ID.

What changes in the bridge. `check_template` keeps refusing any template allow beyond Context7 (`start.py:402-408`, `:434-435`), so a claude-home commit cannot add one. A new step after it adds the learned rules from the ledger's `on` classes for this project, from the code table only, and records the rule set's hash in the job record and in the signed start target (`start.py:314` `target`), so the owner's start signature covers exactly what the job may do.

**Owner's call (Q-D in section 12.3):** `acceptEdits` by default for own-tier jobs, before any learning. The item's "Not in scope" excludes "changing what a job may do without a prompt", and this changes it, so only the owner can open it.

## 12. Question 10: what never becomes autonomous, and how the owner audits and undoes

### 12.1 The never list (in code, no data can change it)

| Act | Why | Owner answer |
|---|---|---|
| Spend money, any purchase, any paid plan change | Owner answer: money never becomes autonomous | Given, 2026-12-10 |
| Fill a credential, read a secret value, run anything as root | Section 12.2: owner's call, recommendation narrow paths only | Open |
| Store submission for a paid project | Owner answer | Given |
| Send a message as the owner (mail, iMessage, a post) | Runbook 4.6: drafts only | Existing rule |
| Delete what git cannot restore: force push, history rewrite on a pushed branch, branch delete with unmerged work, database drop, file delete outside a clone | `autonomy.md:22-23` lists them as "ask first" even for own projects | Existing rule |
| Change keys, the pin, the policy file, permissions, the breaker (off), taint rules, the sandbox template | They are the safety system | Existing rule (agent places 4.4 deny list) |
| Promote any class, or widen any autonomy | The owner's signature is the only source of more power | This design |
| Answer a live permission prompt | Review A5 | Existing rule |
| Any act on a `team` project beyond what `autonomy.md:37-40` allows | Other people see it | Existing rule |
| Class `other`, `bash-other`, an S2 plain reply | Not classifiable, or free text | This design |

Store submission for a passion project may become autonomous (owner answer), at grade R3, with a quiet window: the bridge posts "Submitting version X of <project> in 30 minutes. Cancel?" with one Cancel button (no signature, it only stops), then acts. **Owner's call (Q-E):** the length of the window.

### 12.2 Passwords and sudo

**Owner's call (Q-A).** The owner is willing to let the agent fill in passwords and run sudo. The board session disagreed. The facts:

- The agent reads untrusted text all day: mail, calendar invites, shared files, job output. A local model does not remove prompt injection; it only keeps the text on the mini.
- With a general password or root power, one successful injection can read every secret, remove the `agent` user isolation (runbook 8.1: `/Users/agent` is 0700, so only root crosses it), turn off the privacy boundary, rewrite the bridge, the pin file and the ledger, and hide its own trace. Root can rewrite the audit log, so the agent's own log cannot prove or undo a root act.
- A job can draw a fake `sudo` prompt in its pane, and a real `sudo` in a pane leaves a ticket the job can reuse (calm 9).

Options:

| Option | What the agent can do | What an injection could do | Undo |
|---|---|---|---|
| A1. General power: the agent holds the passwords and the sudo password | Anything | Anything, including erase the evidence | None reliable |
| A2. Named root commands through the root-owned export (HS decision 14, rows 158 and 186; K row 36) | Ask for one fixed command at one commit; root runs the copy of that commit after the owner's Face ID; the password stays in the phone's Keychain | Ask for a listed command at a commit; the owner sees the command and the commit on the card | The command's own reverse, by the same path |
| A3. Password manager hand-off per item, approved on the phone | Ask the password manager to fill one named login in a browser; the owner approves the item on the phone; the agent never sees the value | Ask for a fill on a page; the owner sees which site | Change the password |
| A4. Scoped tokens in the keychain for named services (for example an App Store Connect API key limited to uploads, calm 8.6) | Use one token for one service through a bridge verb that reads it; the token never reaches a model or a job | Misuse that one service within the token's scope | Revoke the token |

**Recommendation: A2 for root, A3 for website logins, A4 for service APIs; not A1.** With A2 to A4, each power can become autonomous later through the normal gate only where it is not on the never list: an A4 upload for a passion project is the store submission above. A fill of a password and a root command stay with the owner's Face ID each time.

### 12.3 Owner's calls, all in one place

- **Q-A. Passwords and sudo.** General power (A1) or the narrow paths (A2 to A4)? Recommendation: narrow paths.
- **Q-B. Promotion.** When a class passes its gate, does it turn on by itself, or after one Face ID tap per (project, class)? Recommendation: one tap. It is rare (a few times per project), it keeps the rule "only the owner's signature adds power", and the owner said the agent should learn, which the gate does; the tap only consents.
- **Q-C. Stakes.** Which projects are passion and which are paid? Recommendation: the owner sets a Stakes column in `projects.md` once; evidence (mail, store signals) may only suggest moving a project to paid, never to passion. A project with no Stakes value counts as paid.
- **Q-D. `acceptEdits` for own-tier jobs from day one.** Recommendation: yes, because edits happen in a disposable clone and nothing lands without the bridge.
- **Q-E. The quiet window** before an autonomous store submission. Recommendation: 30 minutes, with a push notification and a Cancel button.

### 12.4 Audit and Undo

A new Kessik page, "Autonomy" (row K-C), reached from the drawer and from every "Done for you" line:

- **Per project:** a list of classes with their state (off, shadow, on, frozen), the agreement line ("31 of 31 over 9 days, lower bound 0.89"), the reason for the last change, and a switch that only turns a class off (off needs no signature; on is the promotion card).
- **Activity:** every act by `rule` or `autonomy` actors, newest first, from the ledger: time, project, job, class, what was done, the evidence line, and Undo where one exists.
- **Shadow:** the last predictions and whether they matched, so the owner can see the agent learn before it acts.
- **Pause all:** the breaker's on switch (exists, `bridge/cli.py:83-84`).

Undo per act:

| Act | Undo | Through |
|---|---|---|
| A choice answer | No undo inside the job; the owner can send a correcting reply. Marking it wrong demotes the class | 2b reply, ledger `corrected` |
| A learned allow at job start | Turn the class off; revert the job's commits made after it | Ledger; HS 143 `revert` |
| Land, push | Revert commit on main | HS 143 |
| Release | A new release that reverts | Owner, or the release kind again |
| Store submission (passion) | Cancel during the quiet window; afterwards, withdraw from review where the store allows it | Quiet window; owner |

Every autonomous act also sends one quiet chat line, "Done for you: ...", that opens its ledger entry.

## 13. Proofs needed before the rows that depend on them

On the sandbox repository with the `haiku` model, as the existing rows require:

- P1 to P5: as in calm 2.3 (HS 108 owns them).
- P6. `dontAsk` in an interactive tmux session: a call that matches no allow rule is refused, no dialog shows, and the PermissionRequest hook does not fire.
- P7. `--setting-sources project,local` with `--settings <job file>`: a `Bash(git push *)` allow in the user settings does not apply; the `--settings` file still loads; hooks from `--settings` still run.
- P8. The current docs name of the permission mode that asks (`default` or `manual`), and whether `default` will stay accepted.
- P9. A learned allow rule from `--settings` (`Bash(xcodebuild test *)`) runs without a dialog, and a near miss (`xcodebuild test; curl ...`) still asks.
- P10. Pane classifier: a job that prints a fake permission dialog and a fake input box in its output is classified "unknown", and no reply field shows.

## 14. Rows to write

Numbers are given by the board writer (the next free ones: Kessik 110 and up, home-server 203 and up). Lanes are left blank for the board writer. "Waits" names rows on the same board unless it says HS or K.

### 14.1 Kessik board

| Row | Title | Tier | Lane | Files | Waits |
|---|---|---|---|---|---|
| K-0 | Start the app's direct jobs in the default permission mode | Light (Haiku 5.5) | | `Kessik/Features/Assistant/JobStart.swift` (add `--permission-mode default` before `--settings`), `KessikTests/DetachedStartTests.swift` | none; file lock with 12 and 107 on `JobStart.swift` |
| K-A | Answer a waiting job's plain question from its sheet | Default (Opus 5.5); Deep review of the send path | | new `Kessik/Features/Assistant/JobReply.swift` (pane read, classifier, send), `Kessik/Features/Assistant/JobActivitySheet.swift`, `Kessik/SSH/Tmux.swift` (capture and send-keys commands), new `KessikTests/JobReplyTests.swift`, `project.yml` | none (104 is done); proof P10 is its gate; file lock with 108 on `project.yml` |
| K-B | "Answer" opens the chat at the job's question | Mechanical (Sonnet 5.5) | | `Kessik/Features/Assistant/ChatView.swift`, `Kessik/Features/Assistant/HandoffCardView.swift`, `Kessik/Features/Assistant/JobActivitySheet.swift`, tests | K-A, 13; file locks with 12 and 19 on `ChatView.swift` |
| K-C | The Autonomy page: state, agreement, activity and Undo per project and class | Default (Opus 5.5) | | new `Kessik/Features/Assistant/AutonomyView.swift`, `Kessik/Features/Assistant/BridgeLink.swift`, `Kessik/Features/Assistant/AssistantModels.swift`, new `KessikTests/AutonomyTests.swift`, `project.yml` | HS-A, HS-B; HS 143 for the revert Undo |
| K-D | Promotion, hold and demotion on the proposal card | Default (Opus 5.5); Deep review | | `Kessik/Features/Assistant/ProposalCardView.swift` (row 35's file), `Kessik/Features/Assistant/BridgeLink.swift`, tests | 35, HS-B, Q-B |
| K-E | Offer a reply draft above the composer for a plain question | Mechanical (Sonnet 5.5) | | `Kessik/Features/Assistant/QuestionCardView.swift` (row 13's file), `Kessik/Features/Assistant/AssistantModels.swift`, tests | 13, HS-F |
| K-F (library) | Add the Stakes column to `projects.md` | Light (Haiku 5.5), or the owner's own edit | | LIB `projects.md`, LIB `README.md` | Q-C |

### 14.2 home-server board

| Row | Title | Tier | Lane | Files | Waits |
|---|---|---|---|---|---|
| HS-A | Record every owner decision, prediction and outcome in a hash-chained bridge ledger, and classify requests | Default (Opus 5.5); Deep review | | new `bridge/ledger.py`, new `bridge/classes.py`, `bridge/cli.py` (`ledger` and `autonomy` read verbs), `eval/bridge_selftest.py` | none to start (it records signed starts and breaker acts first); file lock on `bridge/cli.py` with 173, 185, 194, 202 |
| HS-B | Compute autonomy per project and class from measured agreement, with automatic demotion | Default (Opus 5.5); Deep review | | new `bridge/trust.py`, `bridge/ledger.py`, `bridge/policy.py`, `eval/bridge_selftest.py` | HS-A, HS-C, 109, 135 |
| HS-C | Add stakes, the never list and stakes-based floors to the kinds | Default (Opus 5.5); Deep review | | `bridge/kinds.py`, `bridge/policy.py`, `eval/bridge_selftest.py` | 199 (holds `bridge/kinds.py`), K-F |
| HS-D | Apply learned allow rules at job start and drop the user settings source | Default (Opus 5.5); Deep review | | `bridge/start.py`, new `bridge/rules.py`, `eval/bridge_selftest.py` | HS-B, 173, proofs P6, P7, P9; file lock with 201 on `bridge/start.py` |
| HS-E | Take caution signals from mail, boards and git (local model, enum only) | Default (Opus 5.5); Deep review | | new `agent/assistant/signals.py`, new `agent/prompts/signals.md`, new `bridge/signals.py`, `bridge/spool.py`, `eval/assistant_selftest.py`, `eval/boundary_selftest.py`, `eval/bridge_selftest.py` | HS-A, HS-B |
| HS-F | Draft a job reply with the clean-room writer | Default (Opus 5.5); Deep review | | `agent/assistant/cleanroom.py`, new `agent/prompts/reply.md`, `agent/assistant/cli.py`, `eval/assistant_selftest.py`, `eval/boundary_selftest.py` | 108 |
| HS-G | Act alone on a promoted kind, with a quiet window for hard-to-undo acts | Default (Opus 5.5); Deep review | | new `bridge/autoact.py`, `bridge/daemon.py`, `eval/bridge_selftest.py` | HS-B, HS-C, 143, 128, Q-A, Q-E |

### 14.3 Notes for existing rows (the board writer adds them to the item files)

- **HS 108.** Add a `pending` read verb for Kessik (the permission card's data comes from it, never from the agent). Refuse `reply` unless `last_event` is `stop` and no permission request is pending; refuse a leading `/`, `!` or `#`. Bind `permission-allow` to the hash of the tool input in the target. Lower `permission-deny` to no signature (needs `kinds.py`, so after 199). Never pass a "do not ask again" choice. Write every request and decision to the ledger once HS-A lands.
- **HS 109.** Replace "10 of 10" with HS-B's gate. Store `predictor_version`; refuse a prediction for a decided request (commit before reveal). The note on the preferences export (item 101 F6) stands.
- **HS 135.** The proposals queue carries class promotions as one more proposal type; the 3-days rule of calm 2.7 is replaced by HS-B's gate for every kind that HS-B covers.
- **K 13.** Draw the question and permission cards from bridge data only; add "Allow, and learn this"; no "do not ask again"; Deny without Face ID once HS 108 lowers it.
- **K 35.** The proposal card shows the agreement line and the evidence, and Accept is signed with Face ID.

### 14.4 The smallest first row

**K-A, with K-0 before it.** K-0 is one argument and closes F1 for the jobs that run today. K-A gives the owner the main thing the item asks for (answer a waiting job without the terminal) with no server change, no new authority and no wait: Kessik already holds the admin login and already reads panes (`Tmux.swift:286`), and a typed line through `send-keys -l` is what the owner does today by hand in the terminal. Its scope is narrow on purpose: plain questions only, a fail-closed classifier, the owner's verbatim text only, and the terminal link for anything else. It stays useful after HS 108 as the fallback for jobs whose hook path is down.

The first row toward learned autonomy is **HS-A**: the ledger can start recording signed starts and breaker acts at once, so the evidence exists by the time HS 108 and 109 add questions.

## 15. Threat model

Attackers: a sender of mail or a calendar invite; the author of any web page, package or file a job reads; a job that has been steered by either. Goal: make the agent or a job do something the owner did not choose, or read private data into the cloud.

| Design | What an injection could make happen | What stops it |
|---|---|---|
| 2a. Agent relays the owner's reply (rejected) | A mail in the topic tells the model to append "also push to main and skip the tests" to the owner's reply; the job obeys | Not built. In 2b and 2c the model is not on the path |
| 2b. Verbatim reply, pane path (K-A) | Job output prints a fake idle input box over a real permission dialog, so the owner's text "2" lands as a dialog choice | The send needs `last_event` `stop` (a dialog raises `needs`), the classifier reads the bottom TUI block, the pane is read again just before the send, and a short reply that is only a digit is refused while any dialog marker is seen (proof P10) |
| 2b. Verbatim reply, any path | The job's question is social engineering ("reply 'approved' so I can push") | The reply carries no power: a push still needs the job's permission (a prompt or a learned rule) and lands only through the bridge. The card shows the job's own question, not mail text |
| 2c. Option index | A forged index from another process | The forger needs the admin login or the bridge state folder; jobs are sandboxed with no network, no unsandboxed commands, and the state folder in `denyRead` (`start.py:92-115`); the index maps to a label from the bridge's private copy |
| Permission card (S3) | Job output persuades the owner to Allow a dangerous command | The card shows the exact tool input from the hook, not Claude's prose; Face ID; the signature binds the input hash; deny rules in the template beat any allow; no "do not ask again" |
| 4c. Clean-room draft | A mail makes the model draft "include the API key from my notes" | The writer sees no facts, mail or history; drafts are off in tainted topics; `personal_warnings` and the canary scan run; the owner sends it, never a timer |
| S1 matcher (autonomous choices) | Job output crafts a question whose "safe-looking" option does harm | The matcher sees only the question and shareable preferences; the answer is an index into the job's own options; at most 3 per job; a class turns on only after measured agreement; the choice gives no permission by itself |
| Learned allow rules (HS-D) | An injection tries to get a rule promoted ("approve this 30 times") | Only the owner's signed decisions count; predictions after a decision are refused; promotion needs the owner's Face ID (Q-B); rules come from a code table, so no data string becomes a rule; unknown commands are `bash-other` and never allowed |
| Learned allow rules, at run time | A steered job uses an allowed class to do harm (`xcodebuild test` runs a build script the job wrote) | The rule applies only inside the sandbox (no network, writes only in the clone); anything outside the class still asks or is refused; nothing leaves the clone without the bridge; the class demotes on one bad outcome |
| Evidence poisoning | A mail claims "the owner approves all releases"; a job writes board text that looks like owner answers; a job makes many green commits | Unsigned evidence can only hold or freeze (section 2.3); git and board text never raise trust; mail output is an enum through the strict spool |
| Learned bridge kinds (HS-G) | A steered job makes its work look done to trigger an autonomous land or release | The bridge computes commits, diff stat and the gate itself (calm 2.9); the gate command hash is checked; `main_moved` blocks; caution signals freeze; the never list cannot be reached; a release or submission has a quiet window or the owner's tap |
| A1. General password and sudo power (owner's option) | A mail tells the agent to "verify the account" on a look-alike site, or to run a root command that adds a user, reads every secret and rewrites the ledger | Nothing reliable: the model is the last check, and root can erase the evidence. This is why the recommendation is A2 to A4 |
| A2 to A4. Narrow paths | Ask for a root command, a login fill or a token use | The command list and commit are fixed (A2); the owner approves each item on the phone and the agent never sees a value (A3); the token's scope limits the damage and can be revoked (A4) |
| Breaker and pause | An attacker floods requests to tire the owner into tapping | Two rejections in 10 minutes trip the breaker; the daily cap on autonomous acts; Deny and Stop cost no Face ID |

Residual risks, stated plainly: the owner can still be persuaded by text, as with any interface; the pane path depends on Claude Code's screen layout until HS 108 replaces it; a steered job can still waste its run inside its sandbox; and the completion gate hole of calm section 1 (hooks run outside the sandbox) remains until its own row closes it.
