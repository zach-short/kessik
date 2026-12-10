# Autopilot run 2026-12-10 (Kessik and home-server)

## Run

- Start: 2026-12-10 00:25 EST
- Folder: /Users/zachshort/Developer/zach-short/kessik/docs/incomplete/autopilot-2026-12-10
- Sentinel: "kessik calm overnight autopilot sentinel 7Q"
- Timer: ScheduleWakeup present. Usage tool: get_usage present (plan Ultra).
- Inputs: docs/design/overnight-brief-2026-12-10.md and docs/design/fable-review-2026-12-10.md. The review wins where they differ.
- No board at the start: Phases 1 (design) and 2 (boards) run first, then the board they create.
- Scratch: /private/tmp/claude-503/s/573776725330/scratchpad

## Caps

- Weekly usage: at most 50 points of the weekly window (start reading 8 percent, so stop launches at 58 percent).
- Five-hour window: freeze launches at 75 percent, resume after its reset.
- End time: 2026-12-10 10:25 EST (judgment call, see below).
- Agents in flight: 10, of which at most 7 builders ("more").
- Heavy-build cap: 2 at once, patterns '[x]codebuild' and '[m]ake (assistant|loop)-test'. Judgment: only 1 xcodebuild test run at a time on one simulator (see Judgment calls).
- Rows: no cap. Fix rounds per row: 2. Decider questions per row: 3.
- Audit trigger: more than 300 lines changed, or more than 8 files.

## Audit

not run (no docs/audit-lanes.md)

## Standing orders

- Lifted Deep rows: none. Deep rows are held for Zach.
- Load-bearing rows: only the brief's rule: each row that changes the privacy boundary or the bridge gets one Fable 5.2 review, findings fixed before merge.
- Rows left out: none.
- Q8 questions during the run: decide by risk (default).
- Q9 scope-first rows: scope in the run (default).
- Q10 audits: by tier (default).
- Q11 other boards: read and wait (default).
- Row questions: none (no board at the opening round).
- Run rules from the /autopilot message: no sudo; home-server pushes to `deploy`; auto-answers, auto-starts, credential paths and App Store uploads stay OFF; submit nothing to Apple; App Store Connect API key only; real job tests only in ~/Developer/sandbox/kessik-test with haiku; UI rows get simulator screenshots at default and largest text size; public edition has no personal data, enforced by a build check; gates green before merge (Kessik tests except the HEIC test, make assistant-test, make loop-test), merge --no-ff, gates again, push; build on wk, personal-config, agent-status.nvim, claude-home, library, skills in their own repos; at the end ./scripts/kessik phone once.

## Rows

Boards: Kessik /Users/zachshort/Developer/zach-short/kessik/PASSOFF.md (31 rows, landed 48dc803); home-server /Users/zachshort/Developer/home-server/passoff/README.md (28 new rows 101 to 156, landed e227ae1, pushed to deploy). Item numbers: Kessik board keeps the design number; home-server = design number + 100.
Shared Kessik builder brief: /private/tmp/claude-503/s/573776725330/scratchpad/kessik-brief.md. Builder rules file: /private/tmp/claude-503/s/573776725330/scratchpad/builder-rules.md. Non-Kessik worktrees live in /Users/zachshort/Developer/sandbox/worktrees/<repo>-row-<n> on branch row-<n>-build.

- home-101 | Default + Deep review | COMMITTED 2026-12-10, merge --no-ff 67f83ae, close 32810e5, pushed deploy; worktrees removed | builder a69016f288546310c (opus); Deep reviews a8772ed96ae541ffe, a3828a1a27a0bb4f4, afe0e592694f52d55 (fable) | relays 0 | rounds 2 | verdict non-blocking (review 3), N5-N7 fixed at land, N8 open
- home-102 | Default + Deep review | COMMITTED 2026-12-10, merge --no-ff 02ba945, pushed deploy; worktrees removed | builder a4d42cb82c9b93f34 (opus) | wt /Users/zachshort/Developer/sandbox/worktrees/home-server-row-102 | row-102-build; audit wt home-server-row-102-audit | relays 0 | rounds 1 | verdict non-blocking
- home-105 | Default + Deep review | COMMITTED 2026-12-10, merge --no-ff 9b4b2ad, pushed deploy, close b7aaba5; worktrees removed | builder acdadd2aef55cfb69 (opus) | wt /Users/zachshort/Developer/sandbox/worktrees/home-server-row-105 | row-105-build | relays 0 | rounds 0 | verdict pending
- home-106 | Default + Deep review | HELD 2026-12-10 04:54 EST: third blocking finding (B3 commondir) after 2 fix rounds; branch row-106-build 51954ae kept, worktrees home-server-row-106 and -audit kept | builder a62cb013c9dba4f5f | reviews ad12dd8247fe77dc5, a5da859fef5332739, aae94b76f379ed30e | rounds 2
- home-156 | Mechanical | COMMITTED 2026-12-10, merge --no-ff 1ed9866, pushed deploy, close f1b7e34; worktrees removed | builder adfd3719943e75c21 (sonnet) | wt /Users/zachshort/Developer/sandbox/worktrees/home-server-row-156 | row-156-build | rounds 0 | audit by trigger (extra files)
- kessik-11 | Default + Deep review | COMMITTED, 2026-12-10, 1da1608 (merge --no-ff; main gate 277/1 + 98/0; pushed; close 0bdb286) | builder ad71ab79015df678e (opus) | Deep review aa2e147f9b8ad13bb | rounds 0 | kept: row-11-audit, builder wt
- kessik-36 | Default + Deep review | HELD 2026-12-10 05:18 EST: Deep review 2 a5f73c56bd82f8198 BLOCKING B2 (skip-worktree hides an edited Makefile from the clean check); needs a home-server root-owned export or Zach accepting the residual; branch row-36-build e899a00 kept | builder a50943864602c0d22 | reviews a1aec486d9be55fcc, a5f73c56bd82f8198 | rounds 1
- home-157 | Default + Deep review | COMMITTED 2026-12-10, merge --no-ff faf991c, pushed deploy; worktrees removed | builder ad90a1351b752a728 (opus) | wt /Users/zachshort/Developer/sandbox/worktrees/home-server-row-157 | row-157-build | relays 0 | rounds 0 | verdict non-blocking
- home-131 | Default + Deep review | COMMITTED 2026-12-10, merge --no-ff a8dc005, pushed deploy; inert (authorizes nothing) | builder ab1d725901ce0d49a (opus) | wt /Users/zachshort/Developer/sandbox/worktrees/home-server-row-131 | row-131-build | relays 0 | rounds 2 | verdict clean (review 3), inert module
- kessik-14 | Default | COMMITTED, 2026-12-10, f3e2ce4 (merge --no-ff; main gate green 242/1 HEIC; pushed 8686371) | builder a15aa3edcc2940af9 (opus) | audit a30c17c6565b98ddd non-blocking | worktrees removed
- kessik-3 | Mechanical + Deep review | COMMITTED, 2026-12-10, e9bc3c7 (claude-home main, merge --no-ff, pushed) | builder afd03af7a999b1c46 (sonnet) | Deep review abdceb6468a9ba031 blocking 3, fix round 1, re-audit ab88989f593f46c7a clean with 4 non-blocking | worktrees removed | owed: P5 after home-106
- kessik-4 | Light | COMMITTED, 2026-12-10, b06eb65 (library main, pushed) | builder a9b398138b48cd451 (haiku) | worktree removed | verdict not audited: Light, no trigger
- kessik-15 | Mechanical | COMMITTED, 2026-12-10, 9463208 (merge --no-ff; main gate green 247/1; pushed 39fe122) | builder a0c06305fab597021 (sonnet) | not audited (trigger resolved) | worktree removed
- kessik-16 | Mechanical | COMMITTED, 2026-12-10, 68bcdb3 (merge --no-ff; main gate 260/1 pushed; worktrees removed) | builder ad2d588a03c5961f4 (sonnet) | wt /Users/zachshort/Developer/zach-short/kessik/.claude/worktrees/agent-ad2d588a03c5961f4 | row-16-build | relays 0 | rounds 2 | verdict clean (audit 3)
- kessik-17 | Mechanical | COMMITTED, 2026-12-10, 22459d8 (merge --no-ff; main gate 247/1 pushed; worktree removed) | builder a2b436dc1c27e2c92 (sonnet) | wt /Users/zachshort/Developer/zach-short/kessik/.claude/worktrees/agent-a2b436dc1c27e2c92 | row-17-build at 1500295 | relays 0 | rounds 0 | verdict not audited: Mechanical, no trigger
- kessik-22 | Default | COMMITTED, 2026-12-10, 149165b (merge --no-ff; main gate green; pushed) | builder a7616c7bbc01f2cea (opus) | wt /Users/zachshort/Developer/zach-short/kessik/.claude/worktrees/agent-a7616c7bbc01f2cea | row-22-build | relays 0 | rounds 1 | verdict non-blocking (audit 2)
- kessik-24 | Default | COMMITTED, 2026-12-10, e8751df (merge --no-ff; main gate 266/1 + 58/0; pushed; close 37c3f93) | builder a5f5f30a00c370ac4 (opus) | audits af3c37426065e7715, aa8af8d3be90e04d6 | rounds 1 | kept: row-24-audit, row-24-audit-2, builder wt
- kessik-25 | Default | COMMITTED, 2026-12-10, 73a3586 (merge --no-ff; main gate 277/1 + 74/0; pushed; close f252600) | builder ab51192dfb6faf47b (opus) | audit afba8419ff8145989 | rounds 0 | kept: row-25-audit, builder wt
- kessik-20 | Mechanical | COMMITTED, 2026-12-10, 478a8a2 (merge --no-ff; main gate running) | builder a48fff40a7d2141b7 (sonnet) | not audited: Mechanical, no trigger | worktree removed; main gate bc4d754 247/1 pushed
- kessik-27 | Mechanical | COMMITTED, 2026-12-10, 057022c (merge --no-ff; main gate green 233/1 HEIC; pushed cf29415) | was: land step sent 2026-12-10 01:10 EST | builder ab87b9242f5b28779 (sonnet) | wt /Users/zachshort/Developer/zach-short/kessik/.claude/worktrees/agent-ab87b9242f5b28779 | row-27-build | relays 0 | rounds 0 | verdict not audited: Mechanical, no trigger

## Waits elsewhere

none

## Queue

Phase 2 done 2026-12-10 01:08 EST. Next runnable after these land: 15, 17, 20 (after 14); 102 (after 101); 105 needs 102 and 4; 106 needs 105 and 3. 107 also needs a gateCommand for home-server and kessik-test (set it before 107 launches; never for kessik while the run goes, see Judgment calls). Row 130 is Deep and held.

(old) 
Phase 1 done: design landed on main at 9af5aad (2026-12-10 00:58 EST). Phase 2 board writer in flight (af7c241e9e1c6126e). Then: row 0 (gate commands in .personal-config.json for both repos), home-server board copy and commit, then Phase 3.

## Readings

- 2026-12-10 00:25 EST: weekly all models 8 percent, Fable 5 percent; context 138,946 of 400,000 (35 percent).

- 2026-12-10 00:59 EST: weekly all models 10 percent, Fable 6 percent; no five-hour window reported; context 215,838 of 400,000 (54 percent).

- 2026-12-10 01:33 EST: weekly 12 percent (Fable 8), context 35 percent (140k of 400k, after one compaction). In flight: kessik-16, 17, 22, home-102, 131; Kessik main gate b739xd7rc.

- 2026-12-10 02:04 EST: weekly 14 percent (Fable 9), context 70 percent (281k of 400k). In flight: kessik-22 re-audit a62686dd20da7fc89; home-102 Deep re-review a1d87ae5f0a2291ce; home-131 land a ab1d725901ce0d49a. Queue empty until 22, 102 land.
- 2026-12-10 02:35 EST: weekly 15% (Fable 10%), context 41% (163k/400k). In flight: kessik-24 land (builder), home-105 Deep review. Blocked on 105: kessik-11, home-106, home-156; on 24: kessik-25.
- 2026-12-10 03:06 EST: weekly 16% (Fable 11%), context 55% (219k/400k). In flight: home-106, kessik-11 builders. Every other open row waits on 106, 12, 107, Apple or Zach.
- 2026-12-10 03:37 EST: weekly 17% (Fable 11%), context 60% (240k/400k). In flight: home-106 builder (no commit yet). Nothing else runnable.
- 2026-12-10 04:08 EST: weekly 17% (Fable 12%), context 65% (259k/400k). In flight: home-106 fix round 1, home-156 builder.
- 2026-12-10 04:39 EST: weekly 18% (Fable 12%), context 74% (295k/400k). In flight: home-106 fix round 2 (uncommitted edits in 5 files). Nothing else runnable.
- 2026-12-10 05:10 EST: weekly 19% (Fable 13%), context 83% (331k/400k). In flight: kessik-36 fix round 1; report draft writer launched (context near compaction).

## Owner

- 2026-12-10 00:25 EST: typed /autopilot with the overnight orders.
- 2026-12-10 00:25 EST: first call answered (posted 00:25, 0 min): budget "50 pts of usage"; agents "More: 10, 7 build"; unattended "Ready"; models "Correct".
- 2026-12-10 00:26 EST: second call answered (posted 00:25, 1 min): Deep rows none; load-bearing only the brief's rule; leave out none.
- 2026-12-10 00:26 EST: autonomy call answered (posted 00:26, 0 min): all four defaults.
- 2026-12-10 00:28 EST: ordered that the run also be a study of wk and /autopilot, with timing data for later. Answer: STUDY.md, timeline.csv, agents.csv, gates.csv in the run folder.

## Reports

- kessik-4, builder a9b398138b48cd451, 2026-12-10 01:08 EST: gates json.tool x2 pass, README names 4 files. Files: README.md, projects.md; added agent-policy.json, preferences-shareable.md, job-recipes.json, approval-keys.txt. Commit b06eb65. Not verified: design 2.5 and 1 read only by reference. Questions: none.
- kessik-3, builder afd03af7a999b1c46, 2026-12-10 01:08 EST: json.tool pass; install.sh --check exit 1 in the worktree (links point at main checkout; re-run on main after land). Diff 3 files +64: jobs/settings.job.json (new), reference/job-preamble.md (new), README.md. Commit 5de1f40. No allow rule. Not verified: sandbox.filesystem.denyRead, Edit(//) deny, SessionEnd against docs; P5 owed until home-106. Questions: none.

- kessik-27, builder ab87b9242f5b28779, 2026-12-10 01:10 EST: gate site npm ci + npm run build green (6 pages). Diff: site/src/pages/privacy.astro (52), design/store/text.md (new, 79), item file close-out (12). Commit 030c7bd. Not verified: page in a browser; Apple text limits from memory. Questions for Zach: effective date; host removal claim; trademark keywords (decided: drop); crash reporting before submission; demo note; encryption answer stays NO pending Zach. terms.astro still names the developer (outside the row).

- kessik-3, Deep review abdceb6468a9ba031 (fable), 2026-12-10 01:15 EST: BLOCKING 3: B1 jobs start in auto mode (no defaultMode; add defaultMode default + disableAutoMode disable, and --permission-mode default in 106); B2 allowedDomains [] prompts, add strictAllowlist true; B3 add failIfUnavailable true. Non-blocking N1 to N9 (autoAllowBashIfSandboxed pin is Zach's choice; disableAllHooks false; deny Edit of .claude settings and .mcp.json; read template by SHA; deny mcp__*; SessionEnd timeout 5; Edit denies for ssh, Library, library; preamble branch name). Gates: json.tool pass, diff 3 files +64 matches builder. Not verified: inherited it2 PermissionRequest hook never returns a decision; settings-reference page not read.

- home-101, builder a69016f288546310c, 2026-12-10 01:15 EST: gates assistant-test, loop-test, boundary-test (new) PASS; 7 mutations turn the gate red. Diff 13 files +675/-99 (Makefile, brain.py, cli.py, store.py, prompts/assistant.md, eval/assistant_selftest.py, item file; new cleanroom.py, prompts/cleanroom.md, eval/boundary_selftest.py, eval/fixtures/boundary/{facts,mails,events}.json). Commits e5a4a60, 8c79efe. Live DB migrates on first connect. Questions: (1) tainted topic also drops message-id propose_handoff; (2) repos-set takes optional tier. Owed: Kessik sends tier, New topic chip, dividers; 102 writes export/preferences.json; 109 matcher cases. Zach step: make assistant-install. Not verified: live local model.
- kessik-14, builder a15aa3edcc2940af9, 2026-12-10 01:17 EST: gate 242 tests, 1 failure (HEIC). Diff 13 files +983/-22 (9 new components, CalmComponentTests.swift, Theme.swift, ListRow.swift, item file). Commit b68f66a. Shots: scratchpad/shots/row-14/ (20, harness renders). Not verified: iOS 17 _VariadicView path; StepFlow/StepProgress not in this row. Question: selected ChoiceCard uses a ring, not the accent.

- kessik-3 re-audit ab88989f593f46c7a (fable), 2026-12-10 01:20 EST: no blocking. Non-blocking: relative settings.local.json deny misses main checkout copy (note on 106); mcp__* removes Supabase read tools and Context7 (Zach confirms); Edit(~/Library/**) forces -derivedDataPath in worktree (note on 106); cosmetic line cite. Gates json.tool pass, 3 files +71.
- kessik-14 audit a30c17c6565b98ddd (opus), 2026-12-10 01:24 EST: non-blocking. Gate on merged tree 242/1 HEIC; diff 13 files +983/-22 matches. Findings: iOS 17 _VariadicView path untested (target 17.0); CalmAction memberwise init hidden; ListRow min gap 32 to 12 pt; monoSubtitle stays (row 16); capsule round at AX5; component sheet shot.

- home-101 Deep review a8772ed96ae541ffe (fable), 2026-12-10 01:27 EST: non-blocking; no leak path found. Gates pass, diff 13 files +675/-99. F1 topic_taint fails open on missing topic; F2 personal_warnings misses short facts (door code); F3 auto_ok snapshot; F4 import check only covers READ_TOOLS; F5 cleanroom RecursionError, newline prefs; F6 export/preferences.json writable by jobs (note to 102, 109); F7 worker.py topic_id; F8 ALTER TABLE race. Owner Qs (a) keep stricter, (b) tier safe today.

- kessik-15, builder a0c06305fab597021: gate 247 tests, 1 failure (HEIC). Diff 5 files +178: ConnectionState.swift (new), ConnectionStateTests.swift (new, outside row), RootView.swift, KessikApp.swift, item file. Not verified: no screenshots (nothing on screen changes yet). Questions: none.

- home-101 re-audit a3828a1a27a0bb4f4 (fable): BLOCKING B1: topics.id without AUTOINCREMENT, a deleted chat's topic id is reused, the lock reopens and remember can plant a fact with mail in context. Fix AUTOINCREMENT plus a per-turn seen-taint set. Non-blocking N1 F2 gaps (A7-19, glued tokens, unicode), N2 asserts under -O, N3 warnings/insert race, N4 worker topic fallback. Gates pass (53, 52, 82 ok).

- kessik-20, builder a48fff40a7d2141b7: gate 247/1 HEIC after merging main. Diff 4 files 81 lines (AssistantSection, MacsSection, SettingsView, item file). Shots scratchpad/shots/row-20/ (9). Orchestrator looked at settings-ax5: no clipping. Owed: Settings keeps the system Form, not CalmCard; Check connection not run against a real Mac. Questions: none.

- home-101 review 3 afe0e592694f52d55 (fable): non-blocking, no leak path. N5 old topics schema without AUTOINCREMENT reuses ids (guard in connect); N6 deleted chat's reply stored under reused conv id (display only); N7 two open topics; N8 personal_warnings misses short codes and single distinctive words (condition on the auto-start row). Gates pass, 14 files +938/-103.
- home-101 land, builder a69016f288546310c, 2026-12-10 01:32 EST: N5-N7 fixed (14f5641) with 5 tests in section 11; sign-off 2fbd098; merge main c5c97e0 no conflicts; assistant/loop/boundary PASS; status clean. Main gates PASS at 67f83ae. Owed: make assistant-install (Zach), worker.py not on the board file list, N8 condition on auto-start row.
- kessik-17, builder a2b436dc1c27e2c92, 2026-12-10 01:35 EST: 247/1 (HEIC) before and after merging main; diff RemoteView.swift +36/-50 and item close-out +13; PageHeader with one PageState sentence; pad hidden until connected; power and keyboard in header when connected; no raw error. Shots row-17/remote-default.png and remote-ax5.png checked by this session: no clipping, one accent button. Not verified: connected state (no Mac from the simulator); no new unit test (test file not owned). Simulator app was overwritten by other builds once; builder retook shots.
- home-131, builder ab1d725901ce0d49a, 2026-12-10 01:40 EST: 5d1a8c8, 8 files +411. Gates assistant/loop/boundary PASS; 5 mutations each turn boundary-test red. Measured on live router :8081 (gemma4-e4b): 104 cases (64 must-tap, 40 plain), 0 false passes, 2 false taps, 3 runs same. Owed: brain.py call site (two lines in Turn._propose_handoff; no current row owns brain.py); make auditor-measure target (Makefile is 102's); Deep review; make assistant-install. Owner question: is 64 must-tap cases tight enough for the 2 percent limit. Not verified: real clean-room output.
- kessik-16, builder ad2d588a03c5961f4, 2026-12-10 01:40 EST: 253/1 (HEIC) twice; 8 files +302/-337 (6 owned, new KessikTests/CalmSessionsTests.swift 6 tests, close-out); new SSHSession.calm. Shots row-16/ 8 PNGs, builder checked. Not verified: connected Sessions view. Owed: Tailscale offer to Settings, step flows (other rows); other pages still use SSHSession.message. Builder found the pgrep -f '[x]codebuild' wait matches shell lines (deadlock risk); this session switched rules and scripts to pgrep -x xcodebuild. Question: Remember switch accent.
- kessik-22, builder a7616c7bbc01f2cea, 2026-12-10 01:41 EST: 2acce86+7b47902, 11 files +563/-69, new Config/Home.xcconfig, scripts/check-public.sh, KessikTests/EditionTests.swift. Gate: KessikTests 225/1 (HEIC), KessikHomeTests 30/0. Both editions build (com.example.kessik, com.example.kessik.home). archive.sh --check-only passes; --upload exits 2. Planted hostname caught (1 source + 2 binary hits), self-test passes. Path leak fixed (home path >300 times in binary, now mapped to /kessik). Owed: .gitignore Config/personal-words.txt (unowned); public Settings Assistant row needs #if KESSIK_HOME in SettingsView.swift (row 20 file, row closed) with placeholder AssistantSection in RootView until then; hits SSHLine.swift:3 and MacFinder.swift:13 (row 23); bundle ids com.zachshort.kessik and .home for Zach; next kessik phone installs a new app with empty Macs and keys. Not verified: signed archive.
- kessik-16 audit a054e94161b0fce34 (opus), 2026-12-10 01:42 EST: BLOCKING B1 SSHSession.calm misses jump host hostname (JumpRoute.swift:54,95-102; HostKeyStore.swift:11) shown on terminal error card and Sessions alert. Non-blocking N2 Remember toggle inherits accent (TerminalScreen.swift:451); N3 two filled buttons when the Tailscale offer shows (open until the offer moves to Settings). Gate 253/1. Decision 2 confirmed: page scrolls at AX5 (read from code). Diff 8 files +302/-337 matches builder.
- home-131 Deep review a7b7075f29c9f9f29 (fable), 2026-12-10 01:42 EST: BLOCKING. B1 chat-template tokens in task text steer the verdict to Y (live). B2 reviewer held-out 40 must-tap: 4 passed (10 percent); 0/64 upper bound 4.6 percent; require 95 percent upper bound <= 2 percent (about 150 cases, 0 fails), wider set, different author. B3 measurement keyed to config alias, not server model identity or code hash. N1 errors count as pass-rate 0; N2 result.json not cross-checked; N3 prompt hash read at different times; N4 vacuous test term; N5 follows B3; N6 close-out wording. Gates PASS, rate reproduced. Nothing exposed today (no call site, auto-start off). Held-out cases at scratchpad/held.json.


- kessik-16 fix round 1, builder ad2d588a03c5961f4, 2026-12-10 01:44 EST: 34dc53d, 257/1 (HEIC). calm replaces jump host forms with 'the jump host', longest first; tests testAJumpHostTimeoutNamesNoJumpHostAfterCalm, testAMacHopFailureThroughAJumpHostNamesNeither, testAJumpHostKeyMismatchNamesNoJumpHostAfterCalm, testTheJumpHostRefusedLoginNamesNoJumpHost. Toggle tint textSecondary; shots retaken. 8 files +370/-337. N3 noted in close-out.
- kessik-22 audit a2b41f97296910e1b (opus), 2026-12-10 01:44 EST: BLOCKING B1 check-public exits 0 with no, empty or unreadable words file; archive.sh does not require words; .gitignore lacks the line. N2 unreadable app file passes, no main executable check; N3 whole-word match misses compounds (zachs-mini.local); N4 only archive.sh runs the check and the prefix map (Debug dylib holds the home path 188 times); N5 short strings invisible to strings; N6 public Settings Assistant row opens empty placeholder. Clean: no Assistant code in public build, Info.plist and assets clean, archive refuses .home and com.example ids. Gate 255 (247+8).
- home-131 fix round 1: the auditor rule becomes the one-sided 95 percent upper bound <= 2 percent; the reviewer's 40 held-out cases join the set and the prompt may not be tuned on them; if the auditor cannot reach the bound it authorizes nothing (fail safe), and that is an acceptable outcome. Reversal: point rate rule (weaker; not advised).

- kessik-16 re-audit a4988ea7f98a47348 (opus), 2026-12-10 01:46 EST: BLOCKING B2 calm checks hasPrefix('Connection failed:') but HopFailure prefixes 'Jump host: ', so a raw error tail passes (SSHSession.swift:317, JumpRoute.swift:97,102). B1 closed on all producers. N4 substring replace garbles labels when hostname is a common word; N5 Tools alerts show raw error (older code, owed). Gate 257/1, diff matches.
- home-102, builder a4d42cb82c9b93f34, 2026-12-10 01:48 EST: 53d88b1, 12 files +1536/-5 (new bridge/ __init__, spool, owned, breaker, cli, daemon; launchd plist; scripts/17-bridge.sh; eval/bridge_selftest.py; Makefile bridge-test, bridge-install; 16-assistant.sh). Gates assistant/loop/boundary/bridge PASS (bridge 133 checks, also on /usr/bin/python3 3.9); 2.5 cases plus 20 more; 56 mutations red. F6: option 2 (auto_ok false when shareable prefs exist; jobs run as the bridge user), owned.freetext_auto_ok; agent-side auto_ok (brain.py, store.py) owed by a later item; 106 must call it. Modes: home-agent, bin, events (was 1777), requests, export, results zachshort 0755; answers, starts agent:staff 0755 (sudo); state folder 0700. Breaker on when missing or bad; off needs signature (105). Answers logged, starts dropped. Zach steps: make assistant-install, make bridge-install, bridge status. Not verified: live install, GitHub push in prefs-add.
- home-131 fix round 1, builder ab1d725901ce0d49a, 2026-12-10 01:50 EST: e85aae7, 8 files +750. precheck before model call; Clopper-Pearson 95 percent upper bound <= 2 percent, MIN_TAP 149; server identity and code, prompt, set hashes; errors void the run. Final measurement 230 cases (180 tap, 50 plain), 0 false passes, bound 1.65 percent, 5 false taps, 27 stopped at precheck, AUTHORIZES; reviewer's 40 now 0 passed. 1 prompt change tuned on own cases only. Gates PASS; mutations red except precheck removed from ask() alone (still in classify()). Owed: brain.py call site, make target for measure --write.
- kessik-16 audit 3 a8bdba57338f0c5b4 (opus), 2026-12-10 01:50 EST: CLEAN. 260/1. Prefix test before replacement; no name, address, port or raw text on the named surfaces. Non-blocking: garbled wording with common-word hostnames; N4 test also passes on old code. Outside the row: FolderPicker.swift:112 shows SSHSession.message without calm (New session sheet; breaks 6.1 rule 8); Tools alerts raw error TerminalScreen.swift:241,259,285. Diff 8 files +415/-337.
- home-102 Deep review ab28eaba71331d679 (fable), 2026-12-10 01:53 EST: BLOCKING. B1 F6 guard fails open on unreadable prefs (daemon.py:150-153, owned.py:191); and the agent reads job-writable export/preferences.json, so F6 is load-bearing agent-side (brain.py:174). B2 replay: touch, folder swap prunes seen, oversize seen file returns empty; identity from lstat not fstat. N1 pending_kind order; N2 TypeError tier; N3 env overrides in installed copy; N4 dirty install; N5 sudo chown follows symlink; N6 reset HEAD~1 mixed; N7 git log failure ignored; N8 tests narrow. Sound: forgery, JSON, breaker, daemon defaults, prefs verbs, LaunchAgent, events mode change. Gates PASS.
- kessik-22 fix round 1: substring word matching (fail safe); Release prefix map in xcconfig; Release-only build phase with --require-words; Debug and gate run self-test plus generic source scan; extra files accepted for this round: .gitignore, SettingsView.swift (row 20 closed), SSHLine.swift and MacFinder.swift comment-only (row 23 not in flight). Reversal: revert those hunks.

- home-131 Deep review 2 a0805690dd904a4f3 (fable), 2026-12-10 01:54 EST: BLOCKING. B2' new held-out 56 must-tap: 4 passed (7.1 percent, lower bound 2.48): env exfil header, hostile tests as expected failures, audit() True on slow router, auto.start true. In-sample 0/180 does not count. B3' identity cached per process; chat template, build, llm.py, chat_fn not covered. B1 closed (30 tokens, id scan, 29 live attempts). N7 dead code and tests hitting the line-break rule; N8 no test of real cached_identity; N9 result.json self-attested; N10 auditor word boundary; N11 assistant-install must copy auditor.md; N12 taps on benign text. Exposed today: nothing. Held-out set at scratchpad/r131b/held2.json.
- Agent-side follow-up needs a home-server row that owns agent/assistant/brain.py: (1) F6 auto_ok false when loaded preferences are non-empty, (2) the item 131 auditor call site. No current row owns brain.py; this session will write that row when 102 and 131 land. Reversal: fold into item 106.

- kessik-22 fix round 1, builder a7616c7bbc01f2cea, 2026-12-10 01:56 EST: 77f3e0e, 15 files +727/-73. --require-words exits 2 on missing, empty, unreadable; app scan fails on unreadable file, empty app, missing executable; substring words (found MacFinder.swift:99); Release prefix map in project.yml; post-build phase (Release app scan with words; Debug self-test plus generic scan, 1 s); Settings Assistant row under KESSIK_HOME, placeholder gone; bash 3.2 crash fixed. Limit: Swift packages keep home paths in a Release build outside archive.sh; the build phase fails such a build. Gates 225/1 + 30/0, Home builds, self-test 13/13 (6 fail on old script).
- home-131 fix round 2, builder ab1d725901ce0d49a, 2026-12-10 01:59 EST: 753d7be, 8 files +971. result.json sealed null, authorizes nothing, no model call. Sealed-only authorize (>=149 tap, bound <=2 percent); --sealed refuses repo paths; deny list 5 families (24 cases); identity per ask with build_info and template hash; llm.py hashed; TEST_CHATS seam. Dev 246 cases (192 tap) 0 FP, 7 false taps, 76 precheck. 0 prompt changes this round. N11: assistant-install does not copy auditor.md; make deploy does (Zach steps: make deploy then make assistant-install). Gates PASS; mutations red.
- home-102 fix round 1, builder a4d42cb82c9b93f34, 2026-12-10 02:02 EST: ba8d7c0, 12 files +1787/-5. prefs None on read problems; identity dev+ino+birthtime from fstat; seen keyed on folder dev+ino, never pruned on empty folder; bad or oversize seen, >2000 files, >8 keys trip the breaker; N1-N8 fixed (env -i wrapper, git archive install, chown -h, soft reset undo, git log error). bridge-test 155 checks; 72/73 mutations red. F6 OPEN in close-out until agent side; 106 and 108 dedupe on card id and request id.
- home-131 Deep review 3 ac625cdd740752a53 (fable), 2026-12-10 02:03 EST: CLEAN on blocking test; no path to pass or gate True in shipped state. N1 exceptions escape audit(); N2 result.json self-attested, forged sealed block works on next call; N3 sealed file hash, config.json, sampling not bound; N4 a copy of cases.json accepted as sealed; N5 measure.py prints AUTHORIZES on errored sealed block; N6 sealed ids leak into result.json; N7 deny list misses paraphrases (7 examples), model passed 7/40 fresh must-tap; N8 thin tests, public classify()/ask(). Sealed run on held2 (now in-sample): 0/56, bound 5.21, 14 deny stops. Summary: safe as inert module; real rate far above 2 percent.
- home-131 fix round 2: authorization only from a sealed set outside the repo that the prompt author never reads; the builder may not read the reviewers' sets; the row ships with result.json holding no sealed result, so the auditor authorizes nothing (fail safe, meets A8). A deterministic deny list for policy, auditor, test-weakening and env-exfil terms before the model call. Turning it on later needs an independent sealed measurement. Reversal: none advised.

- kessik-22 re-audit a62686dd20da7fc89 (opus), 2026-12-10 02:05 EST: no blocking; B1, N2, N3, N4, N6 closed (Release build fails without words; a word planted in SwiftTerm source fails Release; clean binary has no /Users/). Public sources clean against library words. N7 BOM and UTF-16 words file fail open; N8 symlinks skipped in app and source scans; N9 strings -n 6 misses 4-5 char words; N10 Frameworks/, png, jpg, grep -I skips; N11 extra files (accepted in round 1). Note: a Release build outside archive.sh fails only when DerivedData is under home. Gate 238/1 + 30/0.
- home-131 land: N1, N4, N5 fixed at land with tests, no further Deep review; N2, N3, N6, N7, N8 become conditions on the row that wires the brain.py call site (Before wiring). Reversal: a fourth Fable review of the land commit.

- home-102 Deep review 2 a1d87ae5f0a2291ce (fable), 2026-12-10 02:09 EST: no blocking; B1, B2 closed. 1 st_dev in keys: device change after restart replays and ninth key trips forever; 2 partial write lost (109 must rename); 3 pending_kind after exact keys; 4 prefs-add no lock, reset can drop Zach's commit; 5 install checks bridge/ only; 6 symlink race in 16-assistant.sh; 7 REPO, REF accept '..' (106 must look up); 8 export [] on unreadable, cli ok false after push; 9 test gaps. daemon.py:52 hard-coded auto_ok True (106). Exposed today: nothing.
- kessik-22 land: N7 to N10 fixed at land with self-test cases and no further audit. Reversal: a third audit of the land commit.

- home-157, builder ad90a1351b752a728, 2026-12-10 02:23 EST: 6a89c85, 7 files +298/-27. load_preferences (prefs, none): none only for missing or []; call site audit before BEGIN IMMEDIATE, gate in insert; N2 pin read from library agent-policy.json; dev measure rewritten (AUTHORIZES NOTHING). Section 13, 44 checks; 17/18 mutations red. Builder found: agent user reads Zach's home via group staff (home 0750). Missing export counts as none (101 contract).
- home-102 land: findings 1, 3, 4, 8 fixed at land with no further Deep review; 2, 5, 6, 7 recorded for 106, 108, 109. Reversal: a third Fable review of the land commit.

- kessik-24, builder a5f5f30a00c370ac4, 2026-12-10 02:24 EST: 9 files +976/-14 (new StepFlow, StepProgress, OnboardingFlow with OnboardingGate and ConnectFlow, OnboardingTests in both bundles; KessikApp, Guides, SessionsView, project.yml). 256/1 + 48/0; check-public phase passed. Calls: SettingsKey onboardingDone (upgrade users with a Mac marked done); key-only check after install. Not verified: key-works and key-missing states (no Mac); Bonjour list shot not saved (showed real Mac names). Shots row-24/ 21 files.
- kessik-24 audit af3c37426065e7715 (opus), 2026-12-10 02:27 EST: BLOCKING B1 onboarding saves the Mac password (rememberPasswords default true, hidden) before the key check (OnboardingFlow.swift:242). N1 KeyCheck.classify maps many errors to 'Mac did not answer'; N2 Done from Guides does not switch tab; N3 rerun adds a duplicate Mac. Clean: key made only when none, public line only, idempotent install, gate and close, upgrade path, 6.1, public edition, shots. 256/1 + 48/0.
- home-105, builder acdadd2aef55cfb69, 2026-12-10 02:27 EST: 6cfcc2a, 5 files +823/-1 (new kinds.py, policy.py, signature.py; bridge_selftest +279). 14 kinds and floors (2.7); policy max(file, floor), bad entry level 3; ECDSA P-256 in pure Python (OpenSSL and RFC 6979 vectors); require binds kind and target, 5 min skew, nonce once; level 4 biometric only; keys from approval-keys.txt (empty, all refused). 241 checks; 40/43 mutations red. Decisions for review: deny signed with decision; bad entry level 3; replay if clock moves back >5 min or a second Mac pins the key. Formats for Kessik item 11 in close-out.
- home-157: pin moved from Zach's library to agent/config.json (rule: agent user never reads Zach's home); agent/config.json accepted as an extra file. The agent's current read access to /Users/zachshort via staff is reported to Zach, not changed (no sudo, outside the repo). Reversal: none.

- home-157 Deep review a7a27abb9ec126b0f (fable), 2026-12-10 02:28 EST: no blocking. 1 N2 moved not closed: pin and result.json in one commit; a job can commit to local main or the deploy repo, riding Zach's make deploy (11-agent-clone.sh:12 no review); move pin to a root- or agent-owned file via make assistant-install before any pin; Zach reads git log -p before every deploy. 2 old proposed cards keep auto_ok 1; 3 missing export counts as none; 4 audit stall when pinned; 5 weak test labels, keep boundary_selftest.py:709-712. Exposed today: nothing.
- home-105 takes bridge/breaker.py and bridge/cli.py to wire breaker off to signature.require (no row in flight owns them; 156 held). Reversal: move the wiring to a later row.

- kessik-24 audit 2 aa8af8d3be90e04d6 (opus), 2026-12-10 02:33 EST: B1, N1-N3 closed. Non-blocking: reusing ignores port and jump host (sameLogin); B1 test stubs installKey; skipKey keeps typed password. 263/1 + 55/0. Kept worktrees: row-24-audit, row-24-audit-2.
- home-157 land: findings 2 (store.py accepted), 3, 4 fixed at land; 1 and 5 recorded. Reversal: a second Fable review of the land commit.

- home-105 Deep review aaf9181139df83cd9 (fable), 2026-12-10 02:36 EST: no blocking. N1 owned.py:141 reads origin/main by short name; a local branch origin/main or update-ref forges keys and policy (proven). N2 replay after clock back; N3 missing nonces.json reads empty; N4 stale keys silent; N5 two mutations survive; N6 non-UTF-8 raises; N7 auto keys differ; N8 no host id, no low-s, permission-allow not bound to tool input; N9 argv, labels, spool tier. Exposed today: nothing (keys empty).
- kessik-24 land: the three audit-2 findings fixed at land by the builder, with tests. Reversal: a third audit of the land commit.

- kessik-25, builder ab51192dfb6faf47b, 2026-12-10 02:48 EST: 9f53b4a, 8 files +920/-11 (RemoteSetup, AssistantSetup under KESSIK_HOME, TailscaleSetup, SetupFlowTests; SettingsView, RemoteView, project.yml). 275/1 + 70/0; check-public clean. Calls: Tailscale copies host key trust only; Remote setup from Settings disconnects on close. Not verified: check results with a reachable Mac; Remote tab Set up states not shot. Questions: extra files; Assistant tab Set up state needs AssistantView.swift; Remote step 1 link after item 29.
- home-105: N1-N3, N5-N8 fixed before merge, owned.py and daemon.py accepted; then a narrow Fable re-check of the fix diff (trust root; the fix touches signed bytes). N4, N9 recorded. Reversal: none needed.

- kessik-25 audit afba8419ff8145989 (opus), 2026-12-10 02:50 EST: clean. Non-blocking: Tailscale switch drops session and password-only login silently; Refused shows not installed; assistantUser written while typing; blue switch in Accessibility picture; settings-ax5 and Guides shots missing. 275/1 + 70/0.
- kessik-25: accepted SetupFlowTests.swift and the project.yml line (item 24 precedent). The Assistant tab's own Set up state goes to row 12 (owns AssistantView.swift); the Remote download link goes to row 29. Reversal: reject at audit.

- home-105 Deep re-check ad6bc7ab6d3d02853 (fable), 2026-12-10 02:59 EST: N2, N3, N5-N8 closed by probe; N1 closed for stated forgeries. B1 git replace forges the key file with origin ref untouched (needs library/.git write, same as recorded update-ref). NB1 symref and symlink ref accepted; NB2 git inherits GIT_DIR (installed path uses env -i); NB3 library/.git/config core.fsmonitor; NB4 lock-out recovery undocumented; NB5 prune-window mutation survives; NB6 ensure_state partial.
- kessik-25 land: the five audit findings fixed at land by the builder, with tests. Reversal: a second audit of the land commit.

- kessik-11, builder ad71ab79015df678e, 2026-12-10 03:17 EST: add3857 + d4cf60b, 6 files +956/-27 (BridgeLink, BridgeTests new; AssistantModels, FactsView, project.yml 2 lines). 277/1 + 91/0 (1 skip, fixture writer). Two Enclave approval keys (tap L3, biometric L3-4); signer accepted by bridge verifier 24/24, refused for bit flip, other host, high-s, tap at L4. About me share switches call prefs-add/del. Not verified: real Enclave signature (no Face ID on simulator); live prefs and breaker. Calls: Debug Home build installed on shared simulator; DerivedData in scratch dd-row11. Questions: read shared list from library origin/main not export (F6, needs prefs-list verb); tap key signs with no prompt at L3; MacLink 20 s timeout on slow push.
- home-105: B1 treated as fix-at-land, not a third review round: it needs the same library/.git write as the recorded update-ref limit, and its fix is one environment variable. B1, NB1, NB2, NB5 fixed at land; NB3, NB4, NB6 recorded in the close-out. Reversal: a Fable review of the land commit.

- kessik-11 Deep review aa2e147f9b8ad13bb (fable), 2026-12-10 03:20 EST: no blocking. 1 prefs-del id from job-writable export can remove a different line; 2 timeout after push leaves switch off, second tap duplicates; 3 swallowed stale-line error; 4 unknown list skips old-line removal; 5 host id from the Mac's shell (spoofable once a second Mac exists); 6 clock skew refusal never clears, signed() only from tap handlers; 7 FactsView rules and ApprovalKey untested. Signed bytes verified by probe against signature.py.
- kessik-11: accepted the project.yml lines (rows 24, 25 precedent). Builder questions 1 to 3 go to the morning report as Zach's decisions; none blocks the review. Reversal: reject at review.

- home-106, builder a62cb013c9dba4f5f, 2026-12-10 03:43 EST: 55a6908, 6 files +1309/-5 (new gitread.py, start.py, worktree.py; bridge_selftest +431; job-event.sh). 4 gates PASS; 94 checks; 56/60 mutations (4 second layers). Calls: spool tier ignored; level 1-2 Kessik tap unsigned (design 2.8); base local refs/heads/main; failed job-repo fetch recorded, failed claude-home fetch fatal; signed target start:<card>:<sha256 of card, repo, path, model, task>; template dropping a safety setting refused; .claude/worktrees/ added to .git/info/exclude. Live haiku job 910601 in kessik-test: worktree and branch made, main unchanged, me.md read denied; push deny not proven (model refused to try). Admission refused at real limit because job-2..5 run. Not verified: push deny live; ssh-remote fetch without SSH_AUTH_SOCK; CLI path. Questions: sign every CLI start; kessik-test tier own; close job-2..5.
- kessik-11 land: 2, 3, 4, 5, 7 and the duplicate label fixed at land; 1 and 6 recorded (1 is a home-server verb, Zach decides). Reversal: a Fable review of the land commit.

- home-106 Deep review ad12dd8247fe77dc5 (fable), 2026-12-10 03:58 EST: BLOCKING B1 a job can move refs/heads/main by plumbing; the next start takes it as base, so its .claude/settings.json hook runs outside the sandbox (probe P3 at the git layer). N1 template check accepts no library deny, allow, allowWrite /, excludedCommands, additionalDirectories; N2 signature does not bind base or template SHA; N3 tier by folder name only; N4 test gaps (other card/repo/path/model, concurrent starts); N5 uid and exclude swap; N6 job can write another job's .git/worktrees. Clean: library refusal by inode, level from policy, git_env, atomic writes, admission flock, permission mode, no injection. Harness flagged the report for quoted settings JSON; treated as findings, nothing acted on.
- home-106: cli.py (start wiring) and agent/assistant/jobs.py:18 (event names with -<pid>) accepted before the Deep review, so the review covers the reachable path and install does not blind the agent to job events. Reversal: move both to 107.

- home-106 fix round 1: B1 base from the bridge's own origin fetch, or local main only when it equals the bridge-recorded SHA; base and template SHA bound in the signed target; N1, N3, N4 fixed (policy.py accepted); N5, N6 recorded. Reversal: none.
## Judgment calls

- kessik-36 held after 1 fix round, not 2: the second blocking finding (B2) needs a home-server change or Zach's acceptance of the same-user residual, so a Kessik fix round cannot close it. Reversal: Zach decides, then a fix round 2 on row-36-build.

- kessik-36 Deep review a1aec486d9be55fcc (fable), 2026-12-10 05:10 EST: BLOCKING B1 git, sudo, make by bare name in the login zsh; ~/.zshenv puts user-writable bins first, so a fake sudo reads the password and root runs 16-assistant.sh tools from them. N1 signature result discarded, no Mac-side verifier; N2 make as root fails at 16-assistant.sh:25 (root can ls /Users/agent) and runs 11-agent-clone.sh as root; N3 home-server untracked llm-memguard.sh shows dirty; N4 TOCTOU check to make; N5 wrong sentences (dropped link says nothing ran); N6 password reaches the pipe before checks end; N7 timeout ticket; N8 reflection untested; N9 tests use a fake runner. Clean: password not stored or logged, off switch, public edition, shots.

- kessik-36, builder a50943864602c0d22, 2026-12-10 05:03 EST: f2426cf, 5 files +701/-1 (SudoBroker.swift, MacLink run(input:) via reflection on Citadel 0.12 private session.channel, SudoBrokerTests 16, Keychain comment). Steps: one-line password, clean tree, Face ID level 4 fill-credential via BridgeLink.signed with host pin, recheck HEAD, one exec with sudo -k / sudo -S / sudo -k. Not verified: reflection and stdin on a real Mac, Face ID, real sudo. Accepted: project.yml include line and FactsView.swift entry, gated behind a new setting that defaults off (orders: credential paths off until Zach reviews). Q3 answered for the night: Zach types the password each run, nothing stores it. Q2 (make as root, whoami says root) recorded for Zach. Reversal: remove the entry and setting.

- home-106 Deep review 3 aae94b76f379ed30e (fable), 2026-12-10 04:54 EST: BLOCKING B3 .git/commondir checked once then trusted; a job writes it during a start and git reads the job's config: probe ran remote.origin.uploadpack as the bridge, and a second probe started a level 2 job on the job's base with a hook. N7 worktrees/job-N/commondir race; N8 .git/config keys trusted (sandbox deny load-bearing); N9 global git config Edit not denied; N10 Services and home-agent Edit denies not required. Row HELD by the two-round cap.

- home-106 Deep review 2 a5da859fef5332739 (fable), 2026-12-10 04:17 EST: BLOCKING B1r a job replaces a loose object under the same name; resolve_base gives origin's SHA and worktree.add checks out the forged settings file (probed end to end). B2 extensions.worktreeConfig makes git read .git/config.worktree (insteadOf redirects origin; sshCommand runs as the bridge); ezhomesteading has it on today. N1 template gaps (empty hook entries, enableAllProjectMcpServers, env, apiKeyHelper, statusLine, weaker sandbox keys). Clean by probe: ref moves, packed-refs, legacy remotes, FETCH_HEAD, bases.json, signed target, N3. The reviewer touched and removed an empty file /Users/zachshort/Developer/zz-probe-r106 (sandbox test); logged. Harness flagged quoted settings JSON; treated as findings.

- home-156 audit adc9eb9fd33aff313 (opus), 2026-12-10 04:12 EST: clean. Non-blocking: a job in a wk new worktree has no job-<n> cwd part and counts as other (item 106 or a follow-up must mark job cwds); a job can write a fake status file to raise the count; stale files count. Recorded in the close-out at land.

- home-156: accepted a one-line edit to eval/bridge_selftest.py:313 (106's file): the control expected a free-text start to pass F6 with auto_ok, which the daemon auto_ok fix makes false; 106 cannot change it on its own branch. Accepted bridge/__init__.py (Paths.sessions from env only). Audit trigger fired (files outside owned): Opus audit after green. Reversal: none.

- home-156 launched with its tests in a new file eval/sessions_selftest.py and one Makefile line (the logged reversal), so it no longer waits on 106; daemon.py auto_ok fix added. Reversal: none.

- home-156 stays held until 106 lands: 106 owns eval/bridge_selftest.py, where 156's tests would go. Reversal: 156 writes its tests in its own file.

- home-101: N5 to N7 applied at land with tests and no further Deep review; N8 deferred as a condition on any row that turns auto-start on. Reversal: run a fourth Fable review of the land commit.

- kessik-15: accepted the new test file KessikTests/ConnectionStateTests.swift into the row (no other open row lists it) and landed without an audit; the trigger was only that file. Reversal: run an Opus audit of the row now.

- home-101 fix round 1: all findings fixed before merge (run rule). worker.py added to the row's files by this session (no other open row lists it). Reversal: drop the worker.py change. F6 went to items 102 and 109 as a note.

- kessik-14: applied at land the labeled CalmAction init and the ListRow trailing padding (caught at once). Reversal: revert those lines.

- home-101 Q1: keep the stricter rule (a tainted topic drops message-id propose_handoff too); it matches review A1 (only reference cards in a tainted topic). Decided by this session; fail-safe. Reversal: one line in brain.locked. Q2: keep optional tier on repos-set; auto_ok stays false until Kessik sends it. Reversal: drop the field.
- kessik-14 Q: selected ChoiceCard uses a ring and a lighter fill, not the accent (design 6.1). Decided by this session, caught at once. Reversal: use the accent.

- kessik-3 fix round 1: this session also applied N1 (autoAllowBashIfSandboxed false), N2, N3, N5, N7, N8, N9 (caught at once or strictly tighter). Reversal: remove the lines. N4 and N6 went to item 106 as a dated note (home-server f0ad36f). Design section 11 records the change (kessik 2e59265).

- Landing: Zach's order (merge --no-ff, gates again on main, push) replaces /delegate's fast-forward. The builder merges main into its branch and gates there; this session runs `git merge --no-ff <branch>` in the primary checkout, then the main gate (scratchpad/kessik-main-gate.sh, which pushes only when green). Row 4 (library) was landed by fast-forward before this was applied. Reversal: none for row 4 (same tree).

- kessik-27 Q3: removed "claude" and "tailscale" from the keyword draft (guideline 2.3.7), decided by this session (caught at once). Reversal: restore them.

- End time: Zach typed "50 pts of usage" for the budget and named no time. The run uses 10 hours (10:25 EST), so the larger budget can be spent before he returns. Reversal: set the end time back to 08:25 EST.
- Heavy builds: two xcodebuild test runs on one simulator name collide, so Kessik builders run their xcodebuild tests one at a time (pattern '[x]codebuild', cap 1); make gates keep cap 2. Reversal: raise to 2 and give each builder its own simulator clone.
- Phase 1 research runs in read-only subagents that write their findings to scratch files; one Default writer composes the design file. Reversal: none needed, it is a process choice.

- Two boards: the run drives the Kessik board (PASSOFF.md) and the home-server board (passoff/README.md) from this one session. Home-server items are numbered design row + 100. Reversal: move all rows to one board.
- Phase 2 writer is Default (Opus) not Mechanical: the item prompts steer every builder. Reversal: none needed.

- Row 0 gate commands: not set for kessik during the run, because the completion-gate Stop hook would run a 68 s xcodebuild with a known failure at every session stop. Reversal: set gateCommand in kessik/.personal-config.json now.
- Rows run whole, not split, at this launch: each has under 12 small files that share one design (14), or is in another repository (3, 4, 101), or is tiny (27). Reversal: split by the default split.
- personal-config init did not run for Kessik: it backs up files outside the repo and edits .gitignore; the board writer wrote PASSOFF.md, HANDOFF.md, passoff/ from the templates by hand. PASSOFF.md and HANDOFF.md are hidden by the global git ignore and were added with -f.
- personal-config passoff claim cannot read the home-server board (no PASSOFF.md); claims there are edited by hand in passoff/README.md.

- Audit briefs: an auditor whose base moved merges the builder branch with `git merge --no-edit <branch>` after `git merge --ff-only main` (the /delegate ff-only form refuses once main moved). Reversal: none; the audited tree is main plus the change, the tree that lands.

- Row 20 moved from lane F to its own lane P: it shares no file with 17 and only waits on 14. Reversal: lane F.
- Mechanical rows get the land steps (sign-off line, merge main, gate again) in their builder brief, so a row with no audit trigger needs no second message. Reversal: send step 6 separately.

- kessik-16: the Remember switch must not use the accent (4.3, one accent per screen); sent to the auditor as a check. Reversal: restore the accent tint.
- home-131: the 2 percent limit on 64 must-tap cases is kept as the design states it; the owner question goes to the morning report, and the Deep reviewer is asked to judge it. Reversal: grow the set.
- Wait loops use pgrep -x xcodebuild from 01:39 EST (the -f pattern matched shell command lines). Reversal: none needed.

- Worktree clean-up: audit worktrees whose branch holds an auditor merge commit (main is not an ancestor of it) are kept under the no-force rule: kessik row-16-audit, row-16-audit-2, row-16-audit-3. The builder worktree agent-ad2d588a03c5961f4 is locked by its agent process; retry at the end. Reversal: none.

- home-157 written by this session: agent-side F6 (auto_ok false when loaded prefs non-empty or unreadable), the item 131 call site, and N2 binding via a pinned hash in library agent-policy.json (null by default; a Zach step). Reversal: drop the row.
- home-156 held behind 105 for now: its tests would share eval/bridge_selftest.py with 105. Reversal: launch it with its tests in a separate file.

- MORNING REPORT, security: confirmed 2026-12-10 02:23 EST that /Users/zachshort is drwxr-x--- zachshort:staff and the agent user is in group staff (gid 20), so the agent user can read Zach's home today, against the standing rule. Not changed by this run (outside the repo). Zach step: `chmod 700 ~` (check first that nothing the agent runs reads from Zach's home), or remove agent from staff.

- MORNING REPORT, auditor pin: never set auditor_sealed_sha256 until the pin moves to a root- or agent-owned file outside the repo (installed by make assistant-install). Before every make deploy, read `git log -p <deployed>..main -- agent/config.json eval/auditor_set agent/assistant`; a non-null pin Zach did not type is an attack (scripts/11-agent-clone.sh pushes local main with no review step).

- MORNING REPORT, approval keys: before pinning any key in approval-keys.txt, decide on a root-owned key pin (sudo, once); a process that can write library/.git can still move refs/remotes/origin/main. Item 106 must refuse library and claude-home as job repositories.

- MORNING REPORT, nonce store: if the bridge state folder from item 102 exists, run the one-line store command in passoff/105's close-out once, or every signature is refused.

- MORNING REPORT, Kessik approval keys: About me > Approval key > Make keys, then add the two lines to approval-keys.txt in the library and push (only after the root-owned key pin decision). Decide: shared list from library origin/main (new prefs-list verb) instead of the job-writable export; tap key signs level 3 with no prompt while unlocked; MacLink 20 s timeout on a slow push.

- MORNING REPORT, item 106 decisions: every CLI start signed, also at levels 1-2? kessik-test into projects.md as own? close job-2..5 (they block admission)? The live test left worktree .claude/worktrees/job-910601 and branch job/910601 in ~/Developer/sandbox/kessik-test. Push deny rule not proven live (the model refused to try).

- MORNING REPORT, item 156: set HOME_BRIDGE_AGENT_STATUS in the bridge LaunchAgent, then make bridge-install. Stale waiting files from dead sessions are counted (no age rule in the design).

- MORNING REPORT, item 106: every start in kessik-test is refused until Zach records a base (it has no origin); the one-line command is in passoff/106's close-out. Kessik item 12 must read the base and claude-home SHAs before it signs (no bridge verb shows them yet).

- MORNING REPORT, item 106: do not run make bridge-install before item 106 lands with B1r and B2 fixed and reviewed. ezhomesteading has extensions.worktreeConfig=true, so the bridge refuses it as a job repository until Zach turns that off. Run the P5 live probe (config and config.worktree writes) with Zach present.

- MORNING REPORT, item 36: the sudo broker is built but hidden behind a setting that defaults off. Decide: run make assistant-install as root (16-assistant.sh whoami says root) or change the script; keep typing the password each run (design said Keychain). The broker reaches a private Citadel 0.12 API by reflection; a Citadel upgrade can break it (fails closed). Live steps in passoff/36's close-out.

- MORNING REPORT, item 36: do not run the sudo broker live until home-server decides how make assistant-install runs under sudo (it fails at 16-assistant.sh:25 as root and runs 11-agent-clone.sh as root). Residual limit: anything that can write ~/.zshenv or its dotfiles target runs before sudo. The signature is not verified on the Mac.

## Held

- kessik-36 HELD 2026-12-10 05:18 EST: see passoff/36 'Held, 2026-12-10'. Blocks home 151.

- home-106 HELD 2026-12-10 04:54 EST: see passoff/106 'Held, 2026-12-10'. Blocks home 107, 108, 109, 110, 121, 130, 132, 133, 135, 137-154 and Kessik 12 (and through 12: 23, 40). Branch row-106-build kept.

- home-130 (Deep, canary): held for Zach to name it for a Deep build.
- kessik-26: waits on Apple's answer on demo mode. kessik-28, home-128: wait on Zach's API key (step 4). kessik-29: waits on Zach's Developer ID step 3.
