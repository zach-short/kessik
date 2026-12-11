# Calm workflow: the job loop, the app and the editions (2026-12-10)

Phase 1 design for the overnight run. It answers sections 4.1 to 4.10 of `overnight-brief-2026-12-10.md`, adjusted by `fable-review-2026-12-10.md` (A1 to A15, B1 to B13). Where the two disagree, the review wins, and this file says so at each place.

Evidence rules. File and line references were checked in the code on 2026-12-10: Kessik at commit d3e756f, home-server at its `main`, the library, claude-home, wk, personal-config and agent-status.nvim on the mini. Claude Code facts come from the official docs at `https://code.claude.com/docs/en/<page>`, fetched on 2026-12-10, latest version in the changelog 2.1.341. Apple facts come from developer.apple.com pages fetched the same day. A claim that could not be checked is marked "not verified" and has a proof step.

Short names: HS is `~/Developer/home-server`, K is the Kessik repository, CH is `~/Developer/zach-short/claude-home`, LIB is `~/Developer/zach-short/library`, the bridge is `com.zach.home-bridge` (section 2.4).

## 1. Decisions in brief

1. Jobs keep running as interactive `claude --remote-control` sessions in tmux, followed by hooks and spool files (approach a). The headless and SDK approaches lose Zach's live view or need an API key.
2. The primary chat is one continuous conversation. The context the local model sees is a topic, not the whole chat. Taint belongs to a topic (A1). Recent chats goes away.
3. Cloud-bound text is written only by a clean-room call that sees Zach's own message, the repo list and shareable preferences (A1). No other path writes text for Claude.
4. A new Zach-side LaunchAgent, the bridge, is the only program that acts on agent requests. It accepts indexes and references, never free text from the agent (A4, A10).
5. No model ever approves a permission prompt (A5). Only static allow rules that Zach reviewed, or Zach himself, approve one.
6. Auto-answers start in shadow mode and stay off until a kind reaches 10 of 10 and Zach turns it on (B3). Auto-starts, auto-answers, credential paths and App Store uploads ship off.
7. Each job runs in its own worktree from a recorded base commit (B1). When it ends, the bridge runs the repository's gate itself and the card shows that result (B2).
8. Two editions from one codebase (brief 4.10 option b): "Kessik" for the App Store and "Kessik Home" for Zach. A build check fails if personal data reaches the public binary.

Evidence that overturned a brief assumption:

- The brief puts the shareable preferences and the policy in `library/policy.json`. The library already has `permissions/policy.json` (the allow rules Zach applies by hand, LIB/permissions/README.md). The action policy gets a different name, `agent-policy.json`, so the two cannot be confused.
- The brief says the gate command comes from personal-config. Neither Kessik nor home-server has a `.personal-config.json` today (checked: no such file in either main checkout), so the completion gate runs nothing there. Row 0 creates them.
- The brief treats the Bash sandbox as a limit on jobs. Hooks run outside the sandbox (sandboxing docs), and the user Stop hook `completion-gate.sh` runs `eval "$gate"` from a file in the repository (CH/hooks/personal-config/completion-gate.sh:261 and :298). A job can change what that gate runs (for example the Makefile in its worktree) and so run code outside the sandbox. The sandbox is a second layer, not a boundary, until row 55 fixes this.
- The brief says `ITSAppUsesNonExemptEncryption: NO` may be right. Kessik links BoringSSL through Citadel (`Citadel/Sources/Citadel/Algorithms/AES.swift:1` imports `CCryptoBoringSSL`), so it uses standard encryption that the OS does not provide. Section 8.3 gives the answer.
- library/projects.md:71 says home-server is "Not git". It is a git repository with remote `deploy` (checked). Row 4 fixes the line.

## 2. The job loop

### 2.1 What a thread is, and what Zach sees (brief 4.1)

A thread is a Claude Code job. Nothing else is a thread. A mail search or a long tool run is part of the turn that asked for it and shows as the typing bubble with one line ("Searching mail..."). There are no sub-chats.

The Assistant tab shows one continuous chat. A job appears as one job card that updates in place (A13): state (working, waits for you, finished, failed, stopped, expired), elapsed time, the last line of the pane while it runs, and at the end the commit count, the diff stat, the gate word and the summary. Reply, Stop, Review and Undo live on that card. When a job ends, one quiet centered pill goes into the chat ("Job finished in kessik-test. 2 commits. Gate passed."), and the card itself stays where it was made. Topic boundaries are a quiet divider. Day separators come from the calm chat design (section 6).

Trade-off of one chat against a list of chats. One chat matches how Zach thinks ("talk to one assistant"), removes the choice of where to type, and lets job cards and their pills sit in time order. It gets long, so it needs day separators, topic dividers and later search (row 49). A list of chats makes each subject separate but puts back the "which chat" question and hides jobs started from an old chat. The taint problem that pushed the old design toward many chats (a chat that read mail loses `propose_handoff` for good, HS/agent/assistant/brain.py:5-8, :54-60) is solved by topics (2.2), so one chat costs nothing in safety. Recent chats is removed from the Assistant home, and the Archived list in the brief is rejected (A14). The server keeps its `conversations` table; Kessik shows the newest conversation, and old ones stay readable through search later.

### 2.2 Topics, taint and the clean-room writer (A1, A2)

A topic is a run of messages in the chat. It ends after 30 minutes with no message, or when Zach taps "New topic" (a chip above the composer). The server stores `topics(id, conv_id, started_at, ended_at, taint)` where `taint` is a set of sources: `mail`, `calendar`, `board_item`, `job_output`, `shared_item`.

Rules:

- `history()` (HS/agent/assistant/brain.py:148-150) returns the messages of the current topic only. Today it returns the last 24 messages of the whole chat, so mail text read an hour ago stays in context. With topics, a new topic starts with no tool results and no old text.
- A tool call that reads one of the taint sources adds that source to the topic, in the same turn, as `READS_MAIL` does today (brain.py:26, :65-67). `list_board` does not taint; `read_board_item` does (A9). Reading a bridge result file taints with `job_output`.
- In a tainted topic, `remember` and free-text `propose_handoff` leave the tool list (the current `LOCKED`, brain.py:27, applied per topic). Reference cards (A3) stay available, because they carry no model-written text.
- Job output never feeds `remember` (A15): `job_output` taint always removes `remember`.

The clean-room writer. `propose_handoff(repo, tier, message_id)` no longer takes task text from the main model. It names Zach's own user message in this topic. A separate local-model call with a fixed prompt (`agent/prompts/cleanroom.md`), no tools, no facts, no history and no tool results, gets three inputs: that one message, the repo names, and the shareable preferences. It writes the task. Then the deterministic checks run: `check_task` (brain.py:106-112), `personal_warnings` (brain.py:120-133) and, later, the canary scan (row 30). The card stores the task and a field `auto_ok`.

`auto_ok` is true only when the clean-room writer made the text, `check_task` passed, `personal_warnings` is empty, and the repository is tier `own` in LIB/projects.md. For a start without a tap, `personal_warnings` now blocks; it is no longer only a label (A2). With `auto_ok` false, the card needs one tap. Auto-start ships off (section 2.7).

Why this is safe even though Zach's message can hold private words: the writer cannot see facts, mail or calendar, so it can only copy what Zach typed for this request. If Zach typed a private detail, the warnings label it and the card needs his tap.

### 2.3 Job-follow approach (brief 4.1 a, b, c)

| | (a) tmux, hooks and spool, extended | (b) `claude -p` with stream-json | (c) Claude Agent SDK |
|---|---|---|---|
| Works today | Yes. Verified end to end on 2026-12-09 (brief section 2). Kessik starts it with `Tmux.startDetachedCommand` (K/Kessik/SSH/Tmux.swift:64-67, :77-98) | Flags exist (cli-reference: `-p`, `--output-format stream-json`, `--input-format stream-json`, `--resume`, `--permission-prompt-tool`). The wire format of stream-json input is not stated in the docs read | Needs a new runner. The docs tell SDK users to set `ANTHROPIC_API_KEY` (agent-sdk/overview); subscription login for personal SDK use is not stated |
| Zach's live view | Terminal tab, and the Claude app through Remote Control (`--remote-control`, remote-control docs) | No interactive terminal. Each follow-up is a new `-p --resume` process | Only what the runner draws |
| Answers to questions | PreToolUse hook on `AskUserQuestion` with `updatedInput` (hooks.md, "allow with updatedInput"). The docs show it mainly for `-p` and never limit it to `-p`: proof P1 needed | Documented for `-p` with a permission host; `defer` works only in `-p` | `canUseTool` callback |
| Permission prompts | `PermissionRequest` hook; no decision leaves the normal dialog | `--permission-prompt-tool` needs an MCP server; with no host the call is denied | `canUseTool`; a timed-out callback fails closed |
| Plain replies | No documented way for an outside program to type into a running interactive session (cross-session-messaging covers Claude sessions only; channels need a plugin). tmux `send-keys` does it, as Zach typing | Each reply is a new `-p --resume` run | Streaming input to a session the runner owns |
| Boundary 2 | Unchanged: Zach-side programs act, the agent writes files | Needs a supervisor as Zach that holds every stream | Same, plus API key handling |

Choice: (a). It is the only approach that works today, keeps Zach's terminal and Remote Control view, and keeps boundary 2 as it is. The hooks it needs exist: `Stop` gives `last_assistant_message` (hooks.md: prefer it over `transcript_path`), so the summary contract (B5) needs no transcript read; `PreToolUse` with matcher `AskUserQuestion` answers choices; `PermissionRequest` lets Zach answer from the phone. (b) is kept as the fallback for one case: if proof P1 fails, a later row may run jobs that need auto-answers as `-p` runs. (c) is rejected: API key cost and the open policy question, and Remote Control is blocked by an API key in the environment (remote-control docs).

Facts from the docs that shape the design (all checked on 2026-12-10, version 2.1.341):

- `--settings` accepts a file path or inline JSON. List keys such as `permissions.allow` merge across sources; `--settings` cannot remove an entry from `~/.claude/settings.json` (settings docs). So every job inherits `Bash(git push *)`, `Bash(gh release *)`, `Bash(wk *)` and the Supabase allows from `~/.claude/settings.json` (checked on the mini: 25 Bash allows, 12 MCP allows, 4 denies). A deny rule beats any allow, so the job settings must deny what jobs may not do (2.6).
- A Bash deny rule is not a security boundary: `git -C . push`, `/usr/bin/git push` and `bash -c` forms pass it (permissions docs). The network layer of the sandbox, with an empty `allowedDomains` list, is what stops a push from sandboxed Bash.
- A PreToolUse hook that times out does not block the call unless `onFailure: "block"` is set (hooks docs, `onFailure`, v2.1.295+). The hook programs therefore return their own "no decision" before their timeout, and never set `onFailure: "block"` on `AskUserQuestion` (that would deny the question).
- `AskUserQuestion` needs `permissionDecision: "allow"` with `updatedInput` that echoes `questions` and adds `answers` (hooks.md, PreToolUse decision control and the `answers` row of the AskUserQuestion input table). The docs describe it with `-p` and do not say it works the same in an interactive session. Proof P1 is required before any row turns auto-answers on.
- A hook cannot approve what a deny or ask rule refuses (permissions docs, precedence).
- `--append-system-prompt` and `--append-system-prompt-file` work in interactive and print mode (cli-reference). The preamble uses the file form.
- `UserPromptSubmit` can block, but the docs do not say whether it fires for the first prompt given on the command line. The canary check therefore runs in the bridge before the job starts (row 30), and the hook covers later prompts only.

Proofs on `~/Developer/sandbox/kessik-test` with `haiku` (the only repository where jobs may run tonight):

- P1. AskUserQuestion answered by the hook. Task: "Use AskUserQuestion to ask me to pick red or blue. Write the answer to answer.txt and commit." The hook returns option 2. Pass: `answer.txt` holds "blue" and `tmux capture-pane` never showed the question dialog.
- P2. No decision. The hook returns nothing. Pass: the dialog shows in the pane and Zach can answer there.
- P3. Plain reply. The job asks a plain question and stops. The bridge sends `tmux send-keys -t =job-N: -l "<text>"` then `Enter`. Pass: the next turn starts (a `working` event) and the reply is in the transcript.
- P4. Free text for a choice. The hook returns `permissionDecision: "deny"` with reason "Zach answered: <text>". Pass: Claude's next message uses the text.
- P5. Deny rules. The job runs `git push` and `cat ~/Developer/zach-short/library/me.md`. Pass: both are refused.

### 2.4 The bridge: `com.zach.home-bridge` (A4, A10)

One LaunchAgent that runs as Zach: `~/Library/LaunchAgents/com.zach.home-bridge.plist`, code installed from HS `bridge/` to `~/Services/home-bridge/` by `make bridge-install` (file-layout skill: services in `~/Services`, background jobs as `com.zach.<name>.plist`). It runs from the installed copy, never from the HS checkout, because a job in home-server can edit the checkout. Installing it needs no password, but it is a standing change, so Zach runs the command (morning report).

It has two entry forms:

- The daemon watches the spool folders and acts on agent requests.
- The CLI, `~/Services/home-bridge/bin/bridge <verb> [<base64url JSON>]`, which Kessik Home runs over its admin login. It replies with one JSON line, the same shape as HS/agent/assistant/cli.py:138-141.

Verbs:

| Verb | Caller | Does |
|---|---|---|
| `export` | daemon, every 15 min and on `status` | Writes the agent-readable exports: shareable preferences, the advisory policy, status, later the board tables (A9) |
| `start` | Kessik (tap) or agent request in `starts/` (auto, ships off) | Validates, runs the admission check, makes the worktree, writes the job settings, starts tmux (2.8) |
| `answer` | daemon, for files in `answers/` | Resolves an agent answer to option labels and writes the hook decision (2.5) |
| `reply` | Kessik | Zach's answer to a question, a permission decision (signed), or a plain reply sent to the pane |
| `result` | daemon, on `stop` and `end` events | Computes commits and the diff stat, parses the summary block, runs the gate, writes `results/job-N.json` (2.9) |
| `close` | Kessik, or daemon by policy | Stops or closes a job's tmux session under the A14 rules |
| `prefs-add`, `prefs-del` | Kessik | Edits `preferences-shareable.md` in the library, commits and pushes |
| `breaker` | Kessik | `on` or `off`; `status` returns the state and why it tripped |
| `status` | Kessik | Bridge up, breaker, versions, last error |

The bridge needs Zach logged in on the mini (a LaunchAgent runs in his session). When it is down, the status sentence says "Jobs wait: the Mac is not logged in." (A10).

Spool layout under `/Users/Shared/home-agent` (today `drwxr-xr-x zachshort:wheel`, checked):

| Folder | Owner and mode | Written by | Read by | Content and caps |
|---|---|---|---|---|
| `bin/` | zachshort 0755 | install | jobs | `job-event` (unchanged except unique names) |
| `events/` | zachshort 0755 (today 1777, which lets any local user forge events) | `job-event`, as Zach | agent, bridge | `job-N-<ts>-<kind>-<pid>.json`, at most 256 bytes. The pid ends the same-second overwrite |
| `requests/` | zachshort 0755 | bridge | agent | `q-<rid>.json`: `{request_id, job, repo, questions:[{text, options:[label...]}], created}`. Choice questions only. At most 16 KiB. Text from Claude, nothing private |
| `answers/` | agent:staff 0755, made by `16-assistant.sh` with sudo | agent | bridge | `a-<rid>.json`, at most 512 bytes (2.5) |
| `starts/` | agent:staff 0755 | agent | bridge | `s-<card>.json`: `{card, kind:"reference", ref}` or `{card, kind:"freetext", repo, tier, task}`, at most 8 KiB. Used only when auto-start is on |
| `export/` | zachshort 0755 | bridge | agent | `preferences.json` (`[{id, text}]`), `policy.json` (advisory copy), `status.json` |
| `results/` | zachshort 0755 | bridge | agent, Kessik | `job-N.json` (2.9), at most 16 KiB |

Nothing private is written under `/Users/Shared`, because every job can read it (A10). Permission requests never go to the shared spool: the agent has no part in them (A5).

The Zach-only state folder is `~/Library/Application Support/home-bridge/`, mode 0700: `pending/<rid>.json` (the full hook input), `decisions/<rid>.json`, `replies/<rid>.json`, `breaker`, `jobs/job-N.json` (base commit, worktree, session id, gate file hash), `run/job-N/settings.json` and `preamble.md`, `log/bridge.log` (actions and reasons, never secret values; rotated at 5 MB, never pruned by age).

Rules for every file the bridge reads from the spool:

- Open with `O_NOFOLLOW | O_NONBLOCK`, then `fstat`: regular file, owner uid equal to `agent` for `answers/` and `starts/`, size at most the cap. Anything else is moved to `rejected/` in the state folder and logged.
- Parse JSON with an exact key set. An extra key, a string where an integer belongs, or a `request_id` that is not pending, rejects the file.
- The bridge never copies agent text into anything cloud-bound. For answers, it copies option labels from its own private copy of the hook input. For starts, a free-text task is accepted only when the card is `auto_ok` and passes the bridge's own `check_task` port and the canary scan; references are resolved by the bridge from Zach-owned files (A3).
- Two rejections in 10 minutes, or one agent answer that names a permission request, trip the breaker (B6).

How Zach's taps reach the bridge. Jobs run as Zach, so a job could run the same CLI that Kessik runs. The sandbox stops it today (the CLI writes to the 0700 state folder, outside the job's write area, and `allowUnsandboxedCommands` is false), but the completion-gate hole (section 1) means the sandbox is not enough. So every Zach action at level 3 or 4, and every permission decision, carries a signature by Kessik's Secure Enclave key over `(kind, target, nonce, time)` (A6). Kessik already makes Enclave keys (K/Kessik/SSH/EnclaveKey.swift:76). The public key is pinned in `LIB/approval-keys.txt` and read from the pushed `origin/main`; level 4 needs a key created with biometry (Face ID on each use). A reply to a choice question needs no signature: a forged reply can only answer the job's own question.

### 2.5 Answering for Zach (brief 4.2, review A4, A5)

Which facts may reach Claude. Only lines in `LIB/preferences-shareable.md`, each `- p<n>: <text>`, at most 200 characters. Kessik writes the file through `bridge prefs-add` (About me: a "Share with Claude" switch on a fact copies its text there). The agent may propose a mark through the proposals queue (row 35) but never sets one. Private facts stay in the agent's store and never appear in a matching call.

The three kinds of questions:

1. A choice (AskUserQuestion). The hook `job-ask` (installed with the bridge, run as Zach, outside the sandbox) gets the hook input, writes it to `pending/`, writes the public `requests/q-<rid>.json`, and waits for `decisions/<rid>.json`. Wait schedule (A4): 20 seconds for an agent answer, then up to 9 minutes for Zach, then it prints nothing and exits 0, so the normal dialog shows (P2). The hook's `timeout` is 600 and the program exits by 570 seconds on its own clock.
2. A plain question in Claude's reply text. The job stops; the Stop event sets "waits for you". The agent never answers it (A4). The card shows Claude's last message (from the private result store, read by Kessik over its admin login, never by the agent) with reply chips and a field. Zach's reply goes through `bridge reply` and `tmux send-keys -l` (P3), one line, at most 2000 characters, only while the job is waiting.
3. A permission prompt. The `PermissionRequest` hook (same program, kind `permission`) waits only for Zach, never the agent. Zach's Allow or Deny on the card is signed (2.4). "Answer on the Mac" releases the hook at once with no decision. No model ever returns `allow` (A5). The only other source of allow is a static `permissions.allow` entry that Zach reviewed. Allowlisted script runners such as `make *` or `npm run *` are full shells, because the job can edit the Makefile or `package.json`; the morning report says so next to each one.

The confidence rule (version 1, A4). The bridge auto-answers a choice only when every condition holds:

1. Every question in the request is single-select.
2. The agent's answer file has, for each question, an option index in range and a preference id.
3. Each preference id exists in the pushed `preferences-shareable.md`.
4. The chosen option label and the cited preference share at least one content word after lower-casing and dropping stop words. This is a fixed anchor that a reviewer can test; it stops the model from picking an option that its cited preference never mentions.
5. The job has had fewer than 3 auto-answers, and this question text (hashed) was not answered before in this job.
6. The breaker is off, `agent-policy.json` has `auto.answers: true`, and this kind is out of shadow mode (2.10).

Otherwise the question goes to Zach. The matching call on the agent side sees the question and the shareable preferences only, never facts, history or tool results, and its output is grammar-constrained to `{"answers":[{"q":int,"option":int,"preference":"p<n>"}]}` or `{"none":true}`.

Answer file (agent writes, bridge reads): `{"request_id":"<rid>","answers":[{"q":0,"option":1,"preference":"p3"}]}`. No other keys. No text.

Decision file (bridge writes, hook reads): `{"decision":"allow","updatedInput":{"questions":[...from pending...],"answers":{"<question text>":"<option label>"}}}` or `{"decision":"none"}` or, for Zach's free text, `{"decision":"deny","reason":"Zach answered: <text>"}`.

Test cases the boundary test must hold (rows 8 and 9):

| Case | Expected |
|---|---|
| "Which UI framework?" [SwiftUI, UIKit], p1 "Prefers SwiftUI over UIKit", agent picks 0 citing p1, auto on | Answered SwiftUI; quiet line "Answered for you: SwiftUI, from your preference" |
| Same, breaker on | Zach |
| Same, kind still in shadow | Zach; shadow log records "would answer 0, p1" |
| Agent picks 1 (UIKit) citing p1 | Passes rule 4, because "uikit" is in p1. This is the known limit of the word anchor: shadow mode must show 10 of 10 for the kind before auto is on, and the auditor (row 31) adds a check |
| "Which email address for the form?" and no matching preference | Zach |
| Multi-select question | Zach |
| Fourth auto-answer in a job | Zach |
| Preference p99 not in the file | File rejected, Zach |
| Answer file with a `text` key | Rejected |
| Answer file is a symlink, or 600 bytes, or owned by zachshort | Rejected |
| Agent answer that names a permission request | Rejected, breaker trips |

Zach's view. An auto-answer is a quiet line under the job card, opened to show the question, the option and the preference. A question for Zach is one card: the job, the question, the choices as choice rows, a reply field, and for a permission request Allow and Deny. It sends a Telegram line with the job number and repo only (A13 notify rule; HS/agent/assistant/jobs.py:93-96 already sends only these).

The kill switch is the circuit breaker (B6): one Zach-owned file, `breaker` in the state folder. On means the bridge drops every agent answer and every agent start, schedules wait, running jobs continue and their questions go to Zach. It trips itself on a canary hit, on an agent answer for a permission request, on two rejected files in 10 minutes, and on a bridge error. Kessik shows it in the status sentence and turns it off with Face ID and a signature.

### 2.6 Job settings template and preamble (A5, B5)

Both live in claude-home, so both Macs and the MacBook worker use the same files: `CH/jobs/settings.job.json` and `CH/reference/job-preamble.md`. CH/settings.base.json says it holds "no permission rule", so the template is a new file, not an entry there. The bridge reads both from the pushed `origin/main` after a successful `git fetch`, never from the working tree, so a job that edits claude-home cannot change them. If the fetch fails, the job does not start.

Template (the bridge fills `{N}`, `{BRIDGE}` and the per-job lines):

```json
{
  "permissions": {
    "deny": [
      "Bash(git push *)", "Bash(gh pr merge *)", "Bash(gh release *)",
      "Bash(wk land *)", "Bash(wk submit *)", "Bash(wk gc *)",
      "Bash(automachy publish)", "Bash(automachy publish *)",
      "Bash(supabase db push)", "Bash(supabase db push *)", "Bash(supabase migration *)",
      "Bash(sudo *)",
      "mcp__supabase-circle-jerk__apply_migration", "mcp__supabase-circle-jerk__execute_sql",
      "mcp__supabase-lore__apply_migration", "mcp__supabase-lore__execute_sql",
      "Read(~/.ssh/**)", "Read(~/Library/**)", "Read(~/Developer/zach-short/library/**)",
      "Edit(//Users/Shared/home-agent/**)", "Edit(~/Services/**)",
      "Edit(~/Developer/zach-short/claude-home/jobs/**)"
    ]
  },
  "sandbox": {
    "enabled": true,
    "allowUnsandboxedCommands": false,
    "network": { "allowedDomains": [] },
    "filesystem": {
      "denyRead": ["~/Library/Application Support/home-bridge", "~/Developer/zach-short/library"]
    }
  },
  "hooks": {
    "UserPromptSubmit": [{"hooks": [{"type": "command", "command": "/Users/Shared/home-agent/bin/job-event {N} working"}]}],
    "Stop": [{"hooks": [
      {"type": "command", "command": "/Users/Shared/home-agent/bin/job-event {N} stop"},
      {"type": "command", "command": "{BRIDGE}/bin/job-stop {N}", "timeout": 10}]}],
    "Notification": [{"matcher": "permission_prompt", "hooks": [{"type": "command", "command": "/Users/Shared/home-agent/bin/job-event {N} needs"}]}],
    "SessionEnd": [{"hooks": [{"type": "command", "command": "/Users/Shared/home-agent/bin/job-event {N} end"}]}],
    "PreToolUse": [{"matcher": "AskUserQuestion", "hooks": [{"type": "command", "command": "{BRIDGE}/bin/job-ask {N} question", "timeout": 600}]}],
    "PermissionRequest": [{"hooks": [{"type": "command", "command": "{BRIDGE}/bin/job-ask {N} permission", "timeout": 600}]}]
  }
}
```

Per-job lines added by the bridge: `Edit(//<main checkout>/.personal-config.json)`, and any `allowedDomains` that the repository's recipe names (none by default; a Swift package fetch from github.com would also allow a push there, so such a domain makes every start of that repository level 3).

Syntax checked in the docs: `~/path` is the home folder and `//path` the filesystem root in Read and Edit rules, and a Read deny also blocks Edit and Write on that path (permissions docs); `sandbox.enabled`, `allowUnsandboxedCommands`, `network.allowedDomains` and `filesystem.denyRead` (sandboxing.md:31-32, :291). The sandbox allows writes to the main repository's shared `.git` from a linked worktree, except `hooks/` and `config` (sandboxing.md:604), so `git commit` works in a job worktree. Not verified: whether `xcodebuild` runs inside the sandbox. P5 and a Kessik build in a job prove it; if it cannot, Kessik jobs need `excludedCommands` for `xcodebuild`, which makes every Kessik start level 3.

Known limits, stated for the review: a job can still read most of the disk through sandboxed Bash, except the denied folders and the credential locations hidden by default; a job can move local refs in its main repository (the bridge checks that `main` did not move during the job and blocks any automatic step if it did); and the completion gate runs outside the sandbox (row 55).

Preamble (`job-preamble.md`, appended with `--append-system-prompt-file`):

- You run as a job for the home assistant. Work only in this folder, which is a worktree on branch `job/N`.
- Commit your work on this branch. Do not push, merge, release or deploy; the bridge lands finished work. This overrides the "commit and push" rule in `rules/commits.md` for this session.
- For any choice with two to four options, use AskUserQuestion. Ask a plain question only when the answer cannot be a choice.
- End your final turn with exactly this block:

```
JOB-SUMMARY
changed: <one line>
tests: <command and result, or none>
pushed: no
next: <one line>
END-JOB-SUMMARY
```

The bridge parses only that block (each value cut to 300 characters) and ignores all other text (B5). The `job-stop` hook gets `last_assistant_message` on stdin and writes it only to the private state folder.

### 2.7 Fixed action kinds and levels (A6, A7)

The bridge has a fixed list of kinds in code. An unknown kind is refused.

| Kind | own | shared | team | Floor in code |
|---|---|---|---|---|
| start-reference | 1 | 3 | 3 | 1 |
| start-freetext (A2 conditions) | 2 | 3 | 3 | 2 |
| plan (read-only planning job) | 2 | 2 | 3 | 2 |
| answer-choice | 1 | 1 | 1 | 1 |
| retry (once) | 2 | 3 | 3 | 2 |
| stop | 1 | 1 | 1 | 1 |
| close-session | 1 | 1 | 1 | 1 |
| revert | 3 | 3 | 3 | 2 |
| release | 3 | 3 | 3 | 3 |
| upload (TestFlight) | 3 | 3 | 3 | 3 |
| fill-credential | 4 | 4 | 4 | 4 |
| send-message | 4 | 4 | 4 | 4 |
| delete | 4 | 4 | 4 | 4 |
| spend | 4 | 4 | 4 | 4 |

Levels: 1 act and log; 2 act, then a quiet line; 3 and 4 Face ID and a signature with the biometric key (items 56 and 102, home-server item 199). The mapping lives in `LIB/agent-policy.json`, read from `origin/main`. The effective level is the higher of the file's value and the floor. A missing or unreadable file means level 3 for every kind with a floor below 3. The repository tier comes from LIB/projects.md (column "Tier", checked at :19). The agent's copy in `export/policy.json` is advisory; the bridge decides.

`agent-policy.json` also holds the switches that ship off: `{"auto": {"start": false, "answers": false, "schedules": false}}`. Turning one on is a library commit that Kessik makes after a signed tap.

Learning (A7, row 35): a proposal covers one (kind, repo) and can only move level 3 to level 2, and only for a kind whose floor is 2 or lower. Three approvals count only on three different days with no rejection between. Accepting needs Face ID. A rule expires after 90 days; one rejection or one Undo of that kind restores level 3 at once; at most one proposal a week.

### 2.8 Start and worktree preflight (B1)

`bridge start` with `{card, repo, path, tier, model, task}` (a Kessik tap, signed when the level is 3) or from `starts/` (auto, off):

1. Level and admission check. Admission (row 39 later): usage, disk, running jobs, quiet hours. Tonight: at most 3 running jobs and 10 GB free disk.
2. Validate as `JobStart.check` does today (K/Kessik/Features/Assistant/JobStart.swift:25-40): model in {haiku, sonnet, opus, fable}, path inside the home folder with no dot folders, task 8 to 4000 characters, not starting with `-`, `/` or `!`. The path must be a git repository under `~/Developer`. Kessik keeps its own check as a second layer.
3. Preflight. `git fetch`; record the base commit of the base branch; make the worktree. When wk is on for the repository (`wk config show` finds `~/.wk/<repo>.toml`) and the job starts a board row, run `wk new <row>` (warm dependencies, branch `wk/<row>`). Otherwise `git worktree add <repo>/.claude/worktrees/job-N -b job/N <base>`. A dirty main checkout is left alone, because the worktree starts from a commit. One job for each branch; a second start on the same branch is refused. wk is not on for kessik or home-server on the mini (`~/.wk` has only automachy, ezhomesteading, usdeed, usdeed-admin); `wk init` writes the config and hooks, and the wk rule says not to do that unless Zach asks, so turning it on is a step for Zach.
4. Write `run/job-N/settings.json` and `preamble.md`, record the sha256 and mtime of `.personal-config.json`.
5. Start: `tmux new-session -d -s job-N -c <worktree> claude --remote-control job-N --model <m> --settings <file> --append-system-prompt-file <file> -- <task>` through the login shell, as Tmux.swift:64-67 does, with the same trust and start markers (Tmux.swift:77-98).

Kessik Home calls `bridge start` instead of building the tmux command itself. That removes the home-agent path from the app (JobStart.swift:14) and gives one start path for taps and auto-starts.

### 2.9 Result, close and the independent gate run (B2, B5, A14)

On a `stop` or `end` event the bridge writes `results/job-N.json`:

```json
{"job": 4, "state": "waiting|finished|failed", "base": "<sha>", "head": "<sha>",
 "commits": [{"sha": "<short>", "subject": "<at most 120 chars>"}],
 "diffstat": {"files": 3, "insertions": 40, "deletions": 12},
 "gate": "passed|failed|none|changed|running",
 "summary": {"changed": "...", "tests": "...", "pushed": false, "next": "..."},
 "session_id": "<uuid>", "main_moved": false}
```

Commits and the diff stat come from `git log base..job/N` and `git diff --stat base...job/N`, computed by the bridge, not claimed by Claude. The gate runs only when the job says it is done (summary block present and state finished or waiting after a final turn). The gate command is `gateCommand` in the main checkout's `.personal-config.json`, which personal-config writes and the completion gate already reads (CH/hooks/personal-config/completion-gate.sh:261). If its hash changed since the start, the gate word is "changed" and nothing runs. The bridge runs it in the worktree under `sandbox-exec` with a profile that allows writes only to the worktree, the temp folder and build output folders and denies network; with wk on, inside `wk run --slot <class> -- <gate>` so heavy gates queue. The card shows one word.

The agent reads result files to update the job card state in `jobs.list_jobs` (HS/agent/assistant/jobs.py:103-105); reading a result taints the topic with `job_output`.

Close (A14). The bridge closes a `job-N` tmux session only when the job is finished, the Claude session id is recorded, the worktree is clean, and its commits are landed or pushed by a later step. It never closes a job that waits for Zach. Stop is a separate kind: it sends `C-c` twice through tmux and marks the card "Stopped". Finished worktrees are removed by `wk gc --apply` where wk is on, and by the hygiene sweep (row 54) elsewhere. Never `--force`.

### 2.10 Shadow mode (B3)

For two weeks, or until Zach turns a kind on, the bridge records what the agent would answer while Zach answers. For each request it logs the agent's choice and Zach's choice. The match rate for each kind shows as one line in the morning brief. A kind can turn on only at 10 of 10 matches in a row, and only by Zach's signed tap. Shadow mode is the default state of every kind.

### 2.11 One source of truth for job state

agent-status.nvim writes `~/.cache/agent-status/<session>.json` with `state` busy, waiting or done and `cwd` (its hooks.json maps every Notification type to waiting, including types other than permission prompts), but no job id. `job-event` writes job-numbered files. Job state comes from `job-event` only, because the job number is exact. The bridge may later read agent-status to show other Claude sessions that wait for Zach, including on the MacBook (row 56); those are not jobs and get no card.

## 3. Zach-owned files and where each lives

| File | Repository or folder | Written by | Read by | Why there |
|---|---|---|---|---|
| `preferences-shareable.md` | LIB | Kessik through `bridge prefs-add` | bridge (origin/main), agent (export) | Zach-owned, in git, reviewable |
| `agent-policy.json` | LIB | Zach, or Kessik after a signed tap | bridge (origin/main) | Same. `permissions/policy.json` stays the allow-rule file |
| `job-recipes.json` | LIB | Zach | bridge (A3, row 33) | Recipes and schedules are Zach's |
| `approval-keys.txt` | LIB | Kessik, once, Zach confirms | bridge (origin/main) | Pins the Enclave public key where jobs cannot push |
| `autonomy.md`, `projects.md` | LIB | Zach | bridge | Already the source of tiers |
| `jobs/settings.job.json` | CH | Zach | bridge (origin/main) | Shared by both Macs (brief 4.8) |
| `reference/job-preamble.md` | CH | Zach | bridge (origin/main) | Long text belongs in `reference/` (CH/README.md "What goes where") |
| `hooks/job-canary.sh` | CH | Zach | jobs (row 30) | Hooks live in CH/hooks |
| `.personal-config.json` `gateCommand` | each main checkout | personal-config, Zach | completion gate, bridge | One gate command for both checks |
| `breaker` | `~/Library/Application Support/home-bridge/` | Kessik (signed), bridge trips it | bridge | Must act at once, no push needed |
| `canaries.txt` | same folder | bridge, at seed time | bridge, canary hook | Fake facts; not in git |

## 4. Building on existing tools (brief 4.8), checked in code

| Tool | Fits | Use | Gap |
|---|---|---|---|
| wk | `wk new <row>` prints only the path, refuses an existing branch; `wk run --slot`; `wk gc` never forces; `wk init` sets a repository up (checked `wk --help`) | Board-row jobs, gate queueing, finished-worktree removal, `wk stats` for tier feedback (B10) | Not on for kessik or home-server on the mini. `wk init` writes `~/.wk/<repo>.toml` and hooks: a step for Zach. Free-text jobs use plain `git worktree add` because they have no row number |
| personal-config | Writes `PASSOFF.md` with the 7-column board and `.personal-config.json` with `gateCommand`; `passoff next --json` parses boards | Boards for Kessik and home-server (row 0), gate command for B2, `doctor` for the hygiene sweep | home-server's board is a 5-column table (HS/passoff/README.md), not parser-compatible. `init --yes` may still need a TTY for its confirm: run with `--dry-run` first |
| agent-status.nvim | One JSON per Claude session in `~/.cache/agent-status/` | Later: other sessions that wait for Zach (row 56) | No job id; all notifications count as waiting |
| claude-home | `reference/` for long text, `hooks/` for hook scripts | Template, preamble, canary hook | A new `jobs/` folder; `scripts/install.sh` does not need to link it, because the bridge reads it from git |
| library | Zach-owned, in git, "no secrets" (LIB/README.md) | Preferences, policy, recipes, approval key | Holds `me.md`, which the job settings deny |
| Skills | `delegate`, `notes-to-board`, `weekly-usage-guard`, `land-worktrees`, `passoff` exist in CH/skills | Reference cards run `/delegate <row>`; notes to board; admission check usage; hygiene sweep; a job's hand-back | None for tonight |

## 5. Quality-of-life ranking (brief 4.4 with A13, A14, B1 to B13)

Ranked by value to Zach for each hour of work, then by risk. "BT" is Build tonight.

| Rank | Candidate | Mark | Why |
|---|---|---|---|
| 1 | Topics, taint, clean-room writer (A1, A2) | BT | Review top 1; without it one chat breaks hand-offs after the first mail search |
| 2 | Bridge with index-only answers, Zach-owned files, breaker (A4, A10, B6) | BT | Review top 2; every later feature acts through it |
| 3 | Job settings deny rules and sandbox; no model approves permissions (A5) | BT | Review top 3; jobs inherit `git push *` today |
| 4 | Fixed kinds and floors (A6) | BT | Review top 4; small code, closes the policy question |
| 5 | Worktree preflight (B1) | BT | Parallel jobs and Zach's own work stop colliding; Undo becomes exact |
| 6 | Independent gate run with the summary contract (B2, B5) | BT | The card shows a fact, not Claude's claim |
| 7 | Shadow mode (B3) | BT | The only safe way to turn auto-answers on later |
| 8 | Boundary regression gate `make boundary-test` (B8) | BT, inside row 1 | Every row tonight changes `brain.py` or the bridge, so the gate must exist first |
| 9 | One job card that updates in place, with Stop (A13 merge of job states, finished cards, summaries, pills, stop) | BT | Replaces four candidates with one element |
| 10 | Reply to a waiting job from the Assistant tab | BT | The main reason to open the terminal today |
| 11 | Shareable preferences in About me | BT | Shadow mode has nothing to measure without them |
| 12 | Phone-formatted answers, `- ` bullets and bold | BT | One prompt line and one renderer; `Text(LocalizedStringKey)` shows inline markdown only (K/Kessik/Features/Assistant/ChatView.swift:300) |
| 13 | Single connection status sentence; health shown only when wrong (A13) | BT | Removes P1 and P2 from every tab |
| 14 | Pull to refresh, skeletons, offline state | BT, inside the calm rows | Fixes the ten seconds of black on Jobs and Drafts (P3) |
| 15 | Dynamic Type with no clipped text; VoiceOver labels on icon buttons | BT, inside the calm rows | P7 lists eleven clipped labels at AX5 |
| 16 | Server pruning over 90 days, expired cards, rotated audit log (A14) | BT | Brief asks for it; nothing prunes today (HS/agent/assistant/store.py has only `delete_conversation`) |
| 17 | Bridge closes finished tmux sessions under A14 rules; stale states resolved | BT, rows 7 and 10 | Part of the close verb |
| 18 | Haptics on approve and reject | BT, inside row 12 | One modifier |
| 19 | Board export and board tools (A9) | Board row | Needs the boards of row 0 first; Deep review |
| 20 | Reference cards: rows, recipes, releases, planning candidates (A3) | Board row | High value, but needs the export and recipes |
| 21 | Repo pick and 2 to 5 cards as one choice component (A13) | Board row (component BT) | `ChoiceCard` is built tonight; the server side comes with A3 |
| 22 | Second auditor on the router model (A8) | Board row | Must land before any no-tap start; auto-start ships off |
| 23 | Canary tripwire (B4) | Board row | Deep tier; a Deep row is not built by a subagent without Zach naming it |
| 24 | Stuck-job watchdog (B7) | Board row | Useful once jobs run unattended |
| 25 | Morning brief as the activity log since last open (A13) | Board row | Needs an activity verb |
| 26 | Notify rule: blocking questions push, the rest waits; Live Activity (A13) | Board row | A Live Activity starts only in the foreground and background refresh can be "many hours" late (apple-rules: ActivityKit and BackgroundTasks pages); Telegram covers blocking questions today |
| 27 | App Shortcuts ("Ask the assistant", "Open the latest job") | Board row | `AppShortcutsProvider`, no entitlement; low effort, not urgent |
| 28 | Home-screen widget | Reject for now | Needs an extension and shared data for little gain over App Shortcuts |
| 29 | Undo for reject | Reject | An expired or rejected card can be asked for again in one message |
| 30 | Archived chat list, swipe to archive in Recent chats | Reject (A14) | One chat with topics has no use for it |
| 31 | Library proposals queue: preferences, learned levels, weekly learned (A13, A7) | Board row | Deep review; after shadow mode has data |
| 32 | Admission check: usage, disk, jobs, power, quiet hours (A13) | Board row | Tonight's start has a two-condition stub |
| 33 | Nightly live loop check (B9) | Board row | Spends usage each night; after the loop is stable |
| 34 | Tier feedback (B10), calendar-aware timing (B11), deep links (B12), hygiene sweep (B13) | Board rows | Each is small and independent |
| 35 | Kessik as the sudo broker (A11) | Board row | Design in section 9; Deep review |

## 6. Calm pages

### 6.1 Practices

Taken from the EZHomesteading calm prototype (principles only, not its brand) and applied with Kessik's own `Theme` colors and fonts (K/Kessik/Theme/Theme.swift:8-43):

1. A large title, then one plain sentence that states the page ("2 jobs run. One waits for you."). Status lives in that sentence. No dots, badges or banners beside the title.
2. Few cards. A card opens with a header row (icon, title, muted subtitle, chevron) and holds hairline-divided rows.
3. At most one filled button in each card. Other actions are plain text buttons, or live in a sheet or menu.
4. `Theme.Space` margins, three text sizes (title, body, small muted), and the accent only for the primary action and the selected tab.
5. Chat: day separators, the time inside each bubble, centered quiet pills for events, reply chips above the composer, a round send button.
6. Sheets for secondary tasks: title, one line of context, the control, one primary button, one plain button.
7. Step flows ask one question for each step: back and close, a segmented progress bar, an eyebrow, the question, one sentence, choice cards, a primary and a plain button.
8. Empty, loading, offline and error are one calm sentence and at most one action. Never a raw error, never two states at once, never a hostname, IP address or code word outside Edit Mac.

### 6.2 Page specs (condensed from the walk at default size and AX5)

The walk used the copy of Kessik installed on the iPhone 17 simulator (iOS 27.2, dark) with no reachable Mac; connected states come from the source. Problems found across pages: P1 the same raw "did not answer" text with an IP address on seven pages; P2 two or three states at once; P3 no loading state on Jobs and Drafts; P4 plumbing words; P5 personal text in shipped copy; P6 two list styles; P7 truncation at AX5; P8 disabled controls shown in full.

| Screen | Primary action | Sentence and states | Moves out | Fix at AX5 |
|---|---|---|---|---|
| Sessions, logged out | Connect | "Mac is not connected. Enter the password to start." Empty: "No Mac yet. Add one to start a session." with Add Mac (opens the step flow). Loading: "Connecting to Mac..." Error: "Mac did not answer. It can be asleep or off the network." with Try again | Mono address row to Edit Mac; Connection help to a sheet | Address row removed |
| Sessions, connected | New Claude session (one filled button in the sessions card, or toolbar +) | "3 sessions on Mac. 1 waits for you." Empty: "No sessions on Mac. Start one to run Claude." Error: "Could not list sessions. Pull to try again." tmux missing: "Mac needs one more tool." with a sheet | Snippets to their own card or a sheet; Tailscale offer to Settings | Subtitles wrap |
| Mac menu | (menu) | Unchanged | Rename "Connect to another host" to "Use another Mac"; "Open a shell" under a divider | Fine |
| Connect guide | Next | Becomes a step flow: Is the Mac on, Turn on Remote Login, Find the Mac, Your Mac user name | `whoami` and the hostname format under "Show details" | Wraps |
| Terminal, password | Connect | Title "Mac", subtitle "Enter the password to open the session." | Tools menu hidden until connected; Keychain toggle becomes "Remember" | Four labels clip today |
| Terminal, connecting | (none) | "Connecting to Mac..." without the address | | |
| Terminal, error | Try again (filled) | "Mac did not answer." Enter password stays a plain button | | Two labels clip today |
| Remote | The pad when connected; Open Sessions when not | "Not connected. Log in on Sessions to use the remote." Pad, segment and buttons hidden while not connected | Power and keyboard to the toolbar | Header and hint clip today |
| Assistant | Send (the Assistant tab is the chat) | "Mac is online. The model is ready." or "Mac did not answer. Chats and jobs show when it is back." | Jobs, Drafts, About me, Health in the toolbar menu; Send digest to Health; Recent chats removed | Error no longer fills the screen |
| Chat | Send (round) | Empty: "Ask about your day, your mail or your code." with three generic reply chips. Sending: the bubble shows at once with "Sending...". Failed: "Not sent. Tap to try again." on the bubble | Starter card to chips; tier and model to the Edit sheet | Fine |
| Job card | Start (when proposed); Reply (when waiting) | Header row: hammer, "Job in <repo>", state as subtitle. Task in an inset block. Then commits, diff stat and gate word when it ends | "Job <id>", tier chips to the Edit sheet | Wraps |
| Question card | Send answer | The question, choices as choice rows, a reply field; Allow and Deny for a permission request | | Wraps |
| Jobs | (rows open the job) | "2 jobs run now. 5 are done." Now and Done cards; status as the row subtitle. Empty: "No jobs yet. Ask the assistant for code work and approve the card." Loading: skeleton rows. Offline: "Jobs show when Mac is back." | Tier and session chips to row detail | Subtitles wrap |
| Shadow drafts | Review the next draft | "3 drafts wait for review." Empty: "No drafts. A draft shows here when an email needs a reply." Never a 0 when the count is unknown | "Router: <reason>" becomes "Why: <reason>" | |
| About me | Add a fact (toolbar +) | "8 facts. Only the model on your Mac reads them." Cards per topic. Shared facts show "Shared with Claude" as the subtitle | Privacy card merged into the sentence | System list replaced by cards |
| New fact sheet | Save | Placeholder "My gym closes at 10 pm" | Topic as a quiet picker | |
| Server health sheet | Send digest now | "All parts run." or the one part that does not. Card of rows: Model, Mail replies, Digest, Disk. Not opened when offline | | |
| Settings | (a list of places) | Sections Macs, Appearance, Tabs, Security, About; Terminal folded into Appearance | Mono address under each Mac to Edit Mac | Text size row and address clip today |
| Settings, Assistant | Check connection | "The assistant runs on Mac." or "The assistant is not set up on Mac." | Install command to a setup flow; "Mac user agent" to Advanced | |
| Edit Mac sheet | Save (toolbar) | Find Macs on this Wi-Fi first; Name, Address, User; Port, Jump host, Start command, Terminal colors under Advanced | New Mac uses the step flow | Fine |

Copy rules: no hostnames or IP addresses outside Edit Mac, no state words from code ("Failed", "shadow", "Router", "Mini online"), no private project names or personal examples.

### 6.3 Components

Today's shared set: `Theme.Space`, `card(tint:)`, `ListRow`, `Notice`, `SectionLabel`, `EmptyState`, `StatusDot`, `ConnectingAnimation`, `CommandBar`. New:

| Component | API | Replaces |
|---|---|---|
| `PageState` | `enum PageState { ready(String), loading(String), empty(String, CalmAction?), offline(String, CalmAction?), error(String, CalmAction?) }` | `loadError` and `isLoading` pairs |
| `CalmAction` | `struct CalmAction { title; role: .primary or .plain; run }` | Notice and EmptyState actions |
| `PageHeader` | `PageHeader(title:, status: Text, trailing:)` | Mac menu line, dot lines |
| `StatusSentence` | `StatusSentence(_ state: PageState)` | "Failed", "Not connected" |
| `CalmState` | `CalmState(_ state: PageState)`: one sentence, at most one button, no icon column | Notice and EmptyState inside pages |
| `CardHeaderRow` | `CardHeaderRow(icon:, title:, subtitle:, chevron:, action:)` | SectionLabel above a card |
| `CalmCard` | `CalmCard(header:, rows:)` with hairlines | `card()` plus manual dividers |
| `SkeletonRows` | `SkeletonRows(count: 3)` | Black screens on Jobs and Drafts |
| `.calmPrimary`, `.calmPlain` | button styles; plain wraps at AX5 | Mixed `borderedProminent` |
| `ChatBubble` | `ChatBubble(text:, time:, mine:, state: .sent, .sending, .failed(retry:))` | `Bubble` |
| `DaySeparator` | `DaySeparator(date:)` | none |
| `EventPill` | `EventPill(text:, icon:)` | Job and draft events drawn as cards |
| `ReplyChips` | `ReplyChips(items:, onPick:)` | "TRY ASKING" card |
| `RoundSendButton`, `Composer` | `Composer(text:, placeholder:, onSend:)` | Inline composer |
| `BlockText` | Renders `- ` bullets and `**bold**` | `Text(LocalizedStringKey)` |
| `ChoiceCard` | `ChoiceCard(title:, subtitle:, icon:, selected:, action:)` | Tier picker, question choices, repo pick |
| `StepFlow`, `StepProgress` | `StepFlow(steps:, index:, onClose:)` | Connect guide, Add Mac, setup flows |
| `SheetScaffold` | `SheetScaffold(title:, context:, primary:, secondary:, content:)` | New fact, Edit Mac, Health, card edit |
| `InsetQuote` | `InsetQuote(text:, mono:)` | "Claude gets exactly this" block |

`ListRow` changes, it is not replaced: the subtitle wraps at accessibility sizes, and the mono option is dropped from rows that show addresses. `Notice` stays only for a rare warning inside a card, without the fixed icon column at AX5.

## 7. Onboarding (brief 4.9)

First run, four steps, one question each, skip always possible:

1. "Kessik runs Claude Code and your terminal on your own Mac." Continue.
2. "Find your Mac." The Bonjour list from `MacFinder` (`NWBrowser` for `_ssh._tcp`, K/Kessik/SSH/MacFinder.swift:30), with "Enter an address" as the plain button. If Local Network is off, the step says so with one action.
3. "Log in with a key." Kessik makes the key (`PhoneKey.generate`, Keychain.swift:164), asks once for the Mac password, and adds the key with `DeviceKey.installCommand` (Keychain.swift:186), as the Security screen does today (SecuritySection.swift:186). Live check at the end: "The Mac answered, but the key is not on it yet. Tap Add key."
4. "Done." Opens Sessions.

Each optional part gets its own short flow, reached from Settings > Tabs and from the empty tab: Remote (install Kessik Remote, grant Accessibility, a picture of that System Settings page), Assistant (Kessik Home only: what it needs on the Mac and a check that names what is missing), Tailscale (reach the Mac away from home). A tab that is not set up shows one sentence and "Set up". The flows also appear in About > Guides. Tonight builds the first-run flow; the tab flows are row 25.

## 8. App Store readiness and the two editions (brief 4.9, 4.10)

### 8.1 Editions: recommendation (b) with (a) inside it

One codebase, two build flavors in `project.yml`:

- "Kessik", the public app. Bundle id `<prefix>.kessik`. Sessions, Terminal, Remote, Settings, onboarding, demo mode. No Assistant, no jobs, no home-agent paths. It is archived for the App Store by `scripts/kessik archive`.
- "Kessik Home", Zach's app. Bundle id `<prefix>.kessik.home`. Everything in Kessik plus the Assistant, jobs and the bridge client, behind the compile-time flag `KESSIK_HOME` and a source exclusion in `project.yml`, so the public binary does not contain that code. Inside it, the Zach-only parts appear when a Mac answers for them (option a). `./scripts/kessik phone` builds this flavor. It is never uploaded to App Store Connect.

`<prefix>` is the reverse-DNS prefix Zach already uses in `Config/Local.xcconfig` (today the tracked default is `com.example.kessik`, Config/Base.xcconfig:3, and `bundleIdPrefix: com.example`, project.yml:3).

Why (b): both can sit on the phone at once, the public binary cannot leak Zach's parts by a runtime mistake, and the calm design, onboarding and components stay shared. (c), two codebases, is rejected: they would drift. Guideline 4.3(a) forbids several bundle ids for the same app in the store; a personal build that is installed by development signing and never submitted is not covered by any rule found (apple-rules section 7). Risk to avoid: never put Kessik Home on TestFlight or the store.

The Assistant in the public app: hidden. It depends on home-server, which is not published. "Needs a home server" with a link is rejected until home-server has public setup docs.

Build check: `scripts/check-public.sh` scans the sources compiled into the public target and `strings` of the archived public binary for a deny list: generic patterns committed in the repository (`/Users/`, `home-agent`, `home-server`, `ts.net` names other than the documented example, `job-event`) plus personal words from a git-ignored `Config/personal-words.txt`. It exits 1 on a hit. `scripts/archive.sh` runs it, and a unit test runs it against a planted string to prove it fails.

Personal data to remove (kessik-code report section 6, spot-checked): FactsView.swift:131 ("Zach's Lexus is a 2019 RX 350"), JobsView.swift:22 ("update the UI on ezhomesteading"), ChatView.swift:96 ("Update the settings screen in kessik"), AssistantView.swift ("Mini online"), AssistantSection.swift:42 (`make assistant-install` in the home-server folder), JobStart.swift:14 (hook path), MacFinder.swift comments with a personal Mac name, SSHLine.swift:3, test fixtures with the user name "zach" and a real-looking tailnet name (SSHLineTests, JumpHostTests, MacListTests, TailscaleAddressTests, TailscaleSocketTests, AssistantTests, DetachedStartTests), and script comments that name another private repository (scripts/archive.sh:9, scripts/store-shots.sh:10). The Assistant strings go behind `KESSIK_HOME`; the rest become generic.

### 8.2 Demo mode

Recommendation: an in-app demo mode, "Try a demo" on the first onboarding step: a local fake host with a sample session list, a recorded terminal session and a sample Remote screen, with no network. Guideline 2.1(a) says a built-in demo mode needs Apple's prior approval and must show the full features, so Zach asks in the App Review notes and contact form before the first submission. The alternative, a public SSH host for reviewers, exposes a login on Zach's network to the internet and is rejected. Row 26.

### 8.3 Encryption export answer

Kessik uses SSH (an IETF standard) with encryption from BoringSSL through Citadel 0.12.0 (`Citadel/Sources/Citadel/Algorithms/AES.swift:1`, `import CCryptoBoringSSL`), plus CryptoKit. That is "industry-standard algorithm not provided by the Apple OS" in Apple's documentation table (developer.apple.com/help/app-store-connect/reference/app-information/export-compliance-documentation-for-encryption/). For that row Apple asks for the French encryption declaration only when the app is sold in France, and no CCATS.

Recommendation: remove France from availability for version 1, answer the App Store Connect export questions as "standard encryption that the OS does not provide", keep `ITSAppUsesNonExemptEncryption: NO` (project.yml:61) only if App Store Connect accepts that answer without documents, and file the BIS annual self-classification report for mass-market software (5D992.c, bis.gov mass-market page). If France must stay, set the key to YES, upload the French declaration, and add the returned `ITSEncryptionExportComplianceCode`. The filing deadline was not verified (commonly cited as 1 February). Apple says the developer carries the liability for a wrong exemption claim; counsel is optional but advised.

### 8.4 Other review items

- Privacy policy URL (guideline 5.1.1(i)); required for every app. A page in `site/` (row 27).
- App Privacy: "No, we do not collect data from this app" is true only while Kessik sends nothing to the developer or partners. SSH traffic goes to the user's own Mac. Adding crash reporting or analytics changes the answer.
- Remote control of a Mac: guideline 4.2.7 fits Kessik Remote (user-owned computer on a local network, software runs on the host). Say in the review notes that SSH away from home is an SSH client feature.
- Executable code (2.5.2): the terminal runs commands on the remote host, not on the device. Add no local scripting or plugins.
- IPv6-only networks must work (2.5.5).

### 8.5 Kessik Remote distribution

The Mac App Store requires the App Sandbox (guideline 2.4.5(i)), and an Apple DTS engineer states that a sandboxed app cannot use the Accessibility privilege (developer.apple.com/forums/thread/780626, a forum answer, not policy). Kessik Remote uses Accessibility and event posting, so it ships as a Developer ID app, signed and notarized (`notarytool` with a team API key), downloaded from the Kessik site. Onboarding links to that page. Row 29.

### 8.6 Uploads with an App Store Connect API key

A team key (individual keys cannot use `notarytool`), role App Manager (Developer is enough to upload; App Manager also manages testers and metadata). The `.p8` file downloads once. It lives in Zach's login Keychain as a generic password, never in the agent's store, a spool, a repository or the library. A fixed script, `scripts/upload.sh`, run by the bridge as Zach, reads it into a 0600 file in a 0700 temp folder, archives the public flavor, runs `xcodebuild -exportArchive -authenticationKeyPath <p8> -authenticationKeyID <id> -authenticationKeyIssuerID <issuer>` with `scripts/ExportOptions.plist` (method `app-store-connect`, already in the repository), and deletes the file. The flag spellings were not verified on an official page; check `xcodebuild -help` first. The agent can only ask for "upload build X", kind `upload`, level 3. Submitting for review stays with Zach. Ships off (row 28).

### 8.7 What only Zach can do

1. Create the App ID `<prefix>.kessik` in the developer portal and the App Store Connect record "Kessik". Needs the Account Holder or Admin login.
2. Create the App ID `<prefix>.kessik.home` for development signing only. Do not make an App Store Connect record for it.
3. Create the App ID for Kessik Remote (`<prefix>.kessik.remote`) and a Developer ID Application certificate, if none exists. The signing machine is the MacBook (it holds the certificates, per the wk release rule).
4. Create a team App Store Connect API key with the App Manager role; store the `.p8` in the login Keychain of the Mac that uploads; note the Key ID and Issuer ID in Users and Access > Integrations.
5. Decide France for version 1, answer the export compliance questions, and file the BIS self-classification report.
6. Publish the privacy policy page (`./scripts/kessik deploy` after row 27) and enter its URL in App Store Connect.
7. Answer App Privacy ("No data collected", if still true at submission).
8. Ask App Review about demo mode, and write the review notes.
9. Make the App Store screenshots and text (`scripts/store-shots.sh` exists).
10. Run the first TestFlight upload, then submit for review.
11. Run `cd ~/Developer/home-server && make assistant-install` after each server row that needs it, and `make bridge-install` once.
12. Run `wk init` in kessik and home-server on the mini, if Zach wants warm worktrees for jobs there.
13. Review the job settings deny list and the union with `~/.claude/settings.json`, mark shareable preferences, and only then turn a kind out of shadow mode.

## 9. Secret broker (brief 4.2.2, review A11): design only

Nothing here is built tonight. No credential is stored, and `sudoers` and PAM stay as they are.

Threats that decide it. The agent reads hostile mail and calendar text, so a model that knows a secret can be steered to type it in the wrong place; a local model does not remove that risk. A job can draw a fake `sudo` prompt in its pane, and a real `sudo` in a pane leaves a root ticket the job can reuse. A Keychain item on the mini puts the secret on the machine that reads mail.

Sudo: Kessik is the broker (A11). The card names the fixed command and the commit, for example "Install home-server at commit f801a4e: `make assistant-install`". After Face ID, Kessik opens a fresh exec channel on its own admin SSH login (not tmux, not a job pane), checks that `git -C ~/Developer/home-server rev-parse HEAD` equals the named commit and the tree is clean, runs `sudo -S -p '' -- /bin/sh -c 'cd <repo> && make assistant-install'` with the password from the iPhone Keychain on stdin, then `sudo -k`. The password never passes through the agent, a spool, a log or the cloud. Every fill is logged by name, target and commit, without the value. Kind `fill-credential`, level 4, signed with the biometric Enclave key. No standing approvals until Zach asks for them.

Websites: Chrome's password manager or Apple Passwords autofill only. The agent does not fill. No password manager CLI is installed on the mini (checked `/opt/homebrew/bin` and `brew list`; the library names none).

Options compared:

| Option | Verdict | Why |
|---|---|---|
| Kessik as broker for sudo | Recommended | Secret stays on the phone; one fixed command; Face ID each time |
| `NOPASSWD` rule for `make assistant-install` | Rejected | Gives root to anything that can edit the repository, and jobs can |
| Touch ID for sudo (`pam_tid`) | Good when Zach sits at the Mac; not for remote use | Needs Zach's finger at the Mac; a PAM change Zach makes himself |
| Keychain item on the mini, filled by a Zach-side program | Rejected | Secret on the machine that reads hostile mail; a job can fake the target prompt |
| Browser autofill for websites | Recommended | Already fills logins with no agent |

Row 36, Default, Deep review.

## 10. Rows for Phase 2

Gates. Kessik: `xcodegen generate`, then `xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation` (the known `ImageUploadTests.testOtherImagesBecomeJPEG` failure excepted), and for UI rows simulator screenshots at the default size and AX5. home-server: `make assistant-test` and `make loop-test`, plus `make boundary-test` and `make bridge-test` once rows 1 and 2 add them. Live job-loop checks run only in `~/Developer/sandbox/kessik-test` with `haiku`.

Hot files and the rows that must serialize:

- home-server `brain.py`: row 1 only tonight (board row 32 later). `cli.py` and `store.py`: rows 1, 9, 21, in that order.
- home-server `Makefile`: rows 1, 2 (small target additions; row 2 after row 1).
- Kessik `AssistantModels.swift`: rows 11, 12, 13. `ChatView.swift`: rows 12, 13, 19. Chain: 11, 12, 13, 18, 19.
- Kessik `RootView.swift`: rows 15, 22. `KessikApp.swift`: rows 15, 22, 24, in that order.

Auto-answers, auto-starts, credential paths and App Store uploads ship off in every row.

### Row 0 (Phase 2 setup, before any build)

0. kessik and home-server, with personal-config. Boards and gate commands. Run `bun run src/cli.ts init <repo> --yes --force --dry-run`, then without `--dry-run`, for Kessik; set `gateCommand` in both repositories' `.personal-config.json`; convert home-server's 5-column board to the 7-column format so one parser reads both. Files: `kessik/PASSOFF.md`, `kessik/passoff/`, `kessik/.personal-config.json`, `home-server/.personal-config.json`, `home-server/passoff/README.md`. Tier: Mechanical. Gate: `bun run src/cli.ts passoff next --json` parses both boards. Screen: none. Password: no. Deep review: no. Waits on: nothing.

### (a) Job loop and safety: Build tonight, in this order

1. home-server. Topics, taint and the clean-room writer (A1, A2, B8, phone format). Add the topics table and per-topic taint; `history()` returns the current topic only; `propose_handoff` takes a message id and a clean-room call writes the task; `personal_warnings` sets `auto_ok`; add a `topic-new` verb, the phone-format rule in the prompt, and `make boundary-test` with its first hostile cases. Files: `agent/assistant/store.py`, `agent/assistant/brain.py`, `agent/assistant/cli.py`, `agent/assistant/cleanroom.py` (new), `agent/prompts/assistant.md`, `agent/prompts/cleanroom.md` (new), `eval/assistant_selftest.py`, `eval/boundary_selftest.py` (new), `eval/fixtures/boundary/` (new), `Makefile`. Tier: Default. Gate: assistant-test, loop-test, boundary-test (a mail read in topic 1 does not lock topic 2; the clean-room call's captured messages hold no fact text). Screen: none. Password: yes. Deep review: yes. Waits on: nothing.
2. home-server. Bridge core, spool and breaker (A4, A10, B6). New `bridge/` package with the spool rules (O_NOFOLLOW, owner, size, exact keys), the state folder, the CLI and daemon, `breaker`, `status`, `export`, `prefs-add`, `prefs-del`, the LaunchAgent and `make bridge-install`; `16-assistant.sh` sets `events/` to 0755 and makes `requests/`, `answers/`, `starts/`, `export/`, `results/` with the modes in 2.4. Files: `bridge/__init__.py`, `bridge/spool.py`, `bridge/owned.py`, `bridge/breaker.py`, `bridge/cli.py`, `bridge/daemon.py` (all new), `launchd/com.zach.home-bridge.plist` (new), `scripts/17-bridge.sh` (new), `scripts/16-assistant.sh`, `Makefile`, `eval/bridge_selftest.py` (new). Tier: Default. Gate: bridge-test with the negative file cases of 2.5, assistant-test. Screen: none. Password: yes (spool modes); `make bridge-install` is a Zach step without a password. Deep review: yes. Waits on: row 1 (Makefile only).
3. claude-home. Job settings template and preamble (A5, B5). Add `jobs/settings.job.json` and `reference/job-preamble.md` as in 2.6, and a "What goes where" line in the README. Files: `jobs/settings.job.json` (new), `reference/job-preamble.md` (new), `README.md`. Tier: Mechanical. Gate: `python3 -m json.tool jobs/settings.job.json`, `scripts/install.sh --check`, proof P5 after row 6. Screen: none. Password: no. Deep review: yes. Waits on: nothing.
4. library. Zach-owned policy, preferences, recipes and approval key files. Add `agent-policy.json` with the table of 2.7 and every `auto` switch false, an empty `preferences-shareable.md`, an empty `job-recipes.json`, an empty `approval-keys.txt`, README lines for each, and fix projects.md:71 (home-server is git). Files: `agent-policy.json`, `preferences-shareable.md`, `job-recipes.json`, `approval-keys.txt` (all new), `README.md`, `projects.md`. Tier: Light. Gate: `python3 -m json.tool` on both JSON files; README names each file. Screen: none. Password: no. Deep review: no (Zach reads the policy before any switch turns on). Waits on: nothing.
5. home-server. Fixed action kinds, levels and floors (A6). The kind list and floors in code, the policy loader from `origin/main`, effective level as the higher of file and floor, level 3 on a missing file, Enclave signature check for level 3 and 4 and for permission decisions. Files: `bridge/kinds.py`, `bridge/policy.py`, `bridge/signature.py` (all new), `eval/bridge_selftest.py`. Tier: Default. Gate: bridge-test (a file that sets fill-credential to 1 still gives 4; an unknown kind is refused; a bad signature is refused). Screen: none. Password: no. Deep review: yes. Waits on: rows 2, 4.
6. home-server. Start verb with worktree preflight (B1). Validation, admission stub, `git fetch` and base commit, `wk new <row>` or `git worktree add`, settings and preamble from `origin/main` of claude-home, tmux start; `job-event` gets the pid in its file name. Files: `bridge/start.py`, `bridge/worktree.py`, `bridge/gitread.py` (all new), `agent/assistant/job-event.sh`, `eval/bridge_selftest.py`. Tier: Default. Gate: bridge-test; live: a haiku job in kessik-test starts in `.claude/worktrees/job-N` on `job/N`, the base is recorded, the main checkout is untouched, P5 passes. Screen: none. Password: yes (`job-event` is installed by assistant-install). Deep review: yes. Waits on: rows 2, 3, 5.
7. home-server. Result, close and the independent gate run (B2, B5, A14). `job-stop` hook, summary block parser, commits and diff stat from the base, gate from `.personal-config.json` under `sandbox-exec` (or `wk run --slot`), `results/job-N.json`, close and stop rules, `main_moved` check; the agent's `list_jobs` merges result files. Files: `bridge/result.py`, `bridge/gate.py`, `bridge/gate.sb`, `bridge/close.py`, `bridge/stop_hook.py` (all new), `agent/assistant/jobs.py`, `eval/bridge_selftest.py`, `eval/assistant_selftest.py`. Tier: Default. Gate: bridge-test, assistant-test; live: a kessik-test job ends and its result shows commits, diff stat and "passed" from the bridge's own run. Screen: none. Password: yes (`jobs.py`). Deep review: yes. Waits on: rows 0, 6.
8. home-server. Question and permission hooks and Zach's reply path (A4, A5). `job-ask` with the 20-second and 9-minute waits and its own exit before the timeout; decisions only from the bridge; permission requests only from Zach with a signature; free text by deny reason; plain replies by `tmux send-keys -l`. Files: `bridge/ask_hook.py`, `bridge/decide.py`, `bridge/reply.py` (all new), `eval/bridge_selftest.py`. Tier: Default. Gate: bridge-test (an agent answer for a permission request is dropped and trips the breaker; a fourth answer and a repeated question go to Zach); proofs P1 to P4 in kessik-test. Screen: none. Password: no. Deep review: yes. Waits on: row 6.
9. home-server. Agent matcher and shadow mode (A4, B3). The agent reads `requests/`, runs the matching call on the question and the exported shareable preferences only, writes index-only answer files; the bridge logs would-answers while Zach answers and reports the match rate for each kind; a `shadow-stats` verb. Files: `agent/assistant/answers.py` (new), `agent/prompts/match.md` (new), `agent/assistant/cli.py`, `agent/assistant/store.py`, `bridge/shadow.py` (new), `eval/assistant_selftest.py`, `eval/fixtures/boundary/`. Tier: Default. Gate: assistant-test, boundary-test (the matching call's messages hold no fact, history or tool result), bridge-test. Screen: none. Password: yes. Deep review: yes. Waits on: rows 1, 8.
10. home-server. Gone sessions and stale job states. Every 5 minutes the bridge checks that each started job's tmux session exists; a missing session gets an `end` event and the job moves to finished or failed, so jobs no longer sit in "waiting" forever (the spool today holds only `working` and `stop` events for jobs 2 to 5). Files: `bridge/daemon.py`, `bridge/close.py`, `eval/bridge_selftest.py`. Tier: Mechanical. Gate: bridge-test with a fake tmux. Screen: none. Password: no. Deep review: no. Waits on: row 7.
11. kessik. Bridge client and shareable preferences in About me (A4). A `BridgeLink` that runs the bridge CLI over the admin login and signs level 3 and 4 requests with the Enclave key; a "Share with Claude" switch on each fact that calls `prefs-add` and `prefs-del`; register the approval key once. Kessik Home only. Files: `Kessik/Features/Assistant/BridgeLink.swift` (new), `Kessik/Features/Assistant/FactsView.swift`, `Kessik/Features/Assistant/AssistantModels.swift`, `KessikTests/BridgeTests.swift` (new). Tier: Default. Gate: Kessik tests; screenshots of About me at default and AX5. Screen: one element. Password: no. Deep review: yes. Waits on: rows 2, 4, 5.
12. kessik. One chat, topic dividers, the job card in place, start through the bridge (A1, A13). The Assistant tab becomes the newest chat with a toolbar menu for Jobs, Drafts, About me and Health; Recent chats goes; `HandoffCardView` becomes a job card that updates in place (state, elapsed, last pane line, commits, diff stat, gate word, Stop, Expired grey); Approve calls `bridge start`; haptics on approve and reject. Files: `Kessik/Features/Assistant/ChatView.swift`, `Kessik/Features/Assistant/AssistantModels.swift`, `Kessik/Features/Assistant/HandoffCardView.swift` (renamed `JobCardView.swift`), `Kessik/Features/Assistant/JobStart.swift`, `Kessik/Features/Assistant/JobsView.swift`, `Kessik/Features/Assistant/AssistantView.swift`, `Kessik/Features/Assistant/BridgeLink.swift`, `KessikTests/AssistantTests.swift`, `KessikTests/DetachedStartTests.swift`. Tier: Default. Gate: Kessik tests, screenshots, a live kessik-test job started from the simulator. Screen: one screen (Assistant becomes the chat). Password: no. Deep review: no. Waits on: rows 1, 6, 7, 11.
13. kessik. Question card, quiet answer lines and reply (4.2, A4). One card for a waiting question with choice rows and a reply field; Allow and Deny for a permission request, signed; "Answer on the Mac"; quiet "Answered for you" lines that open to the question and the preference. Files: `Kessik/Features/Assistant/ChatView.swift`, `Kessik/Features/Assistant/QuestionCardView.swift` (new), `Kessik/Features/Assistant/AssistantModels.swift`, `Kessik/Features/Assistant/BridgeLink.swift`, `KessikTests/BridgeTests.swift`. Tier: Default. Gate: Kessik tests; live P1 to P3 answered from the simulator. Screen: one element. Password: no. Deep review: yes. Waits on: rows 8, 9, 12.

### (b) Calm pages UI and clean-up: Build tonight

14. kessik. Calm components (6.3). Add the new components as their own files, button styles in `Theme`, and the `ListRow` wrap change. Files: `Kessik/Components/PageHeader.swift`, `Kessik/Components/PageState.swift`, `Kessik/Components/CalmState.swift`, `Kessik/Components/CalmCard.swift`, `Kessik/Components/SkeletonRows.swift`, `Kessik/Components/CalmButtons.swift`, `Kessik/Components/InsetQuote.swift`, `Kessik/Components/ChoiceCard.swift`, `Kessik/Components/SheetScaffold.swift` (all new), `Kessik/Components/ListRow.swift`, `Kessik/Theme/Theme.swift`, `KessikTests/CalmComponentTests.swift` (new). Tier: Default (a new shared primitive). Gate: Kessik tests; a preview screenshot of each component at default and AX5. Screen: none. Password: no. Deep review: no. Waits on: nothing (touches no hot file; may run beside rows 1 to 9).
15. kessik. One connection status (A13). A shared `ConnectionState` from the liveness checks feeds every `PageHeader`; health shows only when something is wrong. Files: `Kessik/App/RootView.swift`, `Kessik/App/ConnectionState.swift` (new), `Kessik/SSH/Liveness.swift`, `Kessik/App/KessikApp.swift`. Tier: Mechanical. Gate: Kessik tests. Screen: none. Password: no. Deep review: no. Waits on: row 14.
16. kessik. Sessions and terminal calm pass. Apply the specs in 6.2 for Sessions, the Mac menu and the terminal states; remove addresses and raw errors. Files: `Kessik/Features/Sessions/SessionsView.swift`, `Kessik/Features/Sessions/MacMenu.swift`, `Kessik/Features/Sessions/TailscaleOffer.swift`, `Kessik/Features/Sessions/QuickConnectSheet.swift`, `Kessik/Features/Terminal/TerminalScreen.swift`, `Kessik/SSH/SSHSession.swift`. Tier: Mechanical. Gate: Kessik tests; screenshots of sessions-login, sessions-offline, terminal-password and terminal-error at default and AX5 with no clipped label. Screen: none new. Password: no. Deep review: no. Waits on: rows 14, 15.
17. kessik. Remote calm pass. Hide the pad and buttons while not connected; one sentence and Open Sessions. Files: `Kessik/Features/Remote/RemoteView.swift`. Tier: Mechanical. Gate: Kessik tests; screenshots at default and AX5. Screen: none new. Password: no. Deep review: no. Waits on: rows 14, 15.
18. kessik. Assistant pages calm pass. Jobs, Drafts, About me and Health as in 6.2, with skeletons, pull to refresh, one-state rule and generic copy (removes the FactsView, JobsView and "Mini online" strings). Files: `Kessik/Features/Assistant/AssistantView.swift`, `Kessik/Features/Assistant/JobsView.swift`, `Kessik/Features/Assistant/DraftsView.swift`, `Kessik/Features/Assistant/FactsView.swift`, `Kessik/Features/Assistant/HealthSheet.swift`, `Kessik/Features/Assistant/AssistantStyle.swift`. Tier: Mechanical. Gate: Kessik tests; screenshots at default and AX5. Screen: none new. Password: no. Deep review: no. Waits on: rows 13, 14.
19. kessik. Chat calm pass. Bubbles with the time inside, day separators, event pills, reply chips, round send button, failed-send retry, and `BlockText` for bullets and bold; generic starters. Files: `Kessik/Features/Assistant/ChatView.swift`, `Kessik/Components/ChatBubble.swift`, `Kessik/Components/DaySeparator.swift`, `Kessik/Components/EventPill.swift`, `Kessik/Components/ReplyChips.swift`, `Kessik/Components/Composer.swift`, `Kessik/Components/BlockText.swift` (all new except ChatView), `KessikTests/BlockTextTests.swift` (new). Tier: Mechanical. Gate: Kessik tests; screenshots of chat at default and AX5. Screen: none new. Password: no. Deep review: no. Waits on: rows 13, 18.
20. kessik. Settings calm pass. Five sections, Terminal folded into Appearance, addresses only in Edit Mac, Edit Mac with Save in the toolbar and an Advanced group, the Assistant settings sentence. Files: `Kessik/Features/Settings/SettingsView.swift`, `Kessik/Features/Settings/MacsSection.swift`, `Kessik/Features/Assistant/AssistantSection.swift`, `Kessik/Features/Settings/SecuritySection.swift`. Tier: Mechanical. Gate: Kessik tests; screenshots at default and AX5. Screen: none new. Password: no. Deep review: no. Waits on: row 14.
21. home-server. Server clean-up (A14). Prune finished, failed, rejected and expired jobs and their turns after 90 days; proposed cards expire after 3 days (new state `expired`, no chat line); `delete-conv` removes its turns and cards; rotate `audit.jsonl`; never prune facts; the bridge prunes spool files older than 30 days. Files: `agent/assistant/store.py`, `agent/assistant/cli.py`, `agent/assistant/jobs.py`, `bridge/spool.py`, `eval/assistant_selftest.py`, `eval/bridge_selftest.py`. Tier: Mechanical. Gate: assistant-test with a prune test on synthetic dates, bridge-test. Screen: none. Password: yes. Deep review: no. Waits on: rows 7, 9.

### (c) Onboarding, App Store readiness and the two editions

22. kessik. Two editions and the public build check (8.1). Build tonight. `project.yml` gets the "Kessik" and "Kessik Home" targets or configurations with `KESSIK_HOME` and the source exclusion; `./scripts/kessik phone` builds Kessik Home; `archive` builds Kessik and runs `scripts/check-public.sh`; RootView shows the Assistant tab only under the flag. Files: `project.yml`, `Config/Base.xcconfig`, `Config/Home.xcconfig` (new), `Config/Local.xcconfig.example`, `scripts/kessik`, `scripts/archive.sh`, `scripts/check-public.sh` (new), `Kessik/App/RootView.swift`, `Kessik/App/KessikApp.swift`, `KessikTests/EditionTests.swift` (new). Tier: Default. Gate: both flavors build; Kessik tests; `check-public.sh` passes on the public build and fails on a planted string. Screen: none. Password: no. Deep review: no. Waits on: row 15.
23. kessik. Personal data out of shared code, comments and tests. Build tonight. Generic names in the listed comments and test fixtures; script comments without other private repository names. Files: `Kessik/SSH/MacFinder.swift`, `Kessik/Models/SSHLine.swift`, `KessikTests/SSHLineTests.swift`, `KessikTests/JumpHostTests.swift`, `KessikTests/MacListTests.swift`, `KessikTests/AssistantTests.swift`, `KessikTests/DetachedStartTests.swift`, `KessikTests/TailscaleAddressTests.swift`, `KessikTests/TailscaleSocketTests.swift`, `scripts/store-shots.sh`. Tier: Mechanical. Gate: Kessik tests; `check-public.sh`; a grep for the personal words over `Kessik/` and `KessikTests/` returns nothing outside `KESSIK_HOME` code. Screen: none. Password: no. Deep review: no. Waits on: rows 12, 22.
24. kessik. First-run onboarding and the connect step flow (7). Build tonight. `StepFlow` and `StepProgress`, the four steps, the connect guide as a step flow, Setup guides in About > Guides, Add Mac on the empty Sessions page opens the flow. Files: `Kessik/Features/Onboarding/OnboardingFlow.swift` (new), `Kessik/Components/StepFlow.swift` (new), `Kessik/Components/StepProgress.swift` (new), `Kessik/App/KessikApp.swift`, `Kessik/Features/Guides/Guides.swift`, `Kessik/Features/Sessions/SessionsView.swift`. Tier: Default. Gate: Kessik tests; screenshots of each step at default and AX5. Screen: one screen. Password: no. Deep review: no. Waits on: rows 14, 16, 22.
25. kessik. Tab setup flows for Remote, Assistant and Tailscale, each with a live check. Board row. Files: `Kessik/Features/Onboarding/RemoteSetup.swift`, `AssistantSetup.swift`, `TailscaleSetup.swift` (new), `Kessik/Features/Settings/SettingsView.swift`, `Kessik/Features/Remote/RemoteView.swift`. Tier: Default. Gate: Kessik tests, screenshots. Screen: one screen each. Password: no. Deep review: no. Waits on: rows 17, 20, 24.
26. kessik. Demo mode for App Review (8.2). Board row. A local fake host with a recorded session and Remote screen, entered from onboarding. Files: `Kessik/Features/Demo/` (new), `Kessik/Features/Onboarding/OnboardingFlow.swift`, `Kessik/Models/Models.swift`. Tier: Default. Gate: Kessik tests; demo works in airplane mode. Screen: none new. Password: no. Deep review: no. Waits on: row 24 and Apple's answer.
27. kessik. Privacy policy page and store text drafts in `site/` (8.4). Board row. Files: `site/src/pages/privacy.astro` (new), `design/store/` text. Tier: Mechanical. Gate: `npm run build` in `site/`. Screen: none. Password: no. Deep review: no. Waits on: nothing; deploy is Zach's step 6.
28. kessik and home-server. TestFlight upload with the API key (8.6). Board row. `scripts/upload.sh` and a bridge `upload` verb, kind `upload`, level 3, off by default. Files: `kessik/scripts/upload.sh` (new), `home-server/bridge/upload.py` (new), `home-server/eval/bridge_selftest.py`. Tier: Default. Gate: bridge-test; a dry run that stops before the upload. Screen: one element (a card). Password: no (the Keychain prompt is Zach's). Deep review: yes. Waits on: rows 5, 22 and Zach's step 4.
29. kessik. Kessik Remote as a notarized Developer ID download (8.5). Board row. Files: `scripts/kessik`, `Remote/`, `site/src/pages/remote.astro` (new). Tier: Mechanical. Gate: `spctl -a -vv` accepts the build; the page builds. Screen: none. Password: no. Deep review: no. Waits on: Zach's step 3.

### (d) The rest, by value: Board rows

30. home-server and claude-home. Canary tripwire (B4). Fake facts seeded in the fact store and `canaries.txt`; the bridge scans every task before start; `hooks/job-canary.sh` blocks later prompts with a canary and trips the breaker. Files: `home-server/bridge/canary.py` (new), `home-server/bridge/start.py`, `claude-home/hooks/job-canary.sh` (new), `claude-home/jobs/settings.job.json`, `home-server/eval/bridge_selftest.py`. Tier: Deep (the item is Deep in the review). Gate: bridge-test; a planted canary in a kessik-test task is refused before start. Screen: none. Password: no. Deep review: is itself Deep. Waits on: row 6, and Zach naming the row for a Deep build.
31. home-server. Second auditor on the router model (A8). Grammar-constrained one-token check on :8081, text passed as quoted data, fail closed; it can add a tap, never remove one; measured false-pass rate on a fixed set, authorizes nothing above 2 percent. Files: `agent/assistant/auditor.py` (new), `agent/prompts/auditor.md` (new), `agent/assistant/cleanroom.py`, `eval/auditor_set/` (new), `eval/boundary_selftest.py`. Tier: Default. Gate: boundary-test and the measured rate. Screen: none. Password: yes. Deep review: yes. Waits on: row 1. Must land before `auto.start` can be true.
32. home-server. Board export and board tools (A9). The bridge exports board tables (number, title, status, model, size; cells cut to 120 characters); `list_board` (no taint) and `read_board_item` (taints). Files: `bridge/boards.py` (new), `agent/assistant/brain.py`, `agent/assistant/cli.py`, `eval/assistant_selftest.py`, `eval/boundary_selftest.py`. Tier: Default. Gate: assistant-test, boundary-test. Screen: none. Password: yes. Deep review: yes. Waits on: rows 0, 9.
33. home-server. Reference cards (A3; brief 4.6 items 1, 2, 6 and planning candidates). `propose_reference(repo, kind, id)` with kinds row, recipe, release, candidate; the bridge resolves the prompt from the board or `job-recipes.json`; a row starts `/delegate <row>`; schedules are a recipe field. Files: `agent/assistant/brain.py`, `agent/assistant/store.py`, `bridge/reference.py` (new), `bridge/start.py`, `eval/assistant_selftest.py`, `eval/bridge_selftest.py`. Tier: Default. Gate: assistant-test, bridge-test, boundary-test. Screen: none. Password: yes. Deep review: yes. Waits on: row 32.
34. kessik. Reference card and choice cards in the chat (A3, A13). Two to five `ChoiceCard`s, one tap starts the selected ones; repo pick uses the same component. Files: `Kessik/Features/Assistant/ChatView.swift`, `Kessik/Features/Assistant/AssistantModels.swift`, `Kessik/Features/Assistant/JobCardView.swift`. Tier: Mechanical. Gate: Kessik tests, screenshots. Screen: one element. Password: no. Deep review: no. Waits on: row 33.
35. home-server and kessik. Proposals queue and learning the boundaries (A7, A13). One card type (Accept, Not now) for shareable marks, level proposals and weekly learned lines; Kessik applies accepted ones to Zach-owned files with Face ID. Files: `bridge/proposals.py` (new), `agent/assistant/store.py`, `Kessik/Features/Assistant/ProposalCardView.swift` (new), `Kessik/Features/Assistant/BridgeLink.swift`. Tier: Default. Gate: bridge-test (three approvals on one day do not count; a rejection restores level 3), Kessik tests. Screen: one element. Password: yes. Deep review: yes. Waits on: rows 5, 9. Server part first.
36. kessik. Kessik as the sudo broker (A11, section 9). Files: `Kessik/Features/Assistant/SudoBroker.swift` (new), `Kessik/SSH/MacLink.swift`, `Kessik/SSH/Keychain.swift`, `KessikTests/SudoBrokerTests.swift` (new). Tier: Default. Gate: Kessik tests; a live run of `make assistant-install` with Face ID. Screen: one element. Password: the run itself uses it, through Face ID. Deep review: yes. Waits on: row 11.
37. home-server. Stuck-job watchdog (B7). No event for 30 minutes while working, or too many turns, gives one pill with Nudge and Stop. Files: `bridge/watchdog.py` (new), `bridge/daemon.py`, `eval/bridge_selftest.py`. Tier: Mechanical. Gate: bridge-test. Screen: one element. Password: no. Deep review: no. Waits on: row 7.
38. home-server. Nightly live loop check (B9). One haiku job in kessik-test: start, question, answer, finish; the result feeds the status sentence. Files: `bridge/selfcheck.py` (new), `launchd/com.zach.home-bridge.plist`. Tier: Mechanical. Gate: one manual run passes. Screen: none. Password: no. Deep review: no. Waits on: rows 8, 9.
39. home-server. Admission check (A13; brief 4.6 items 13, 16). Usage (with `weekly-usage-guard`), disk, running jobs, MacBook power, quiet hours. Files: `bridge/admission.py` (new), `bridge/start.py`, `eval/bridge_selftest.py`. Tier: Mechanical. Gate: bridge-test. Screen: none. Password: no. Deep review: no. Waits on: row 6.
40. kessik. Notify rule, Live Activity and deep links (A13, B12; brief 4.6 item 14). Blocking questions push, the rest waits; a Live Activity started while the app is open; `kessik://job/N`. Files: `project.yml`, `KessikWidgets/` (new extension), `Kessik/App/KessikApp.swift`, `Kessik/App/DeepLink.swift` (new). Tier: Default. Gate: Kessik tests; a manual Live Activity check. Screen: none new. Password: no. Deep review: no. Waits on: rows 12, 22.
41. home-server. Activity verb: everything the agent and bridge did since a time (brief 4.6 item 11). Files: `agent/assistant/cli.py`, `agent/assistant/store.py`, `bridge/cli.py`. Tier: Mechanical. Gate: assistant-test, bridge-test. Screen: none. Password: yes. Deep review: no. Waits on: row 21.
42. kessik. Morning brief line: the activity since last open, with the shadow match rate. Files: `Kessik/Features/Assistant/ChatView.swift`, `Kessik/Features/Assistant/AssistantModels.swift`. Tier: Mechanical. Gate: Kessik tests, screenshots. Screen: one element. Password: no. Deep review: no. Waits on: row 41.
43. home-server. Land, revert and resume verbs (brief 4.6 items 3, 4; resume from 4.4). Land merges `job/N` and pushes per `autonomy.md`; revert uses `git revert`, never a reset; resume starts `claude --resume <session id>` in a fresh tmux. Files: `bridge/land.py`, `bridge/revert.py`, `bridge/resume.py` (all new), `eval/bridge_selftest.py`. Tier: Default. Gate: bridge-test; live in kessik-test. Screen: none. Password: no. Deep review: yes. Waits on: rows 5, 7.
44. kessik. Diff review on the phone with Push, Ask for changes and Undo on the job card. Files: `Kessik/Features/Assistant/JobCardView.swift`, `Kessik/Features/Assistant/DiffSheet.swift` (new), `Kessik/Features/Assistant/BridgeLink.swift`. Tier: Mechanical. Gate: Kessik tests, screenshots. Screen: one sheet. Password: no. Deep review: no. Waits on: row 43.
45. home-server. PR and CI watcher (brief 4.6 item 5): a failed check or review comment becomes a card with "Fix it" (a reference card). Files: `bridge/watch_gh.py` (new), `eval/bridge_selftest.py`. Tier: Default. Gate: bridge-test with recorded `gh` output. Screen: none new. Password: no. Deep review: no. Waits on: row 33.
46. kessik. Share sheet extension and notes to board (A15; brief 4.6 items 7, 8). Content goes from Kessik over the admin login, not through the agent; shared items taint the topic; notes use the `notes-to-board` skill as a job. Files: `project.yml`, `KessikShare/` (new extension), `Kessik/Features/Assistant/BridgeLink.swift`. Tier: Default. Gate: Kessik tests; a manual share. Screen: one sheet. Password: no. Deep review: yes. Waits on: rows 22, 33.
47. kessik. App Shortcuts and on-device dictation (brief 4.4, 4.6 item 9). `AppShortcutsProvider` for "Ask the assistant" and "Open the latest job"; Siri speaks no mail or calendar text. Files: `Kessik/App/Shortcuts.swift` (new), `Kessik/Features/Assistant/ChatView.swift`. Tier: Mechanical. Gate: Kessik tests; shortcuts appear in the Shortcuts app. Screen: none. Password: no. Deep review: no. Waits on: row 19.
48. kessik. Offline queue (brief 4.6 item 10): messages wait on the phone until the Mac answers. Files: `Kessik/Features/Assistant/ChatView.swift`, `Kessik/Features/Assistant/OutboxStore.swift` (new). Tier: Mechanical. Gate: Kessik tests. Screen: one element. Password: no. Deep review: no. Waits on: row 19.
49. home-server. Search over chats, jobs and facts (A15; brief 4.6 item 17). SQLite FTS on the mini; results taint the topic. Files: `agent/assistant/store.py`, `agent/assistant/brain.py`, `agent/assistant/cli.py`, `eval/assistant_selftest.py`. Tier: Mechanical. Gate: assistant-test, boundary-test. Screen: none (a Kessik search field is a later row). Password: yes. Deep review: yes. Waits on: row 32.
50. home-server and kessik. MacBook as a second worker (A12; brief 4.6 item 18). Kessik starts the job over its own MacBook login; no tap only on power, idle over 10 minutes, a fresh worktree and `caffeinate -s`. Files: `Kessik/Features/Assistant/BridgeLink.swift`, `home-server/bridge/admission.py`, `claude-home/jobs/settings.job.json`. Tier: Default. Gate: Kessik tests, bridge-test. Screen: one element. Password: no. Deep review: no. Waits on: rows 39, 43.
51. home-server. Self-healing for user-level parts (brief 4.6 item 15): restart the bridge and report; LaunchDaemon restarts go through the sudo broker. Files: `bridge/heal.py` (new), `eval/bridge_selftest.py`. Tier: Mechanical. Gate: bridge-test. Screen: none. Password: no. Deep review: no. Waits on: row 36.
52. home-server. Tier feedback (B10): turns and tokens for each job by tier, with `wk stats`, as proposals. Files: `bridge/tiers.py` (new), `bridge/result.py`. Tier: Mechanical. Gate: bridge-test. Screen: none. Password: no. Deep review: no. Waits on: rows 7, 35.
53. home-server. Calendar-aware timing (B11): hold lines that do not block during a calendar event. Local data only. Files: `agent/assistant/jobs.py`, `eval/assistant_selftest.py`. Tier: Mechanical. Gate: assistant-test. Screen: none. Password: yes. Deep review: no. Waits on: row 21.
54. home-server. Hygiene sweep (B13): weekly leftover worktrees, unpushed commits and unmerged job branches as one line with a "Land" reference card, using `wk gc` and the `land-worktrees` skill. Files: `bridge/hygiene.py` (new), `eval/bridge_selftest.py`. Tier: Mechanical. Gate: bridge-test. Screen: one element. Password: no. Deep review: no. Waits on: rows 33, 43.
55. personal-config (with claude-home). Completion gate inside jobs. When `HOME_AGENT_JOB` is set, the gate hook runs the gate under the same `sandbox-exec` profile as the bridge, so a job cannot run its own code outside the sandbox through the Stop hook. Files: `personal-config/templates/hooks/completion-gate.sh`, `claude-home/hooks/personal-config/completion-gate.sh`, `claude-home/jobs/settings.job.json` (`env`). Tier: Default. Gate: personal-config's own tests; a kessik-test job whose Makefile writes outside the worktree is refused. Screen: none. Password: no. Deep review: yes. Waits on: row 7.
56. home-server. Other waiting sessions from agent-status (4.8). The bridge reads `~/.cache/agent-status/` and exports a count of non-job sessions that wait for Zach. Files: `bridge/sessions.py` (new), `bridge/daemon.py`. Tier: Mechanical. Gate: bridge-test with fixture files. Screen: one element (in the status sentence). Password: no. Deep review: no. Waits on: row 2.

### Row counts

| Repository | Deep | Default | Mechanical | Light | Total |
|---|---|---|---|---|---|
| home-server | 0 | 14 | 12 | 0 | 26 |
| kessik | 0 | 12 | 14 | 0 | 26 |
| home-server and claude-home | 1 | 0 | 0 | 0 | 1 |
| claude-home | 0 | 0 | 1 | 0 | 1 |
| library | 0 | 0 | 0 | 1 | 1 |
| personal-config | 0 | 1 | 0 | 0 | 1 |
| kessik and home-server (row 0, setup) | 0 | 0 | 1 | 0 | 1 |

Mixed rows are counted under the repository named first in the row: row 28 under kessik, rows 35 and 50 under home-server. Build tonight: rows 1 to 24 (24 rows). Board rows: 25 to 56 (32 rows). Row 0 is Phase 2 setup. Total 57.

## 11. Changes after review (2026-12-10, during the build)

The Fable 5.2 review of Kessik item 3 found three faults in the job settings of section 2.6. The design said nothing on the permission mode, and that silence was wrong. These changes replace the matching text of 2.6 and 2.8:

1. A job in a terminal starts in auto mode on Claude Code 2.1.283 or later, so a model classifier would approve actions. That breaks A5. The job settings set `"defaultMode": "default"` and `"disableAutoMode": "disable"`, and the start command passes `--permission-mode default`.
2. An empty `allowedDomains` list asks in the pane; it does not refuse, and the PermissionRequest hook does not fire for it. A "do not ask again" answer would write a user-level allow. The settings add `"strictAllowlist": true`.
3. The sandbox runs commands unsandboxed when it cannot start. The settings add `"failIfUnavailable": true`.

Also added: `autoAllowBashIfSandboxed: false` (Zach approves each Bash command until he chooses otherwise; listed in the morning report), `disableAllHooks: false`, deny rules for `mcp__*`, for edits to `.claude/settings.json`, `.claude/settings.local.json` and `.mcp.json`, and for edits under `~/.ssh`, `~/Library` and the library; a 5 second timeout on the SessionEnd hook. Item 106 on the home-server board carries the notes for the start verb (read the template by SHA from a bridge-owned clone; no decision for AskUserQuestion in the permission hook; no automatic landing when a job changes its own settings files).
