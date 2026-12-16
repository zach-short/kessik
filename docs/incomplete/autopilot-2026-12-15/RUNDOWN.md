# Autopilot run 2026-12-15: rundown

## In one paragraph

The owner selected 20 board rows (161-164, 166-169, 171-174, 176-179, 181-184) at 2026-12-15 17:23 EST. Rows 165, 170, 175 and 180 and the Mac/ folder stayed reserved for Codex. Fourteen rows are committed on main and pushed: 161, 162, 163, 164, 166, 167, 168, 171, 172, 173, 176, 177, 178 and 181. Three rows are held: 169 (its final audit stayed blocking after two fix rounds), 182 and 184 (no UI test fixture can show the evidence they must test; the fixture file belongs to open row 147). Rows 174, 179 and 183 never started, because they wait in lane DD behind row 169. The run ended at 2026-12-15 22:30 EST, about three hours before its end time, because no selected row was runnable. The board fold did not run: the repository has no archive home recorded in .personal-config.json, so `personal-config fold` refused, and nothing moved.

## Audit

not run (the owner skipped the optional repository-wide audit)

## Rows

Gates for every landed row: `xcodegen generate`, `scripts/check-public.sh` (its personal-words half skipped in worktrees), the full Kessik Home unit suite, the Kessik scheme build and `git diff --check`, run again after the final merge of main. Unit test counts below are at the landed commit.

| Row | Model (builder) | Review | Fix rounds | Status and measured result |
|---|---|---|---|---|
| 164 | Opus 5.5 | 3 audit rounds, clean | 2 | COMMITTED d7d5509. Everyday probe set: wrong plans 10 to 0; dev 12/12, held-out 8/8. |
| 162 | Opus 5.5 | audit, re-audit clean | 1 | COMMITTED 057ccac, 473 tests. Task page: wrong reading 2/4 to 0/4 (frozen), 5/5 to 0/5 (held-out). |
| 163 | Opus 5.5 | audit, re-audit clean | 1 | COMMITTED 9985a85, 480 tests. Home lead: irrelevant first 5 to 1 of 16; 300 seeded histories 180 to 0; unseen 1/300. |
| 167 | Opus 5.5 | audit, non-blocking | 0 | COMMITTED d2b71cf, 491 tests. Worker questions: stale sends 1 to 0 and 2 to 0 (unseen), lost context 7 to 0. |
| 161 | Opus 5.5 | audit, fix pass, re-audit clean | 1 | COMMITTED 1a7ae71, 507 tests. Loose task questions: 18 typo probes, silent wrong 8 to 0. |
| 181 | Sonnet 5.5 | audit (numbers claimed), clean | 0 | COMMITTED ed89db0. 14 UI challenge tests; 13 pass, 1 fails by design as a product finding (see Defects). |
| 168 | Opus 5.5 | audit, fix round; no re-audit by the owner's order | 1 | COMMITTED 8f58ae7, 516 tests. Overnight digest: open items at positions 2-6 (was 2, 13, 16, 19), steps 50 to 20. |
| 166 | Opus 5.5 | none (owner's order) | 0 | COMMITTED 3d77043, 523 tests. Chat suggestions: one-tap 1 to 14 of 30, retyping 13 to 0, wrong 0. |
| 172 | Opus 5.5 | none (owner's order) | 0 | COMMITTED aa1dcd5, 524 tests. Mac outage: lost tasks 2 to 0, owner time 58.5 to 27.0 s; no duplicates. |
| 177 | Opus 5.5 | none (owner's order) | 0 | COMMITTED 2570de2, 530 tests. False success: wrong first cue 4/7 to 0/7, time 140.3 to 34.2 s; unseen 0/7. |
| 171 | Opus 5.5 | none (owner's order) | 0 | COMMITTED 9612fa1, 537 tests. Corrections: repeated facts 14 to 0, wrong 2 to 0; held-out repeated 12 to 0. |
| 173 | Opus 5.5 | none (owner's order) | 0 | COMMITTED ddaa334, 540 tests. Interrupted notes: retyped characters 183 to 0, recovery steps 199 to 12. |
| 176 | Opus 5.5 | none (owner's order) | 0 | COMMITTED b9108a7, 550 tests. Chat search on 492 chats: found 1/12 to 12/12 first row, wrong opens 5384 to 0; unseen 10/10. |
| 178 | Opus 5.5 | none (owner's order) | 0 | COMMITTED fa1b02e, 556 tests. Stale reads: wrong steps 27/58 to 0/58; seeds 1-300 (13,668 steps) 0 rule breaks. |
| 169 | Opus 5.5 | audit, Deep review (Fable 5.2), final audit blocking | 2 | HELD. Note in passoff/169. Blocks 174, 179, 183. |
| 182 | Sonnet 5.5 | none | 0 | HELD. Branch row-182-build @53f15bf holds the close-out only. Needs a worker-screen sample fixture. |
| 184 | Sonnet 5.5 | none | 0 | HELD. Branch row-184-build @c8e88b3 holds the close-out only. Needs a suggestion fixture. |
| 174, 179, 183 | | | | OPEN, not started (lane DD behind 169). |

Each row's sign-off section in its item file names the agents, the gates and what was not verified.

## Defects found and not fixed

- **A read retry can write.** In JobsView.swift, every successful list read, Try again included, runs `archiveDone` and can send `job-archive`. Item 178 says no retry may write data. The code predates this run and is outside row 178's files. (Found by row 178.)
- **A digit beats a title.** "Is the changelog task 47 done?" opens kessik #47 though the title points to #46. The failing test `testFindingNumberAgainstTitleMustNotOpenTheNumber` in UITests/Home/TaskSelectionChallengeTests.swift records it. (Row 181.)
- **Home can flash an empty state.** At the start of each Home read, Shell.swift passes no task while connected, so "What is on your mind?" can show before the read finishes. (Row 178.)
- **The task list says "Ready for review"** for a finished job with no readable check, while the task page does not. (Row 177.)
- **Home overstates the age of an unchanged task.** (Row 178.)
- **Shell.swift does not pass `mac: mac.id`** where row 163 needs it, and Home cannot show the overnight digest (row 168). Rows 73, 97 and 136 own Shell.swift.
- **Search does not match "4" and "four",** and a result opens at the end of the chat, not at the matched message (row 176; the jump needs ChatDrawer.swift).
- **CONVERSATION.md keeps an expected line** that conversation_release.py no longer prints (row 164 disclosed the change and kept the file unchanged, as its item says).

## Collisions and merge order

Merge order on main: 164, 162, 163, 167, 161, 181, 168, 166, 172, 177, 171, 173, 176, 178. No two rows claimed the same number. No merge conflict. Row 161 and row 171 each had one fast-forward refused because main moved during their land step; each merged main again and passed the gates again. Row 171's second refusal was caused by this session: it committed two board-only holds while the land step ran.

## Judgment calls

Each is in STATE.md under "Judgment calls" with its time and reversal. The run-wide ones:

- 20:25 EST: auditors take builder gates by name and judge test changes statically; land steps rerun only the unit suite and the Kessik build; rows land one at a time. Reversal: per-audit mutant runs.
- 20:30 EST: a MacBook gate lane was built, then withdrawn before use (see Warnings). Reversal: none.
- 18:34 EST: the heavy-build wait changed to `pgrep -x xcodebuild` as its own command, because the earlier form deadlocked. Reversal: none needed.
- Each row ran whole, by the owner's order.

## Decisions taken for the owner

Decided by this session from the item's words, each with its reversal:

- 161: the active project breaks a tie; a choice lists up to 3 tasks. Reversal: always ask; limit to 2.
- 163: due note and fresh result ordered as HANDOFF.md settles. Reversal: swap the two tiers in HomeLead.choose.
- 166: a draft suggestion opens the Drafts list with the draft named; replies from an older mini keep their buttons. Reversal: a single-draft route; hide the buttons.
- 167: worker reply text is "Option N: <option text>". Reversal: bare "Option N".
- 171: "the other project" prefers the project asked about earlier; an ordinal is not carried to an unseen list. Reversal: the similarly named project; carry the ordinal.
- 172: reopening keeps "read first, then Retry", with no automatic resend. Reversal: resend under the same request ID.
- 173: note drafts stay in memory only; "Finish note" stays the label. Reversal: save drafts on the phone; other wording.
- 177: keep "Ready for review. Checks on screen ran clean." with "This phone ran none of these checks." Reversal: only the README check says ready.
- 169: decided by an Opus decider, with a narrow Deep review (Fable 5.2, high) of the selected_reply veto path.

### Decisions waiting for the owner

1. Should a read retry in Tasks skip the automatic archive (JobsView.swift)?
2. When a task number and a task title disagree, which wins (row 181's finding)?
3. Should note drafts survive quitting the app? This is a privacy choice.
4. Row 169: accept the held change, reverse change 1, or rescope the row (passoff/169).
5. One fixture row on UITestFixtures.swift (row 147's file) unblocks 182, 184 and row 181's same-title and archived cases. Should it run before row 147 finishes?
6. Should a second simulator slot be added in ~/.wk/machine.toml and ~/.wk/kessik.slots.toml? Codex shares them, so this session did not edit them.
7. Should the repository get an archive home (`personal-config setup`) so the board can fold?

## Budget

- Usage: not measured (no usage tool in this session).
- Hours: 2026-12-15 17:23 EST to 22:30 EST, 5 hours 7 minutes, of an 8-hour cap.
- Agents, 33 in all: Opus 5.5 medium 18; Opus 5.5 with effort not set 11 (launched before the 17:48 EST reload); Sonnet 5.5 medium 3; Fable 5.2 high 1.
- This session's peak context: 341,000 tokens (18:59 EST reading).
- Owner's attention: 7 messages (17:23, 17:24, 17:25, 17:25, 17:48, 20:25, 20:26 EST). Questions answered: 4, with 1, 1, 0 and 1 minutes from question to answer, 3 minutes in all. Per committed row (14): 0.5 messages and 0.21 minutes.

These figures count the messages the owner typed in this session and the whole minutes from each question to its answer, which include any time the owner was away; they do not capture reading time, such as reading this rundown, a report or a diff, the time spent writing a message no question asked for, a message another session relayed, or the work the run leaves for the owner, such as the decisions waiting and any commit blocks.

## Not verified

- No row was run on a phone. No VoiceOver pass and no screen walk.
- Rows 166 to 178 landed with no independent review, by the owner's order of 20:26 EST. Their builders wrote their own held-out sets.
- UI tests were not run for rows 168, 173 and 178. Row 173's keyboard-up behaviour is modelled.
- Row 176: the network cost of reading messages per chat, and typing lag in very large histories (314 ms for 200 chats of 150 messages in the simulator).
- Row 178's stretch (recovery across Home and Tasks) is unproven; it needs a reading flag in Shell.swift.
- Row 177's 10x is unproven (estimated cap about 5.6x).

## Warnings

- **The Xcode slot is the bottleneck.** The wk xcode class has one place, because all gates share the "iPhone 17" simulator. At 18:46 EST two waiters held the queue 11-12 minutes with the place free; a stop was denied by the auto mode check. A plain `xcodebuild -version` also waits in that queue.
- **The MacBook cannot serve as a gate lane yet.** Its Xcode 26.6 fails to type-check ChatView.swift:256 in the Kessik Home test build (the mini has 27.3). The Kessik build passes there in 62 s. The lane script also reported exit 0 on a failure. It needs Xcode 27 (macOS 27).
- **Foreign uncommitted edits** sit in the primary checkout: Kessik/App/Shell.swift, Kessik/Features/Assistant/ChatDrawer.swift, KessikTests/EditionTests.swift. This run left them alone.
- Row 161's first builder worktree disappeared during the run; the cause is not confirmed.
- Row 171's builder added `wk run --slot xcode` by hand once, after auto mode blocked the hook's rewrite. The run still used the slot.
- Unmerged branches stay for the owner: row-161-audit-2, row-162-audit-2, row-163-audit-2, row-167-audit, row-168-audit, row-169-audit, row-169-audit-3, row-169-build, row-169-deep, row-182-build, row-184-build. Git refuses `-d` on them, and this run does not force a delete.

## Landed

Every landed row was a fast-forward of main, and every push went. Main is not ahead of origin.

| Row | Branch | Main after the fast-forward |
|---|---|---|
| 164 | row-164-build | d7d5509 |
| 162 | row-162-build | 057ccac |
| 163 | row-163-build | 9985a85 |
| 167 | row-167-build | d2b71cf |
| 161 | row-161-build | 1a7ae71 |
| 181 | row-181-build | ed89db0 |
| 168 | row-168-build | 8f58ae7 |
| 166 | row-166-build | 3d77043 |
| 172 | row-172-build | aa1dcd5 |
| 177 | row-177-build | 2570de2 |
| 171 | row-171-build | 9612fa1 |
| 173 | row-173-build | ddaa334 |
| 176 | row-176-build | b9108a7 |
| 178 | row-178-build | fa1b02e |

The run commit names docs/incomplete/autopilot-2026-12-15/STATE.md, docs/incomplete/autopilot-2026-12-15/RUNDOWN.md and HANDOFF.md.

## Next assignment

One row that adds UI test fixtures in UITestFixtures.swift: a worker-screen sample (a pane text per job, read by a debug-only branch in JobActivitySheet), a chat suggestion sample, and two tasks with the same title in different projects. It unblocks rows 182 and 184 and row 181's two missing cases. Then decide row 169, which frees lane DD (174, 179, 183).
