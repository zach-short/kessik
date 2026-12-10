# Fable review of the overnight brief (2026-12-10)

A read-only review by Fable 5.2 of `overnight-brief-2026-12-10.md`. Where this file and the brief disagree, this file wins. Zach approved adding these to the plan.

Verified in code by the coordinator after the review: `brain.py` puts every stored fact into the system prompt of every turn (line 145); `personal_warnings` only labels a card and blocks nothing; `~/.claude/settings.json` allows `Bash(git push *)`, and jobs inherit it; `/Users/Shared/home-agent/events` is mode 1777 (`drwxrwxrwt`).
Not verified: the Claude Code flags named below (`--append-system-prompt`, the Bash sandbox, deny-rule path syntax, a prompt hook that blocks). Check the docs before a build.

## A. Refinements to the brief

**A1. One chat and the mail lock.** With one continuous chat, the first mail search removes `propose_handoff` for good. Rule: the screen shows one chat, but the context is a topic. A topic ends after 30 minutes idle or when Zach starts a new subject; a quiet divider marks it. Taint is set for each topic by mail, calendar, board item text, job output and shared items. Cloud-bound text is never written in the chat context. A clean-room call writes it, and that call sees only Zach's own message for this request, the repo list and shareable preferences: no facts, no history, no tool results. A tainted topic can still make reference cards (A3).

**A2. Auto-start and the privacy check.** Today Zach reading the card is the real check. Rule: a free-text job starts without a tap only when the clean-room writer (A1) made it, `check_task` passes, `personal_warnings` is empty and the repo is tier `own`. Any warning means one tap. For no-tap starts, `personal_warnings` blocks; it is no longer only a label.

**A3. Reference cards.** Merge "start a board row", job recipes, scheduled jobs, release buttons and planning candidates. A reference card carries `{repo, kind: row|recipe|release|candidate, id}` and no model-written text. The Zach-side bridge resolves the prompt from the repository or from a Zach-owned recipes file. A schedule is a field on a recipe. Planning candidates pass through verbatim; the local model never rewrites them. The planning prompt is a fixed template plus Zach's verbatim message, runs read-only, and is level 2.

**A4. Reply path and auto-answers.**
- Shareable preferences live in one Zach-owned file, written only by Kessik over the admin login, exported read-only to the agent.
- An agent answer file holds only `{request_id, option_index}` or `{request_id, preference_id}`. The bridge resolves the text itself, rejects anything else, checks the file owner, opens with O_NOFOLLOW and caps the size.
- The matching call sees the question and the shareable preferences only, never private facts.
- Version 1 auto-answers AskUserQuestion only. A plain question in reply text always goes to Zach, with reply chips. A fixed preamble tells each job to use AskUserQuestion for choices.
- At most 3 auto-answers for each job, never the same question twice, then Zach.
- Zach's own answer goes from Kessik over the admin login to a Zach-only folder (mode 700), never through the shared spool.
- The kill switch is a Zach-owned file that the bridge checks. Off means the bridge drops every agent answer.
- Hook wait: 20 seconds for the agent, then up to 9 minutes for Zach, then no decision.

**A5. Permission prompts.** No model ever returns `allow` on a PermissionRequest. The only source of allow is static `permissions.allow` entries that Zach reviewed; everything else goes to Zach. The review list in the morning report is the union of the job settings and `~/.claude/settings.json`. Treat any allowlisted script runner (`make *`, `npm run *`) as a full shell, because the job can edit the Makefile or `package.json`, and say so in the review. Add to job settings (check the syntax): deny Read and Bash on `~/Library`, `~/.ssh` and the library `me.md`, and turn on the Bash sandbox.

**A6. Risk levels.** The policy covers agent actions only, as a fixed list of kinds in code: start-reference, start-freetext, answer-choice, retry, stop, close-session, revert, release, fill-credential, send-message, delete. One Zach-owned file maps (kind, repo tier) to a level. The bridge enforces it; the agent's copy is advisory. Level 1: start-reference on `own`, answer-choice. Level 2: start-freetext under A2, one retry, a planning job. Level 3: release, revert, any start on `shared` or `team`. Level 4: fill-credential, send-message, delete, spend. A level 4 request is valid only when signed by Kessik's Secure Enclave key over (kind, target, nonce), and the bridge checks the signature.

**A7. Learning the boundaries.** A proposal covers one (kind, repo) from the fixed list. Only level 3 to level 2 can be proposed; level 4 and every boundary 4 item have a floor. Three approvals count only on three different days with no rejection between. Accepting needs Face ID and Kessik writes it to the Zach-owned policy file. A rule expires after 90 days. One rejection or one Undo of that kind restores level 3 at once. At most one proposal each week, and the card shows the three instances.

**A8. Second auditor.** The same Qwen with a new prompt has the same blind spots. Order of defense: (1) the clean-room writer, so private text is never in context; (2) deterministic checks: `personal_warnings`, shingle overlap against every tool result read in the last 24 hours, and canary strings (B4); (3) an auditor on the gemma router (:8081, a different model family) with grammar-constrained one-token output, the text passed as quoted data, and fail closed on a parse error. The auditor can only add a tap, never remove one. If its measured false-pass rate on the fixed set is above 2 percent, it authorizes nothing.

**A9. Board export.** The export holds the table only: number, title, status, model, size, each cell cut to 120 characters. `list_board` does not taint; `read_board_item` taints the topic. Board text never travels through the agent to Claude; a row starts by reference (A3). The export runs in the bridge every 15 minutes and when Kessik connects.

**A10. One Zach-side bridge.** One LaunchAgent, `com.zach.home-bridge`, with fixed verbs: export, start-reference, answer, result, close. It records the base commit at start and computes commits and the diff stat itself. Nothing private is ever written under `/Users/Shared`, because every job can read it. Fix the mode of the `events` folder. The bridge needs Zach logged in on the mini, so the status sentence says when it is down.

**A11. Secret broker.** No secret is ever typed into a job pane: a job can fake a sudo prompt, and a real sudo leaves a root ticket the job can reuse. A `NOPASSWD` rule on `make assistant-install` gives root to anything that can edit the repository, and a Keychain item on the mini puts the secret on the machine that reads hostile mail. Rule: for sudo, Kessik is the broker. After Face ID it runs one fixed command with `sudo -S` on its own admin SSH channel, with the password from the iPhone Keychain, in a fresh shell that is not a job, then `sudo -k`. The card names the command and the commit to install. For websites: Chrome or Apple Passwords autofill only; the agent does not fill.

**A12. MacBook power rule.** Power does not mean idle, a job in Zach's live checkout collides with his work, and closing the lid stops the job. Rule: the mini is the default. A job goes to the MacBook only when the row needs it or Zach picks it. Kessik starts it over its own login; the mini holds no key to the MacBook. It starts without a tap only when the MacBook is on power, has been idle for more than 10 minutes, and the job runs in a fresh worktree under `caffeinate -s`. On battery or in use: one tap. Events come back through Kessik.

**A13. Merges.**
- Job states, finished cards, summaries, chat pills, thread cards, diff review, undo, stop and resume become one job card that updates in place, plus one pill when it ends. Reply, Stop, Review and Undo live on that card.
- The morning brief is the activity log filtered to "since last open". No new screen.
- Health, connection status and self-healing become one status sentence. Health shows only when something is wrong.
- Live Activity, Telegram and quiet hours become one notify rule: blocking questions push, the rest waits. A pushed line holds the job number and repo only.
- Library proposals, weekly "what I learned", shareable marks and level proposals become one proposals queue with one card type (Accept, Not now), applied by Kessik to Zach-owned files.
- Usage guard, heavy-job timing, the power rule and usage cost become one admission check in the bridge: usage, disk, running jobs, power, quiet hours.
- Repo pick, the 2 to 5 cards and reply chips use one choice component.

**A14. Clean-up.** Reject the Archived list: with one chat and topics it has no use. Keep server pruning; search covers old text. Before closing a finished tmux session, record the Claude session id, and never close when the tree is dirty or commits are not pushed. The bridge closes, not the agent. Expired cards grey out to "Expired", with no chat line. Never prune facts or the audit log; rotate the log.

**A15. Later features with a boundary risk.** Notes to board and the share sheet send content for Claude from Kessik over the admin login, not through the agent; shared items taint the topic. Search is local SQLite FTS on the mini, and its results taint. Voice uses on-device dictation, and Siri speaks no mail or calendar text. Job output never feeds `remember` (that chain would let job text become a preference that auto-answers).

## B. New features, ranked

1. **Job preflight and isolation.** Each job runs in its own worktree from a recorded base commit, one job for each branch, and a dirty main checkout is left alone. Parallel jobs and Zach's own work never collide, and Undo becomes exact. UI: nothing new. Default.
2. **Independent gate run.** When a job says done, the bridge runs the repository's own gate and the card shows the result, not Claude's claim. UI: one word on the card. Mechanical. The gate command comes from a Zach-owned file only.
3. **Shadow mode for auto-answers.** For two weeks the agent records what it would answer while Zach answers. The brief shows the match rate for each kind; a kind turns on only at 10 of 10. UI: one line in the brief. Default plus a Deep review.
4. **Canary tripwire.** Fake private facts sit in the fact store. A prompt hook in each job's settings and `JobStart.check` in Kessik block any text with a canary and trip the breaker (6). A leak check that depends on no model. UI: nothing. Deep. Check that a prompt hook can block the first prompt.
5. **Job summary contract.** A fixed Zach-owned preamble tells each job to end with a small fixed block (changed, tests, pushed, next step), and the bridge parses it. No local-model read of free cloud text. UI: nothing. Mechanical. Check `--append-system-prompt`.
6. **Circuit breaker.** One Zach-owned switch pauses auto-starts, auto-answers and schedules; running jobs wait. It trips itself on a canary hit, a spike in auditor disagreement or a bridge error. It replaces the auto-answer switch. Default plus a Deep review.
7. **Stuck-job watchdog.** No event for 30 minutes while "working", or too many turns, makes one pill with Nudge and Stop. Mechanical.
8. **Boundary regression gate.** A fixed set of hostile mails, job questions and board rows runs offline as `make boundary-test`, required for any change to `brain.py` or the bridge. Default to write, Deep review of the cases.
9. **Nightly live loop check.** One haiku job in `kessik-test` runs start, question, answer and finish; the result feeds the status sentence. Mechanical.
10. **Tier feedback.** Record turns and tokens for each job by tier, and propose a tier change for a kind of task through the proposals queue. Mechanical.
11. **Calendar-aware timing.** Hold lines that do not block during a calendar event and send them after. Local data only. Mechanical.
12. **Deep links.** Each pushed line opens the exact card (`kessik://job/4`). Light.
13. **Hygiene sweep.** Weekly: leftover worktrees, unpushed commits, unmerged job branches, as one line with a "Land" reference card. Mechanical.

## Top 5

1. A1 and A2: topics, taint and the clean-room writer.
2. A4 and A10: the bridge accepts only indexes and references; preferences, policy and switches live in Zach-owned files.
3. A5: no model approves a permission prompt, and job settings deny reads outside the repository.
4. A6 and A7: fixed kinds, floors, Enclave-signed level 4, and learning that never goes below level 2.
5. B1 to B3: worktree preflight, the independent gate run and shadow mode.

Also early: A11, Kessik as the sudo broker.
