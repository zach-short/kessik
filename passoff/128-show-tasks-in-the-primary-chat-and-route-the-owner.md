# 128. Show tasks in the primary chat as task notices, and route the owner's answer with the target pill

> **Claimed `IN FLIGHT` 2026-12-16.**

*Opened 2026-12-10 from the item 125 scope (`docs/design/primary-thread-and-task-threads-2026-12-10.md`). The owner asked to start the new UI at once.*

**Model: Default (Opus 5.5); Deep review of the answer route. Lane BU. Waits on 127, home-server 219, 113, 122.**

Design input: `docs/design/primary-thread-and-task-threads-2026-12-10.md` sections 4.3, 4.4 and 10.2 (row 128). A full prompt is written before the build.

## Close-out, 2026-12-16

Built on Default (Opus 5.5), branch `row-128-build`. Deep review of the answer route is owed.

Already present before this build: approved cards drawn as compact task lines (`TaskChatRow.rows`, TaskLine.swift, rows 126 and 161); waiting tasks not in the chat listed at its end (`TaskChatRow.unrepresented`); pane questions read for up to 6 waiting jobs (`WaitingQuestions`); item 113's checked send (`JobReply.command`, `JobReply.outcome`, the Mac script with its pane, version and echo checks) used only by the task sheet (JobActivitySheet.swift `send()`); read-only discussions for task questions (rows 161, 171, 187). Missing: the phone did not decode or draw item 219's notices (role `notice` was dropped), and no send from the chat box reached a task.

What changed:
- `AssistantModels.swift`: `Message.notice` and `Message.refs` (lenient `TaskNoticeRefs`; a bad ref or list is dropped, never a failed page).
- `TaskLine.swift`: `TaskNoticeKind` (phone-built phrases), `TaskChatRow.started` (adjacent started notices as one compact list) and `.notice`; notice refs count as representing a waiting task. `AnswerPill`, `AnswerPillState` (`answerable`, `refresh`, `choose`, `clear`, `live`, save and load per Mac and login) and `AnswerRoute.decide` / `AnswerRoute.targets`: the only code that picks a target. Views `TaskNoticeRow`, `AnswerTargetPill`, `AnswerHereButton`; `TaskLine` and `TaskLineList` take an optional Answer tap.
- `ChatView.swift`: draws notices; shows the pill above the box (`AnswerTargetHost`); `sendPending` reads the pill on screen first and, for a composer send with a pill, calls `answer(_:pill:shownLive:)`: a fresh `jobs` read, `AnswerRoute.decide`, then item 113's checked send to `job-<id>`. A refusal or a send that typed nothing puts the text back in the box with the reason; the chat shows the owner's words and the outcome line.
- `project.yml`: the two new test files join the Home test target lists (Assistant code is Home only).

Rules of the route: a pill shows only for a current job waiting after a finished turn (`stop`), on `job-<id>`, with a plain question read from its pane (no permission prompt, no setup). Code shows the newest such question unless the owner cleared it; the owner can pick another (Answer) or clear it (x). While text is in the box or a send is on its way the pill never appears, moves or goes away; if its task stops waiting it shows "stopped waiting" and the send is refused. The send goes only if the fresh list shows the same job (id, repo, task, path, session, update time) still waiting after `stop`; otherwise it is refused, never sent to the chat or another task. Suggestion chips and board choices always go to the chat.

Measured: 27 frozen routing cases (KessikTests/TaskLineTests.swift). Main: 16 wrong (no answer path: 0 of 7 answers delivered; 9 refusals went to chat), 0 worker misroutes. After: 0 wrong, 0 worker or stale routes, 7 of 7 delivered. Held-out 7 cases (KessikTests/AnswerRouteHeldOutTests.swift), written after freezing: first run 1 wrong (H03: after the owner picked a task and tapped x, code put the other open question in the pill at once); fixed so the x also dismisses the questions open at that moment (`clear(also:)`); then 0 wrong, frozen set still 0 wrong. 12 mutants, each applied alone, all killed: auto pill ignores the owner's pick; no same-wait (update time) check; shown-stale ignored; pill moves while typing; stale goes to the newest waiting task; stale goes to chat; chip takes the pill; clear not remembered; no finished-turn gate; permission prompt answerable; most recent waiting task instead of the pill's task; x clears only the pill (killed by held-out H03 only).

Not verified / owed: no run against a live job on the mini; no UI test or screenshots of the pill and notices; the "record of the owner's words in the task thread" and the "Answered" notice of section 4.4 are not built (the mini has no record-only verb; `send` to a task thread starts a model turn), so the phone shows a local receipt only; a notice's question as quoted data waits on HS 108 (the phone shows the pane question it read).

## Fix round 1, 2026-12-16

Deep review (Fable 5.2) of f6907a5: one blocking finding (B1) and non-blocking ones (N2, N4, N5).

Owner decision, 2026-12-16 04:00 EST: the pill appears only after the owner taps Answer; there is no automatic pill. This replaces section 4.4's "the composer shows a small target pill" for the newest open question. The automatic pill, its cleared-question list and the mode switch built earlier in this round were removed; nothing moves the pill to another question after an answer or a clear.

What changed:
- B1: `AnswerVisibility` (TaskLine.swift) records whether the owner typed while the pill could not be seen; `ChatView.answerOnTop` is true only for the primary chat in view with the box under it (no pushed page such as Recently deleted, no thread, discussion, activity, terminal, card edit, board or health sheet, Chat tab showing, app active). `shownPill` is nil unless on top and typed in view, and `sendPending` routes only through `AnswerPress.at` (root, on top, typed in view, composer send, pill on screen). A send typed elsewhere that lands in the primary chat goes the usual chat way, as on main.
- With a pill set, text the chat already reads as a request for the home agent (`NamedWorkerRequest`, `ChatTaskLookup`, `ChatTaskClose.requested`) is refused with "This reads as a request for the chat ... Clear the target to send it to the chat."
- The task name is in the composer's prompt while a pill is set ("Answer <title>"; `AnswerPrompt`, read by Shell.swift's one `PillComposer` prompt).
- N4: a `notice` that is not a string drops only that notice (`TaskNoticeName`), tested.
- N5: tests drive `AnswerPress.at` (the decision `sendPending` makes) and `AnswerVisibility` directly.

Measured (tap-to-answer, the only mode): 44 frozen cases (F01 to F27 expectations rewritten for a pill set only by Answer; F28 to F38 and F39 to F44 added before their code ran, including home-agent text with a pill set and the B1 cases). Main: 14 wrong, 0 worker misroutes, 0 of 5 answers. After: 0 wrong, 0 worker or stale routes, 5 of 5 answers. Held-out 7: 0 wrong. 17 mutants, each alone, all killed (M07 chip-takes-pill and M08 no-finished-turn-gate first survived and were killed after adding direct assertions; the frozen set does not cover them because the press and the Answer offer already filter those cases).

Still owed: a run against a live job on the mini; screenshots or a UI test of the pill and notices; the thread record and "Answered" notice of section 4.4 (no record-only verb on the mini). ChatView's `answerOnTop` itself is covered by reading, not by a test.

## Fix round 2, 2026-12-16

Deep review of b60210a: B1 closed, no pill without a tap, the home-agent refusal is not a silent drop. One blocking finding (T1, tests only) and two cheap ones.

- T1: in fix round 1, F24, F25, H02, H04, H06 and H07 lost their tap with the automatic pill, so they never reached `AnswerRoute.decide`, and a mutant dropping the single-match, archived and task-text guards passed. Each case has its `.choose` back and expects `.refused` again, and `testAnswerCarriesTheCheckedTextAndTheFreshJob` checks each guard alone. Mutants R1 (no `found.count == 1`), R2 (no `job.archivedAt == nil` in `decide`) and R3 (no `job.task == task` in `AnswerPill.names`) are each killed alone.
- N1: `answerOnTop` no longer reads the scene phase, so the app switcher, Notification Centre or Face ID mid-draft do not mark the typing as out of view. A tap on Answer in view (`chooseAnswer`, now only while on top) calls `AnswerVisibility.tapped()`, which puts the pill in view for what is in the box. New frozen case F45 and a unit assertion.
- N3: the refusal reads "This reads like a request for the home agent. Nothing was sent. Clear the target to send it there, or reword it as an answer to <title>."
- N2 (shell sheets and the open drawer are not part of `answerOnTop`) is left as a noted gap.

Measured: 45 frozen cases, main 17 wrong (0 worker misroutes, 0 of 6 answers), after 0 wrong, 0 worker or stale routes, 6 of 6 answers. Held-out 7: 0 wrong. 21 mutants (M01 to M17, R1 to R3, M18 tap-does-not-reset), each alone, all killed.

Sign-off, 2026-12-16. Builder: Opus 5.5 (Default, board tier), effort medium, branch row-128-build: f6907a5, fix round 1 b60210a, fix round 2 fd3ba9c (one resume after a session restart). Deep review: Fable 5.2, effort high: blocking B1 at f6907a5 (a send typed off the root chat answered a task); blocking T1 at b60210a (six cases lost their tap); verified non-blocking at fd3ba9c. Owner decision 2026-12-16 04:00 EST: the pill appears only after a tap on Answer. Frozen 45 cases: main 17 wrong -> 0; answers 6/6; held-out 7: 0 wrong; 21 mutants killed. test-weakening.py: none. Open: ChatView wiring verified by reading only; screenshots of design 10.2 owed to the owner's phone review; shell sheets and the open drawer not in answerOnTop; no live job run; section 4.4 thread record not built.
