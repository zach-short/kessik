# Deep review of the item 109 scope: answer jobs from the chat, and learned autonomy

*Written 2026-12-10 on Fable 5.2 (the Deep tier), branch `row-109-review`. Review only: no code, and no file changed except this one. It reviews `docs/design/answer-jobs-from-chat-2026-12-10.md` (called "the scope" below) against `passoff/109-answer-a-waiting-job-from-the-chat.md`, the Kessik code at 528aaaa, the home-server code at c72da74 (read only) and the installed `claude --help`, version 2.1.345.*

Short names as in the scope: K is this repository, HS is home-server, LIB is the library, CH is claude-home.

## Verdict

**Blocking findings.** The shape of the design is right and should be kept: six roles, the model off every path that carries the owner's words, permission autonomy only as a rule that the owner promoted, a ledger, and floors in code. The citations to the code are accurate, with small drift noted at the end. The statistics are computed correctly.

Six points must change in the scope before the rows go to the boards, because each one can fail without any gate or test showing it. None of them needs a new design. Each has a fix that fits the scope as written.

| Point | Result |
|---|---|
| 1. Model output becoming an allow, a promotion, a keystroke or a rule | Pass for the model paths. Fail for the K-A send path (B1) |
| 2. Finding F1 and row K-0 | F1 is real. K-0 fixes half of it and the row text claims all of it (B2) |
| 3. The statistics | The numbers are right. The cases are not independent, and the gate does not measure what a steered job does (N1 to N4) |
| 4. The evidence rule | Fail in two places: unsigned choice answers raise autonomy, and tier and stakes come from a file a job can write (B3) |
| 5. The never list | Pass for the kinds in `kinds.py`. Fail for the repositories that hold the safety system and for a push to a public remote (B5) |
| 6. The threat model | Gaps in the learned allow rules (B4) and the quiet window (B6) |
| 7. The rows | Tiers are right. Some waits, locks and files are wrong or missing (N9 to N13). The first row is right once B1 and B2 are fixed |

## What was checked and holds

The model paths hold. No model sits between the owner's composer and the job in options 2b and 2c. The agent's answer files can only carry an index and a preference id (`bridge/spool.py:163-193`), an agent answer that names a permission request trips the breaker (`bridge/daemon.py:226-233`, `bridge/spool.py:170-172`), and permission requests never enter the shared spool (`calm-workflow-2026-12-10.md` section 2.4). The S3 card is drawn from the hook input and the Allow signature binds the input hash, so the local model cannot shape an allow. The S1 matcher returns an index into the job's own options. A promotion proposal is computed by the bridge from its ledger. These paths were traced and no model text reaches an `allow`, a promotion, a keystroke or a rule string, with the exceptions in B3 (unsigned choices) and B4 (the web-fetch domain).

The shell path of the send is sound. `Tmux.quote` wraps in single quotes and escapes a single quote (`Kessik/SSH/Tmux.swift:194-196`), `--` ends the options, `-l` stops key-name lookup, and the target form `=job-N:` is the one the code already uses for `capture-pane` (`Tmux.swift:138-139`, `Kessik/Features/Terminal/Scrollback.swift:16-18`).

The ground-truth table in section 1 of the scope matches the code. F2 was confirmed here: `claude --permission-mode bogus -p` is refused with the list `acceptEdits, auto, bypassPermissions, manual, dontAsk, plan`, and both `default` and `manual` pass option parsing. F3 was confirmed as far as the parser: `--setting-sources` exists, a bogus value is refused with "Valid options are: user, project, local", and an empty value passes parsing. F5 was recomputed: the Wilson 95 percent lower bounds are 0.722 for 10 of 10, 0.867 for 25 of 25, 0.901 for 35 of 35 and 0.911 for 59 of 60.

## Blocking findings

### B1. The K-A send can land in a dialog that appeared after the pane was read

**Where.** Scope section 4 (rules for the 2b verb), section 14.1 row K-A, section 15 row "2b. Verbatim reply, pane path".

**The fault.** The rule is "read the pane again just before the send", then `send-keys -l` with the text, then `Enter` as a second call. Three facts make the gap between the read and the keys a real one.

1. A job can leave the idle state with no input from the owner. A background command that ends, a background subagent, a scheduled wake or a Stop hook that continues the turn each start a new turn, and the next tool call can raise a permission dialog. The scope's threat row covers a fake input box drawn over a real dialog. It does not cover a real idle box that becomes a real dialog a moment later. A steered job can arrange this on purpose: ask a plain question, stop, and have a background command end some seconds later.
2. `last_event` does not close the gap. The state reaches Kessik only when Kessik asks the agent for the job list (`agent/assistant/cli.py:181` runs `jobs.pump` on that call), and the `needs` event fires only on the `permission_prompt` notification (`Kessik/Features/Assistant/JobStart.swift:53`). A turn that starts with no owner prompt may raise no `working` event at all, because that event comes from `UserPromptSubmit` (`JobStart.swift:51`).
3. Each `link.run` is its own SSH exec with a 20 second timeout (`Kessik/SSH/MacLink.swift:84-88`). A read, a send and an Enter as three calls leave a gap of network round trips, which is long enough to hit by chance and easy to hit on purpose.

The result is the failure this design exists to prevent. In a Claude Code permission dialog, Enter confirms the option under the cursor, which is the first one ("Yes"), and a digit selects an option by number, where the second option is the lasting "do not ask again" allow. This key behaviour is taken from the product as known at 2.1.x and was not tested here, so it gets a proof step below. If it holds, the owner's line "use 2 spaces" followed by Enter can approve a command the owner never saw and write a lasting allow rule. The scope's guard, "a short reply that is only a digit is refused while any dialog marker is seen", checks the wrong moment and the wrong text: the dialog is not on the screen at the read, and any text with a digit in it is enough.

After K-0 the jobs run in the asking mode, so dialogs become more frequent and the gap is hit more often than today.

Three smaller faults sit on the same path.

- The input box must be empty. If the owner, the Claude app through Remote Control (`--remote-control`, `Tmux.swift:147`) or an earlier failed send left text in the box, the new text is appended to it, and the refused-first-character rule checks only the new text. A box that already holds `!` or `/` turns the owner's line into a bash command or a slash command.
- The target `=job-N:` is the active pane of the active window. A job that may run `tmux` (the jobs of the direct path are not sandboxed) can split the window, so the active pane is another program. The read and the send then both go to that program.
- A timeout after the text and before the Enter leaves the text in the box with nothing sent, and the next reply is appended to it.

**Fix.** Change the 2b rules and row K-A as follows.

1. One script on the Mac does the whole send, in one `link.run`: capture the pane, check the state, send the text, capture again, check that the input box now holds exactly the sent text and that no dialog is on the screen, and only then send Enter. If the second check fails, the script clears the box (the same number of backspaces, never Enter) and reports "not sent". This cuts the gap from network round trips to a few milliseconds and makes the Enter conditional on the echo.
2. The classifier must accept only an empty idle input box with no spinner line and no dialog, question, survey, limit or update menu. Everything else is "unknown".
3. The script checks that the session has one window and one pane and that the pane's `#{pane_current_command}` is the Claude Code program, and sends to the pane id it read.
4. Kessik asks for the job list again immediately before the send, so `last_event` is as fresh as it can be.
5. For the lasting path, HS 108 must close the gap for good: the `PermissionRequest` and `PreToolUse` hook programs wait on a per-job lock that `bridge reply` holds for the length of a send, so no dialog can open during one. Add this to the HS 108 note in scope section 14.3.
6. Add proof P11 as a gate of K-A: with a real permission dialog and a real `AskUserQuestion` dialog on the screen, record what each of these does: Enter alone, each digit, a letter, a full line of text. Then run the one-script send against a job that raises a dialog 0.2, 1 and 3 seconds after its Stop, 50 times each. Pass: no dialog option is ever selected. If the residual cannot be shown to be zero, K-A ships only for jobs whose settings ask for nothing (after HS-D with `dontAsk`), or waits for HS 108.
7. State the residual in section 15. The scope's current text says the four checks stop this row. They do not.

### B2. K-0 closes the permission mode and leaves the inherited allow list, and its text says it closes both

**Where.** Scope section 1.1 (F1), section 14.1 row K-0, section 14.4 ("K-0 is one argument and closes F1 for the jobs that run today").

**F1 is real.** `JobStart.claudeArguments` returns `--model`, `--settings` and the task (`JobStart.swift:18-21`), and the settings hold only four hooks (`JobStart.swift:44-58`). The session starts in the main checkout (`Tmux.swift:147`, `-c <path>`), with no sandbox, no deny list and every user allow rule. The bridge start, which is not wired (`bridge/cli.py:33`, `:101-102`), passes `--permission-mode default` and the full template (`bridge/start.py:585-587`, `:416-454`). The calm design records the auto mode default and the inherited push and release allows (`calm-workflow-2026-12-10.md:70`, `:652`).

**The fault.** A permission mode decides what happens to a call that no rule matches. It does not remove an allow rule. After K-0 a job still runs `git push` and the release commands with no prompt, because the user allow list still applies, and the user settings can still carry an auto mode block. So the second half of F1 ("every job inherits the user allow list, push and release rules among them") stays open, and a board reader who trusts the row text would believe it closed.

**Does the one argument also need `--setting-sources`?** Yes for the allow list, and no for a Light row. Dropping the `user` source is the only start-time control that removes the inherited allows, but it also drops the owner's hooks and whatever else the user settings carry, and whether user memory files still load without it is not stated in `--help`. That is what proof P7 is for, and P7 has not run. So it cannot ride in a Light row.

**Fix.**

1. Keep K-0 as the mode fix, and write `manual`, the listed name, not `default` (F2: `default` is accepted today and is not on the list, so it can be removed without notice). Add `"permissions": {"disableAutoMode": "disable"}` to the settings JSON that `JobStart.settings` already builds, as the template requires (`start.py:430`).
2. Change the row text and section 14.4 to say K-0 closes the mode half only.
3. Add row K-0b (Mechanical, waits on P7): start the direct jobs with no `user` source, and with deny rules for push, release and `sudo` in the job settings as a second layer. State in the row that a Bash deny is not a boundary (`calm-workflow-2026-12-10.md:71`), so the real close is the bridge start (HS 173, then K 12).
4. Tier. The edit is Light. The check is not: a wrong or ignored mode starts a job that looks the same and approves by classifier, which is a silent failure. Give K-0 a proof step as its gate: start one job on the sandbox repository and read the mode line in its pane. With that step the Light tier is right.
5. Files. The arguments are asserted in `KessikTests/AssistantTests.swift:81-90` (`args[2]` must equal `--settings`), not in `DetachedStartTests.swift`, which has no such test. Insert the new arguments after `--settings <json>` or update that test.

### B3. Unsigned evidence can raise autonomy in two places, against the scope's own rule

**Where.** Scope section 2.3 (the evidence rule), section 4 ("A plain reply and a choice index need no signature"), section 10.3 and 10.4, section 10.5 (`autonomy.md`, `projects.md`: "Caps only"), section 12.3 Q-B and Q-C.

**Fault 1: choice answers.** The `choice` class turns on from agreement between the matcher and the owner's choice. The owner's choice is unsigned by design. The reason given, "a forged reply can only answer the job's own question", was true before a reply was also evidence. Once it is counted, any process that can run the bridge CLI as the owner can write choices that match the predictions and raise the class. The code names that party itself: "Jobs run as the same user as the bridge, so a job could run the bridge CLI itself; the signature is what a job cannot make" (`bridge/signature.py:3-5`), and the jobs of the direct path are not sandboxed at all today. The same gap exists for every S4 kind whose level is below 3, where a decision carries no signature.

**Fault 2: tier and stakes.** The tier, and the new Stakes column, are read from `projects.md` on LIB's origin main (`bridge/policy.py:248-254`). The code states that a job can write that place: "A job runs as [the owner], so it can write the library and its origin/main" (`signature.py:11-12`), which is why the approval keys moved to a root-owned pin. A change from `paid` to `passion`, or from `team` to `own`, removes a cap. Calling them "caps only" does not help, because removing a cap raises what can be promoted. The rule "evidence may only suggest moving a project to paid" binds the mail signal, and nothing binds a commit.

**Fault 3: what the promotion signature covers.** The scope gives the `autonomy` row a `signature` field and does not say what is signed or when it is checked. The ledger is a file of the owner's user. A hash chain with no secret shows damage only to a reader who holds an older head, and a writer can rebuild it. If the bridge reads "state is on" from the table at a job start, then a write to the table is a promotion.

**Fix.**

1. A decision counts toward a gate only when it is covered by the owner's signature. For signed kinds that is the decision's own signature. For unsigned ones (choices), the promotion signature must cover them: its target holds the hash of the exact set of counted request ids, answers and input hashes, and the promotion card lists them. The bridge refuses a promotion whose set does not match its ledger.
2. The promotion target binds everything that defines the power: project folder id, class, grade, the hash of the rule strings that the class maps to in the code table, the tier and the stakes at that moment, and the evidence set hash. The bridge stores the signed payload and checks it against the pinned key at every use, from the stored bytes, with no time window. A class with no valid stored signature is off. A change in any bound value (a wider rule table after a deploy, a tier or stakes change) makes the class off until the owner signs again.
3. Stakes do not live in LIB. The owner sets `passion` with a signed bridge verb, and the value is kept with the promotions. Absent means `paid`. LIB may only make a project stricter. Row K-F becomes a Kessik and bridge row, and Q-C stays the owner's call on the values.
4. A demotion must survive a rewrite of the ledger. Keep the chain head, or a counter of demotions per class, where a job cannot write it and outside the ledger file, and have Kessik show a warning when the head it last saw is not an ancestor of the current one.
5. Q-B is not open in the way section 12.3 presents it. With promotion "by itself", faults 1 and 2 become direct escalations, section 12.1 ("Promote any class": never) is contradicted, and four rows of the threat model cite the Face ID tap as the stop. Present the tap as required by the design, and tell the owner why.

### B4. The learned allow rules are wider than the evidence, cannot be withdrawn from a running job, and leave no record

**Where.** Scope section 10.2, 10.4, 11 and 12.4, row HS-D, section 15 rows "Learned allow rules".

**Fault 1: the rule and the classifier are two different matchers.** The evidence comes from the bridge's strict classifier: one simple command, a fixed program, no pipe, no expansion. The power is a string such as `Bash(xcodebuild test *)` that Claude Code matches with its own matcher. The owner approves 25 commands that the strict parser accepted, and the rule then allows everything the prefix matcher accepts, with any flags and paths. The agreement number describes the first set and the rule grants the second. Proof P9 tests one near miss (`;`), which is not enough to show the two sets are equal.

**Fault 2: a data string becomes a rule.** Section 11 says "never a rule from data" and section 15 says "no data string becomes a rule". The class `web-fetch (per domain)` needs the domain, and the domain comes from the job's request. WebFetch does not run inside the Bash sandbox, so a learned rule for a domain is a way out of a job that has "network off": the job can put file contents in the URL, and it can read text from any page on that domain that someone else can write.

**Fault 3: a class with no grade.** `read-outside` is in the class list of section 10.2 and in no row of the grade table in 10.4. An allow rule for reads outside the clone moves files of the mini into a cloud session. `bash-package` is graded R2 but needs the network, which the template turns off (`start.py:440-441`), so it either does nothing or implies a change to the sandbox that the scope does not state.

**Fault 4: "immediate" demotion does not reach a running job.** The rules are written at the start. A demotion, a freeze or the breaker changes the next start only. Section 10.4 says demotion is "automatic and immediate" and that no autonomous act happens while the breaker is on. For S3 both statements are false for every job that is already running. The limits of 3 per job and 20 per day cannot apply either, because Claude Code allows the call with no question to the bridge.

**Fault 5: no record and no measurement.** The Autonomy page lists "every act by `rule`" (section 12.4), and no hook is named that would tell the bridge a rule was used. After promotion the owner sees no more prompts for the class, so no disagreement can be observed and the one-miss demotion has nothing to fire on. The class then stays on for as long as it is used.

**Fault 6: job-written settings.** P7 proposes `--setting-sources project,local`. Both files are in the clone. The template denies the Edit tool on them (`start.py:94-95`), a Bash deny is not a boundary, and the sandbox lets Bash write anywhere in the clone (the template has no `denyWrite`). A learned `bash-build` or `bash-test` rule runs a script the job wrote, and that script can write `.claude/settings.local.json`. A committed `.claude/settings.json` reaches the next job's clone after a land. Hooks from a settings file run outside the sandbox.

**Fix.** The preferred fix replaces the static rule strings with a decision by bridge code.

1. The job's `PreToolUse` hook program (bridge code, already required by the template, `start.py:116`) classifies the exact tool input with the same classifier that produced the evidence, checks that the class is on by its stored signature (B3), checks the breaker, the caps and the signals at that moment, writes the ledger row and returns `allow`. Otherwise it returns nothing and the normal prompt follows. No model is involved, so rule A5 holds as before: a deterministic program applies what the owner promoted. Faults 1, 4 and 5 close together, because one matcher is used, each call is decided at call time, and each call is recorded. This depends on proof P1's family: add a proof that a `PreToolUse` allow for Bash is honoured in an interactive session and does not override a deny.
2. If the static rules stay, then: build each rule string so that the strict classifier accepts every input the string can match, and test that with a generated set, not one case; record uses through a `PostToolUse` hook; say in the scope that demotion and the breaker act at the next start, and stop the running jobs of a project on a freeze; and apply point 3 below.
3. Keep measuring after promotion. Send a sample of in-class calls to the owner as a normal prompt (for example 1 in 10, and always the first call of a new job), and count them. Expire a class after a fixed number of uses or 90 days and ask for a new signature.
4. Remove `web-fetch` from the first class set, or limit it to a domain list in code. Put `read-outside` on the never list. Remove `bash-package` until a design for network access exists. State as a rule that a learned class never changes a sandbox setting, and add a code default: a class with no grade is never.
5. Start jobs with no settings source at all (`--setting-sources ""` passes the parser here, P7 must show it works) so that only `--settings` and managed settings load. Add `denyWrite` for `.claude` and `.mcp.json` in the clone to the template and to `check_template`.
6. The promotion card must show the literal power in plain words, for example: "Jobs in this project will run `xcodebuild test` with any arguments, with no question. Tests are code the job wrote." It must show distinct sample commands from the evidence.
7. HS-D changes the signed start target (`start.py:314-321`). Kessik builds the same target and must show the learned rules on the start card, or the owner signs a hash of something the card never showed. No Kessik row covers this. Add one, or fold it into K 12.

### B5. The never list leaves out the repositories that hold the safety system, and grades a public push as reversible

**Where.** Scope section 12.1, section 10.4 (R2: `land`, `push` (own tier), `release` (passion); R3: `upload` for a passion project).

**Fault 1.** Section 12.1 forbids autonomous changes to keys, the pin, the policy file and the sandbox template. It does not name the code that enforces all of this. The bridge start refuses LIB, CH and one other repository as job repositories (`start.py:79`), and it does not refuse HS or K. HS holds the bridge, the hooks, the classifier, the rule table and the agent. K is the consent surface: it draws every card and makes every signature. Under the scope, a job in HS or K can have `land` and `push` turned on at R2, and K can have store `upload` turned on at R3 if it is a passion project. Then a build of K that no person read reaches the owner's phone, and it can draw one card and sign another target. The installed bridge is a copy that the owner installs by hand (`scripts/17-bridge.sh:6`), which helps only if the owner reads the diff before each install. This is the "promotion of autonomy itself" by a route the never list does not cover.

**Fault 2.** A push to a public remote is graded R2, "reversible with work", with a revert commit as the undo (section 12.4). A revert does not remove what was published. A sandboxed job can read most of the home folder: the sandbox denies two folders (`start.py:115`) and the other read denies are tool rules. A steered job can copy a private file into a commit, pass a gate that it wrote the tests for, and have it landed and pushed with no person in the path.

**Fix.**

1. Add a fixed list in `kinds.py` or `classes.py` of protected repositories: HS, K, CH, LIB, and the repository of any tool the bridge or the hooks run. For these, no class and no kind is ever autonomous, by folder id as `policy.tier_at` matches folders. Add the row to section 12.1 and a self-test to HS-C.
2. Grade `push` by the remote. A push to a public remote is R3 at least: the canary scan and a personal-data check run on the full diff, and a quiet window applies (with the B6 fixes). The simpler choice is to keep a public push with the owner. `land` stays R2.
3. Say in section 12.4 that the undo of a public push or a store submission is partial, and show that on the card.

### B6. The quiet window treats silence as consent with no proof that the owner saw the notice

**Where.** Scope section 12.1 (last paragraph), section 10.4 (R3), row HS-G, Q-E.

**The fault.** "Submitting version X in 30 minutes. Cancel?" then the act. Nothing requires that the notice reached the phone or that the owner could have seen it. A steered job chooses when it finishes, so the window can open at night, in a meeting or while the phone is off. The window is the only stop on the one hard-to-undo act that may be autonomous, and in that case it is no stop. Three more gaps: the scope does not say that the preconditions are checked again at the end of the window, that the act is bound to the commit and build named in the notice, or what happens when the bridge or the phone was down during the window. And R3 asks for "at least 10 owner approvals", which is the same 10 of 10 that F5 rejects as weak for a lesser act.

**Fix.**

1. The window runs only after Kessik confirms that the notice was shown on an unlocked phone (a receipt written through the admin login), and never inside the quiet hours that admission already knows (`start.py:21`). With no receipt the act waits, and after a fixed time it becomes a normal signed card.
2. At the end of the window the bridge checks every precondition again, the class state, the breaker and the signals, and acts only on the commit and build hash that the notice named. Any change restarts the window.
3. A bridge restart or a lost phone link during the window restarts it.
4. At most one autonomous submission per project per day, and the submission never releases to users by itself: the store setting is manual release, so a person still makes the last step, or the scope states plainly to the owner that it does not.
5. Raise the R3 evidence to the R2 count, or say that the quiet window is what carries the risk and why that is enough. Tell the owner, next to Q-E, that the recommended answer for a first version is no autonomous submission at all until the receipt exists.

## Non-blocking findings

N1. **Cases are not independent** (section 10.4). Twenty-five `xcodebuild test` prompts can come from one job on five days. The Wilson bound assumes independent draws. Fix: count one case per (job, input hash), at most 3 cases per job and 5 per day, and require a minimum number of distinct jobs (for example 8 for R1 and 12 for R2).

N2. **The gate measures the past, and a steered job chooses the future.** Agreement on past requests says nothing about a job that behaves well in shadow and differently after promotion. The scope should say that the gate measures the owner's habit, and that the sandbox, the narrow classes and the checks at call time (B4) carry the safety. For S1, one `choice` class per project pools unlike questions; split by question tag before any promotion, and count only the cases where the matcher gave an answer.

N3. **One-miss demotion is sound and needs something to observe.** See B4 fault 5 for S3. For S1 and S4 it works as written. Add: a demoted class needs the full gate again from zero and a new signature, which the scope implies and should state.

N4. **A window of 60 lets R1 pass with 3 misses in 60** (57 of 60 has a lower bound of 0.863). If the intent is "no known miss", add "no disagreement in the last 25" to R1.

N5. **"No control characters" needs a definition** (section 4). Refuse Unicode categories Cc, Cf, Zl, Zp, Cs, Co and Cn, which covers C1 controls, U+2028, U+2029, U+0085 and the direction overrides. Trim, and refuse an empty line.

N6. **A verbatim send is not verbatim in three cases.** tmux reads a trailing `;` in an argument as a command separator, so a line that ends in `;` loses it unless it is sent as `\;`. A line that ends in `\` makes Enter a line break in the input box, so nothing is sent. An `@` can open the file picker, where Enter picks a file. The echo check of B1 catches all three; the row should name them as test cases. A leading `&` and a box in vim normal mode (a user setting that jobs inherit until K-0b) belong in the same tests.

N7. **The card must show all of what the signature covers** (section 5). The Allow signature binds the hash of the full tool input. If the card cuts a long command, or renders direction overrides or zero-width characters, the owner signs text the card did not show. Fix: the card shows the full input with controls made visible, or offers only "Answer on the Mac" above a length limit. Use the full SHA-256 in the target; 16 hex characters save nothing.

N8. **The reply draft takes job text as its input** (section 6). The clean-room writer today reads the owner's message, the repository names and the preferences (`agent/assistant/cleanroom.py:3-5`). A draft for a job's question reads text from a cloud job, which is a new and untrusted input, and the preferences export is writable by a job (`cleanroom.py:11-13`). The owner's adoption still holds the line. Say so in section 6, and keep "a drafted reply never counts as evidence".

N9. **Caution signals are a way to stop the system** (section 10.5). A mail sender can freeze a class at will. That is the safe direction, but each demotion writes a chat line. Cap the lines, and let a `freeze` from mail expire unless the owner confirms it.

N10. **Q-D must name the path.** `acceptEdits` is acceptable only for bridge-started jobs in a clone with the B4 `denyWrite` fix. On the direct path the working folder is the main checkout (`Tmux.swift:147`), where an edit to a git hook or a settings file runs code as the owner. State "never on the direct path".

N11. **Row waits and locks.** K-C, K-D and K-E touch `BridgeLink.swift` or `AssistantModels.swift`, which K 102 also holds; name the lock. HS-C waits on HS 199, which has landed (HS 48195d3), so that wait is gone and the cited lines in `kinds.py` moved by one (floors at `:21-36`, the owner's actions at `:38-42`). HS-D needs the Kessik row of B4 point 7. HS-A should not wait on anything, as written, and should include the anchor of B3 point 4.

N12. **Missing proofs.** P11 (B1). A proof that a `PreToolUse` allow for Bash works in an interactive session (B4). P7 should test an empty source list and record what else stops loading (user hooks, memory files). P9 should use a generated set of near misses: `&&`, `|`, a newline, `$()`, backticks, a redirect, an environment prefix and a path outside the clone.

N13. **Small drift.** The scope cites HS at 3380dc1; HS is at c72da74 and the only change under `bridge/` is `kinds.py` (item 199). `mcp-context7` is listed as a learnable class, and the template denies `mcp__*` (`claude-home` `jobs/settings.job.json`) while `check_template` allows the two Context7 tools, so the class has nothing to learn; drop it or say what it is for.

## The rows and the first row

The tiers are right: Default builds with a Deep review on every row where a fault is silent (K-A's send path, K-D, HS-A to HS-G). K-B and K-E at Mechanical and K-F at Light are right, and K-F changes shape under B3. K-0 at Light is right only with the proof step of B2.

The first row is right in order and wrong in content until B1 and B2 are fixed. K-0 goes first, with `manual`, the auto mode switch and the honest claim. K-A second is the correct choice for value, and it is also the path with the widest reach, because it types into jobs that today have no sandbox and the full user allow list. It should start only after K-0 has landed and with P10 and P11 as its gates. HS-A as the first row toward learned autonomy is right, with the signature rules of B3 in its design from the first commit, because a ledger whose rows cannot be bound to a signature later is evidence that cannot be used.

## What the owner should hear from this review

The owner's answers bind the design, and three of the findings touch them. Q-B (promotion by itself or with a tap) is not a free choice inside this design: the tap is what makes promotion safe (B3). Store submission for a passion project is allowed by the owner's answer, and the scope's window does not yet make it safe to do unattended (B6). Kessik and home-server themselves must stay outside every autonomous class, whatever their stakes (B5).
