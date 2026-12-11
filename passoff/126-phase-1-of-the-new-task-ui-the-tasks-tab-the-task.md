# 126. Phase 1 of the new task UI: the Tasks tab, the task thread and task lines in the chat

*Opened 2026-12-10 from the item 125 scope (`docs/design/primary-thread-and-task-threads-2026-12-10.md`). The owner asked to start the new UI at once.*

**Model: Default (Opus 5.5). Lane BT. Waits on 105 (DONE).**

Your prompt is section 14.2 of `docs/design/primary-thread-and-task-threads-2026-12-10.md`, in full, with sections 4.3, 4.5 and 4.6 as the target layouts. Read it there; it is binding. Item 105 is done.

## Close-out, 2026-12-10

Model: Default (Opus 5.5), equal to the header. Branch `row-126-build`. Item 105 was DONE on `main` at the start.

What changed:

- `Kessik/Features/Assistant/TaskLine.swift` (new): `TaskLook` (approved and started are Working, waiting is Needs input in `Theme.warning`, finished is Ready for review in `Theme.online`, failed is Could not finish in `Theme.danger`, a note is the plain check circle; proposed and rejected give no task), the title cut (first line, 80 characters), the short age ("now", "1m", "5h", "3d"), the event line (the hook kinds `stop`, `needs`, `end`, `started` and `start failed` read as words), `TaskItem` (one row model for a job, a card and a note; the job of a card wins over the card), `TaskScope` (Today and All), `TaskGroup` (by repo, "Your tasks" last, needs input first), `TaskChatRow` (a run of cards past approval becomes one compact list; proposed and rejected keep the full card), the seen record (`TaskSeen`, `TaskSeenStore`, per Mac and job, in the phone's defaults), `TaskRing`, `TaskLine`, `TaskLineList` with "Show tasks", `NeedsInputLine`, and Debug-only samples.
- `Kessik/Features/Assistant/TasksView.swift` (new): the Tasks tab. Large title, search button (filters titles on the phone), Today and All, the group filter `Menu` ("All projects", each repo, "Your tasks"), groups with the repo icon and color of `RepoLook`, a count and a collapse chevron, rows with the ring, title (two lines, five at accessibility sizes), age, and the second line. The add field "Add a task..." (Return calls `task-add`, optimistic row, inline "Try again"). A note's ring calls `task-finish` with an inline Undo for 8 s; a trailing swipe deletes it with an inline Undo for 8 s, and `task-del` goes only when the 8 s end. Loading is `SkeletonRows`; empty and no Mac are `CalmState`.
- `Kessik/Features/Assistant/TaskThreadView.swift` (new): back button, centred pill (icon, title on one line, state word in its color and "N new" from the seen record), the round check for a note only, the request as the first bubble (shown as text, never markdown), the agent activity view of item 95 in a bubble with its "Open the terminal" link, and the reply composer with plus and microphone, shown and off, with the later-update line while the job needs input.
- `Kessik/Features/Assistant/ChatView.swift`: rows go through `TaskChatRow`; a run of cards past approval draws as task lines; the root chat ends with one `NeedsInputLine` per waiting job from the `jobs` list; the jobs list is read on load, refresh and approve; a line opens the thread; "Show tasks" opens the Tasks tab. Approve, reject, edit and `JobStart` are unchanged.
- `Kessik/Features/Assistant/AssistantModels.swift`: `Assistant.Task`, `AssistantReply.Tasks` and `AssistantReply.OneTask`, and the verbs `tasks`, `task-add`, `task-finish` and `task-del`.
- `Kessik/App/Shell.swift`: the `.tasksNotice` route draws `TasksView()` in place of the notice (one line in, two out).
- `KessikTests/TaskUITests.swift` (new, 19 tests) and `project.yml` (the test file in the `KessikTests` excludes and the `KessikHomeTests` includes).

Decisions made in the build:

- The thread opens as a full-screen cover, not a push. A push on the Tasks tab would leave the shell's chat box under the thread's own composer (two fields), and the chat's push path is in `AssistantView.swift`, which this row does not own. The cover has the back button of design 4.5, and item 93 can put its zoom on it.
- The add field is the last row of the list, not pinned to the bottom, because the shell's chat box already sits at the bottom of the Tasks tab.
- The groups are list sections with a header button and a chevron, not `DisclosureGroup`, so that each row keeps its own swipe action.
- "N new" counts the update times the phone saw after the last open of that thread; a job never opened on the phone shows none.

Gates (final code):

- `xcodegen generate`: done.
- `xcodebuild test -scheme 'Kessik Home' ...`: exit 0, 227 tests, 1 skipped, 0 failures, TEST SUCCEEDED.
- `xcodebuild test -scheme Kessik ...`: exit 65, 484 tests, 1 failure, the known `ImageUploadTests.testOtherImagesBecomeJPEG` only. An earlier run of this gate froze its test host in the simulator for 49 minutes and was stopped by the board session; the run again was clean.
- `scripts/check-public.sh`: clean. The personal-words file does not exist on this Mac, so only the generic half ran.

Screenshots, dark and light, default size and AX5, on a separate simulator with the Debug launch arguments `-KessikSampleTasks`, `-KessikSampleTasksEmpty`, `-KessikSampleProposed`, `-KessikSampleOpenTasks`, `-KessikSampleThread` and `-KessikSampleAll`: `row-126-tasks-*` (groups and each state), `row-126-empty-*`, `row-126-thread-*` (needs input), `row-126-chat-*` (three task lines and a needs-input line), `row-126-proposed-*` (the proposed card, unchanged), in the session scratchpad `shots` folder.

Owed:

- The activity view in the thread says "Needs you" (`JobLook.word`, in `HandoffCardView.swift`, item 122) while the pill and the rows say "Needs input". Item 122 or a follow-up row aligns the word.
- The Kessik Home tab badge for tasks that need input is not set (the shell's `badge` is in `Shell.swift`).
- Phase 2 (K 127, K 128): the job's question, inline links, the target pill and the reply send. K 93: the zoom. K 66: Suggested, Hand off, Rename, Move, the collapsed Done group and channel groups.
- A person check on the phone: swipe to delete, finish and Undo, and add with the mini, which the simulator samples do not reach.

Landed 2026-12-11, no audit (UI row, owner direction). Owed: the Needs you / Needs input wording; the Tasks tab badge in Shell.swift (item 131 takes it with the centre button); the owner's phone check of add, finish, Undo and swipe-delete.
