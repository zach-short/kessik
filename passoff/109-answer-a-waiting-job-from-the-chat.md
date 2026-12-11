# 109. Answer a waiting job from the chat, and let the agent learn when to act alone

*Opened 2026-12-10, from the owner's direction on item 104's open question.*

**Model: Default (Opus 5.5), scope first; Deep review of the scope. Lane BC. Waits on nothing for the scope.**

## Who you are and what to read first

You scope this item. Write no code. Read, in order: this file; `passoff/104-open-a-job-s-activity-not-its-terminal.md` (the job activity sheet and its "Answer" button); `docs/design/agent-places-and-settings-2026-12-10.md` (sections 2.2 and "Answers, 2026-12-10": the live `/model` verb is the precedent of a fixed command sent into a job's session); `docs/design/calm-workflow-2026-12-10.md`; the home-server bridge job code (`/Users/zachshort/Developer/home-server/bridge/`, read only) for how a job's tmux session is found and how a prompt state is read.

Session rules, restated here because this prompt may be pasted alone:
- Email, calendar, messages, facts and uploaded files stay on the mini and go only to local models.
- The home agent never approves a permission prompt on its own. Voice never approves. A quick-reply chip never approves.
- Files: no em dashes, no contractions, no emojis, straight quotes. Public repo: no personal names or private data.
- Commit only your own files, by name. Never add a Co-Authored-By trailer or a "Generated with" line. Do not edit `PASSOFF.md` or `HANDOFF.md`.

## Why this exists

When a Claude Code job stops for input (a question from Claude, or a permission prompt), the owner today must open the job's terminal and type there. The owner wants to answer in the agent chat instead: the chat shows what the job asks, the owner replies in the chat, and the agent carries that reply to the job. The terminal stays available but is never needed for a normal answer.

## The scope must answer

1. How the mini reads what a waiting job asks (the question text or the permission prompt and its options) and shows it in the chat, as a card or a message.
2. How the owner's reply reaches the job. The line that must hold: the job receives the owner's own words or the owner's own choice, never text the model wrote. Compare a fixed bridge verb that sends the owner's typed text verbatim, and one that sends only a chosen option number for a permission prompt.
3. Permission prompts. The binding rule is that the agent never approves on its own and a chip never approves. Propose how an owner's explicit choice in the chat counts as the owner's approval (for example, a card with the prompt's options and the owner's tap, signed like the job start), and say which prompts must still need Face ID.
4. Free-text answers that the model helps to word: may the agent draft a reply for the owner to edit and send? Recommend.
5. A tainted chat (one that read mail): can it carry a job answer at all?
6. What "Answer" on the card does after this lands (opens the chat at the job's question), and what the activity sheet shows.
7. The rows to write, on both boards, with tiers, files and waits.

Each option carries a recommendation. Mark a question only the owner can answer as **owner's call**.

## Not in scope

Building any of it. Changing what a job may do without a prompt. Any path where the model alone answers a permission prompt.

## Hand back

Write `docs/design/answer-jobs-from-chat-2026-12-10.md`, commit it naming the file, and append a `## Close-out, <date>` section to this file with the open questions.

## Owner direction, 2026-12-10 (later): widen the scope

The owner wants to interact only with the agent. The agent has full purview over the chat and the jobs, and acts on the owner's behalf when it has learned enough to decide with confidence. Trust differs by project: a hobby project whose agents run thorough checks may let the agent approve a build publish; a paid project gets less; a project whose design direction is still open needs the owner. The agent must learn this over time from evidence (commit and push history, board items, mail, the owner's past answers in Kessik), not from hand-kept notes, and it must be built as a professional, scalable system.

So this scope also answers:

8. The learned-judgment model. Recommendation to test: every owner decision (a job answer, an approval, a correction) is stored as a structured record with its project, action class and evidence; the agent first runs in shadow mode, predicting the owner's answer and comparing; autonomy for one project and one action class turns on only when its measured agreement passes a threshold over enough cases, and turns off on a miss. Say what the evidence sources are and how each stays inside the privacy boundary (local models for mail).
9. Acting through Claude Code's own controls first: per-project permission modes and allow lists set at the job start, before any path that answers a prompt inside a running job.
10. What never becomes autonomous (money, passwords, sudo, store submission, deleting what git cannot restore), and how the owner sees, audits and undoes every autonomous act.

The model tier of the scope rises to Default with a Deep review, as above. Write `docs/design/learned-autonomy-2026-12-10.md` as well, or one document covering both.

## Owner answers, 2026-12-10 (on start)

- Money never becomes autonomous.
- Store submission may become autonomous for passion projects (not for paid projects).
- The owner is willing to let the agent fill in passwords and run sudo. The board session disagreed (see below); the scope must treat this as **owner's call** and give the narrow alternatives.

The board session's reasons against a general password and sudo power: the agent reads untrusted text (mail, web pages, job output), so a prompt injection that reaches an agent holding passwords or root can steal every secret or undo every boundary on the mini at once, including the `agent` user isolation and the privacy boundary; and a root action cannot be audited or undone by the agent's own log. Narrow alternatives to compare: fixed sudoers entries for named commands through the planned root-owned broker (home-server decision 14); a password manager hand-off that the owner approves on the phone per item, where the agent never sees the value; scoped tokens in the keychain for named services.

## Close-out, 2026-12-10

Scoped on Opus 5.5 (the board tier), branch `row-109-scope`. No code. The scope is `docs/design/answer-jobs-from-chat-2026-12-10.md`, one document for both parts of the item. It answers questions 1 to 10, lists the rows for both boards (section 14) and ends with the threat model (section 15). A Deep review of the scope is still owed.

Context7 was not present in this session; Claude Code flags were checked with the installed `claude --help`, version 2.1.345. Hook behaviour is taken from the calm workflow design (docs at 2.1.341) and has proof steps P6 to P10.

Findings for the board session:

- F1. Jobs that Kessik starts today (`JobStart.swift:18-20`) pass no permission mode and no deny list. If the mini starts terminal sessions in auto mode, as calm workflow section 11 records, a model classifier already approves prompts in those jobs, and every job inherits the user allow list. Row K-0 is the one-line fix.
- F2. `default` is accepted but no longer listed as a permission mode in 2.1.345 (`manual` is). Proof P8.
- F3. `--setting-sources` can drop the user settings from a job, which the calm design said `--settings` cannot do. Proof P7.
- F5. "10 of 10" in shadow mode has a Wilson lower bound of 0.72. The scope replaces it with risk-graded gates.

Open questions for the owner (section 12.3 of the scope):

- Q-A. Passwords and sudo: a general power, or the narrow paths (named root commands through the root-owned export, password manager hand-off per item, scoped tokens per service)? Recommendation: the narrow paths.
- Q-B. When a project and action class pass the agreement gate, does autonomy turn on by itself, or after one Face ID tap? Recommendation: one tap.
- Q-C. Which projects are passion and which are paid (a new Stakes column in `projects.md`, set once; evidence may only move a project to paid)?
- Q-D. `acceptEdits` for own-tier jobs from day one, in their disposable clones? Recommendation: yes.
- Q-E. The quiet window before an autonomous store submission for a passion project. Recommendation: 30 minutes with Cancel.

Smallest first row: K-0, then K-A (answer a waiting job's plain question from its sheet, by pane read and a verbatim `send-keys -l`, no server change). First row toward learned autonomy: HS-A (the bridge ledger).

## Fix round 1, 2026-12-10

The Deep review (`docs/design/answer-jobs-from-chat-review-2026-12-10.md`) returned six blocking findings. The scope is revised on Opus 5.5; each changed place in it names its finding.

- B1 (K-A send race): the send is one Mac-side script in one call: fresh job list, one window and one pane running Claude Code, sent to the pane id; a strict classifier that accepts only an empty idle box with no dialog, spinner or menu; text, then an echo check, then Enter, else backspaces and "not sent". HS 108 adds a per-job lock between `reply` and the hooks. Proof P11 is a gate of K-A; the residual is stated in section 15.
- B2 (K-0): K-0 is the mode half only: `--permission-mode manual` plus `disableAutoMode` in the settings, the test is `KessikTests/AssistantTests.swift:81-90`, and proof P13 is its gate. New row K-0b (Mechanical, after P7) drops the user settings source and adds deny rules, stating that the real close is the bridge start.
- B3 (unsigned evidence): a decision counts only when the owner's signature covers it; unsigned choices count only inside a signed evidence set. The promotion target binds project, class, grade, rule table hash, tier, stakes and evidence set, and is verified from stored bytes at every use. Stakes come from a signed verb (K-F, HS-C), absent means paid, and the library may only make a project stricter. A ledger anchor outside the file keeps demotions. Q-B is no longer open: the Face ID tap is required.
- B4 (learned rules): a promoted class is decided at call time by the bridge PreToolUse hook with the same classifier, with each use recorded and sampled; static rules are a fallback only. `web-fetch`, `bash-package` and `mcp-context7` are out; `read-outside` and ungraded classes are never. Bridge jobs start with no settings source and `.claude` and `.mcp.json` write-denied (K-I). The start card shows the promoted classes (K-G). Proof P12.
- B5 (never list): a protected repository list in code (home-server, Kessik, claude-home, the library and the tools the bridge runs); a public push stays with the owner; the partial undo of a public push and a store submission is shown on the card.
- B6 (quiet window): the window starts only on a display receipt from an unlocked phone (K-H), never in quiet hours, is re-checked and bound to the named commit and build at the end, restarts on an outage, runs at most once per project per day with manual release; R3 evidence raised to the R2 count. Q-E now recommends no autonomous submission until the receipt exists.
- Non-blocking: N1 independence limits and distinct jobs; N2 choice classes by tag and `none` not counted, and what the gate measures; N3 full gate after demotion; N4 no disagreement in the last 25 for R1; N5 control characters defined; N6 non-verbatim cases as tests; N7 full input on the card and full SHA-256; N8 untrusted draft inputs; N9 capped lines and expiring mail freezes; N10 `acceptEdits` never on the direct path; N11 locks with K 102, HS 199 no longer a wait, HS-A with no wait, HS-D with K-G; N12 proofs P7, P9, P11, P12; N13 line drift and the next free home-server number (204).

Changed rows: K-0 (rewritten), K-A (waits K-0, gates P10 and P11), K-C, K-D, K-E (lock with 102), K-F (now a signed stakes tap, Default), new K-0b, K-G, K-H, K-I (claude-home); HS-A (anchor, protected list), HS-B (independence, verification at use), HS-C (signed stakes, protected list, no wait on 199), HS-D (call-time hook decision, waits 108, K-I, P7, P12), HS-E (capped lines), HS-G (receipt verb, waits K-H).

Open questions for the owner after this round: Q-A (passwords and sudo), Q-C (which projects are passion), Q-D (`acceptEdits` for bridge jobs), Q-E (the window; recommended none until the receipt exists). Q-B is closed by design.

## Owner answer, 2026-12-10: question Q-C

The owner named their paid projects; every other project is a passion project. The list is in the owner's private library (`projects.md`, section "Stakes"), not in this public repo. A project not on the list counts as paid. Row K-F is done by that edit.

## Fix round 2, 2026-12-10

The second Deep review (`docs/design/answer-jobs-from-chat-review-2-2026-12-10.md`) found B1 and B2 fixed and four new blocking findings. The scope is revised on Opus 5.5; each changed place names its finding (the review's non-blocking items are cited as R2-N1 to R2-N9).

- C1 (edits outside the clone): the sandbox covers Bash only, so `edit-worktree` gets no hook `allow` until new proof P14 (an Edit outside the clone, through a symlink, through a swapped symlink, and into `.git` or `.claude`) shows Claude Code confines it. P14 gates HS-D. If it fails, unprompted edits come only from a mode where Claude Code confines file tools. The threat row now says the sandbox bounds Bash only.
- C2 (protected list and private remote): protected repositories are matched by root commit hash, with the folder id as a second match, at start and at every allow. If an entry cannot be resolved, no autonomy runs in any project. The hook takes the project from the bridge's job record, never from the hook input. Autonomous push is dropped from the first set: every push stays with the owner.
- C3 (unsigned receipt): the display receipt is signed by a second Secure Enclave key that needs an unlocked device and no biometry. It is pinned with the use word `receipt` and accepted only for `window-receipt`. Kessik signs it only in the foreground with the notice on screen. The receipt verb is CLI only; a spool file that names a receipt trips the breaker. Q-E text says this.
- C4 (dead promotions still verify): chosen fix: an epoch per class and per project's stakes, in a root-owned file, raised only by a root-owned increment-only helper through one fixed sudoers entry. The epoch is bound in the promotion target. Every demotion, expiry, switch-off and stakes change raises it first; a failed raise trips the breaker. Kessik warns when an epoch goes down. Chosen over "state the limit" because the completion gate hole keeps unsandboxed owner processes possible even after K 12. Cost: one root install step (HS-A).
- Non-blocking: R2-N1 a 150 ms deadline, the whole idle state re-checked, and background indicators read as unknown. R2-N2 no key unless the screen is the idle box. R2-N3 the pane check uses the executable path, not `pane_current_command`. R2-N4 fault injection in P11, the paste placeholder case, and a "not confirmed" state. R2-N5 the hook fail-closed rules, P12 extended, and the reply lock bounded at 5 seconds. R2-N6 random sampling. R2-N7 the classifier reads the whole input and the zsh forms, the read row is corrected, and `denyRead` widens before the first Bash promotion. R2-N8 the hook allows only classes in the signed start set and on now. R2-N9 tier and stakes shown and flagged on the promotion card, and bound with the epoch.
- Q-C is marked answered in the scope: the stakes live in the owner's private library, and a project not on the list counts as paid. Because a job can write the library, a stakes value takes effect only bound in a promotion signature, on a card that shows it.

Changed rows: K-A (deadline, path check, clear rules, P11 with fault injection), K-F (done by the owner's library edit), K-H (receipt key, foreground only), HS-A (epoch helper and `scripts/20-epoch-helper.sh`, a root install step), HS-B (epoch checks), HS-C (root commit match, fail closed, stakes from the library), HS-D (P14 gate, fail-closed hook, `denyRead`), HS-G (`receipt` use word in `bridge/signature.py` and `scripts/19-key-pin.sh`, lock with HS 203).

Open owner's calls: Q-A (passwords and sudo), Q-D (`acceptEdits` for bridge jobs, after P14), Q-E (the quiet window; recommended none until the signed receipt exists). Q-B is closed by design; Q-C is answered.

## Sign-off, 2026-12-10

Scope by Opus 5.5 (two fix rounds). Deep reviews by Fable 5.2: review 1 blocking (B1 to B6), review 2 blocking (C1 to C4), review 3 non-blocking (M1 to M10), all in `docs/design/answer-jobs-from-chat-review*-2026-12-10.md`. Landed by the board session.

Owed before the rows are built: M1 to M10 of review 3 go into the row prompts when the rows are written (M1, M2, M4, M7, M10 into HS-A; M5 into HS-C; M6 into HS-G and K-H; M8 into K-A; M9 into HS-D; M3 is the Q-D wording). Decided by the board session on the owner's behalf, with the recommendations: Q-D, `acceptEdits` for bridge jobs only after P14 passes; Q-E, no autonomous store submission until the signed display receipt exists. Open owner calls: Q-A (passwords and sudo) and the passwordless epoch helper (review 3, M4). The rows of section 14 are not yet on the boards.

## Owner answers, 2026-12-10 (after the scope)

- Q-A: the narrow paths (a root broker for named commands, a password manager hand-off approved per item on the phone, scoped tokens). No general password or sudo power.
- Review 3, M4: the passwordless, increment-only epoch helper is allowed, as a named exception to the no-passwordless-root rule. It can only switch autonomy off.

## Rows written, 2026-12-10

The rows of section 14 are on both boards: Kessik items 111 to 120 (K-0, K-0b, K-A, K-B, K-C, K-D, K-E, K-G, K-H, K-I; K-F was done by the library Stakes section) and home-server items 205 to 211 (HS-A to HS-G). Written by Opus 5.5 on branch `row-109-rows`. M1 to M10 are placed as the sign-off says. Board calls, made on the owner's behalf:

- The home-server rows start at 205 (204 was taken). The epoch helper script is `scripts/21-epoch-helper.sh`.
- Two circular waits are removed: 211 does not wait on Kessik 118, and 208 does not wait on Kessik 118. Item 208 carries an added rule: with an empty class set, the start target stays valid, so starts work as today until 118 lands. Accepted, because an empty set promotes nothing and every request still asks. Reversal: add the waits back and drop the rule.
- The ledger, epoch, class, hook and quiet-window rows (205, 206, 207, 208, 211, 116, 118, 119) are Deep, because a wrong answer there is silent. Under the routing rule a Deep row is built by a Deep session or by a Deep subagent only when the owner names the row.
- Open owner call in 112, only if proof P7 shows that dropping the user settings source loses something jobs use.
