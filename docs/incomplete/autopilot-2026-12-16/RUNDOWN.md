# Autopilot run 2026-12-16: rundown

## In one paragraph

The owner started this run at 2026-12-16 02:29 EST, with an end time of 10:29 EST. The goal: make Kessik a dependable assistant for running development work from the phone. Thirteen Kessik rows are committed on main and pushed: 189, 140, 190, 141, 128, 108, 129, 192, 191, 149, 193, 194 and 195. Three home-server items are committed on the home-server main branch as local commits only, because that repository's only remote is the deployment repository: 108 (2430b9b), 107 (28e5653) and 109 (3ec69ad). One row is held: 196 (answer a bridge job's question from the phone). Its Deep review stayed blocking after two fix rounds. Weekly usage went from 8% to 18%, inside the 25-point launch cap. No row was built twice and no landed row was reverted. Full detail, with times, is in STATE.md beside this file.

## Audit

Not run. The owner did not ask for the optional repository-wide audit.

## Rows

Kessik gates for every landed row: `xcodegen generate`, `scripts/check-public.sh` (its personal-words half skipped in worktrees), the full Kessik Home unit suite, the Kessik scheme build and `git diff --check`, rerun after the final merge of main. Home-server gates: `make bridge-test`, `assistant-test`, `loop-test` and `boundary-test`, each with its own absolute TMPDIR. `test-weakening.py` ran on every candidate; the results are in the table.

| Row | Builder | Review | Fix rounds | Status and measured result |
|---|---|---|---|---|
| 189 | Opus 5.5 medium | builder evidence (standard risk) | 0 | COMMITTED 9cfd948. Home shows the real state at once: no empty flash. |
| 140 | Opus 5.5 medium | Deep (Fable 5.2 high) | 0 | COMMITTED 4a32604. Job replies were off on main for Claude Code 2.1.347 and later; P11 on 2.1.348: 22/22 cells match; 9 mutants. |
| 190 | Opus 5.5 medium | builder evidence | 0 | COMMITTED 2114c8b. Number search: first row 10/20 to 20/20; wrong opens 8 to 0. |
| 141 | Opus 5.5 medium (relaunched once, defensive brief) | Deep (Fable 5.2 high), non-blocking, polish | 0 | COMMITTED cf237f0. Deny rules plus a planted-git detector. |
| 128 | Opus 5.5 medium | Deep (Fable 5.2 high) | 2 | COMMITTED f21ec17. Tap-only Answer: 45 frozen cases, wrong 17 to 0; 21 mutants caught. |
| 108 | Opus 5.5 medium | significant-risk review | 0 | COMMITTED 21f127c. Siri and Shortcuts expose the open and change classes only; 627 tests. Not tried on a device. |
| 129 | Sonnet 5.5 medium | gates (UI) | 0 | COMMITTED 68864e1. Compaction marker and sheet; reply shapes checked against home-server cli.py; 20 tests, 4 mutants. |
| 192 | Sonnet 5.5 medium | gates (UI) | 1 (regression: Mark done) | COMMITTED 9a7c9b5. One word per finished state: disagreements 4 to 0. |
| 191 | Opus 5.5 medium | independent (Opus 5.5 medium), blocking B1 and B2 | 1 plus polish | COMMITTED 50fcfa0. The git check runs at job end; the review is held in the chat. |
| 149 | Opus 5.5 medium | gates | 0 | COMMITTED d0e6c27. Motion trace, geometry probe, ChatView body split. MacBook build check still owed. |
| 193 | Opus 5.5 medium | independent, non-blocking, polish | 0 | COMMITTED f256076. The hold applies on 11 paths outside the chat. |
| 194 | Opus 5.5 medium | gates | 0 | COMMITTED 6dc0f97. The chat's held words match the other screens. |
| 195 | Opus 5.5 medium | independent (Opus 5.5 medium), non-blocking | 1 (N1, N2) | COMMITTED 7e6e737. Start jobs through the bridge behind a setting that ships OFF. OFF makes the same calls as main (hash equal); ON makes exactly one preview and one signed start; 684 tests. |
| 196 | Opus 5.5 medium | Deep (Fable 5.2 high): B1, then B1b, then B2 | 2 | HELD. Branch row-196-build at 9ab90cd, reviewed, not landed. See "Held". |
| hs108 | Opus 5.5 medium, relay | Deep (Fable 5.2 high) | 1 plus polish | COMMITTED on home-server main 2430b9b, local only. bridge-test 1213 PASS. |
| hs107 | Opus 5.5 medium, relay | Deep (Fable 5.2 high): B1-B5, then F1 | 2 | COMMITTED on home-server main 28e5653, local only. Results, an independent gate in a sandbox, safe close. bridge 1334, assistant 1004, loop 122, boundary 549 PASS. |
| hs109 | Opus 5.5 medium | Deep (Fable 5.2 high), non-blocking, polish | 0 plus polish | COMMITTED on home-server main 3ec69ad, local only. Answer matcher in shadow mode; no agent answer reaches a job; 4 gates PASS; mutants M1-M9, R1-R4 and N1-N5 caught. |

Kessik unit tests: 577 at the first landing (140, ba811ff) and 684 at 7e6e737.

## Held

- **196.** The question card, signed Allow and Deny and "Answer on the Mac" work. The bridge's own reply code checked the signatures: 13 of 13 replay cases were refused or accepted correctly. The open blocker, B2: the card draws a long input with word wrap, and a space at a wrap point draws as nothing. So `rm -rf ~/ aaaa...` and `rm -rf ~/aaaa...` look the same on the card. Two earlier blockers are fixed on the branch: B1 (direction format characters) and B1b (a right-to-left letter). Now Allow is offered only for a printable ASCII input. The next step is one more fix with a fresh review. Draw spaces visibly where a row can end, or lay the rows out by character count, or refuse Allow when a token is longer than a row. The evidence is in the item file's close-out on the branch, and in the scratchpad folder `196-audit/`.

## Rows unblocked and still waiting

- Row 12: the bridge start (195) and the bridge's results and close (hs107) are in. The job card with results and close is the next part. It waits on the owner's decision 1 below.
- Row 13: the question card (196) is held. The "Answered for you" lines wait on the owner's decision 2 and on hs109's shadow evidence from real jobs.
- Rows 114 and 117 wait on home-server 210, 202 and 194. These items run one at a time, because they share the self-test files. None of them started in this run.

## Defects found and not fixed

- hs107: close cannot see changes hidden by skip-worktree, assume-unchanged or `.git/info/exclude` in the job's own clone. A file that only the owner's global gitignore hides blocks close. mach-lookup and the wk exit status are untested.
- hs109 N6: the matcher reads the preferences export, which a job can write. It only affects shadow records now, but it must be closed before any answer kind is turned on. N7: boundary-test has no matcher case.
- 195: MacLink's 20-second limit can cut off a slow bridge start. The card then says the job may be running and records the clone, so nothing is lost. But the start still shows as failed.
- 149: the chat's minimizer clamp end is 148 pt too far. It is harmless today.
- 193: the detector gaps N2 and N3 are open.

## Collisions and merge order

Kessik merge order: 189, 140, 190, 141, 128, 108, 129, 192, 191, 149, 193, 194, 195. Ownership was extended five times on the board before the builders touched the files. Each extension is a separate commit:
- 108: Shell.swift and its tests.
- 129: CompactionMarkerTests and project.yml.
- 192: tests, ChatCardView and TaskThreadView.
- 193: JobsView.swift.
- hs109: decide.py, cli.py, bridge_selftest.py and the events plist.
Row 129 waited for row 108 to release project.yml. No merge conflict. On home-server: 108, then 107, then 109, all fast-forward and local.

## Judgment calls

Each is in STATE.md with its time and reversal. The run-wide ones:
- Every row was reviewed by consequence. Every row that names "Deep review" got Fable 5.2 high. The job-start and git-check rows got an independent Opus 5.5 medium review. UI-only rows landed on gates.
- Rows 12 and 13 were split into children (191, 193, 194, 195 and 196) after a reconciliation against the code. The parents stay OPEN as integration rows.
- The home-server rows landed locally and were not pushed, because the only remote deploys.
- Row 196: Allow only for a printable ASCII input. Reversal: the round 1 character set.

## Decisions waiting for the owner

1. Row 12: one in-place job card in the chat, or the task-line model? Recommendation: the task-line model.
2. Row 13: automatic "Answered for you" lines, or tap-only? Recommendation: the question card opens from the Answer tap.
3. When should "Start jobs through the bridge" go on? Recommendation: after `make bridge-install` and one live job in kessik-test. Also confirm thinking level "high" for bridge jobs.
4. Should each Allow ask for Face ID again? It now uses the app unlock, per item 132.
5. Should the matcher use the "primary" model or the faster "router" model?
6. Should a planted-git finding hold the review, or only warn? Recommendation: hold. This is the built behavior.
7. Push home-server 232's deny rules to claude-home main? Recommendation: yes.
8. Set `gateCommand` in ~/Developer/sandbox/kessik-test/.personal-config.json.
9. The branch wip-drawer-no-more-fold: commit it or discard it.
10. The macOS 27.3 upgrade on the MacBook, which Xcode 27 needs for the MacBook gate lane.

## Owner steps

1. On the mini: `cd ~/Developer/home-server && make assistant-install && make bridge-install`. This installs hs107 and hs109.
2. Run one live bridge job in kessik-test with the new setting on.
3. Run `bridge shadow-stats` after a few real jobs.
4. On the phone, check the question card at the largest text size, after 196 lands.

## Comparison evidence with the 2026-12-15 run

| Measure | 2026-12-15 | 2026-12-16 |
|---|---|---|
| Rows selected by the owner | 20 named rows | 3 named rows plus the unlock chain to 12, 13, 114, 117 |
| Rows landed | 14 Kessik | 13 Kessik plus 3 home-server (local) |
| Rows held | 3 (169 after 2 fix rounds; 182, 184 missing fixture) | 1 (196 after 2 fix rounds) |
| Rows with an independent review | 6 (8 landed without one, by the owner's order) | 8 Kessik (140, 141, 128, 108, 191, 193, 195, 196) plus 3 home-server; the other 6 are UI or standard rows that landed on gates |
| Fix rounds used | 8 | 10 (blocking findings caught: 128 B1 and T1, 191 B1 and B2, hs108 B1 and B2, hs107 B1-B5 and F1, 196 B1, B1b and B2) |
| Owner messages during the run | not recorded | 12 (listed in STATE.md); two were owner steps on the mini (installs, folder trust) |
| Weekly usage | not recorded | 8% to 18% |
| Run end | 22:30 EST, early: nothing was runnable | 10:29 EST, at the end time |

The Kessik performance recorder and its data were not touched.
