# Overnight report, 2026-12-10

Draft written at 05:10 EST from the run record, `docs/incomplete/autopilot-2026-12-10/STATE.md`, while the run was still going. Rows that land after this time are not in it. Nothing was submitted to Apple, and nothing was uploaded to App Store Connect or TestFlight.

## 1. What happened

The run started at 00:25 EST. Phase 1 landed the design on Kessik main at 9af5aad (`docs/design/calm-workflow-2026-12-10.md`). Phase 2 wrote two boards: Kessik `PASSOFF.md` (31 rows, 48dc803) and home-server `passoff/README.md` (rows 101 to 157, e227ae1, pushed to `deploy`). Home-server item numbers are the design row plus 100. At the 05:10 reading the weekly window stood at 19 percent (Fable 13 percent), against a stop at 58 percent.

Eighteen rows landed. Each one was merged with `git merge --no-ff`, gated again on main and pushed, except row 4, which went in by fast-forward before that rule was set.

| Repository | Row | What it does | Merge commit |
|---|---|---|---|
| kessik | 11 | Bridge client, signed approvals, Share with Claude in About me | 1da1608 |
| kessik | 14 | Calm components | f3e2ce4 |
| kessik | 15 | One shared connection status | 9463208 |
| kessik | 16 | Calm pass on Sessions and the terminal | 68bcdb3 |
| kessik | 17 | Calm pass on Remote | 22459d8 |
| kessik | 20 | Calm pass on Settings | 478a8a2 |
| kessik | 22 | Kessik and Kessik Home editions, public build check | 149165b |
| kessik | 24 | First-run onboarding and the connect step flow | e8751df |
| kessik | 25 | Setup flows for Remote, Assistant and Tailscale | 73a3586 |
| kessik | 27 | Privacy policy page and store text drafts (not deployed) | 057022c |
| claude-home | 3 | Job settings template and job preamble | e9bc3c7 |
| library | 4 | Policy, shareable preferences, recipes, approval key file | b06eb65 (fast-forward) |
| home-server | 101 | Topics, per-topic taint, clean-room writer | 67f83ae |
| home-server | 102 | Bridge core, spool rules, breaker | 02ba945 |
| home-server | 105 | Action kinds, levels, floors, signature check | 9b4b2ad |
| home-server | 131 | Second auditor on the router model (inert: authorizes nothing) | a8dc005 |
| home-server | 156 | Count of other waiting sessions | 1ed9866 |
| home-server | 157 | Agent-side preference rule and the auditor call site | faf991c |

The last Kessik main gate (at the row 11 land) was 277 tests with 1 failure in KessikTests and 98 tests with 0 failures in KessikHomeTests. The one failure is the known HEIC test, `ImageUploadTests.testOtherImagesBecomeJPEG`. The home-server gates (`make assistant-test`, `loop-test`, `boundary-test`, `bridge-test`) passed on main at each land.

Rows held, and why:

| Row | Why it is held |
|---|---|
| home-106 (bridge start verb) | A third Deep review found a third blocking finding (B3: `.git/commondir` is checked once and then trusted) after the two allowed fix rounds. Branch `row-106-build` at 51954ae and its two worktrees are kept. It blocks home 107 to 110, 121, 130, 132, 133, 135, 137 to 154, and Kessik 12 (and through 12, rows 23 and 40). |
| home-130 (canary) | Deep tier. It waits for Zach to name it for a Deep build. |
| kessik-26 (demo mode) | Waits on Apple's answer about demo mode. |
| kessik-28, home-128 (TestFlight upload) | Wait on the App Store Connect API key (design 8.7 step 4). |
| kessik-29 (Kessik Remote download) | Waits on the Developer ID step (design 8.7 step 3). |

Held: kessik-36, the sudo broker (branch `row-36-build` at e899a00, not merged). It is built behind a switch that defaults off, and fix round 1 closed the bare-name PATH finding (every tool now runs by full path in a clean root environment). The second Deep review then found a blocking finding the phone cannot close: `git update-index --skip-worktree` hides an edited Makefile from the clean-tree check, so root could run content other than the commit on the card. Only a root-owned export of the commit on the Mac closes it. See the note "Held, 2026-12-10" in `passoff/36-make-kessik-the-sudo-broker.md`.

## 2. What to try first

1. On the MacBook, if the run's last step has not done it: `cd ~/Developer/zach-short/kessik && ./scripts/kessik phone`. This installs Kessik Home as a new app next to the old one, so its saved Macs and keys start empty and the first-run onboarding shows.
2. On the phone, walk the four onboarding steps (add the Mac, make the key, done), then look at Sessions, Remote and Settings, and open Settings for the Remote, Assistant and Tailscale setup flows.
3. On the mini: `cd ~/Developer/home-server && make deploy`, then `make assistant-install` (it asks for your password). The Assistant tab then runs tonight's topic and taint code.

Do not run `make bridge-install` yet. Section 3 says why.

The phone install was tried once at the end of the run, as ordered, and it failed before the build: Xcode had no account signed in. After Zach signed in, `./scripts/kessik phone` built, signed, installed and launched Kessik Home (build 202612101435) at 2026-12-10 09:36 EST.

## 3. What Zach must run or review

### Home-server (on the mini)

1. `cd ~/Developer/home-server && make deploy`. Before every deploy, read `git log -p <deployed>..main -- agent/config.json eval/auditor_set agent/assistant`. A non-null `auditor_sealed_sha256` that you did not type is an attack: `scripts/11-agent-clone.sh` pushes local main with no review step.
2. `make assistant-install` (your password). Rows 101, 102, 131 and 157 each need it. `make deploy` must come first, because it copies `auditor.md`.
3. `make bridge-install`: wait. The run's record says: do not run it before item 106 lands with B1r and B2 fixed and reviewed. The close-outs of 102 and 156 list it as a step; the later order in STATE.md wins.
4. When the bridge is installed: `~/Services/home-bridge/bin/bridge status`. Expect `"bridge": "up"` and `"spool_problems": []`.
5. Nonce store: if the bridge state folder from item 102 exists, run this once, or every signature is refused:
   `/usr/bin/python3 -I -c 'import sys,os; sys.path.insert(0, os.path.expanduser("~/Services/home-bridge")); from bridge import owned, paths; owned.init_nonce_store(paths().state)'`
   If the clock mark is ahead later, delete `run/nonces.json` in the state folder first; the one-liner alone fails with FileExistsError.
6. Item 156: set `HOME_BRIDGE_AGENT_STATUS` to the agent-status folder in the bridge LaunchAgent, then `make bridge-install` (under the wait in step 3). Stale waiting files from dead sessions are counted; the design has no age rule.
7. Item 106, when it lands: every start in kessik-test is refused until you record a base, because kessik-test has no origin. Check main with `git -C ~/Developer/sandbox/kessik-test log --stat -3 main`, then run the `start.record_base` one-liner in the close-out on branch `row-106-build`. Kessik item 12 must read the base and claude-home SHAs before it signs; no bridge verb shows them yet.
8. Item 106: ezhomesteading has `extensions.worktreeConfig=true`, so the bridge refuses it as a job repository until you turn that off. Run the P5 live probe (writes to `config` and `config.worktree`) with you present.
9. Item 106 live test left a worktree `.claude/worktrees/job-910601` and a branch `job/910601` in `~/Developer/sandbox/kessik-test`. Sessions job-2 to job-5 are still running and block admission.

### The library

1. Read `agent-policy.json` before any switch turns on (row 4).
2. Approval keys: do not pin any key in `approval-keys.txt` until you decide on a root-owned key pin (sudo, once). A process that can write `library/.git` can still move `refs/remotes/origin/main`. Item 106 must refuse library and claude-home as job repositories.
3. After that decision: in Kessik Home, About me > Approval key > Make keys, add the two lines to `approval-keys.txt`, and push. Until then the bridge refuses every signed action, which is the safe state.
4. Never set `auditor_sealed_sha256` until the pin moves to a root- or agent-owned file outside the repository, installed by `make assistant-install`. It now lives in `agent/config.json` in home-server, not in the library.

### Kessik

1. Create the App IDs `com.zachshort.kessik` (with an App Store Connect record) and `com.zachshort.kessik.home` (development signing only, no record).
2. Create `Config/personal-words.txt` (git-ignored; it does not exist yet). A Release build fails without it, by design.
3. Make store builds only through `scripts/archive.sh`. A Release build outside it fails when DerivedData is under your home folder.
4. `gateCommand`: the run did not set it for Kessik, because the completion-gate Stop hook would run a 68 s xcodebuild with the known HEIC failure at every session stop. No `.personal-config.json` exists in kessik, home-server or kessik-test. Item 107 needs a gateCommand for home-server and kessik-test before it starts.
5. Item 36 (sudo broker): it is built but hidden behind a setting that defaults off. Do not run it live until home-server decides how `make assistant-install` runs under sudo: as root it fails at `16-assistant.sh:25` and runs `11-agent-clone.sh` as root. Residual limit: anything that can write `~/.zshenv` or its dotfiles target runs before sudo. The signature is not verified on the Mac. The broker reaches a private Citadel 0.12 API by reflection, so a Citadel upgrade can break it (it fails closed). The live steps are in the close-out of item 36 on branch `row-36-build`.
6. Kept worktrees to clean up after the run: `row-11-audit`, `row-16-audit` (and -2, -3), `row-24-audit` (and -2), `row-25-audit`, and some builder worktrees. Their branches hold auditor merge commits, so the no-force rule kept them.

### Security findings

1. The agent user can read your home folder today. Confirmed at 02:23 EST: the home folder is `drwxr-x---` with group staff, and the agent user is in group staff (gid 20). This breaks the standing rule. The run did not change it, because it is outside the repositories.
   - Check first that nothing the agent runs reads from your home folder.
   - Then run `chmod 700 ~`, or remove the agent user from group staff.
   - Check with `ls -ld ~` afterwards.
2. A home-106 reviewer touched and removed an empty file `~/Developer/zz-probe-r106` as a sandbox test. It is logged, and nothing is left.

## 4. App Store checklist

Nothing was submitted to Apple. `scripts/archive.sh --upload` exits 2 by design.

Kessik (the public edition):

| Step | Status |
|---|---|
| Two editions, `KESSIK_HOME` flag, public build check (`scripts/check-public.sh`) | Done tonight (row 22) |
| Assistant hidden in the public edition | Done tonight (row 22) |
| First-run onboarding, tab setup flows, Guides | Done tonight (rows 24, 25) |
| Calm pages for Sessions, terminal, Remote, Settings | Done tonight (rows 14 to 17, 20) |
| Privacy policy page and store text drafts | Written tonight (row 27); deploy with `./scripts/kessik deploy` and enter the URL: Zach |
| Personal data out of shared code, comments and tests | Partly done in row 22; row 23 is open and waits on row 12 |
| App ID `com.zachshort.kessik` and App Store Connect record | Zach |
| `Config/personal-words.txt` | Zach |
| App Store Connect API key: team key, App Manager role, `.p8` in the login Keychain of the Mac that uploads, note Key ID and Issuer ID | Zach; it unblocks rows 28 and home-128 |
| Demo mode | Zach asks App Review first (guideline 2.1(a)); row 26 waits on the answer |
| Encryption: remove France for version 1, answer the export questions, file the BIS self-classification report | Zach (design 8.3) |
| App Privacy answer ("No data collected", if still true) | Zach |
| Privacy page effective date, host removal claim, crash reporting | Zach (row 27 questions) |
| App Store screenshots and text (`scripts/store-shots.sh` exists) | Zach |
| First TestFlight upload, then submit for review | Zach |

Kessik Home (Zach's edition):

| Step | Status |
|---|---|
| Built by `./scripts/kessik phone` | Done tonight (row 22) |
| App ID `com.zachshort.kessik.home`, development signing only, no App Store Connect record | Zach |
| Never put it on TestFlight or the store (guideline 4.3(a)) | Standing rule |

Kessik Remote (Mac): it must be a Developer ID download, signed and notarized, because a sandboxed app cannot use Accessibility. Zach creates its App ID (design 8.7 names `<prefix>.kessik.remote`) and a Developer ID Application certificate on the MacBook. Row 29 waits on that.

## 5. Decisions that wait for Zach

Decisions the run made for the night are marked "decided"; each one can be reversed.

1. Job sandbox model (106): keep jobs writing the shared `.git`, or give each job a separate clone. Every finding in three reviews came from the shared `.git`.
2. Root-owned key pin (105): pin the approval keys in a root-owned file (sudo, once), or keep the library as the trust root with its known limit.
3. Home folder access: `chmod 700 ~`, or remove the agent user from group staff.
4. CLI starts (106): sign every CLI start, also at levels 1 and 2, or only at level 3 and above.
5. kessik-test tier (106): add it to `projects.md` as own, or leave it untiered.
6. Running jobs (106): close job-2 to job-5, or keep them (they block admission).
7. ezhomesteading (106): turn off `extensions.worktreeConfig`, or keep it off the job repositories.
8. Shared list source (11): read it from library origin/main with a new `prefs-list` verb, or keep the job-writable export.
9. `prefs-del` id (11): add a bridge check of id and text, or a verb that reads origin/main; a home-server row either way.
10. Tap key (11): sign level 3 with no prompt while the phone is unlocked (now), or add a prompt.
11. MacLink timeout (11): keep 20 s on a slow push, or raise it.
12. Sudo broker install (36): run `make assistant-install` as root (`whoami` says root), or change `16-assistant.sh`.
13. Sudo password (36): type it each run (decided for the night), or store it in the Keychain as the design said.
14. Sudo broker trust (36): build a root-owned export of the commit in home-server so root runs exactly the approved commit, or accept the same-user residual in writing. The row stays held until you choose.
14. `autoAllowBashIfSandboxed` (3): false now (each Bash command asks), or true.
15. `mcp__*` deny (3): jobs get no MCP tools, Supabase read tools and Context7 included; confirm, or allow named ones.
16. Auditor (131): commission an independent sealed measurement before it is wired on, or leave it inert. The 64-case question was replaced by a 95 percent upper bound of 2 percent on a sealed set.
17. Tainted topic (101): drop message-id hand-offs in a tainted topic too (decided, stricter), or allow them.
18. Tier on `repos-set` (101): optional, `auto_ok` false until Kessik sends it (decided), or drop the field.
19. Selected ChoiceCard (14): a ring and a lighter fill (decided), or the accent.
20. Remember switch (16): no accent (decided), or the accent.
21. iOS 17 path (14): test once on an iOS 17 simulator, or raise the target to 18.0.
22. Store keywords (27): "claude" and "tailscale" removed (decided, guideline 2.3.7), or restore them.
23. Privacy page (27): effective date, host removal claim, crash reporting before submission, demo note.
24. Encryption (27, design 8.3): keep `ITSAppUsesNonExemptEncryption: NO` and drop France, or set YES and upload the French declaration.
25. Row 130 (canary): name it for a Deep build, or leave it held.
26. Kessik `gateCommand`: set it now, or wait until the HEIC failure is fixed.

### Answers, 2026-12-10 12:00 EST

Zach answered these in chat. Each answer took the recommendation unless the line says otherwise.

- 1. Job sandbox (106): each job gets its own clone. Shared `.git` worktrees go. The B3 fix (pin `GIT_DIR`) is no longer needed in that form.
- 14. Sudo broker trust (36): build a root-owned export of the approved commit. A new home-server row does it; row 36 waits on it.
- 2. Key pin (105): pin the approval keys in a root-owned file, set up once with sudo. A new home-server row.
- 4. CLI starts (106): sign every CLI start, at every level.
- 6. Running jobs (106): close job-2 to job-5 after their state is read.
- 5. kessik-test tier: add it to `projects.md` as own.
- 8 and 9. Shared list (11): a `prefs-list` verb reads the library origin/main, and `prefs-del` checks the id and the text there. A new home-server row.
- 7. ezhomesteading: keep it off the job repositories; no change to that repo.
- 10. Tap key (11): level 3 signs only after Face ID. A new Kessik row.
- 13. Sudo password (36): store it in the Keychain behind Face ID (Zach chose this over the recommendation to type it each time).
- 15. MCP in jobs (3): allow Context7 only; every other MCP tool stays denied (Zach chose this over the recommendation of no MCP).
- 16. Auditor (131): stays off until a sealed measurement is done.
- Deep rows: Zach approved every Deep row. The one Deep-tier row is home-130 (canary). The rows with a Deep review keep it.

Not asked yet, and kept as decided for the night: 3 (home folder, done with `chmod 700 ~`), 11, 12, 17 to 23, 24 to 26. The store items (22 to 24) wait for the submission.

## 6. What was not verified

- Row 4: design sections 2.5 and 1 were read only by reference.
- Row 3: `sandbox.filesystem.denyRead`, the `Edit(//)` deny and SessionEnd were not checked against the docs; proof P5 is owed until 106. The inherited PermissionRequest hook never returns a decision; the settings reference page was not read.
- Row 27: the page was not opened in a browser; Apple text limits came from memory.
- Row 101: no run against the live local model.
- Row 14: the iOS 17 `_VariadicView` path is untested.
- Row 15: no screenshots (nothing on screen changes yet).
- Row 20: Check connection was not run against a real Mac.
- Row 17: the connected state was not shot; no new unit test.
- Row 16: the connected Sessions view was not shot.
- Row 131: no real clean-room output; the real false-pass rate on fresh text is far above 2 percent, which is why it ships inert.
- Row 102: no live install; the GitHub push in `prefs-add` was not tested; the device-number change after a restart is not proven live.
- Row 22: no signed archive.
- Row 24: the key-works and key-missing states (no reachable Mac); the Bonjour list was not saved because it showed real Mac names.
- Row 25: check results with a reachable Mac; the Remote tab Set up states were not shot.
- Row 11: no real Secure Enclave signature or Face ID; no live `prefs-add`, `prefs-del` or `breaker off`.
- Row 106: the push deny was not proven live (the model refused to try); ssh-remote fetch without `SSH_AUTH_SOCK`; the CLI path.
- Row 36: reflection and stdin on a real Mac, Face ID and a real sudo; the signature is not verified on the Mac.

Screenshots are in the session scratch folder, `/private/tmp/claude-503/s/573776725330/scratchpad/shots/row-<n>/`. A reboot can clear it.

## 7. Study data

The run was also a study of wk and /autopilot. The data is in `docs/incomplete/autopilot-2026-12-10/`:

- `timeline.csv`: 216 events with times (launch, return, audit, fix round, land, push, hold, wake).
- `agents.csv`: 57 finished agents with model, wall minutes and tokens (28 Opus, 17 Fable, 11 Sonnet, 1 Haiku).
- `gates.csv`: 200 gate runs with results and durations.
- `STATE.md`: the run record, with usage readings and every owner message.
- `STUDY.md`: what each file holds, the questions it can answer, and a note on times typed between 01:15 and 01:21 EST.

wk was off for Kessik and home-server tonight. To compare a later run with wk on, run `wk init` in kessik and home-server on the mini (design 8.7 step 12).

## 8. Found after the run

- 2026-12-10 09:49 EST: the first-run login failed on the real Mac mini. Its sshd has `PasswordAuthentication no` (`/etc/ssh/sshd_config.d/hardening.conf`), so the password login that adds the key can never work there, and the app said the name or password was wrong. The run tested onboarding only in the simulator with no reachable Mac (section 6, row 24), and the design assumed every Mac takes a password. Fixed on main at 5c43691: the login now reports "passwords off", and onboarding offers by-hand steps (copy one command, run it in Terminal on the Mac, Check key).
- Lesson for the study: the run ended near 06:00 EST with 19 of 58 percent used, because most open rows waited on home row 106. When 106 held, the board had almost nothing runnable. A board with one gating row wastes the run's budget when that row holds.
