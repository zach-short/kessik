**Model: Default (Opus 5.5) as the coordinator and for design and builds. Deep (Fable 5.2) for one review of each change that touches the privacy boundary or lets the home agent answer Claude for Zach, because a mistake there compiles, passes every test and still leaks data or approves the wrong action. Mechanical (Sonnet 5.5) and Light (Haiku 5.5) for rows that the tier table in `~/.claude/rules/model-routing.md` puts there.**

# Overnight: a calm, professional workflow across Kessik, the home agent and Claude Code

## 1. Mission

Zach is away for the night. When he returns, the tools he uses to run Claude Code from his phone must feel like one calm, professional product, not four projects that happen to talk to each other. The end state:

1. Zach talks to one primary assistant in Kessik. It answers him, starts Claude Code jobs for coding work, follows those jobs after they start, answers the questions it can answer from what it already knows about his preferences, and brings him only the questions it cannot answer.
2. Every Kessik screen follows one calm design: one spacing scale, one card, one list row, one accent, no clipped content at any text size, and no screen that asks Zach to understand the plumbing.
3. A ranked set of quality-of-life improvements is built, tested, merged, pushed and recorded, and the rest is written as board rows with a clear next step.
4. A morning report tells Zach what changed, what he must do (some steps need his password), and what decisions wait for him.

Primary objective: the job loop (start, follow, answer, report) works end to end and is safe. Secondary: the calm UI and quality-of-life work. If the two conflict for time, finish the job loop first.

## 2. The parts and their current state (verified 2026-12-10)

Read each repository's own instructions before you change it. Read `~/Developer/zach-short/library/README.md`, then `tooling.md`, `machines.md` and `autonomy.md`. They say which tool owns which file and how much you may do without asking.

| Part | Where | State |
|---|---|---|
| Kessik | `~/Developer/zach-short/kessik`, branch `main`, remote `origin` | SwiftUI iOS app made with xcodegen (`project.yml`; `Kessik.xcodeproj` is git-ignored). Tabs: Sessions, Remote, Assistant, Settings, on the system TabView. A calm redesign landed on 2026-12-10 (shared `Theme.Space`, `card()`, `ListRow`, `Notice`, `SectionLabel`; Hosts tab removed; Mac menu on Sessions). The audit behind it is `docs/review/ui-audit-2026-12-10/REPORT.md`. Tests: `xcodebuild test -scheme Kessik -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation -skipMacroValidation`; 233 tests, and `ImageUploadTests.testOtherImagesBecomeJPEG` fails only in the simulator (no HEIC encoder). That failure is known; do not count it as yours. `./scripts/kessik phone` builds and installs on Zach's iPhone when it is connected. No board file yet. |
| Home agent | `~/Developer/home-server`, branch `main`, push to remote `deploy` (bare repo `/Users/Shared/home-server.git`) | Runs as the separate macOS user `agent` (home mode 700; Zach's user cannot read it). Local models only: Qwen on 127.0.0.1:8080, a gemma router on :8081. Code in `agent/assistant/` (`brain.py` tools and prompt loop, `store.py` SQLite, `cli.py` the forced SSH command, `jobs.py` hand-off cards and job events, `worker.py`). Prompt in `agent/prompts/assistant.md`. Tests: `make assistant-test` and `make loop-test` (offline, no sudo). Board: `passoff/README.md`; item 2 (assistant and Kessik tab) is DONE. |
| Claude Code jobs | started by Kessik over SSH as Zach's user | An approved card starts `claude --remote-control job-N --model <tier> --settings '<hooks>' -- '<task>'` in a detached tmux session `job-N` in the repository folder. Hooks call `/Users/Shared/home-agent/bin/job-event N <kind>`, which writes `job-N-<ts>-<kind>.json` into `/Users/Shared/home-agent/events/`. The `com.home.assistant-events` LaunchDaemon (as `agent`) reads new files and sends a Telegram line ("Job 2 (kessik-test) finished its turn and waits for you."). Verified end to end on 2026-12-09. All 36 repositories under `~/Developer` are trusted in Claude Code, so a job no longer stops at the trust question. Test repository: `~/Developer/sandbox/kessik-test` (no remote; anything there may be deleted). |
| claude-home | `~/Developer/zach-short/claude-home` | The shared part of `~/.claude` (rules, reference, agents, skills, hooks). |
| personal-config | `~/Developer/zach-short/personal-config` | Writes the rule files, workflow skills (`autopilot`, `delegate`, `passoff`, `scope`, ...) and each repository's `CLAUDE.md`, `HANDOFF.md`, `PASSOFF.md`. |
| wk | `~/Developer/zach-short/wk` | Warm worktrees and slots for heavy commands. It is on only for repositories with `~/.wk/<repo>.toml`; Kessik and home-server have none, so make worktrees with `git worktree add` there. |

Calm style reference: `~/Developer/dan-short/ezhomesteading/design-review/calm-spec-published` and `calm-spec-shots`. This is the "calm" spec Zach liked for another app. Take its principles (few surfaces, one accent, generous spacing, quiet status, one primary action for each screen), not its brand.

## 3. Hard boundaries

These hold all night. A step that would break one stops and goes into the morning report.

1. **Privacy boundary.** Email text, calendar text and facts about Zach stay on the mini and go only to the local models. Text that goes to Claude (a hand-off task, an answer typed into a Claude job) is cloud-bound: it may hold only coding work and preferences that Zach marked as shareable. Today `brain.py` enforces this with `check_task`, `personal_warnings`, and the rule that a chat that read mail or calendar loses `remember` and `propose_handoff`. Every new path that sends text to a Claude job must pass the same checks, or stricter ones, and gets a Deep review.
2. **The `agent` user never gets access to Zach's home folder or Zach's tmux server.** Data crosses between the two users only through `/Users/Shared/home-agent/` spool folders, as the events spool does today. A new reply path uses the same pattern: the agent writes a request file, and a small program that runs as Zach reads it, checks it and acts. Never give `agent` a shell as Zach.
3. **No sudo.** You cannot type Zach's password. Changes that need `make assistant-install` (anything the running agent loads, LaunchDaemons) are committed and pushed to `deploy`, tested with `make assistant-test`, and listed in the morning report as "run `cd ~/Developer/home-server && make assistant-install`". Do not ask the user for a password, and do not work around sudo.
4. **Permission prompts.** The home agent never approves a Claude permission prompt for a tool that writes outside the job's repository, deletes data, pushes, deploys, spends money, sends a message, or runs a command that is not on an allowlist that Zach reviews. When in doubt, the prompt goes to Zach.
5. **Git.** Commit and push finished, green work (Zach's rule: do not ask first). Never add a `Co-Authored-By:` trailer or a "Generated with" line. No force push, no history rewrite on a pushed branch, no deletion git cannot undo. Never remove a wk worktree by hand.
6. **Files.** Follow the file-layout skill: scripts in `~/bin`, background jobs as `~/Library/LaunchAgents/com.zach.<name>.plist`, no global installs, nothing new at the top level of `~`.
7. **Writing.** Files: no em dashes, no contractions, no emojis, straight quotes (a hook checks this). App strings are short and plain.

## 4. Phase 1: design (do this before any build)

Produce `~/Developer/zach-short/kessik/docs/design/calm-workflow-2026-12-10.md` (and a short pointer from the home-server board). It must answer these questions with evidence from the code, not from memory.

### 4.1 The primary orchestrator

Zach's idea: like a regular Claude chat that opens side threads for sub-tasks, he always talks to one primary assistant, and sub-tasks (a Claude Code job, a mail search, a draft review) run as threads that report back into the primary conversation.

Design it for this system. Answer:
- What is a "thread" here: a hand-off job, a long tool run, a sub-chat? How does the primary chat show a running thread, its state and its result without becoming noisy?
- How does a job's result come back: summary text from the job (the last assistant message), the diff stat, the commit list? Which of these may the local agent read, given boundary 2?
- What does Zach see in the Assistant tab: one continuous conversation with thread cards, or a list of chats? Recommend one, with the trade-off. Keep "Recent chats" only if the design still needs it.
- Compare at least these approaches for how the agent follows a job: (a) the current tmux session plus hooks and spool files, extended with a reply spool; (b) running jobs headless with `claude -p` and structured output (`--output-format stream-json`, `--resume <session id>`, and a permission tool for headless permission prompts), with a tmux or remote-control view kept for when Zach wants to watch; (c) the Claude Agent SDK as the job runner. Check the current Claude Code documentation (Context7 or the official docs) for each flag and hook you rely on; do not trust memory. Pick by reliability, by how cleanly it keeps boundary 2, and by what Zach sees on the phone.

### 4.2 Answering for Zach

The agent should answer a job's question when the answer is obvious from Zach's known preferences, and ask Zach in the Assistant tab when it is not.

Specify:
- **Which facts may ever reach Claude.** Add a fact class "shareable preference" (for example "Zach prefers SwiftUI over UIKit", "commit and push when green"), separate from private facts (gym hours, car, email content). Only shareable preferences may appear in an answer to a job. Zach marks a fact shareable in Kessik (About me); the agent may propose the mark but not set it.
- **The confidence rule.** The agent answers only when the question matches a shareable preference or a standing rule directly, and says which one in the job log. Anything else goes to Zach. Write the rule so a reviewer can test it with cases.
- **Kinds of questions.** A plain question in Claude's reply text, a multiple-choice prompt (AskUserQuestion), and a permission prompt are different. Handle each one, and apply boundary 4 to permission prompts.
- **Zach's view.** Every auto-answer appears in the Assistant tab as a quiet line he can open ("Answered for you: use SwiftUI, from your preference"). A question for Zach appears as one card with the job, the question, the choices and a reply field, and sends a Telegram line.
- **A kill switch.** One setting turns auto-answers off, and the agent then asks Zach every time.

### 4.2.1 Verified mechanism (Claude Code docs, checked 2026-12-10; check again before you build)

Zach wants this built. The jobs already start with `--settings '<hooks json>'`, so it fits the current design:
- **AskUserQuestion:** a `PreToolUse` hook with matcher `AskUserQuestion` returns `{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"allow","updatedInput":{"questions":[...copied from tool_input...],"answers":{"<question text>":"<option label>"}}}}`. `allow` alone is not enough; the `answers` field carries the choice. The docs do not say outright that this works the same in an interactive tmux session: prove it on `kessik-test` first.
- **Permission prompts:** a `PermissionRequest` hook returns `{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"allow"}}}` or `{"behavior":"deny","message":"..."}`. No decision leaves the normal dialog, so Zach can still answer. A hook cannot override a deny rule.
- **Static rules for safe commands** need no agent at all: `permissions.allow` entries such as `Bash(npm run dev *)` in the job's `--settings`. Compound commands need every part allowed. Use this for the reviewed allowlist, and use the hook only for decisions that need the agent.
- **Waiting:** `command` and `http` hooks may block while the decision is made; the default timeout is 600 s and a per-hook `timeout` changes it. A timed-out PreToolUse hook does NOT block the call unless `onFailure: "block"` is set, so the hook program must return its own decision ("no decision", so the dialog shows) before its timeout.
- **Shape for this system:** the hook program runs as Zach, writes a request file to a new spool under `/Users/Shared/home-agent/`, and waits for an answer file from the agent. When the agent is not sure, it asks Zach in the Assistant tab (and Telegram), and Zach's reply goes back through the same answer file. When nobody answers in time, the hook returns no decision and the normal dialog waits in the terminal.

### 4.2.2 Passwords and credentials (design and board row only; nothing live tonight)

Zach wants the home agent to fill passwords for him: `sudo` in a job's terminal, logins in Chrome, and similar. He is comfortable that a local model is involved. Design it so the model never holds or sees a secret value, because the same agent reads email and calendar text, and a crafted email could steer a model that knows a password into typing it in the wrong place. A local model does not remove that risk.

Design a "secret broker" and compare it with simpler options:
- The broker runs as Zach, reads one named item from the macOS Keychain (or a password manager CLI, if Zach has one: check `brew list` and the library), and types it into one exact target (a tmux pane of a known job, or a known login page). The agent may only ask "fill item X into target Y"; the value never passes through the agent, a spool file, a log or the cloud.
- Every fill needs Zach's approval in Kessik with Face ID (one tap, showing the item name, the target and the job). No standing approvals until Zach asks for them.
- Fills are refused when the target does not match the item (for example a sudo item may only go to a `sudo` prompt in a `job-N` pane), and every fill is logged without the value.
- Compare with: a `sudoers` rule (NOPASSWD) for the exact commands that jobs need, such as `make assistant-install`; Touch ID for sudo (`pam_tid`) where Zach is at the Mac; and Chrome's own password manager or the password manager extension for websites, which already fills logins without any agent.
- Recommend one approach for sudo and one for websites, with the risks, as a board row with a Deep review. Do not store any credential, change `sudoers`, or change PAM tonight: those need Zach.

### 4.3 Calm pages for the whole app

Zach likes the "Calm pages" design practices from the EZHomesteading prototype. Look at the shots in `~/Developer/dan-short/ezhomesteading/design-review/calm-spec-shots/` (start with `buyer.basket-dark.png`, `buyer.chat-dark.png`, `buyer.account-dark.png`, the `-sheet-` shots and the flow `-step` shots; `INDEX.md` lists them all) and the source in `calm-spec-published/1793153508-703b/`. Apply these practices to Kessik, adapted to its own colors and fonts:
- A large title, then one plain sentence that says the state of the page ("2 jobs running. One waits for you."). Status lives in that sentence, not in badges and banners.
- Content in a few rounded cards. A card opens with a header row (icon or picture, title, one muted subtitle, chevron) and holds hairline-divided rows. At most one filled primary button for each card.
- Wide margins, few sizes of type, muted secondary text, one accent color used only for the primary action and the selected tab.
- Chat: day separators ("Yesterday", "Today"), the time inside each bubble, centered quiet pills for events ("Job 3 finished. 2 commits."), reply chips above the composer, a round send button.
- Sheets for secondary tasks, and multi-step flows with one question for each step.
- Empty, loading, offline and error states written as one calm sentence with one action.


Walk every screen in the simulator at the default text size and at the largest accessibility size: Sessions (logged out, connected, a session list), the terminal, Remote, Assistant (home, chat, a card, jobs, drafts, About me, health) and Settings. Write one page spec for each screen: its one primary action, what it shows when empty, when loading, when offline and on error, and what moves to a secondary place. Name every element that the shared components do not yet cover.

### 4.4 Quality-of-life candidates

Evaluate each candidate below. Do not build a candidate only because it is on the list; rank them by value to Zach for each hour of work and by risk, and add better ones you find in the code or in current iOS and Claude Code capabilities. Mark each one Build tonight, Board row, or Reject, with one line why.

Job loop and assistant:
- Job cards that show live state (working, waits for you, finished, failed), the elapsed time, the last line of the job, and the diff stat when it ends.
- Reply to a waiting job from the Assistant tab without opening the terminal; "Open terminal" stays as the escape hatch.
- A job summary posted into the chat when a job finishes: what changed, the commits, the tests run, and the next step Claude proposed.
- Repo pick from a list when the agent is not sure, instead of "which repo do you mean?".
- Answers on the phone formatted for a phone: answer first, bullets for lists, at most about 120 words, no tables. Kessik renders `- ` lines as bullets and `**bold**` as bold (today the bubble shows only inline markdown).
- Board awareness: a read-only export, run as Zach every few minutes, copies each repository's board table (`PASSOFF.md` or `passoff/README.md`) to a spool folder the agent can read, plus tools `list_board(repo, status)` and `read_board_item(repo, number)`. Board text is data, like email, and it is cloud-bound only through the same checks. This needs a Deep review.
- A card that can start an existing board row ("build row 12 in kessik") with the row's own model, instead of free text.
- Stop and resume a job from the phone.

Clean-up (Zach asked for this; build it tonight):
- Chats no longer in use: a chat with no message for 7 days moves to an Archived list (one tap restores it); swipe to archive or delete in Recent chats; a delete keeps the facts the chat saved. Decide whether the main orchestrator chat ever archives.
- Finished jobs: a `job-N` tmux session that ended or has been idle and finished for a day is closed, and its card shows "Finished" with its summary. Never close a job that waits for Zach.
- Old cards: proposed cards that Zach never approved expire after 3 days with a quiet line in the chat.
- The server keeps the data small: archived chats and finished jobs older than 90 days are pruned by the agent's own store, with a test.

Kessik app:
- A Live Activity or a notification for a running job, so Zach does not need Telegram for job state (check what an app without a push server can do; local notifications from a background refresh may be enough, or not).
- Home-screen widget or App Shortcuts ("Ask the assistant", "Open the latest job").
- Pull to refresh, skeleton loading in place of spinners, and an offline state that says what to do.
- Dynamic Type at every size with no clipped text; VoiceOver labels on every icon button.
- Haptics on approve and reject; undo for reject.
- A single connection status the whole app shares, in place of a status line on each tab.

Across the tools:
- A morning brief in the Assistant tab: jobs that finished overnight, questions waiting, board rows that changed.
- A health check that the Assistant tab shows (model servers, events daemon, Tailscale state, disk space), fed by the existing health verb.
- Keep the library, `claude-home` and `personal-config` rules in step: when the agent learns a lasting preference that is shareable, it proposes a library line for Zach to accept, instead of writing the library itself.

### 4.5 The autonomy model (the end goal)

Zach's end goal: he talks to the home agent in one clean chat and does not approve routine work. The agent knows where the boundaries are. Approval is for the few actions that are risky or cannot be undone, not for every step. Design this as the spine of the product, and make tonight's work move toward it.

- **Choices, not open questions.** A vague task such as "update the UI on ezhomesteading" never gets "what do you want to change?". The agent reads the open board rows for that repository (through the board export in 4.4) and, when it needs more, asks a short Claude planning job for candidates. It then shows 2 to 5 clean cards that Zach can select, each with a title, one sentence, the model and the size. One tap starts the selected cards. Free text stays available, but it is never the only path.
- **Risk levels.** Write a policy with levels, for example: (1) act and log (read, plan, start a job on a repository whose `autonomy.md` row allows it, answer from a shareable preference, run an allowlisted dev server); (2) act, then tell Zach (start a job that costs real usage, retry a failed job); (3) ask with one tap (push to a protected branch, a release, anything `autonomy.md` marks "ask"); (4) never without Face ID (credential fill, spending money, sending a message to a person, deleting data). The policy lives in one file that Zach can read, and `autonomy.md` in the library stays its source for each project.
- **A second auditor for cloud-bound text.** Text that goes to Claude passes the rule checks (`check_task`, `personal_warnings`) and, when they flag anything or the text came from a chat that read private data, a second, independent check: a separate local-model pass with its own prompt that only answers "does this text contain private facts about Zach or content from mail or calendar?". Both must pass to send without asking. If they disagree, Zach gets one card. Measure the auditor on a fixed test set of safe and unsafe texts, and record its false-pass rate. A Deep review covers this path.
- **Learning the boundaries.** Each time Zach approves or rejects a level-3 card, the agent records it. After a pattern repeats (for example, three approvals of the same kind), it proposes a rule change to move that kind down a level. Zach accepts the rule once; the agent never lowers a level by itself.
- **MacBook as a second worker (feature 18).** A job may run on the MacBook. When the MacBook is on power (check with `pmset -g batt` over SSH), the job starts without asking. When it runs on battery, the job needs one tap from Zach. When the MacBook is asleep or off Tailscale, the job runs on the mini.

### 4.6 Later features (board rows, not built tonight unless the ranking in 4.4 puts one first)

Zach approved all of these. Write each one as a board row with its tier, files, gate and screen cost. Keep the screen cost small: most of them add no new screen.
1. Job recipes: saved repeat tasks with their model and allowlist, one tap to start.
2. Scheduled jobs (for example a nightly `/audit`), with results in the morning brief.
3. Diff review on the phone, with Push and "Ask for changes".
4. One-tap undo of a job's commits with `git revert`, never a reset.
5. PR and CI watcher: a failed check or a review comment becomes a card with "Fix it".
6. Release buttons for the release verbs in `autonomy.md`, with one confirmation.
7. iOS share sheet extension: send a screenshot, link or text to the assistant.
8. Notes to board from the phone, with the `notes-to-board` skill.
9. Voice: Siri ("ask home ...") and dictation.
10. Offline queue: messages wait on the phone until the Mac is back.
11. Activity log: one timeline of everything the agent did for Zach.
12. Weekly "what I learned": proposed preferences to accept or reject, accepted ones go to the library.
13. Usage guard: weekly Claude usage in the status sentence, jobs pause near the cap and resume after the reset.
14. Quiet hours: only blocking questions notify; the rest waits for the brief; follow the iPhone Focus mode.
15. Self-healing: restart a stopped model server, events daemon or Tailscale, then report it.
16. Heavy-job timing: run heavy jobs when Zach is asleep or away, and hold them when the disk is low.
17. Search over chats, jobs, facts and boards.
18. MacBook as a second worker, with the power rule in 4.5, and "Continue on Mac" for a running job.

### 4.7 The Fable review: read it before Phase 1

Read `docs/design/fable-review-2026-12-10.md` in full before you design. Zach approved it. Where it and this brief disagree, the review wins. Most important: topics with taint and a clean-room writer for cloud-bound text (A1, A2), one Zach-side bridge that accepts only indexes and references (A4, A10), no model ever approves a permission prompt (A5), fixed action kinds with floors and Enclave-signed level 4 (A6, A7), Kessik as the sudo broker (A11), the merges in A13, and new features B1 to B13. Its ranked top 5 sets the build order for the job loop.

### 4.8 Build on Zach's existing tools; do not rebuild them

Several features in this brief and the Fable review already exist, in part, in Zach's own projects. Use them, and improve them in their own repositories where needed (each has its own gates and rules; read its README and instructions first). Check each fit in the code before you rely on it.

- **wk** (`~/Developer/zach-short/wk`): job preflight and isolation (review B1) is `wk new <row>`, a warm worktree. The independent gate run (B2) can use `wk run --slot <class> -- <gate>`, so heavy gates queue and do not overload the mini. `wk claim` and `wk lease add` keep two jobs off the same files. `wk gc` is the clean-up of finished job worktrees, and `wk land` merges them. `wk stats` feeds tier feedback (B10). `wk viz` serves the hive page, which Kessik may show as a read-only view of running work. wk is not yet on for Kessik or home-server (no `~/.wk/<repo>.toml`): turning it on is `wk setup --yes` in that repository, but the wk rule says not to edit `~/.wk/*.toml` by hand, so record it as a step for Zach if `setup` needs a choice. Never run `go install ./cmd/wk`, and never release wk with a tag alone.
- **personal-config** (`~/Developer/zach-short/personal-config`): it writes the standard board (`PASSOFF.md`) and ledger (`HANDOFF.md`). Give Kessik and home-server boards with it, so the board export reads one format. Its completion-gate hook already knows each repository's gate command: use that as the Zach-owned source of the gate command for B2. Its `doctor` can feed the hygiene sweep (B13).
- **agent-status.nvim** (`~/Developer/zach-short/agent-status.nvim`): its hook already writes one JSON file for each Claude Code session to `~/.cache/agent-status/` (`agent`, `cwd`, `pids`, `session`, `state`, `time`), with busy, waiting and done states. The bridge (review A10) can read this feed for job state, and Kessik can then show every Claude session that waits for Zach, not only jobs the agent started, including sessions on the MacBook. Compare this with the `job-event` hooks, and keep one source of truth for job state.
- **claude-home** (`~/Developer/zach-short/claude-home`): keep the job preamble (summary contract B5, "use AskUserQuestion for choices"), the job settings template (deny rules, sandbox, allowlist from review A5) and the canary prompt hook (B4) here, so both Macs and the MacBook worker (A12) use the same files.
- **library** (`~/Developer/zach-short/library`): it is Zach-owned, in git and reviewable, so it is the right home for the shareable preferences file (review A4) and the policy file (A6): for example `preferences-shareable.md` and `policy.json`. The bridge exports them read-only to the agent. `autonomy.md` stays the source for each project's tier. Proposals from the agent (A13) become library commits that Zach accepts in Kessik.
- **Skills Zach already has**: a reference card for a board row can start a job that runs `/delegate <row>`, so the row gets its own model and auditor. `notes-to-board` backs feature 8. `weekly-usage-guard` backs the usage part of the admission check. `land-worktrees` backs the hygiene sweep. `passoff` writes a job's hand-back when a job must stop.

### 4.9 App Store readiness and onboarding

Zach wants to publish Kessik on the App Store. Every person who installs it is not Zach: they have no home agent, no Kessik Remote and no boards. Design for that person first, and keep Zach's setup as one path among others.

Onboarding (design tonight, build what the ranking allows):
- A first run of three or four calm steps, one question each, in the Calm pages style: what Kessik is in one sentence; add a Mac (the Bonjour finder already lists nearby Macs, `MacFinder.swift`); log in with a key (make the key, show the one command or button that adds it to the Mac); done, with the Sessions tab open. Skip is always possible.
- Each optional part gets its own short setup flow, reached from Settings > Tabs and from an empty tab: Remote (install the Kessik Remote Mac app and grant Accessibility, with a picture of the exact System Settings page), Assistant (what it needs on the Mac, and a check that says what is missing), Tailscale (how to reach the Mac away from home). A tab that is not set up shows one sentence and one "Set up" button, never an error.
- Each setup flow ends with a live check that names the next step when something fails ("The Mac answered, but the key is not on it yet. Tap Add key.").
- Add the "Setup" guides to About > Guides, so the steps stay findable later.

App Store readiness (audit tonight; record the steps Zach must do):
- Remove personal data from the app: sample text such as "Zach's Lexus is a 2019 RX 350" in `FactsView.swift`, doc comments that name Zach's Macs, and any default host, user or repository. Grep the whole app and its tests.
- A reviewer has no Mac to connect to. Design a demo mode (a local fake host with a sample session, terminal output and assistant chat) that the review notes can point to, or record that Zach must give Apple a test server. Recommend one.
- Check against the current App Review Guidelines and record each item that applies: privacy policy URL, the App Privacy answers (the app collects nothing off the device; say so only if true), the encryption export answer (`project.yml` sets `ITSAppUsesNonExemptEncryption: NO` while the app uses SSH: check whether that is right, and what self-classification it needs), and whether any feature (downloads, remote control of a Mac, the assistant) needs extra explanation for review.
- Kessik Remote is a Mac app that needs Accessibility. Find whether it can ship through the Mac App Store or must be a notarized download, and record what the onboarding links to.
- The Assistant depends on Zach's home-server. Decide whether the public app shows it at all: hidden until a server answers, or shown with "Needs a home server" and a link to setup docs. Recommend one; do not publish home-server tonight.
- Zach is already in the Apple Developer Program. He wants the agent to handle Apple logins in the future. Design this with an App Store Connect API key (a `.p8` key with an issuer id and key id), not his Apple ID password: the key has no two-factor prompt, can be limited to the App Manager role and revoked at any time, and works with `xcodebuild -exportArchive`, `xcrun altool` or `notarytool`. Zach creates the key; the key lives in his login Keychain on the Mac, never in the agent's store, a spool or a repository. A fixed upload script, run by the bridge as Zach, archives the public edition and uploads it to TestFlight; the agent can only ask for "upload build X", which is a level 3 action (one tap). Submitting for App Review stays with Zach. Website and Apple ID password fills follow the secret broker rules (review A11): browser autofill, never the agent.
- Things only Zach can do, for the morning report: create the App Store Connect API key, the App Store Connect record and bundle id (today `bundleIdPrefix: com.example` and `$(SSHTERM_BUNDLE_ID)`), signing, the privacy policy page, App Store screenshots and text, and the TestFlight upload. Write them as a numbered checklist with what each one needs.

### 4.10 Two editions: the public app and Zach's app

Zach wants the public app to serve anyone, while his own install stays made for him, even if that means two versions of Kessik. Compare these and recommend one:
- (a) One app. Every Zach-specific part (the Assistant, jobs, boards, the bridge) appears only when a Mac answers for it, so a stranger never sees it and Zach gets it at once.
- (b) One codebase, two build flavors in `project.yml`: "Kessik" for the App Store, and "Kessik Home" for Zach, with its own bundle id, installed by `./scripts/kessik phone`. A compile-time flag keeps Zach-only code out of the public binary. Both can sit on the phone at once.
- (c) Two codebases. Reject unless the evidence is strong: the two would drift.
The starting recommendation is (b) with the discovery of (a) inside it: shared code and design, the public flavor ships only parts that work for anyone, and the personal flavor adds Zach's parts and defaults. Nothing personal (names, hosts, repository names, sample facts) may be in the public flavor: add a test or a build check that fails if it is. The calm design, onboarding and shared components are the same in both. Make `./scripts/kessik phone` build the personal flavor, and add a script target for an App Store archive of the public flavor. Record the bundle ids Zach must create.

## 5. Phase 2: board rows

Turn every "Build tonight" and "Board row" item into rows:
- Kessik has no board. Create `PASSOFF.md` in the Kessik repository in the same shape as the home-server board (`~/Developer/home-server/passoff/README.md` plus one file for each item), or run `personal-config` for the repository if that is how its boards are made (check `tooling.md`). Record which one you did.
- Home-server rows go on `passoff/README.md` with one item file each.
- Each row names: the change, the files, the model tier (by the tier table, from the bottom), the gate that proves it, whether it needs Zach's password to go live, and whether it needs a Deep review.
- A change that spans Kessik and home-server (for example a new CLI verb and the screen that uses it) is two rows with a stated order: the server verb first, with its self-test, then the app.

## 6. Phase 3: build

Build the "Build tonight" rows, most valuable first, with the job loop first.

- One worktree for each row, on its own branch, with `git worktree add`. Each builder subagent gets an explicit model. Analytical or review subagents get their own worktree and must not edit source; check the diffstat when they return.
- Do not run two builders on the same files. Kessik's `ChatView.swift`, `AssistantModels.swift` and `RootView.swift`, and home-server's `brain.py` and `cli.py`, are hot files: serialize the rows that touch them.
- Gates for each row: Kessik builds and its tests pass (except the known HEIC test); home-server `make assistant-test` and `make loop-test` pass; a new behavior has a new test. For each UI row, take simulator screenshots at the default and the largest text size and look at them before you call the row done.
- Each Deep row: one Fable 5.2 review of the boundary code only, findings fixed, and the review recorded in the item file.
- Merge each finished row to `main` with `--no-ff`, run the gates again on `main`, then push (Kessik to `origin`, home-server to `deploy`).
- At the end, try `./scripts/kessik phone` from the Kessik main checkout. If the phone is not reachable, say so in the report; do not retry in a loop.
- Test the job loop for real on `~/Developer/sandbox/kessik-test` only. A test may start jobs there with the `haiku` model. Do not start jobs in other repositories.

## 7. Stop conditions

Stop the affected row, record why, and go on with other rows when:
- A change would cross boundary 1, 2 or 4 and no design inside the boundaries works. Write the options for Zach.
- A row fails its gate after two fix rounds.
- A row needs sudo to be tested at all. Build and test it offline, and list the live check for the morning.
- The evidence shows a Phase 1 decision was wrong. Revise the design document, say what changed, and re-plan the rows that depend on it.

Stop the whole run and write the report when the board has no runnable rows, or the time or usage cap from `/autopilot` is reached.

## 8. Failure modes to guard against

- Building screens before the job-loop design is settled, then rebuilding them.
- An auto-answer feature that works in the happy path and leaks a private fact or approves a risky permission prompt in an edge case. Write the negative tests first.
- A "calm" pass that only changes colors and spacing while the screens still show plumbing (hostnames, internal states, raw errors).
- Claiming a feature works because the simulator builds. A job-loop feature is done only after a real job in `kessik-test` shows the behavior.
- Making the Assistant tab busier: every new element must replace something or earn its place.
- Trusting memory for Claude Code flags, hooks or iOS APIs. Check current docs and record the version you checked.

## 9. Morning report

Write `~/Developer/zach-short/kessik/docs/design/overnight-report-2026-12-10.md` and put a short version in the final message. Plain short sentences. Contents:
1. What Zach can try first on the phone, in three steps or fewer.
2. Rows built: for each, what changed, the commits, the gate results, and the screenshots path.
3. Steps that need Zach: each command (for example `make assistant-install`), and each fact or allowlist he must review before auto-answers are on. Auto-answers stay off until he reviews the allowlist and marks shareable preferences.
4. Decisions that wait for him, each with a recommendation.
5. Rows left on the boards, with their model and next step.
6. What was not verified, and why.
