# Second Deep review of the item 109 scope, after fix round 1

*Written 2026-12-10 on Fable 5.2 (the Deep tier), branch `row-109-review2-2`, on top of `row-109-scope` at 6db25c8. Review only: no code, and no file changed except this one. It reviews the revised `docs/design/answer-jobs-from-chat-2026-12-10.md` (called "the scope" below, cited by section and line) against the first review (`answer-jobs-from-chat-review-2026-12-10.md`, findings B1 to B6 and N1 to N13), the item file with the owner's answers (Q-C is answered: paid and passion projects are set in the owner's private library), the Kessik code at 6db25c8, the home-server code at dedb8b6 (read only), the claude-home job settings template at d7da438 (read only) and the installed `claude --help`, version 2.1.345.*

Short names as in the scope: K is this repository, HS is home-server, LIB is the library, CH is claude-home.

## Verdict

**Blocking findings.** Fix round 1 answers all six blocking findings of the first review in the way that review asked, and nothing in it needs a new design. Four places still fail with no gate or test showing it. Three of them were introduced by the fix round itself (the call-time hook decision for file edits, the folder-id match of the protected list, the display receipt), and one is a claim of the fix round that its own mechanism does not deliver (a demotion that survives a ledger rewrite). Each has a fix of one or two paragraphs in the scope.

| First review | Result after fix round 1 |
|---|---|
| B1. K-A send race | Fixed. Tightenings in N1 to N4 below |
| B2. K-0 and the inherited allow list | Fixed |
| B3. Unsigned evidence | Fixed for evidence, stakes, the bound target and Q-B. Point 4 (a demotion survives a ledger rewrite) is not delivered: C4 |
| B4. Learned rules | Fixed for Bash classes. The same move opens a new path for `edit-worktree`: C1 |
| B5. Never list | Fixed in intent. The match by folder id and the undefined "private remote" leave both faults reachable: C2 |
| B6. Quiet window | Fixed in structure. The receipt that starts the window is unsigned: C3 |

## B1 to B6, with citations

**B1: fixed.** Scope section 4.1 (lines 115-136) makes the send one script in one `link.run` (the 20 second exec of `Kessik/SSH/MacLink.swift:84-88`), checks one window, one pane and the program, sends to the pane id, requires `idle-empty` from a classifier that fails closed (section 3, line 93), ties Enter to the echo (steps 5 and 6, lines 123-124), and states a residual (line 134). Row K-A (line 417) waits on K-0 and carries P10 and P11 as gates. The HS 108 note (line 441) adds the per-job lock. All seven points of the first review's fix are present. The residual is stated too narrowly and P11 cannot measure it; see N1 to N4. None of these blocks, because of the timing argument in N1.

**B2: fixed.** Section 1.1 F1 (line 49) now separates the two faults. Row K-0 (line 415) is the mode half only, writes `manual`, adds `disableAutoMode`, names the right test (`KessikTests/AssistantTests.swift:81-90`, which asserts `args[2] == "--settings"`; confirmed) and has P13 as its gate. Row K-0b (line 416) waits on P7 and says a Bash deny is not a boundary. Section 14.4 (line 450) no longer claims that K-0 closes F1. `JobStart.claudeArguments` still returns only model, settings and task (`JobStart.swift:18-21`), so the row describes the code correctly.

**B3: fixed, except point 4.** The evidence rule (section 2.3, line 81) counts only signed or signature-covered decisions. The promotion target binds project, class, grade, rule table hash, tier, stakes and evidence set, and is verified from stored bytes at every use (section 10.4, lines 252-259). Stakes come from a signed verb and absent means paid (section 10.5, line 277; rows K-F and HS-C). Q-B is closed (line 365). The owner's answer to Q-C fits this: the private list says which projects the owner will mark, and the signed verb is still what gives `passion` any effect. Point 4 of the first review's fix is not met: see C4. One smaller gap on the tier is N9.

**B4: fixed for Bash classes.** Section 11 (line 302) moves the decision to the bridge PreToolUse hook with the classifier that produced the evidence, so the power equals what was measured, demotion reaches running jobs (line 261), and each use is recorded and sampled (line 263). `web-fetch`, `bash-package` and `mcp-context7` are out and `read-outside` is never (lines 219-223). Bridge jobs load no settings source and `.claude` is write-denied (line 306, rows K-I and HS-D). Row K-G covers the start card. P12 exists. For the file-edit class the same move opens a path that did not exist with Claude Code's own rules: C1. The hook's failure behaviour is not written down: N5.

**B5: fixed in intent, not in the matching rule.** The protected list is on the never list (section 12.1, line 320), a public push stays with the owner (line 321), and the partial undo is on the card (lines 388-389). The list is "matched by folder id as `policy.tier_at` does", and that match fails open: C2. "Private remote" has no definition: C2.

**B6: fixed in structure.** Section 12.1 (lines 335-339) starts the window only on a display receipt, keeps it out of quiet hours (`bridge/admission.py:112-114`), re-checks and binds the act to the named commit and build, restarts on an outage, limits it to one per project per day with manual release, and raises R3 to the R2 count (line 247). Q-E recommends no autonomous submission until the receipt exists. The receipt itself can be written by a party that is not the phone: C3.

## Blocking findings

### C1. A hook `allow` for `edit-worktree` can write outside the clone

**Where.** Scope section 10.2 (line 219, class `edit-worktree`), section 10.4 (line 245, grade R1 "reversible inside the job"), section 11 (line 302), section 15 row "Promoted classes at run time" (line 469: "the call runs inside the sandbox (no network, writes only in the clone)").

**The fault.** The sandbox confines Bash and its child processes. It does not confine the file tools. The code says so in three places: the template must carry `Edit(...)` deny rules for the installed services, the shared events folder and the git config (`bridge/start.py:94-98`), which would be needless if the sandbox stopped those writes; the installed `claude --help` lists "confines the file tools to the working directories" as a property of `--restricted` only; and the claude-home template denies Edit on the owner's key and library folders by rule (CH `jobs/settings.job.json`, `permissions.deny`), not by the sandbox. So for an Edit or Write call, the only things between a job and any file the owner can write are the deny rules and the permission prompt. A hook `allow` removes the prompt.

Section 10.2 defines the Bash classifier in detail and says nothing about how `edit-worktree` decides that a path is in the clone. Three ways out follow.

1. A lexical check passes `<clone>/link/x` where `link` is a symlink that sandboxed Bash made inside the clone. Bash may not write outside the clone, but it may create a symlink in the clone that points outside.
2. A check that resolves the path is still a check before the write. A background process in the sandbox can swap a folder for a symlink between the hook's answer and the tool's write. The job controls both sides and can try again without any prompt, because the class is on.
3. The deny list is short. It does not cover the user's Claude Code settings folder, the shell start files, or other repositories' main checkouts (CH `jobs/settings.job.json`, `permissions.deny`; `REQUIRED_DENY` at `start.py:94-98` requires fewer still).

The result: a steered job in a project whose `edit-worktree` class is on can add a hook to the owner's user settings or a line to a shell start file. That code then runs outside every sandbox, in the owner's own sessions. It passes every gate, the `uses` row looks like a normal edit, and the threat row at line 469 says it cannot happen. Before fix round 1 this path did not exist in this form, because a learned edit rule would have been matched by Claude Code's own path matcher.

Whether Claude Code applies a working-folder check of its own after a hook `allow` was not tested here. The scope must not depend on an untested answer.

**Fix.**

1. Take `edit-worktree` out of the classes that the hook may allow, until proof P14 passes. P14: in an interactive session with the job template, a PreToolUse hook returns `allow` for (a) an Edit whose path is outside the clone, (b) an Edit through a symlink in the clone that points outside, (c) the same with the symlink swapped in after the hook answered, (d) an Edit of `<clone>/.git/config` and of a file under `<clone>/.claude`. Record for each whether Claude Code writes, asks or refuses.
2. If P14 shows that Claude Code confines a hook-allowed edit to the working folder with symlinks resolved at the write, keep the class and write the classifier rule into section 10.2: absolute path, normalized, every component read with `lstat`, no symlink on the way, inside the clone, and never under `.git`, `.claude` or `.mcp.json`.
3. If P14 shows any write, the class stays out for good, and unprompted edits come only from a mechanism where Claude Code itself confines the file tools: `acceptEdits` under Q-D if P14 case (b) asks under that mode, or `--restricted` with `--tools` naming the tools a build job needs (test this in P14 too; the help text says it confines the file tools and keeps `--settings`).
4. Correct line 469: the sandbox bounds Bash calls only.
5. Add P14 as a gate of HS-D next to P12.

### C2. The protected list fails open, and "private remote" is not defined

**Where.** Scope section 12.1 (lines 320-321), section 10.4 (line 246: "`push` to a private remote (own tier)"), row HS-C (line 433), section 15 rows "The safety system's own repositories" and "Public push" (lines 471-472).

**Fault 1: folder id identifies a folder, not a repository.** `policy._folder_id` returns the device and inode of one path, read with `lstat`, and returns `None` when any part is missing or is a symlink (`bridge/policy.py:214-229`). A list in code can hold paths or names, never inodes, so the list resolves at run time. Then:

- A protected checkout that is moved, cloned again or restored from a backup has a new inode or no folder at the listed path. The entry resolves to `None`, nothing matches, and HS and K are ordinary projects. No error is raised, and the HS-C self-test passes because it runs on fixture folders.
- A second clone of a protected repository is a valid job repository. `check_repo` accepts any folder under the developer folder that has no dot part, is no symlink and whose folder name equals the repository name (`bridge/start.py:251-268`). It refuses the library and claude-home by name and by folder (`start.py:79`, and the `_inside` loop that follows line 268), and nothing else. A copy of K in another parent folder has another inode, is not on the list, and pushes to the same origin.

Symlinks and job clones are handled: a symlinked path is refused at start (`start.py:265`) and gives no folder id, and the ledger's `project` is the main checkout's id (scope line 200), provided the hook takes the project from the bridge's own job record (the `{N}` in the hook command of the template) and never from the `cwd` field of the hook input, which a job can change. The scope should say that.

The owner answers prompts in K and HS jobs every day, so evidence for those projects builds up. When the match fails open, the bridge raises a promotion card for a class in K, and the only stop left is the owner noticing that a rule "in code" has gone.

**Fault 2: the bridge cannot see whether a remote is private.** Visibility is a fact of the host, not of git. The scope grades a push to a private remote R2 and keeps a public push with the owner, and names no source for the difference. A builder will choose one (a URL pattern, a library column, a cached answer). Each of those is either writable by a job or stale after the owner makes a repository public.

**Fix.**

1. Identify a protected repository by what it is: a fixed list in code of root commit hashes, checked with `git rev-list --max-parents=0` on the job's main checkout at start and at every hook decision that would allow, plus the folder id as a second match. A clone, a worktree, a rename or a restore keeps its root commit.
2. Fail closed: if any entry of the protected list cannot be resolved on this Mac, no class and no kind is autonomous in any project, and bridge status shows the reason. Add both cases (a moved checkout, a second clone) to the HS-C self-test.
3. Define "private" or drop the grade. Either `push` leaves the first set of autonomous kinds, or a remote counts as private only when the owner marked that project's remote with the signed verb of K-F and the host's own answer at push time agrees; any error, a changed remote URL or a missing mark means public.

### C3. The display receipt is unsigned, so the window can start with no phone involved

**Where.** Scope section 12.1 step 1 (line 335: "Kessik writes a display receipt through the admin login"), rows K-H and HS-G (lines 424, 437, "the receipt verb" in `bridge/cli.py`), section 15 row "Quiet window" (line 476).

**The fault.** The receipt is what turns silence into consent for the one hard-to-undo act that may be autonomous. It arrives as a bridge CLI call over the admin login, with no signature. The code's own statement of who can make such a call is: "Jobs run as the same user as the bridge, so a job could run the bridge CLI itself; the signature is what a job cannot make" (`bridge/signature.py:3-5`). The scope's own rule is that evidence another party can write may only lower autonomy (section 2.3, line 81). The receipt is such evidence and it raises.

Who can forge it, exactly: a model cannot, because the agent's user reaches the bridge only through the spool, as long as the receipt is never accepted from a spool file. A sandboxed bridge job cannot, because the state folder is read-denied and it has no unsandboxed commands (`start.py:92`, `:115`). Any process that runs unsandboxed as the owner can: a job of the direct path today (`JobStart.swift:18-21`, no sandbox), or code that a hook runs outside the sandbox. That is the same party the first review's B3 blocked on.

A second gap is in the meaning of "shown on an unlocked phone". A notification can be delivered and drawn on a locked screen, and an app can be woken in the background. The scope does not say what Kessik must observe before it writes the receipt.

Every signature today needs Face ID (scope line 54, F6), so the builder has no key to sign a receipt with, short of a Face ID prompt that would make the window a normal card.

**Fix.**

1. The receipt is a signature over (notice id, project, version, build, commit, time) by a key in the phone's Secure Enclave that needs an unlocked device and no biometry, pinned in the root-owned pin with its own `use` word and accepted for the kind `window-receipt` only (`signature.py:18-22` already has a `use` field per key). The notice id is single use.
2. Kessik signs only while its scene is active in the foreground with the notice card on screen, never from a notification handler or a background wake. Say so in K-H and test it.
3. The receipt verb is CLI only. An answer file in the spool that names a receipt trips the breaker, as a permission answer does (`bridge/daemon.py:226-233`).
4. Until this exists, Q-E's recommended answer (no autonomous submission) is the only safe one. Say that the receipt must be signed in the Q-E text, so the owner's call is made on the real design.

### C4. A demoted, expired or switched-off class still has a signature that verifies

**Where.** Scope section 10.1 "The anchor" (line 210), section 10.4 (lines 259-263), row HS-A (line 431), section 15 row "Promotion forgery" (line 468).

**The fault.** The bridge turns a class on when a stored signed payload verifies and the bound values still match. The bound values are project, class, grade, rule table hash, tier, stakes and evidence set. None of them changes when the class is demoted, expires after 500 uses or 90 days, or is switched off by the owner. So the stored bytes of a dead promotion stay valid for ever, and "on" versus "off" is a `state` field in a file of the owner's user. The same holds for a signed `passion` value that the owner later takes back.

The anchor does not catch this. Its rule is that "a class whose demotion counter went down is off" (line 210). Setting `state` back to `on` removes no demotion row, so no counter goes down. And the scope does not say who raises the anchor: a file in the root-owned folder of the key pin cannot be written by the bridge, which runs as the owner, and a demotion is automatic "with no tap", so the phone does not sign it either. As written, row HS-A cannot build an anchor that both moves on every demotion and is out of a job's reach. The sentence "A demotion therefore survives a rewrite of the ledger" is not true of this design.

The party that can do this is again a process that runs unsandboxed as the owner. Such a process already holds the owner's own powers, so the gain is narrow: it makes sandboxed jobs run a class with no prompt after the owner turned it off. It is blocking because the scope states the opposite, and a builder who trusts the sentence will ship the weaker thing with every self-test green.

**Fix.** Choose one and write it into sections 10.1 and 10.4.

1. Bind an epoch. Each (project, class) and each stakes value has a counter. The signed target includes the counter's value at signing. Every demotion, expiry, switch-off and stakes change raises the counter. A stored payload is valid only when its epoch equals the current counter. The counter lives where an owner-user process cannot lower it: a small root-owned helper with one increment-only verb reached through a fixed sudoers entry (the pattern of HS decision 14), or the per-epoch state is kept on the phone and Kessik refuses to show a class as on, and warns, when the bridge reports an epoch below the one Kessik last saw.
2. Or state the limit plainly: demotion, expiry and the off switch hold against sandboxed jobs and the agent, and do not hold against a process that runs unsandboxed as the owner. Then remove the "survives a rewrite" sentence, change the threat row at line 468, and make HS-D wait until no job starts on the direct path (K 12), so that no such process exists by design.

## Non-blocking findings

N1. **The K-A residual is stated at the wrong place, and two conditions would bound it by design** (section 4.1, lines 121-124, 134). The scope names the gap between the echo check and Enter. The text itself is typed at step 4 after the check at step 3, and a digit in it selects a dialog option, so the gap between steps 3 and 4 is the same kind. What keeps both gaps safe is not the echo. A permission or question dialog needs a model turn, and a turn shows a spinner for at least one model round trip before any tool call. So: (a) step 5 must require the whole idle state again (no spinner, no dialog, the box holds exactly the text), not only "no dialog marker"; (b) the classifier must return `unknown` when the screen shows any background task or background agent indicator, because a background agent can raise a dialog with no spinner on the main line; (c) the script has a hard deadline from the step 3 read to Enter (for example 150 ms), and past it the script clears and reports "not sent". With these three the residual needs a turn to start and reach a tool call inside the deadline, which the product cannot do. State the residual that way.

N2. **The backspace clear must go only into the idle input box** (line 124). When step 5 fails because a dialog, a menu or another program is on the screen, the script must send no key at all and report "not sent, open the terminal". It clears only when the screen is the idle box and the box holds a prefix of the sent text. What Backspace does in each dialog is not known here; add it to the key record of P11.

N3. **`#{pane_current_command}` is not the word "claude"** (line 120). On the Mac that ran this review, a live job session reports `2.1.341`, because the installed program is a file named by its version. A check for a fixed name refuses every job, and a check for "looks like a version" passes any program a job names that way. Check the program path of the pane's process (`#{pane_pid}`, then the executable path) against the folder that holds the installed Claude Code versions.

N4. **P11 cannot show a zero for a window of milliseconds** (line 403). Fifty runs at three fixed delays almost never land in the window, so a pass says little. Add fault injection: a test switch that pauses the script between steps 3 and 4, and between 5 and 6, while a real dialog is raised, and record that no option is selected. Add to the N6 cases a line long enough to trigger the paste placeholder in the input box. Also: if the link drops after Enter and before the "sent" line arrives, Kessik shows "not sent" for a reply that was sent (line 125); show "not confirmed, check the job" and make the script ignore a hang-up so its clean-up runs.

N5. **Write down how the hook fails** (section 11, line 302; row HS-D). The design fails closed only if these hold, and none is stated: the hook prints `allow` only after the `uses` row is committed; the cap check and the insert are one SQLite transaction with an immediate lock, because parallel tool calls run parallel hooks; any exception, timeout, locked database, unreadable pin or failed anchor check prints nothing and exits 0; the hook never exits with a code or text that Claude Code could read as a decision. Extend P12: a hook that crashes, times out or prints broken JSON leads to the normal dialog in `manual` and to a refusal in `dontAsk`, never to a run. Also bound the time `bridge reply` holds the per-job lock well under the hook timeout (600 seconds in the template), because a hook that times out while waiting lets the dialog open during a send.

N6. **Sampling must not be predictable** (line 263). "1 in 10" by a counter lets a job count its own calls and place a call on an unsampled turn. Draw each sample from the operating system's random source inside the hook, and keep "the first call of each job".

N7. **The classifier must read the whole tool input and the real shell** (section 10.2, line 225). Refuse any Bash input that carries a field other than the command, its description and its timeout (for example a background flag or a sandbox override field), so a later product change cannot ride on an allow. The command runs in the user's shell, which on this Mac is zsh: add globs with qualifiers, brace expansion, `~`, `=name`, process substitution, `||` and a trailing `&` to the refused forms and to the P9 set. Also correct the never-list row for reads (line 322): a promoted `bash-build` or `bash-test` runs code the job wrote, and sandboxed Bash can read most of the home folder (calm design, known limits), so the row is true for the Read tool only. Either widen the sandbox `denyRead` before the first Bash class is promoted, or say this on the promotion card.

N8. **Say what the class hash in the start target means at call time** (line 308). The hook decides by the state "at that moment", so a class promoted after the start would apply to a job whose start card never showed it. Rule to write: the hook allows only a class that is both in the job's signed start set and on now.

N9. **"Stricter than the signed tier" names a thing that does not exist** (section 10.5, line 278). No verb signs a tier. The tier still comes from a library file a job can write, and a change from `team` to `own` before any promotion widens what can be proposed (line 269). The promotion signature binds the tier, which is enough only if the card shows it. Either put the tier in the signed verb of K-F next to the stakes, with absent meaning `team`, or require the promotion card (K-D) to show the tier and stakes and to flag a tier that changed since the first counted case.

## The rows

The row changes of fix round 1 are right. Changes from this review: HS-D gains proof P14 as a gate and loses `edit-worktree` until it passes (C1); HS-C gains the root-commit match, the fail-closed rule and the two self-test cases, and K-F or HS-C gains the remote mark if `push` stays (C2); K-H and HS-G gain the receipt key and the foreground rule, and the key pin script gains a `use` word (C3); HS-A and HS-B gain the epoch, or HS-D gains a wait on K 12 (C4). K-0, K-0b and K-A are not touched by any blocking finding, so the first rows can go to the board once N1 to N4 are written into K-A.

## What the owner should hear from this review

The design holds. Three things to know. First, "jobs may edit files with no question" is not safe yet, because the sandbox does not cover the edit tool; it waits for one proof. Second, an autonomous store submission needs a receipt the phone signs, which means one more key on the phone; until then the answer to Q-E stays "none". Third, Kessik and home-server stay outside every autonomous class only if the bridge recognizes them by their history and not by their folder, which is a small change.
