# Answer a waiting job from the chat, and learned autonomy: scope for item 109

*Written 2026-12-10 for Kessik board item 109 (lane BC) on Opus 5.5, the board tier. Scope only: no code. One document covers both parts of the item (the item file allows this in place of a second file `learned-autonomy-2026-12-10.md`). Revised the same day in fix round 1 after the first Deep review (`answer-jobs-from-chat-review-2026-12-10.md`, findings B1 to B6 and N1 to N13) and in fix round 2 after the second (`answer-jobs-from-chat-review-2-2026-12-10.md`, findings C1 to C4 and N1 to N9, cited here as R2-N1 to R2-N9); each changed place names its finding in brackets. The owner answered Q-C the same day (section 12.3).*

Short names, as in `calm-workflow-2026-12-10.md`: HS is the home-server repository, K is this repository, LIB is the library, CH is claude-home. Line references were read on 2026-12-10: K at commit 15f7a6e, HS at 3380dc1, with `bridge/kinds.py` read again at HS dedb8b6 after item 199 landed (its lines moved by one) [N13]. "Today" means those commits.

Sources for Claude Code facts. The Context7 tool is not present in this session (a tool search for it found nothing). Flags were checked with the installed `claude --help`, version 2.1.345, on the Mac that wrote this document. Hook behaviour (PermissionRequest, PreToolUse with `updatedInput` and `allow`, Stop with `last_assistant_message`) is taken from `calm-workflow-2026-12-10.md` section 2.3, which cites the official docs at version 2.1.341; it was not checked again here. A claim that needs a live check has a proof step in section 13.

## 0. The answer in one page

The owner wants to talk only to the home agent. The agent shows what a waiting job asks, carries the owner's answer to it, and in time acts alone where it has earned trust for one project and one kind of action. The design below does this without a model ever being the thing that approves.

1. **Six roles, one actor.** Hooks *perceive* (the job's question or prompt, by structure). The local model *predicts* (in shadow, index only). The bridge *decides* (deterministic policy, floors in code). Kessik *consents* (the owner's tap, Face ID where needed, Secure Enclave signature). The bridge alone *acts*. A hash-chained ledger in the bridge *records*. The agent is the face the owner talks to; the bridge is the hand.
2. **The owner's words reach the job from Kessik, not from the model.** A plain reply, a choice and a permission decision travel from Kessik to the bridge (or, in the first row, to tmux) over the admin login. The model never sits on that path, so the job receives the owner's own text or the owner's own choice (question 2).
3. **Permission prompts are learned as classes that bridge code decides at call time, not answered by a model** [B4]. Each owner decision on a prompt is a data point for one (project, action class). When a class has earned trust, the owner promotes it with Face ID. From then on the job's PreToolUse hook (bridge code) classifies each call with the same classifier that produced the evidence, checks the signed promotion and its epoch, the breaker, the caps and the signals at that moment, records the use, and returns `allow`. No model returns `allow` at any time, and no static rule string is wider than the evidence. File edits are not a hook-allowed class until proof P14 shows Claude Code confines them to the clone, because the sandbox covers Bash only [C1] (questions 3, 8, 9).
4. **Measured agreement, not a streak.** A class becomes eligible when the Wilson lower bound of agreement passes a threshold set by the class's risk, over enough independent cases, jobs and days [N1]. The current design's "10 of 10" has a lower bound of 0.72; the proposed gates need about 0.87 to 0.90 (question 8).
5. **One rule for evidence.** Only decisions covered by the owner's signature can raise autonomy [B3]. Evidence that anyone else can write (mail, job output, board files, git history, the library's files) can only lower it. So a prompt injection can make the agent more careful, never more powerful.
6. **The Face ID tap on a promotion is required, not optional** [B3]. The promotion signature binds the project (by root commit and folder), the class, the code rule table, the tier, the stakes, the exact evidence set and an epoch that only a root-owned helper can raise. Every demotion, expiry, switch-off or stakes change raises the epoch, so an old signature stops verifying [C4]. The bridge verifies the signature from the stored bytes at every use.
7. **Never autonomous, in code:** money, credentials, root, sending a message as the owner, deleting what git cannot restore, changes to keys, policy or permissions, the promotion of autonomy itself, reads outside the job's clone, any push to a remote [C2], and any act in the repositories that hold the safety system (home-server, Kessik, claude-home, the library), recognized by their root commit, failing closed when one cannot be found [B5, C2]. Store submission for a paid project is never autonomous. For a passion project it may become autonomous only after a notice that the phone signs with a receipt key while Kessik is in the foreground, outside quiet hours, with a re-check bound to the named build [B6, C3].
8. **Passwords and sudo stay narrow.** This is the owner's call. The recommendation is the three narrow paths (named root commands through the root-owned export, password manager hand-off per item, scoped tokens per service), never a general power (question 10).
9. **The first rows.** K-0 starts today's direct jobs in the `manual` permission mode with auto mode disabled; it closes the mode half of finding F1 only [B2]. K-0b drops the user settings source after proof P7. K-A then lets the owner answer a waiting job's plain question from the job sheet: one script on the Mac checks the pane, sends the owner's typed line, checks the echo, and only then presses Enter [B1]. Permission prompts in that row only open the terminal.

## 1. What exists today (ground truth)

| Topic | What the code does today | Where |
|---|---|---|
| Who starts jobs | Kessik builds the tmux command itself over the admin login and starts `claude --remote-control job-N --model <m> --settings <hooks JSON> -- <task>` in the repository's main checkout. The bridge `start` verb exists but the CLI does not route to it yet. | K `Kessik/Features/Assistant/JobStart.swift:18-20`, `ChatView.swift:345-358`, `Kessik/SSH/Tmux.swift:147`; HS `bridge/cli.py:33`, `:101-102` (HS item 173 wires it) |
| Permission mode of those jobs | The Kessik start passes no `--permission-mode` and no deny list, so a job takes the user settings' mode and every user allow rule. The user settings on the Mac that wrote this document set no `defaultMode` and hold push and release allow rules. `calm-workflow` section 11 records that a terminal session starts in auto mode on 2.1.283 and later, where a model classifier approves prompts. | K `JobStart.swift:18-20`, `:43-57`; `calm-workflow-2026-12-10.md:70`, `:652` |
| Bridge start (not wired) | Fixed safety template, `--permission-mode default`, `--strict-mcp-config`, `--no-chrome`, a clone per job at `~/Developer/sandbox/jobs/job-N`. Allow list may hold only the two Context7 tools. Refuses the library, claude-home and one other repository as job repositories, not home-server or Kessik. | HS `bridge/start.py:38-40`, `:79`, `:402-408`, `:416-454`, `:579-605` |
| Job events | The hook drops `{job, kind, ts}` and throws the hook input away, so neither the question text nor the last message is kept. Kinds: stop, needs, working, end. `working` comes only from `UserPromptSubmit`, so a turn that starts with no owner prompt may raise none. | HS `agent/assistant/job-event.sh:8-15`; K `JobStart.swift:51-53` |
| Job state | `stop` and `needs` both map to status `waiting`; `last_event` keeps which one. The state moves only when Kessik asks for the job list (`pump` runs on that call). | HS `agent/assistant/jobs.py:19`, `:90`; `agent/assistant/cli.py:181` |
| The "Answer" button | A waiting job card shows one Answer button; since item 104 it opens the activity sheet, whose quiet link opens the terminal only while the job runs or waits. | K `HandoffCardView.swift:158-159`; `JobActivitySheet.swift:41`, `:51`; item 104 close-out |
| Pane reading | Kessik already reads panes with `tmux capture-pane` (trust prompt at start, session state fallback of item 61). Each `link.run` is its own SSH exec with a 20 second timeout. | K `Kessik/SSH/Tmux.swift:138-151`, `:286`; `Kessik/SSH/MacLink.swift:84-88` |
| Questions and permission hooks | Designed (calm-workflow 2.5), not built: HS item 108 (`job-ask`, decisions, `reply`), HS item 109 (matcher, shadow), K item 13 (question card). | HS `passoff/README.md` rows 108, 109; K `PASSOFF.md` row 13 |
| Agent answers in the spool | Parsed with an exact key set; an answer that names a permission request trips the breaker; a valid answer is only logged ("deciding is item 108"). An odd pending file counts as a permission request. | HS `bridge/spool.py:144-193`; `bridge/daemon.py:226-233` |
| Kinds and levels | A fixed list in code with floors; the policy file can only raise a level. `upload` has floor 3, `fill-credential`, `send-message`, `delete`, `spend` floor 4. The owner's own `permission-allow`, `permission-deny` and `breaker-off` are fixed at level 3. | HS `bridge/kinds.py:21-36`, `:38-42` (at dedb8b6); `bridge/policy.py:47-55` |
| Repository tier | own, shared or team, from `projects.md` on the library's origin main, matched by folder identity. No column says passion or paid. A job runs as the owner and can write the library and its origin main. | HS `bridge/policy.py:248-262`, `bridge/signature.py:11-12`; LIB `projects.md` (Tier column), `autonomy.md:12-40` |
| Signatures | ECDSA P-256 from the phone's Secure Enclave over (kind, target, nonce, time), bound to the Mac's hardware id, keys pinned in a root-owned file, nonces single use, 5 minute window. Every signature uses the Face ID key (owner decision 10); the tap key is being retired. | HS `bridge/signature.py:1-40`, `:372-409`; K `BridgeLink.swift:53-62`; K `PASSOFF.md` row 102 |
| Audit | One JSON line per bridge action, no secret values, rotated at 5 MB, never pruned by age. | HS `bridge/owned.py:113-127` |
| Breaker | Fails closed (missing file reads as on); trips on a canary hit, two rejected spool files in 10 minutes, an agent answer for a permission request, a bridge error. Off needs a signature. | HS `bridge/breaker.py:1-9`, `:28-40` |
| Taint | Every read tool taints its topic; a tainted topic loses `remember` and `propose_handoff`; `job_output` taint always removes `remember`. A choice chip may never approve. | HS `agent/assistant/brain.py:41-43`, `:47-50`, `:88-92` |
| Clean-room writer | The only code that writes text for Claude: one local call with no tools, facts, history or tool results. Its inputs today: the owner's message, the repository names, the shareable preferences (a file a job can write). | HS `agent/assistant/cleanroom.py:1-13` |
| Quiet hours | The admission check knows quiet hours (`is_quiet`). | HS `bridge/admission.py:21-23`, `:112-114` |
| Learning today | Design only: 3 approvals on 3 days move a (kind, repo) from level 3 to 2; 10 of 10 matches turn a question kind on; a rule expires after 90 days. | `calm-workflow-2026-12-10.md:273`, `:306-308`; HS row 135 |
| Root | The phone is the sudo broker (K row 36, held); root runs only a copy of the approved commit from a root-only folder (HS decision 14, row 158, held). | `calm-workflow-2026-12-10.md:527-547`; HS `passoff/158-*.md:23` |

### 1.1 Findings that change the plan

- **F1. Jobs started by Kessik today do not have the bridge's safety settings.** The direct path (`JobStart.swift:18-20`) sets no permission mode and no deny rules, and runs in the main checkout with no sandbox. If the mini's Claude Code starts terminal sessions in auto mode (as section 11 of the calm design records), a model classifier already approves prompts in those jobs. Separately, every job inherits the user allow list (push and release rules among them). These are two faults. A permission mode decides only what happens to a call that no rule matches; it removes no allow rule [B2]. Row K-0 fixes the mode half: `--permission-mode manual` and `disableAutoMode` in the job settings. Row K-0b fixes the allow-list half after proof P7, by starting with no `user` settings source plus deny rules for push, release and `sudo` as a second layer. A Bash deny is not a boundary (`calm-workflow-2026-12-10.md:71`), so the real close is the bridge start (HS 173, then K 12).
- **F2. `default` is not a listed permission mode in 2.1.345.** `claude --help` lists `acceptEdits`, `auto`, `bypassPermissions`, `manual`, `dontAsk`, `plan`. `--permission-mode default` is still accepted (a bogus value is refused with the list; the review confirmed both `default` and `manual` pass), so `bridge/start.py:586` works today, but `default` can go without notice. New rows write `manual`; the bridge template check (`start.py:429`) and start command move to `manual` when the docs confirm the rename (proof P8).
- **F3. `--setting-sources` exists** (`claude --help`: "Comma-separated list of setting sources to load (user, project, local)"; a bogus value is refused, an empty value passes the parser). `calm-workflow` 2.3 records that `--settings` cannot remove a user allow rule. Starting a job with an empty source list leaves only `--settings` and managed settings. Proof P7 confirms what else stops loading.
- **F4. The job event throws the question away** (`job-event.sh:8`). Today nothing on the mini knows what a waiting job asks, except the pane. The structured path needs HS 108's hook programs; the first row reads the pane.
- **F5. "10 of 10" is weak evidence.** Its 95 percent Wilson lower bound is 0.722 (computed: 25 of 25 gives 0.867, 35 of 35 gives 0.901, 59 of 60 gives 0.911). Question 8 replaces it with risk-graded gates.
- **F6. Every signature already needs Face ID** (owner decision 10, K row 102, HS row 199, now landed). So "a tap" in this document means "a tap and Face ID" whenever a signature is involved. Question 3 says where no signature is needed at all.
- **F7. The bridge refuses the library and claude-home as job repositories, but not home-server or Kessik** (`start.py:79`) [B5]. Those two hold the bridge, the hooks, the classifier and the consent surface. Section 12.1 puts them, with the config repositories, on a protected list.

## 2. The shape of the system

### 2.1 Roles

| Role | Who | Sees | May do | May never do |
|---|---|---|---|---|
| Perceive | Hook programs in the job (HS 108), as the owner, outside the sandbox | The hook input (question, tool and its input) | Write the full input to the bridge's private state; write a public question file for choices | Decide anything, except the deterministic class check of HS-D |
| Predict | The agent (user `agent`, local models) | The question and shareable preferences only (calm 2.5); never permission requests | Write an index-only prediction file | Write text that reaches a job; see the owner's answer before predicting |
| Decide | The bridge (as the owner, LaunchAgent) and its PreToolUse hook program | Its own ledger, the policy, the signed promotions | Compute the level of an act from code floors, policy and signed learned state | Lower a floor; read model text as a decision; trust an unsigned ledger row as a promotion |
| Consent | Kessik, with the owner | The card the bridge data draws | Sign (Face ID) a permission allow, a promotion, a stakes value, a release | Be driven by model text: card labels come from bridge data |
| Act | The bridge | | Send a decision to a hook, a checked line to a pane, start, land, release, upload | Act on an unsigned request at level 3 or more |
| Record | The bridge ledger (`ledger.db` in the 0700 state folder) and the root-owned epoch counters | Every request, prediction, decision, use and outcome | Append; raise an epoch through the root helper | Be written by the agent or a job (the folder is in every job's `denyRead`, `start.py:92`, `:115`); lower an epoch |

### 2.2 Four surfaces where the owner answers a job

| Surface | Example | How it is answered for the owner today | Path after this scope | Can become autonomous |
|---|---|---|---|---|
| S1. Choice question (`AskUserQuestion`) | "SwiftUI or UIKit?" | In the terminal | Card with the options; tap sends the index to the bridge, the PreToolUse hook returns it (calm 2.5) | Yes: the matcher's index, per question tag, after its class passes the gate and the owner signs the evidence set |
| S2. Plain question in Claude's reply | "Should I also update the tests?" | In the terminal | Card with the last message; the owner's typed line reaches the pane through the checked send | No. Only an owner-adopted draft (question 4) |
| S3. Permission prompt | "Bash: xcodebuild test ..." | In the terminal | Card with the tool and its exact input from the hook; Allow (Face ID) or Deny | Only as a promoted class that the bridge PreToolUse hook decides at call time (question 9) |
| S4. Bridge action after the job | Land, store upload | A signed tap | Same card flow | Yes, per (project, kind), within the floors, the never list and the protected list |

### 2.3 The evidence rule

> A decision counts toward a gate only when the owner's signature covers it. Evidence that any other party can write may only lower autonomy. [B3]

Covered decisions: a decision with its own verified signature (`signature.py:408`), or an unsigned decision (a choice index, a Deny) that is listed in the evidence set of a promotion the owner signed (section 10.4). The promotion card lists the cases, so the signature is the owner saying "these were my answers". Uncovered evidence: mail, board files and git history (jobs commit as the owner, so authorship proves nothing), job output, the agent's own store, an unsigned receipt, and every file in the library. The owner keeps the stakes of each project in the library (Q-C, answered); because a job can write the library, a library value has effect only through a promotion signature that binds it and a card that shows it (section 10.4) [R2-N9]. The rule is enforced by type: an uncovered signal enters the trust computation only through a fixed list of "hold" and "freeze" effects, and the computation has no code path that turns a signal into a promotion or a lower cap.

## 3. Question 1: how the mini reads what a waiting job asks

| Option | How | Strength | Weakness |
|---|---|---|---|
| 1a. Hooks (HS 108) | PreToolUse on `AskUserQuestion` writes the questions; PermissionRequest writes the tool and its input; the Stop hook keeps `last_assistant_message` in the bridge's private state | Structured, exact, no screen parsing; the permission card can show the exact command | Needs HS 108, which waits on HS 106 (done) and HS 173 (open, waits on owner steps) |
| 1b. Pane reading (Kessik) | `tmux capture-pane` over the admin login, inside the one send script of question 2, ANSI removed, the bottom block classified | Works with every job running today; no server change; the same view the owner gets in the terminal | Screen text; a job can print text that looks like a dialog; the job can leave the idle state with no input (B1) |
| 1c. Transcript file | Read the session's JSONL under `~/.claude/projects/` | Full history | Format is not a public contract; the transcript can hold anything the job read |

**Recommendation: 1b now for plain questions only (row K-A), 1a as the lasting path (HS 108, K 13), never 1c.** The 1b classifier is strict and fails closed [B1]: it returns `idle-empty` only when the bottom block is Claude Code's idle input box, the box holds no text, and there is no spinner line and no dialog, question, survey, usage-limit, update or other menu on the screen. Everything else is `unknown`, and `unknown` shows the text and the terminal link only. A permission dialog seen in the pane never gets buttons in 1b, because a job can print a fake dialog whose option order differs.

How it shows in the chat. The question is a card that Kessik draws from bridge or pane data, never a message that the model writes. The model may say one line ("Job 12 asks you a question") and attach the job reference, as item 187's `View:` line does (HS `brain.py:52`). Card contents:

- S1: the question text, the options as rows, a reply field ("Other").
- S2: the last message of the job (bridge private state in 1a; pane block in 1b), a reply field, "Open the terminal".
- S3: the tool name, the full tool input with control and invisible characters made visible (section 5), the working folder, Allow, Deny, "Answer on the Mac". No "do not ask again" option.

The agent reads the question only if the owner asks it about the job, and then the topic takes `job_output` taint (calm 2.2), so `remember` and `propose_handoff` leave the topic (`brain.py:88-92`).

## 4. Question 2: how the owner's reply reaches the job

The line that holds: the job receives the owner's own words or the owner's own choice, never text the model wrote.

| Option | Path | Holds the line | Verdict |
|---|---|---|---|
| 2a. Agent relays | The owner types in the chat; the agent passes the text to the bridge | No. The model sits on the path and can change the text; an injection in the topic can rewrite it | Rejected |
| 2b. Fixed verb, verbatim text | Kessik sends the owner's composer text to `bridge reply` (or, in K-A, to the send script) over the admin login; the agent gets a copy for context | Yes. The model never touches the bytes | Recommended for S2 |
| 2c. Fixed verb, option index only | Kessik sends `{request_id, option}`; the bridge maps the index to the label from its own private copy of the hook input | Yes, and stronger: no free text at all | Recommended for S1 and S3 |

**Recommendation: 2c for choices and permission prompts, 2b for plain questions, 2a never.**

### 4.1 The checked send (K-A, and HS 108's `reply`) [B1]

The danger is a real idle box that becomes a real dialog between the read and the keys. In a Claude Code dialog, Enter confirms the option under the cursor and a digit selects an option by number (from the product as known at 2.1.x, not tested here: proof P11). So the send must never be several network calls. It is one script that runs on the Mac in one `link.run`, with a hard deadline of 150 ms from the read at step 3 to the Enter at step 6 [R2-N1]:

1. Just before the script, Kessik asks for the job list again, so `last_event` is as fresh as it can be; the script runs only when it is `stop`.
2. Identity. The session `job-N` has exactly one window and one pane. The script takes the pane's `#{pane_pid}`, reads that process's executable path, and requires it to lie in the folder that holds the installed Claude Code versions; it does not trust `#{pane_current_command}`, which shows a version number for the installed program [R2-N3]. The script sends only to the pane id it read, never to `=job-N:`. A split pane or another program is refused.
3. Read the pane; the classifier must return `idle-empty`. It returns `unknown` when any background task or background agent indicator is on the screen, because a background agent can raise a dialog with no spinner on the main line [R2-N1].
4. `tmux send-keys -t <pane id> -l -- <text>`.
5. Read the pane again. The whole idle state must hold again: no spinner, no dialog, no menu, no background indicator, and the input box holds exactly the sent text [R2-N1].
6. Only then, and only inside the deadline, send `Enter`. If step 5 fails because the screen is no longer the idle box (a dialog, a menu, another program), the script sends no key at all and reports "not sent, open the terminal". It clears with backspaces only when the screen is still the idle box and the box holds a prefix of the sent text, and past the deadline it clears the same way and reports "not sent" [R2-N2].
7. The script ignores a hang-up so its clean-up always runs. If the link drops after Enter and before the script's "sent" line arrives, Kessik shows "not confirmed, check the job", not "not sent" [R2-N4].

Text rules:

- One line, 1 to 2000 characters, trimmed, not empty. Refused: Unicode categories Cc, Cf, Zl, Zp, Cs, Co and Cn (this covers C1 controls, ESC, U+2028, U+2029, U+0085 and the direction overrides) [N5].
- A leading `/`, `!`, `#` or `&` is refused (slash command, bash mode, memory, background), with the one exception of HS 202's fixed `/model` verb, which is its own verb.
- Cases where a literal send is not verbatim, each a test of K-A [N6, R2-N4]: a trailing `;` (tmux reads it as a separator, so it is sent as `\;`), a trailing `\` (Enter becomes a line break), an `@` (opens the file picker, where Enter picks a file), a box in vim normal mode (a user setting that direct jobs inherit until K-0b), and a line long enough to turn into the paste placeholder in the input box. The echo check of step 5 catches each; the test proves it.
- Logged as `job-reply` with the job, the length and a hash, never the text (the bridge log keeps no content, `owned.py:113-115`).

The residual, stated plainly [B1, R2-N1]: the text is typed at step 4 after the check at step 3, and Enter follows the check at step 5, so a dialog that opens inside either gap would receive keys. A permission or question dialog needs a model turn, and a turn shows a spinner on the screen for at least one model round trip before any tool call. With the whole idle state checked at steps 3 and 5, background indicators treated as `unknown`, and the 150 ms deadline, a dialog would need a turn to start and reach a tool call inside 150 ms, which the product cannot do. Proof P11 checks this with fault injection. If P11 fails, K-A ships only for jobs that ask for nothing (after HS-D, in `dontAsk` mode) or waits for HS 108. HS 108 closes the gap for good: the PermissionRequest and PreToolUse hook programs wait on a per-job lock that `bridge reply` holds for the length of a send (at most 5 seconds, well under the hook timeout of 600 seconds, R2-N5), so no dialog can open during one (note in section 14.3).

Signature. A plain reply and a choice index need no signature to be delivered. The party that could forge one would need the admin login or the owner's tmux socket, which already allows typing into the pane, and the sandboxed bridge-started job can reach neither (`start.py` template: `allowUnsandboxedCommands` false, network off). Calm 2.4 reaches the same answer for choices. An unsigned choice never counts as evidence on its own: it counts only once a signed promotion covers it (section 2.3) [B3].

## 5. Question 3: permission prompts

The binding rule: the agent never approves on its own, and a chip never approves.

**Recommendation.** The permission card (S3) is drawn by Kessik from the bridge's private copy of the hook input (calm 2.4: permission requests never enter the shared spool, so the agent never sees them). Its controls:

| Control | Effect | Signature |
|---|---|---|
| Allow | The bridge returns `allow` for this one request | Yes: kind `permission-allow`, target `job-N:<request id>:<full SHA-256 of the tool input>`, Face ID (level 3, `kinds.py:39`) [N7]. Binding the hash means a signature cannot approve a different command under the same request id |
| Deny | The bridge returns `deny` with reason "The owner denied this." | **Recommended: no signature.** A forged deny only stops one call, as `breaker on` only stops things (`bridge/cli.py:83-84`). Today `permission-deny` is fixed at level 3 (`kinds.py:40`); HS 108 lowers it |
| Answer on the Mac | Releases the hook with no decision; the dialog shows in the pane | No |
| Allow, and learn this | Allow once (signed), and mark the request's class as a candidate for that project (question 8) | Same as Allow; learning is a separate, later signed promotion |

What the card shows must be all of what the signature covers [N7]: the full tool input, with control, zero-width and direction characters drawn as visible escapes. Above a length limit (4000 characters) the card offers only "Answer on the Mac" and Deny.

Never offered: Claude Code's "do not ask again" choice. It writes a user-level allow rule that every later job inherits (`calm-workflow-2026-12-10.md:653`). Lasting allows come only from promoted classes (question 9).

Which prompts still need Face ID: every Allow, every promotion of a class, every release and upload while it is not autonomous, breaker off, and every level 4 act. No Face ID: Deny, Stop, a choice index, a plain reply, opening a place, turning a class off.

Voice never approves, and a quick-reply chip never approves: the Allow control is a card button drawn from bridge data, and its Face ID prompt is on the phone. In voice mode the card stays on screen (K row 70).

## 6. Question 4: may the agent draft a free-text reply for the owner to edit and send?

| Option | Effect on the line "never text the model wrote" | Privacy |
|---|---|---|
| 4a. No drafts | Holds exactly | No risk |
| 4b. Draft in the composer, the owner edits or adopts, then sends | Holds in the sense that matters: the job gets only text the owner chose to send | A main-model draft could copy a fact or mail into a cloud job |
| 4c. Draft by the clean-room writer, shown above the composer; a tap copies it into the composer | Same as 4b, and the owner sees the draft before it is in the field | The writer sees only the job's question and the shareable preferences, so no fact, mail or calendar text can enter the job |

**Recommendation: 4c, in untainted topics only, after HS 108.** Two inputs of that writer are untrusted [N8]: the job's question is text from a cloud job, and the preferences export is a file a job can write (`cleanroom.py:11-13`). Neither can leak private data (the writer sees none), but either can steer the draft. What holds the line is the owner's adoption: the Send button sends whatever is in the composer, so the owner's tap adopts the text. The draft passes `check_task`-style rules, `personal_warnings` and the canary scan, as task text does. A drafted reply never counts as evidence for any class. A draft is never sent by a timer, by voice or by a chip. The ledger records "drafted, edited" or "drafted, sent as is".

## 7. Question 5: can a tainted chat carry a job answer?

**Recommendation: yes for the owner's own words and choices; no for anything the model writes.** In a topic tainted by mail, calendar, a shared file or job output:

- The question card shows and works: its controls send the owner's choice (2c) or the owner's typed text (2b), and the card is drawn from bridge data, so the taint cannot reach the job through it.
- No draft (question 4), no suggestion chip that holds an answer, no `Choices:` line about the job.
- The matcher never runs inside a chat topic in any case: it is its own call with the question and the shareable preferences only (calm 2.5).
- A reply that the owner typed in a tainted topic is marked `tainted_topic: true` in the ledger. It is still the owner's decision, and it counts only when a signed promotion covers it, as every unsigned case does.

The risk this leaves: a mail can persuade the owner, as any text can. The card shows the job's own question next to the reply field, so the owner answers the job, not the mail.

## 8. Question 6: what "Answer" does, and what the activity sheet shows

**Recommendation.**

- "Answer" on a waiting job card scrolls the chat to that job's question card and focuses its reply field, with a "Replying to job N" pill above the composer and an x to leave. If the chat has no question card for the job yet, it inserts the card at the end of the chat.
- Before HS 108 lands, "Answer" opens the activity sheet in its answer state (row K-A): the job's last message from the pane, the reply field only when the pane is `idle-empty`, and the quiet "Open the terminal" link.
- The activity sheet shows: the state line ("Waits for your answer", "Asks for permission", "Working"); the question in at most 4 lines with "Answer in chat"; for a permission prompt, the tool and command in one line; the last autonomous act on this job, if any, with Undo where one exists; and the quiet terminal link. This answers item 104's open question: "Answer" does not open the terminal.

## 9. Question 7: rows

Section 14 lists them, with tiers, files and waits, the notes for existing rows, and the smallest first row.

## 10. Question 8: the learned-judgment model

### 10.1 Records

The bridge keeps one SQLite file in its state folder, `ledger.db` (mode 0600, in the folder that every job's sandbox denies, `start.py:92`, `:115`). Append-only tables; each row carries `prev_hash` and `hash` (SHA-256 over the row and the previous hash). The bridge log stays as the plain line log.

| Table | One row per | Key fields |
|---|---|---|
| `requests` | Question, prompt or bridge act that needs a decision | `id`, `job`, `project` (main checkout folder id, as `policy.tier_at`), `surface` (S1 to S4), `class`, `tag` (S1 question tag), `input_hash`, `opened_at`, `taint` (of the chat topic, when the card was shown in one) |
| `predictions` | Predictor output for a request | `request_id`, `predictor` (`matcher`, `class`, `policy`), `predictor_version`, `answer` (index, allow or deny, act or hold, or `none`), `made_at`. Accepted only while the request is open and before any decision row exists for it |
| `decisions` | Who decided | `request_id`, `actor` (`owner`, `class`, `autonomy`), `answer`, `key_fingerprint`, `nonce` and the stored signed payload when signed, `decided_at`, `latency_s` |
| `uses` | Each call a promoted class allowed at call time [B4] | `job`, `project`, `class`, `input_hash`, `promotion_id`, `at` |
| `outcomes` | Later truth about a decision or use | `request_id` or `use_id`, `kind` (`kept`, `undone`, `corrected`, `reverted`, `gate_failed`), `at`, `source` (`owner` signed, `bridge` computed) |
| `promotions` | A signed promotion or stakes value [B3] | the stored signed payload bytes, the bound values (section 10.4), `state` (`on`, `off`, `expired`) |
| `signals` | Caution signal from uncovered evidence | `project`, `signal` (fixed list), `source` (`mail`, `board`, `git`, `job`), `effect` (`hold`, `freeze`), `at`, `expires_at` |

Commit before reveal. A prediction counts only when its row was written before the decision row for the same request. Predictions for a decided request are refused. This closes the obvious way to fake agreement.

The epoch [B3, C4]. The hash chain alone shows damage only to a reader who holds an older head, and a process of the owner's user could rebuild it or set a `state` field back to `on`. So each (project, class) and the stakes of each project have an epoch counter that lives in a root-owned file next to the key pin (`/Library/Application Support/home-bridge/epochs`). A small root-owned helper has one verb, increment, reached through one fixed sudoers entry whose arguments are a project id and a class from the code list (the pattern of HS decision 14 and the key pin of HS 159). Nothing can lower a counter: the bridge runs as the owner and the file is root's. Every promotion target includes the current epoch, and a stored promotion verifies only while its epoch equals the counter. Every demotion, expiry, owner switch-off and stakes change calls the increment before anything else; if the increment fails, the bridge trips the breaker. Kessik also keeps the highest epoch it saw per class and warns when the bridge reports a lower one. So a demoted, expired or switched-off class stays off even against a process that runs unsandboxed as the owner and rewrites the ledger. Why this and not the other choice of the review (state the limit and make HS-D wait on K 12): unsandboxed processes of the owner's user exist even after K 12, through the completion gate hole of calm section 1 (hooks run outside the sandbox) until its own row closes it, so a stated limit would hold only on paper; the helper costs one root install step of a kind the owner already runs for the key pin.

### 10.2 Action classes

A fixed taxonomy in code (`bridge/classes.py`), like `kinds.py`: the data can never add a class, and a class with no grade in code is never autonomous [B4]. A deterministic classifier maps each request to one class; anything it cannot place is `other`.

| Surface | Classes (first set) |
|---|---|
| S1 choice | `choice:<tag>`, per project, split by the preamble's question tag; untagged questions are `choice:other`, never autonomous [N2] |
| S3 permission | `bash-build`, `bash-test`, `bash-git-local` (add, commit, branch in the clone), `bash-other`, `other`, `read-outside` (never), and `edit-worktree`, which is held until proof P14 passes [C1] |
| S4 bridge kinds | The kinds in `kinds.py:21-36`: `start-reference`, `start-freetext`, `retry`, `plan`, `stop`, `close-session`, `revert`, `release`, `upload`, plus `land` and `push` when HS 143 adds them |
| S2 plain reply | None: free text is never a class |

Removed from the first set [B4, N13]: `web-fetch` (the domain would be data from the job's request, and WebFetch runs outside the Bash sandbox, so a learned domain is a way out of a job with network off), `bash-package` (it needs network, which the template turns off; it waits for a network design), and `mcp-context7` (the two Context7 tools are already allowed by the template, so there is nothing to learn). A learned class never changes a sandbox setting. A promotion card for a Bash class says that the class runs code the job wrote and that sandboxed Bash can read most of the home folder (only the denied folders are out of reach); before the first Bash class is promoted, HS-D widens the sandbox `denyRead` to the private folders the owner names [R2-N7].

The Bash classifier reads the whole tool input: any field other than the command, its description and its timeout (for example a background flag or a sandbox override) makes the call `other` [R2-N7]. It parses the command with a lexer for the user's real shell (zsh on the mini) and classifies only a single simple command whose program is on a fixed list (`xcodebuild`, `swift`, `make <gate target>`, `npm test`, `git add`, `git commit` and so on), with arguments that stay inside the clone. A pipe, `;`, `&&`, `||`, a trailing `&`, a newline, a subshell, `$()`, backticks, process substitution, a redirect, an environment prefix, a glob or glob qualifier, brace expansion, `~`, `=name`, a path outside the clone, `bash -c`, `env`, `xargs` or a variable expansion makes it `bash-other`. Calm 2.3 records why: a Bash rule is not a boundary (`git -C . push` passes a `git push *` deny). The same classifier produces the evidence and makes the call-time decision (question 9), so the power never differs from what was measured [B4].

The `edit-worktree` class [C1]. The sandbox confines Bash and its children, not the Edit and Write tools: the template needs `Edit(...)` deny rules for that reason (`start.py:94-98`), and `claude --help` names file-tool confinement only for `--restricted`. A hook `allow` for an edit therefore removes the only stop between a job and a file the owner can write, and a job can make a symlink in its clone or swap one in after the hook answers. So `edit-worktree` gets no hook `allow` until proof P14 passes. If P14 shows that Claude Code confines a hook-allowed edit to the working folder with symlinks resolved at the write, the classifier rule is: absolute path, normalized, every component read with `lstat`, no symlink on the way, inside the clone, and never under `.git`, `.claude` or `.mcp.json`. If P14 shows any write outside, the class stays out for good, and unprompted edits come only from a mode where Claude Code itself confines the file tools (`acceptEdits` under Q-D if P14 shows it asks for case (b), or `--restricted` with `--tools`, also tested in P14).

### 10.3 Predictors and shadow mode

| Surface | Predictor | Why |
|---|---|---|
| S1 | The local matcher of HS 109: question and shareable preferences in, `{q, option, preference}` or `none` out, grammar-constrained | Needs language; index-only output keeps text off the path |
| S3 | The class check: "would the class, if on, have allowed this call?" Deterministic, no model | The decision is a policy fact, not language; no model sees a permission request (A5) |
| S4 | A fixed check per kind: gate passed (HS 107), `main_moved` false, diff stat under the class limit, no caution signal | Deterministic and explainable |

Shadow is the default state of every class. In shadow the predictor writes its prediction and the owner decides. Agreement is exact match: same option index (S1, counted only when the matcher gave an answer, not `none`) [N2], same allow or deny (S3), same act or hold (S4). An owner decision that is later undone or corrected (an `outcomes` row) counts as a disagreement for the class that acted.

What the gate measures, stated plainly [N2]: agreement on past requests measures the owner's habit. It does not predict what a steered job does after promotion. The safety after promotion comes from the sandbox, the narrow classes, the protected list, and the check at call time with continued sampling (section 10.4), not from the agreement number.

### 10.4 The gate that makes a class eligible

Counting [N1]: one case per (job, input hash); at most 3 cases per job and 5 per day count; a minimum number of distinct jobs per grade.

| Grade | Classes | Cases (window of the last 60) | Distinct jobs | Distinct days | Wilson 95 percent lower bound | Other conditions |
|---|---|---|---|---|---|---|
| R1, reversible inside the job | `choice:<tag>`, `bash-build`, `bash-test`, `bash-git-local`, and `edit-worktree` only after P14 [C1] | at least 25 | 8 | 5 | 0.85 (25 of 25 gives 0.867) | no disagreement in the last 25 [N4] |
| R2, reversible with work | `retry`, `start-reference`, `land` (merge into the local main, no push), `release` (passion) | at least 35 | 12 | 10 | 0.90 (35 of 35 gives 0.901; 59 of 60 gives 0.911) | no `undone` or `reverted` outcome in the window. `push` is not in the first set of autonomous kinds: the bridge cannot know from git whether a remote is private, so every push stays with the owner [C2] |
| R3, hard to undo | `upload` for a passion project | at least 35 owner approvals with no edit, as R2 [B6] | 12 | 10 | 0.90 | hard preconditions (gate passed, version raised, release notes present, the TestFlight build of the same commit exists) and the confirmed quiet window of section 12.1 |
| Never | section 12.1, and every class with no grade | | | | | no path in code |

Promotion needs the owner's Face ID tap. This is required by the design, not a preference [B3]: without it, an unsigned choice or a changed library file would become power with no person in the path, which section 12.1 forbids. When a class passes, the bridge raises a proposal through the proposals queue (HS 135, K 35). The card states the literal power in plain words, for example "Jobs in this project will run `xcodebuild test` with any arguments inside their clone, with no question. Tests are code the job wrote." It shows distinct sample commands from the evidence, the counted cases, the tier and the stakes, and it flags a tier or stakes value that changed since the first counted case, with the library commit that changed it [B4, R2-N9].

The promotion signature [B3]. Kind `promote`, at level 3 or higher (level 4 for R3). The target is a hash over:

- the project's root commit hash and folder id, the class, the grade;
- the hash of the code rule table for the class (the classifier version);
- the tier and the stakes at that moment (both from the library on origin main, both shown on the card);
- the evidence set hash: the exact counted request ids, answers and input hashes;
- the current epoch of the class (section 10.1) [C4].

The bridge refuses a promotion whose evidence set does not match its ledger. It stores the signed payload bytes and checks them against the pinned key at every use, with no time window (the nonce and window rules of `signature.require` apply at signing; at use, the stored bytes are verified again, the bound values recomputed and the epoch compared with the root-owned counter). A class with no valid stored signature, or with an epoch below the counter, is off. A change in any bound value (a new classifier version after a deploy, a tier or stakes change) turns the class off and raises its epoch, so the owner must sign again.

Demotion is automatic, with no tap: one disagreement on an autonomous act (the owner undoes or corrects it), one `reverted` or `gate_failed` outcome, one caution signal with effect `freeze`, a breaker trip, a bound value change, or 90 days with no case. Each demotion raises the epoch first. Because the decision happens at call time (question 9), a demotion and the breaker take effect on the next call in every running job, not only at the next start [B4]. A demoted class needs the full gate again from zero and a new signature [N3]. The agent says so in one chat line (lines capped, section 10.5).

Measuring after promotion [B4]. A promoted class still sends a sample of its calls to the owner as a normal prompt: the first call of each new job, and each later call with probability 1 in 10, drawn inside the hook from the operating system's random source, so a job cannot count its way to an unsampled call [R2-N6]. Each sampled answer is a case; one disagreement demotes. A class expires after 500 uses or 90 days, whichever comes first, and needs a new signature.

Versioning. Each prediction stores `predictor_version` (model file hash, prompt hash, preference set hash). A new version starts its own count; the old record stays for audit. A replay check runs a new matcher version over the stored S1 requests offline before it may predict live, and reports the agreement it would have had.

Limits that hold even when a class is on, checked at call time: the class is in the job's signed start set and is on now, so a class promoted after the start never applies to that job [R2-N8]; at most 3 autonomous answers per job (calm 2.5); at most 20 autonomous acts per day across all projects; none while the breaker is on; none in a protected repository; and none for a project with an open owner's-call question on its board (section 10.5).

Pooling. A new project starts with no autonomy in any class. Tier and stakes act only as caps: a `team` project can never pass `land` or `push`; a `shared` project follows `autonomy.md:25-35`. Agreement is not borrowed between projects, because the owner said trust differs by project.

### 10.5 Evidence sources and the privacy boundary

| Source | What it gives | Who reads it | Can raise autonomy | Privacy |
|---|---|---|---|---|
| The bridge ledger | Owner decisions; outcomes; uses | Bridge | Yes, for decisions covered by a signature (section 2.3) | Holds hashes, classes and indexes, never prompt or reply text |
| Kessik chat decisions | Card approvals, rejections, tier edits (`jobs.py:22-52`) | Agent store, exported as counts per repo to the bridge | No, until they flow through signed bridge verbs (K 12 moves starts there) | Counts only cross users |
| Stakes | `passion` or `paid` per project | Bridge, from the "Stakes" section of `projects.md` in the owner's private library, on origin main (Q-C, answered) | Caps only. The value has effect only through a promotion signature that binds it, on a card that shows it and flags a change; a stakes change raises the epoch of every class of the project. A project not on the list counts as paid [R2-N9] | The project names stay in the private library |
| `projects.md` Tier, `autonomy.md` | Tier and the written limits | Bridge, from the library's origin main | No. A job can write the library, so the tier has effect only as stakes do: bound in the promotion signature, shown on the card, flagged when it changed since the first counted case, and a change raises the epoch [R2-N9] | Already the source of tiers |
| Git history | Per project: job commits landed without an owner change in 48 hours, reverts of job commits, gate failures, the owner's commits on files a job just changed | Bridge, from the main checkouts, read only | No: `reverted` and `corrected` outcomes and `hold` signals only | Code metadata, stays on the mini |
| Board items | Open owner's-call questions, HELD rows, "SETTLED AS NO" for the project | Bridge, from the pushed board files | No: an open owner's call on a project gives `hold` on every `choice` class of that project. This is how "a project whose design direction is still open needs the owner" becomes data | Board text is public in some repositories; no content is stored, only the count |
| Mail | Signals such as a store rejection, a customer report, a payment notice, a security report, named to a project from a fixed list | The agent, with the local model only, in a call with no tools; output is a fixed enum per project | No: only `hold` or `freeze`, and a `paid` stakes suggestion | Mail text never leaves the agent user; the bridge gets `{project, signal}` from an enum through the spool with the exact-key rules of `spool.py` |
| The owner's own Claude Code sessions | How the owner answers prompts in the terminal | Not used in this scope | | The transcript format is not a public contract and holds whatever a session read (not verified) |

Caution signals are also a way to stop the system [N9]: a mail sender can freeze a class at will. That is the safe direction, but it must not flood the chat. Chat lines for demotions are capped at 3 a day, and a `freeze` from mail expires after 7 days unless the owner confirms it.

Mail goes only to local models, as the session rules require: the signal call runs on the mini's own model server, and its output carries no text.

## 11. Question 9: Claude Code's own controls first

Checked with `claude --help`, version 2.1.345 (Context7 not present):

| Control | What it gives | Use here |
|---|---|---|
| `--permission-mode` | `acceptEdits`, `auto`, `bypassPermissions`, `manual`, `dontAsk`, `plan` (and `default`, accepted, not listed, F2) | `manual` for every job (K-0 now; the bridge after P8). `acceptEdits` only for bridge-started jobs in a clone with the `denyWrite` fix below, never on the direct path (Q-D) [N10]. `dontAsk` for unattended runs after proof P6: anything not allowed is refused instead of asked. Never `auto` (a model classifier approves, against the binding rule; calm section 11 disables it) and never `bypassPermissions` |
| `permissions.allow`, `--allowedTools` | Static tool rules that need no prompt | Not the recommended carrier for learned classes [B4]: Claude Code's own matcher would grant more than the classifier measured, a static rule cannot be withdrawn from a running job, and its uses are not recorded. Fallback only, with the conditions below |
| `permissions.deny`, `--disallowedTools` | Rules that always refuse | The template's deny list stays (`start.py:416-454`); a deny beats any allow, including a hook allow (proof P12) |
| `--setting-sources` | Which settings files load (user, project, local) | Start bridge jobs with an empty list, so only `--settings` and managed settings load: no job-writable settings source [B4]. Start direct jobs without `user` in K-0b. Proof P7 |
| `--tools`, `--restricted` | Which built-in tools exist | Not needed for build jobs; `--restricted` fits a read-only `plan` job later |
| `--effort` | Thinking level | HS 201, unchanged |
| Hooks: PreToolUse, PermissionRequest | Decide a call from outside | PreToolUse: the call-time class decision (below). PermissionRequest: the owner's live answer (HS 108). Never a model's |

**Recommendation: a promoted class is applied by the bridge's PreToolUse hook program at call time** [B4]. The job's PreToolUse hook (bridge code, already required by the template, `start.py:116`) gets the exact tool input. It takes the job number and the project from the bridge's own job record (the `{N}` in the hook command), never from the `cwd` field of the hook input, which a job can change [C2]. It classifies the input with the same classifier that produced the evidence, checks that the class is in the job's signed start set and on now by its stored signature and epoch (section 10.4), checks the breaker, the caps, the signals and the protected list at that moment, writes a `uses` row, and returns `allow`. In every other case it returns nothing, and the normal prompt follows. No model is involved, so rule A5 holds: a deterministic program applies what the owner promoted. This closes the matcher gap, makes demotion and the breaker immediate for running jobs, and records each use. It depends on proof P12 (a PreToolUse `allow` for Bash is honoured in an interactive session and does not override a deny) and, for `edit-worktree`, on P14 [C1].

How the hook fails [R2-N5]. The design fails closed only if these hold, and HS-D tests each: the hook prints `allow` only after the `uses` row is committed; the cap check and the insert are one SQLite transaction under an immediate lock, because parallel tool calls run parallel hooks; any exception, timeout, locked database, unreadable pin, failed epoch read or failed signature check prints nothing and exits 0; the hook never exits with a code or text that Claude Code could read as a decision; and the hook finishes well inside its timeout. P12 covers a hook that crashes, times out or prints broken JSON: the result is the normal dialog in `manual` and a refusal in `dontAsk`, never a run.

Fallback, only if P12 fails: static rule strings built so that the strict classifier accepts every input the string can match, tested with a generated set (proof P9); uses recorded through a `PostToolUse` hook; the scope then says that demotion and the breaker act at the next start, and a freeze stops the running jobs of the project.

Job-written settings [B4]. Both `project` and `local` settings files live in the clone, and a script that a learned `bash-build` or `bash-test` class runs can write them; a committed `.claude/settings.json` reaches the next clone after a land, and hooks from a settings file run outside the sandbox. So: an empty `--setting-sources` for bridge jobs, and `sandbox.filesystem.denyWrite` for `.claude` and `.mcp.json` in the clone, added to the claude-home template and required by `check_template`.

What the owner signs at start [B4, R2-N8]. The signed start target (`start.py:314-321`) gains the hash of the promoted classes, with their epochs, that the job will be decided under. The hook allows only a class that is in that set and still on. Kessik builds the same target, so the start card must show those classes in plain words, or the owner signs a hash of something the card never showed. Row K-G covers this (or it folds into K 12).

**Owner's call (Q-D in section 12.3):** `acceptEdits` by default for own-tier bridge jobs, before any learning. The item's "Not in scope" excludes "changing what a job may do without a prompt", and this changes it, so only the owner can open it.

## 12. Question 10: what never becomes autonomous, and how the owner audits and undoes

### 12.1 The never list (in code, no data can change it)

| Act | Why | Owner answer |
|---|---|---|
| Spend money, any purchase, any paid plan change | Owner answer: money never becomes autonomous | Given, 2026-12-10 |
| Fill a credential, read a secret value, run anything as root | Section 12.2: owner's call, recommendation narrow paths only | Open |
| Any class or kind in a protected repository: home-server, Kessik, claude-home, the library, and the repository of any tool the bridge or the hooks run [B5, C2] | They hold the bridge, the hooks, the classifier, the consent surface and the policy. A build of Kessik that no person read would reach the phone that draws every card | This design. A fixed list in `classes.py` of root commit hashes, checked with `git rev-list --max-parents=0` on the job's main checkout at start and at every hook decision that would allow, with the folder id as a second match, so a clone, a worktree, a rename or a restore is still recognized. Fail closed: if any entry cannot be resolved on this Mac, no class and no kind is autonomous in any project, and bridge status says why. The HS-C self-test covers a moved checkout and a second clone |
| Any push to a remote [C2] | Visibility is a fact of the host, not of git, so the bridge cannot tell a private remote from a public one; a revert does not unpublish, and a sandboxed job can read most of the home folder (only two folders are denied, `start.py:115`). Every push stays with the owner. A later row may add private pushes only with a signed mark per project remote and the host's own answer at push time, where any error, a changed URL or a missing mark means public | This design |
| Reads outside the job's clone through the Read tool (`read-outside`) [B4, R2-N7] | Moves files of the mini into a cloud session. Sandboxed Bash can still read most of the home folder; a Bash class card says so, and HS-D widens `denyRead` before the first Bash promotion | This design |
| Any change to a sandbox setting, and every class with no grade in code [B4] | The sandbox is the boundary that makes learned classes safe | This design |
| Store submission for a paid project, and for any project not on the passion side of the library's Stakes list | Owner answer; a project not on the list counts as paid | Given |
| Send a message as the owner (mail, iMessage, a post) | Runbook 4.6: drafts only | Existing rule |
| Delete what git cannot restore: force push, history rewrite on a pushed branch, branch delete with unmerged work, database drop, file delete outside a clone | `autonomy.md:22-23` lists them as "ask first" even for own projects | Existing rule |
| Change keys, the pin, the policy file, permissions, the breaker (off), taint rules, the sandbox template | They are the safety system | Existing rule (agent places 4.4 deny list) |
| Promote any class, or widen any autonomy | The owner's signature is the only source of more power [B3] | This design |
| Answer a live permission prompt as a model | Review A5 | Existing rule |
| Any act on a `team` project beyond what `autonomy.md:37-40` allows | Other people see it | Existing rule |
| Class `other`, `bash-other`, `choice:other`, an S2 plain reply | Not classifiable, or free text | This design |

Store submission for a passion project may become autonomous (owner answer), at grade R3, only with a confirmed quiet window [B6]:

1. The bridge posts "Submitting version X (build B, commit C) of <project> in 30 minutes. Cancel?" with one Cancel button (no signature, it only stops). The window starts only on a signed display receipt [C3]: a signature over (notice id, project, version, build, commit, time) by a separate Secure Enclave key that needs an unlocked device and no biometry, pinned in the root-owned pin with its own `use` word, `receipt`, and accepted for the kind `window-receipt` only. Kessik signs it only while its scene is active in the foreground with the notice card on screen, never from a notification handler or a background wake. The notice id is single use. The receipt verb is CLI only; an answer file in the spool that names a receipt trips the breaker, as a permission answer does (`bridge/daemon.py:226-233`). With no receipt the act waits, and after 4 hours it becomes a normal signed card. This key differs from the retired tap key (K 102): it signs one kind that can only start a window the owner can still cancel, and the pin refuses it for every other kind.
2. Never inside the quiet hours that admission knows (`admission.py:112-114`); a window that would reach them waits for the morning.
3. At the end of the window the bridge checks every precondition again, the class state and its signature, the breaker and the signals, and acts only on the commit and build hash that the notice named. Any change restarts the window with a new notice.
4. A bridge restart or a lost phone link during the window restarts it.
5. At most one autonomous submission per project per day. The store setting is manual release: the submission never reaches users by itself, and a person still makes the last step.

**Owner's call (Q-E):** the length of the window. The recommended answer for a first version is no autonomous submission at all until the signed display receipt and its key exist (rows K-H and HS-G) [C3].

### 12.2 Passwords and sudo

**Owner's call (Q-A).** The owner is willing to let the agent fill in passwords and run sudo. The board session disagreed. The facts:

- The agent reads untrusted text all day: mail, calendar invites, shared files, job output. A local model does not remove prompt injection; it only keeps the text on the mini.
- With a general password or root power, one successful injection can read every secret, remove the `agent` user isolation (runbook 8.1: `/Users/agent` is 0700, so only root crosses it), turn off the privacy boundary, rewrite the bridge, the pin file, the ledger and the epoch file, and hide its own trace. Root can rewrite the audit log, so the agent's own log cannot prove or undo a root act.
- A job can draw a fake `sudo` prompt in its pane, and a real `sudo` in a pane leaves a ticket the job can reuse (calm 9).

Options:

| Option | What the agent can do | What an injection could do | Undo |
|---|---|---|---|
| A1. General power: the agent holds the passwords and the sudo password | Anything | Anything, including erase the evidence | None reliable |
| A2. Named root commands through the root-owned export (HS decision 14, rows 158 and 186; K row 36) | Ask for one fixed command at one commit; root runs the copy of that commit after the owner's Face ID; the password stays in the phone's Keychain | Ask for a listed command at a commit; the owner sees the command and the commit on the card | The command's own reverse, by the same path |
| A3. Password manager hand-off per item, approved on the phone | Ask the password manager to fill one named login in a browser; the owner approves the item on the phone; the agent never sees the value | Ask for a fill on a page; the owner sees which site | Change the password |
| A4. Scoped tokens in the keychain for named services (for example an App Store Connect API key limited to uploads, calm 8.6) | Use one token for one service through a bridge verb that reads it; the token never reaches a model or a job | Misuse that one service within the token's scope | Revoke the token |

**Recommendation: A2 for root, A3 for website logins, A4 for service APIs; not A1.** With A2 to A4, a power can become autonomous later through the normal gate only where it is not on the never list: an A4 upload for a passion project is the store submission above. A fill of a password and a root command stay with the owner's Face ID each time.

### 12.3 Owner's calls, all in one place

- **Q-A. Passwords and sudo.** General power (A1) or the narrow paths (A2 to A4)? Recommendation: narrow paths.
- **Q-B is not an open choice** [B3]. Promotion needs one Face ID tap per (project, class), by design. The tap is what binds the unsigned choice answers and the tier and stakes to the owner; without it, a process that can write a choice or a library file could promote a class, which section 12.1 forbids, and four rows of the threat model rely on it. The agent still does the learning; the tap only consents, a few times per project.
- **Q-C. Stakes. Answered by the owner, 2026-12-10.** The owner named the paid projects in the "Stakes" section of `projects.md` in the private library; every other listed project is a passion project, and a project not on the list counts as paid. The names stay out of this public repository. Because a job can write the library, a stakes value takes effect only through a promotion signature that binds it, on a card that shows it, and a change raises the epoch (section 10.4). Row K-F is done by the owner's edit.
- **Q-D. `acceptEdits` for own-tier bridge jobs from day one.** Recommendation: yes, only for bridge-started jobs in their disposable clones with the `.claude` `denyWrite` fix, never on the direct path, where the folder is the main checkout and an edit to a git hook or settings file runs code as the owner [N10].
- **Q-E. The quiet window** before an autonomous store submission. Recommendation: none at all until the signed display receipt exists (a second, no-biometry Secure Enclave key used only for `window-receipt`, signed only with Kessik in the foreground); then 30 minutes with the rules of section 12.1 [C3].

### 12.4 Audit and Undo

A new Kessik page, "Autonomy" (row K-C), reached from the drawer and from every "Done for you" line:

- **Per project:** a list of classes with their state (off, shadow, on, frozen), the agreement line ("31 of 31 over 9 days and 10 jobs, lower bound 0.89"), the reason for the last change, the stakes and the tier from the library, with a flag when either changed, and a switch that only turns a class off (off needs no signature; on is the promotion card).
- **Activity:** every act by `class` or `autonomy` actors, newest first, from the ledger's `decisions` and `uses` rows: time, project, job, class, what was done, the evidence line, and Undo where one exists.
- **Shadow:** the last predictions and whether they matched, so the owner can see the agent learn before it acts.
- **Ledger health:** the epoch check (a warning when an epoch Kessik saw went down) and a warning when the chain head does not descend from the last one seen [C4].
- **Pause all:** the breaker's on switch (exists, `bridge/cli.py:83-84`).

Undo per act:

| Act | Undo | Through |
|---|---|---|
| A choice answer | No undo inside the job; the owner can send a correcting reply. Marking it wrong demotes the class | 2b reply, ledger `corrected` |
| A call a promoted class allowed | Turn the class off (next call asks); revert the job's commits made after it | Ledger; HS 143 `revert` |
| Land (local main, no push) | Revert commit on main | HS 143 |
| Release | A new release that reverts | Owner, or the release kind again |
| Store submission (passion) | Cancel during the window; afterwards, withdraw from review where the store allows it. **Partial**: the card says so [B5] | Quiet window; owner |
| Push to a public remote | Not autonomous. When the owner does it, the card says that a revert does not unpublish [B5] | Owner |

Every autonomous act also sends one quiet chat line, "Done for you: ...", that opens its ledger entry.

## 13. Proofs needed before the rows that depend on them

On the sandbox repository with the `haiku` model, as the existing rows require:

- P1 to P5: as in calm 2.3 (HS 108 owns them).
- P6. `dontAsk` in an interactive tmux session: a call that matches no allow rule is refused, no dialog shows, and the PermissionRequest hook does not fire.
- P7. `--setting-sources` with an empty list and with `project,local`, each with `--settings <job file>`: a `Bash(git push *)` allow in the user settings does not apply; the `--settings` file still loads; hooks from `--settings` still run; and a record of what else stops loading (user hooks, memory files, output style, vim mode) [N12].
- P8. The current docs name of the permission mode that asks (`default` or `manual`), and whether `default` will stay accepted.
- P9. Only for the static-rule fallback: a generated set of near misses for each class rule (`&&`, `|`, `;`, a newline, `$()`, backticks, a redirect, an environment prefix, a path outside the clone) all still ask [N12].
- P10. Pane classifier: a job that prints a fake permission dialog and a fake input box in its output is classified `unknown`, and no reply field shows.
- P11. Dialog keys and the send race [B1, R2-N4]: with a real permission dialog and a real `AskUserQuestion` dialog on screen, record what Enter alone, each digit, a letter, Backspace and a full line of text do. Then fault injection: a test switch pauses the script between steps 3 and 4, and between steps 5 and 6, while a real dialog is raised, and the record shows that no option is selected and no key goes into the dialog. Also run the send against a job that raises a dialog 0.2, 1 and 3 seconds after its Stop, 50 times each, and against a background agent that raises one. Pass: no dialog option is ever selected. A gate of K-A.
- P12. A PreToolUse hook that returns `allow` for a Bash call is honoured in an interactive session without a dialog, and does not override a deny rule [B4]. A hook that crashes, times out or prints broken JSON leads to the normal dialog in `manual` and to a refusal in `dontAsk`, never to a run [R2-N5]. A gate of HS-D.
- P13. K-0's mode: start one direct job on the sandbox repository and read the mode line in its pane; it is the asking mode, not auto [B2]. The gate of K-0.
- P14. File tools after a hook `allow` [C1]: in an interactive session with the job template, a PreToolUse hook returns `allow` for (a) an Edit whose path is outside the clone, (b) an Edit through a symlink in the clone that points outside, (c) the same with the symlink swapped in after the hook answered, (d) an Edit of `<clone>/.git/config` and of a file under `<clone>/.claude`. Record for each whether Claude Code writes, asks or refuses, in `manual`, in `acceptEdits`, and under `--restricted` with `--tools`. A gate of HS-D for `edit-worktree`.

## 14. Rows to write

Numbers are given by the board writer (the next free ones: Kessik 110 and up; home-server 204 and up, since 203 was claimed after this scope was first written). Lanes are left blank for the board writer. "Waits" names rows on the same board unless it says HS or K.

### 14.1 Kessik board

| Row | Title | Tier | Lane | Files | Waits |
|---|---|---|---|---|---|
| K-0 | Start the app's direct jobs in the asking permission mode with auto mode off (closes the mode half of F1 only) [B2] | Light (Haiku 5.5), with proof P13 as its gate | | `Kessik/Features/Assistant/JobStart.swift` (`--permission-mode manual` after `--settings <json>`; `"permissions": {"disableAutoMode": "disable"}` in the settings JSON that `JobStart.settings` builds), `KessikTests/AssistantTests.swift` (the argument test at `:81-90`) | none; file lock with 12 and 107 on `JobStart.swift` |
| K-0b | Start the app's direct jobs without the user settings, and deny push, release and sudo in their settings [B2] | Mechanical (Sonnet 5.5) | | `Kessik/Features/Assistant/JobStart.swift`, `KessikTests/AssistantTests.swift` | K-0, proof P7; file lock with 12 and 107. The row text says a Bash deny is not a boundary and the real close is HS 173 then K 12 |
| K-A | Answer a waiting job's plain question from its sheet, by the one-script checked send [B1, R2-N1 to R2-N4] | Default (Opus 5.5); Deep review of the send path | | new `Kessik/Features/Assistant/JobReply.swift` (the Mac-side script with the 150 ms deadline, the executable path check, the classifier with background indicators, the clear rules, the text rules), `Kessik/Features/Assistant/JobActivitySheet.swift` ("not confirmed" state), `Kessik/SSH/Tmux.swift` (pane id, pid, capture and send-keys commands), new `KessikTests/JobReplyTests.swift` (the N5 and N6 cases and the paste placeholder), `project.yml` | K-0 landed; proofs P10 and P11 (with fault injection) are its gates; file lock with 108 on `project.yml` |
| K-B | "Answer" opens the chat at the job's question | Mechanical (Sonnet 5.5) | | `Kessik/Features/Assistant/ChatView.swift`, `Kessik/Features/Assistant/HandoffCardView.swift`, `Kessik/Features/Assistant/JobActivitySheet.swift`, tests | K-A, 13; file locks with 12 and 19 on `ChatView.swift` |
| K-C | The Autonomy page: state, agreement, activity, ledger health and Undo per project and class | Default (Opus 5.5) | | new `Kessik/Features/Assistant/AutonomyView.swift`, `Kessik/Features/Assistant/BridgeLink.swift`, `Kessik/Features/Assistant/AssistantModels.swift`, new `KessikTests/AutonomyTests.swift`, `project.yml` | HS-A, HS-B; HS 143 for the revert Undo; file lock with 102 on `BridgeLink.swift` and `AssistantModels.swift` [N11] |
| K-D | Promotion, hold and demotion on the proposal card: literal power, samples, the counted cases, Face ID over the bound target [B3, B4] | Default (Opus 5.5); Deep review | | `Kessik/Features/Assistant/ProposalCardView.swift` (row 35's file), `Kessik/Features/Assistant/BridgeLink.swift`, tests | 35, HS-B; file lock with 102 [N11] |
| K-E | Offer a reply draft above the composer for a plain question | Mechanical (Sonnet 5.5) | | `Kessik/Features/Assistant/QuestionCardView.swift` (row 13's file), `Kessik/Features/Assistant/AssistantModels.swift`, tests | 13, HS-F; file lock with 102 on `AssistantModels.swift` [N11] |
| K-F (library) | Mark the paid projects in the Stakes section of `projects.md` | Done by the owner's own edit, 2026-12-10 (Q-C) | | LIB `projects.md` (private) | none |
| K-G | Show the promoted classes on the start card that the owner signs [B4] | Default (Opus 5.5); Deep review | | the start card and target builder of row 12 (`Kessik/Features/Assistant/JobStart.swift` and the approval sheet), tests | HS-D, 12 (or fold into 12) |
| K-H | Show the quiet-window notice in the foreground and sign its display receipt with a no-biometry receipt key [B6, C3] | Default (Opus 5.5); Deep review | | new `Kessik/Features/Assistant/QuietWindowCard.swift`, `Kessik/Features/Assistant/BridgeLink.swift`, the approval key code (a second Enclave key with `use` `receipt`, unlocked-device access, no biometry), notification code, tests (no signature from a background wake or a notification handler) | HS-G, Q-E; file lock with 102 |
| K-I (claude-home) | Deny writes to `.claude` and `.mcp.json` in job clones in the job settings template [B4] | Light (Haiku 5.5) | | CH `jobs/settings.job.json` | none; must land before HS-D, whose template check requires it |

### 14.2 home-server board

| Row | Title | Tier | Lane | Files | Waits |
|---|---|---|---|---|---|
| HS-A | Record every owner decision, prediction, use and outcome in a hash-chained bridge ledger, add the root-owned increment-only epoch helper, and classify requests [B3, C4] | Default (Opus 5.5); Deep review | | new `bridge/ledger.py`, new `bridge/classes.py` (classes, grades, the protected list by root commit), new `bridge/epoch.py`, new `scripts/20-epoch-helper.sh` (the root helper and its one sudoers entry; the owner runs it once with sudo), `bridge/cli.py` (`ledger` and `autonomy` read verbs), `eval/bridge_selftest.py` | none to start (it records signed starts and breaker acts first); the owner's one root install step for the helper before any class can turn on; file lock on `bridge/cli.py` with 173, 185, 194, 202 |
| HS-B | Make classes eligible from measured, independent agreement; verify promotions and their epochs from stored bytes at each use; demote at once by raising the epoch [B3, C4, N1 to N4] | Default (Opus 5.5); Deep review | | new `bridge/trust.py`, `bridge/ledger.py`, `bridge/epoch.py`, `bridge/policy.py`, `eval/bridge_selftest.py` | HS-A, HS-C, 109, 135 |
| HS-C | Add the never list, the protected repository list by root commit (fail closed), stakes from the library's Stakes section, and stakes-based floors [B5, C2] | Default (Opus 5.5); Deep review | | `bridge/kinds.py`, `bridge/classes.py`, `bridge/policy.py`, `eval/bridge_selftest.py` (a moved checkout and a second clone of a protected repository; an unresolvable entry turns all autonomy off) | HS-A. HS 199 has landed, so it is no longer a wait [N11] |
| HS-D | Decide promoted classes at call time in the PreToolUse hook, fail closed, start bridge jobs with no settings source, require `denyWrite` for `.claude`, and widen `denyRead` before the first Bash promotion [B4, C1, R2-N5, R2-N7, R2-N8] | Default (Opus 5.5); Deep review | | `bridge/start.py` (template check, empty `--setting-sources`, the class set with epochs in the start target), new `bridge/classgate.py` (the hook decision, random sampling, one transaction), `bridge/ask_hook.py` (108's file), `eval/bridge_selftest.py` | HS-B, 108, 173, K-I, proofs P7, P12 and P14 (`edit-worktree` stays out until P14 passes); file locks with 201 and 203 on `bridge/start.py`; Kessik row K-G [N11] |
| HS-E | Take caution signals from mail, boards and git (local model, enum only), with capped lines and expiring mail freezes [N9] | Default (Opus 5.5); Deep review | | new `agent/assistant/signals.py`, new `agent/prompts/signals.md`, new `bridge/signals.py`, `bridge/spool.py`, `eval/assistant_selftest.py`, `eval/boundary_selftest.py`, `eval/bridge_selftest.py` | HS-A, HS-B |
| HS-F | Draft a job reply with the clean-room writer [N8] | Default (Opus 5.5); Deep review | | `agent/assistant/cleanroom.py`, new `agent/prompts/reply.md`, `agent/assistant/cli.py`, `eval/assistant_selftest.py`, `eval/boundary_selftest.py` | 108 |
| HS-G | Act alone on a promoted kind, with the confirmed quiet window for hard-to-undo acts [B6, C3] | Default (Opus 5.5); Deep review | | new `bridge/autoact.py`, `bridge/daemon.py`, `bridge/cli.py` (the receipt verb, CLI only), `bridge/signature.py` and `scripts/19-key-pin.sh` (the `receipt` use word, accepted for `window-receipt` only), `eval/bridge_selftest.py` | HS-B, HS-C, 143, 128, Q-A, Q-E; Kessik row K-H; file lock with 203 on `bridge/signature.py` and `scripts/19-key-pin.sh` |

### 14.3 Notes for existing rows (the board writer adds them to the item files)

- **HS 108.** Add a `pending` read verb for Kessik (the permission card's data comes from it, never from the agent). The `reply` verb follows section 4.1: the one-script checked send, the pane identity check, the strict classifier, the text rules; it refuses unless `last_event` is `stop` and no permission request is pending. The PermissionRequest and PreToolUse hook programs wait on a per-job lock that `bridge reply` holds for the length of a send, so no dialog can open during one [B1]. Bind `permission-allow` to the full SHA-256 of the tool input in the target [N7]. Lower `permission-deny` to no signature (`kinds.py`). Never pass a "do not ask again" choice. Write every request and decision to the ledger once HS-A lands.
- **HS 109.** Replace "10 of 10" with HS-B's gate. Store `predictor_version`; refuse a prediction for a decided request (commit before reveal); allow a `none` answer that is not counted. The note on the preferences export (item 101 F6) stands.
- **HS 135.** The proposals queue carries class promotions as one more proposal type, with the bound target of section 10.4; the 3-days rule of calm 2.7 is replaced by HS-B's gate for every kind that HS-B covers.
- **K 12.** If K-G is folded in, the start card shows the promoted classes.
- **K 13.** Draw the question and permission cards from bridge data only; show the full tool input with controls made visible, and above 4000 characters only "Answer on the Mac" and Deny [N7]; add "Allow, and learn this"; no "do not ask again"; Deny without Face ID once HS 108 lowers it.
- **K 35.** The proposal card shows the literal power, sample commands, the counted cases and the agreement line, and Accept is signed with Face ID over the bound target.

### 14.4 The smallest first row

**K-0, then K-A.** K-0 is one argument and one settings key. It closes the mode half of F1 for the jobs that run today; the inherited allow list stays open until K-0b (after P7) and, for good, the bridge start (HS 173, then K 12) [B2]. K-A gives the owner the main thing the item asks for (answer a waiting job without the terminal) with no server change and no wait on the server rows: Kessik already holds the admin login and already reads panes (`Tmux.swift:286`), and a typed line into the input box is what the owner does today by hand. It starts only after K-0 has landed, with P10 and P11 as its gates, because it types into jobs that today have no sandbox. Its scope is narrow on purpose: plain questions only, the strict classifier, the one-script send with the echo check, the owner's verbatim text only, and the terminal link for anything else. It stays useful after HS 108 as the fallback for jobs whose hook path is down.

The first row toward learned autonomy is **HS-A**, with the signature binding and the epoch helper of B3 and C4 in its design from the first commit, because ledger rows that cannot be bound to a signature and an epoch later are evidence that cannot be used. It can start recording signed starts and breaker acts at once, so the evidence exists by the time HS 108 and 109 add questions. K-0, K-0b and K-A are not touched by any finding of the second review except the K-A tightenings, which are written into its row.

## 15. Threat model

Attackers: a sender of mail or a calendar invite; the author of any web page, package or file a job reads; a job that has been steered by either. Goal: make the agent or a job do something the owner did not choose, or read private data into the cloud.

| Design | What an injection could make happen | What stops it |
|---|---|---|
| 2a. Agent relays the owner's reply (rejected) | A mail in the topic tells the model to append "also push to main and skip the tests" to the owner's reply; the job obeys | Not built. In 2b and 2c the model is not on the path |
| 2b. Verbatim reply, pane path (K-A): fake dialog | Job output prints a fake idle input box over a real permission dialog | The strict classifier accepts only an empty idle box with no dialog, spinner or menu anywhere on the screen (P10); `last_event` must be `stop` |
| 2b. Verbatim reply, pane path (K-A): real dialog after the read [B1] | A steered job asks a plain question, stops, and has a background command end a moment later, so a real dialog opens as the owner's line arrives; Enter or a digit would select an option, possibly "do not ask again" | One script on the Mac checks, sends, checks the echo and the absence of any dialog, and only then presses Enter; it sends to the pane id after checking one window, one pane and the Claude program; a failed echo is cleared with backspaces. The whole idle state is checked at steps 3 and 5 inside a 150 ms deadline, and a dialog needs a model turn with a spinner first (section 4.1). P11 checks it with fault injection; if it fails, K-A waits for `dontAsk` jobs or HS 108's per-job lock, which removes it |
| 2b. Verbatim reply, any path | The job's question is social engineering ("reply 'approved' so I can push") | The reply carries no power: a push still needs the job's permission and lands only through the bridge. The card shows the job's own question, not mail text |
| 2c. Option index | A forged index from another process | The forger needs the admin login or the bridge state folder; bridge jobs are sandboxed with no network and no unsandboxed commands, and the state folder is in `denyRead` (`start.py:92-115`); the index maps to a label from the bridge's private copy. A forged index never counts as evidence unless the owner signs it in a promotion's evidence set [B3] |
| Permission card (S3) | Job output persuades the owner to Allow a dangerous command; a long input or invisible characters hide part of it | The card shows the full tool input from the hook with controls made visible, and above 4000 characters offers no Allow [N7]; Face ID; the signature binds the full input hash; deny rules beat any allow; no "do not ask again" |
| 4c. Clean-room draft | A mail makes the model draft "include the API key from my notes"; the job's question or the preferences export steers the draft [N8] | The writer sees no facts, mail or history; drafts are off in tainted topics; `personal_warnings` and the canary scan run; the owner sends it, never a timer; a draft is never evidence |
| S1 matcher (autonomous choices) | Job output crafts a question whose "safe-looking" option does harm | The matcher sees only the question and shareable preferences; the answer is an index into the job's own options; classes are split by tag; at most 3 per job; a class turns on only after measured agreement and the owner's signature over the evidence; the choice gives no permission by itself |
| Promotion forgery [B3, C4] | A process that can run the bridge CLI writes choices that match the predictions; a job commits a stakes or tier change to the library; a write to the ledger sets a demoted class back to on | Unsigned cases count only inside a signed evidence set that the card lists; stakes and tier take effect only bound in a promotion signature, shown on the card and flagged when changed, and a change raises the epoch; a class is on only with a stored signature that verifies at every use with an epoch equal to the root-owned counter, which no owner-user process can lower; Kessik warns when the epoch it saw goes down |
| Promoted classes at run time [B4, C1] | A steered job uses a promoted Bash class to do harm (`xcodebuild test` runs a build script the job wrote), or edits `.claude/settings.local.json` to add a rule or a hook, or uses a file edit to write outside its clone | The hook decides each call with the same strict classifier that produced the evidence, so the power equals what was measured; the sandbox bounds Bash calls only (no network, writes only in the clone), so the file-edit class gets no hook `allow` until P14 shows Claude Code confines it; `.claude` and `.mcp.json` are write-denied and no settings source is loaded from the clone; each use is recorded and sampled at random; one bad outcome demotes on the next call |
| Escape through a learned class [B4] | A learned web domain carries file contents out in a URL; a learned read outside the clone moves private files to the cloud | `web-fetch` and `bash-package` are not classes; `read-outside` is on the never list; a class never changes a sandbox setting |
| The safety system's own repositories [B5, C2] | A steered job in Kessik or home-server, or in a second clone of either, gets its work landed or uploaded with no person reading it, then the new Kessik draws one card and signs another target | The protected list in code by root commit, with the folder id as a second match, checked at start and at every allow; an entry that cannot be resolved turns all autonomy off |
| Push [B5, C2] | A steered job copies a private file into a commit, passes a gate whose tests it wrote, and has it pushed to a public remote | No push is autonomous; the card says that a revert does not unpublish |
| Evidence poisoning | A mail claims "the owner approves all releases"; a job writes board text that looks like owner answers; a job makes many green commits | Uncovered evidence can only hold or freeze (section 2.3); git, board and library text never raise trust; mail output is an enum through the strict spool |
| Freeze flooding [N9] | A sender freezes classes again and again to tire the owner | Demotion lines are capped; a mail freeze expires unless confirmed; the direction is always toward caution |
| Learned bridge kinds (HS-G) | A steered job makes its work look done to trigger an autonomous land | The bridge computes commits, diff stat and the gate itself (calm 2.9); the gate command hash is checked; `main_moved` blocks; caution signals freeze; the never and protected lists cannot be reached |
| Quiet window [B6, C3] | A steered job finishes at night or while the phone is off, so the notice is never seen; an unsandboxed process of the owner's user calls the receipt verb itself; the build changes during the window | The window starts only on a receipt signed by the phone's receipt key while Kessik is in the foreground, a key no process on the Mac holds; the pin accepts that key for `window-receipt` only; never in quiet hours; the act is bound to the named commit and build and re-checked at the end; a restart or lost link restarts the window; at most one per project per day; manual release keeps a person on the last step |
| A1. General password and sudo power (owner's option) | A mail tells the agent to "verify the account" on a look-alike site, or to run a root command that adds a user, reads every secret and rewrites the ledger and the epoch file | Nothing reliable: the model is the last check, and root can erase the evidence. This is why the recommendation is A2 to A4 |
| A2 to A4. Narrow paths | Ask for a root command, a login fill or a token use | The command list and commit are fixed (A2); the owner approves each item on the phone and the agent never sees a value (A3); the token's scope limits the damage and can be revoked (A4) |
| Breaker and pause | An attacker floods requests to tire the owner into tapping | Two rejections in 10 minutes trip the breaker; the breaker and demotions act on the next call of running jobs; the daily cap on autonomous acts; Deny and Stop cost no Face ID |

Residual risks, stated plainly: the owner can still be persuaded by text, as with any interface; the pane path depends on Claude Code's screen layout and relies on the turn-time argument of section 4.1 until HS 108's lock replaces it; the epoch helper and the receipt key add one root install step and one phone key; the agreement gate measures the owner's habit, not a steered job's future, so the sandbox and the call-time checks carry the safety; a steered job can still waste its run inside its sandbox; and the completion gate hole of calm section 1 (hooks run outside the sandbox) remains until its own row closes it.
