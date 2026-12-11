import XCTest
@testable import Kessik

/// The new task UI, phase 1 (item 126): the state mapping, the title cut, the chat rows, the
/// Today list, the groups, the seen record and the four task verbs.
@MainActor
final class TaskUITests: XCTestCase {
    private func job(_ status: String, id: Int = 7, repo: String = "demo-app", task: String = "Fix the sort order",
                     event: String? = nil, updatedAt: String = "2026-12-10T10:00:00Z") -> Assistant.Job {
        Assistant.Job(id: id, session: "job-\(id)", repo: repo, path: "/work/\(repo)", tier: "Default",
                      model: "opus", task: task, status: status, lastEvent: event, updatedAt: updatedAt, archivedAt: nil)
    }

    private func card(_ status: String, id: Int = 7) -> Assistant.Card {
        Assistant.Card(id: id, repo: "demo-app", path: "/work/demo-app", tier: "Default",
                       task: "Fix the sort order", warnings: [], status: status, lastEvent: nil)
    }

    private func message(_ id: Int, card: Assistant.Card? = nil, role: String = "assistant") -> Assistant.Message {
        Assistant.Message(id: id, role: role, text: card == nil ? "Hello" : "", cardId: card?.id,
                          createdAt: "2026-12-10T10:00:00Z", card: card)
    }

    private func note(_ id: Int, done: Bool = false, due: String? = nil, repo: String? = nil,
                      created: String = "2026-12-10T09:00:00Z", finished: String? = nil) -> Assistant.Task {
        Assistant.Task(id: id, title: "Note \(id)", repo: repo, due: due, done: done, createdAt: created, finishedAt: finished)
    }

    // MARK: TaskLook

    func testEveryJobStatusMapsToItsState() {
        XCTAssertEqual(TaskLook(jobStatus: "approved")?.state, .working)
        XCTAssertEqual(TaskLook(jobStatus: "started")?.state, .working)
        XCTAssertEqual(TaskLook(jobStatus: "waiting")?.state, .needsInput)
        XCTAssertEqual(TaskLook(jobStatus: "finished")?.state, .ready)
        XCTAssertEqual(TaskLook(jobStatus: "failed")?.state, .failed)
        XCTAssertEqual(TaskLook(jobStatus: "waiting")?.word, "Needs input")
        XCTAssertEqual(TaskLook(jobStatus: "finished")?.word, "Ready for review")
        XCTAssertEqual(TaskLook(jobStatus: "failed")?.word, "Could not finish")
        XCTAssertEqual(TaskLook(jobStatus: "started")?.word, "Working")
    }

    /// A waiting job asks something only when its last event is `needs`. After `stop` it finished its
    /// turn: "Your turn", no warning color, no chat line, and the step "Finished its turn" in place of
    /// "Waiting for your answer in the terminal".
    func testAWaitingJobThatFinishedItsTurnIsYourTurn() {
        XCTAssertEqual(TaskLook(jobStatus: "waiting", lastEvent: "needs")?.state, .needsInput)
        XCTAssertEqual(TaskLook(jobStatus: "waiting", lastEvent: "stop")?.state, .yourTurn)
        XCTAssertEqual(TaskLook(jobStatus: "waiting", lastEvent: "stop")?.word, "Your turn")
        XCTAssertEqual(TaskLook(jobStatus: "waiting", lastEvent: "stop")?.showsInChat, false)
        // A missing or other event never hides a question.
        XCTAssertEqual(TaskLook(jobStatus: "waiting", lastEvent: nil)?.state, .needsInput)
        XCTAssertEqual(TaskLook(jobStatus: "waiting", lastEvent: "working")?.state, .needsInput)
        // Only a waiting job can be "your turn".
        XCTAssertEqual(TaskLook(jobStatus: "started", lastEvent: "stop")?.state, .working)

        let finished = TaskItem(job: job("waiting", event: "stop"))
        XCTAssertEqual(finished?.look.state, .yourTurn)
        XCTAssertEqual(finished?.activity.look.stage, .yourTurn)
        XCTAssertEqual(finished?.activity.look.word, "Your turn")
        XCTAssertEqual(finished?.activity.step, "Finished its turn")
        XCTAssertEqual(finished?.session, "job-7")
        XCTAssertTrue(TaskScope.today.includes(finished!, now: Date()))

        let asks = TaskItem(job: job("waiting", event: "needs"))
        XCTAssertEqual(asks?.look.state, .needsInput)
        XCTAssertEqual(asks?.activity.look.stage, .waiting)
        XCTAssertEqual(asks?.activity.step, AgentActivity.waitingLine)
    }

    #if KESSIK_HOME
    func testTheTasksBadgeCountsOnlyJobsThatAsk() {
        let jobs = [job("waiting", id: 1, event: "needs"), job("waiting", id: 2, event: "stop"), job("started", id: 3)]
        XCTAssertEqual(ShellTaskBadge.waiting(jobs), 1)
    }
    #endif

    func testTheJobCardLookUsesTheLastEvent() {
        XCTAssertEqual(JobLook(status: "waiting").stage, .waiting)
        XCTAssertEqual(JobLook(status: "waiting", lastEvent: "needs").stage, .waiting)
        XCTAssertEqual(JobLook(status: "waiting", lastEvent: "stop").stage, .yourTurn)
        XCTAssertEqual(JobLook(status: "waiting", lastEvent: "stop").word, "Your turn")
        XCTAssertEqual(JobLook(status: "finished", lastEvent: "stop").stage, .done)
        // A question read from the pane wins over a stop event.
        let asked = AgentActivity(status: "waiting", currentStep: "stop", question: "Job 7 asks: Run the tests?")
        XCTAssertEqual(asked.look.stage, .waiting)
        XCTAssertEqual(AgentActivity(status: "waiting", currentStep: "stop").look.stage, .yourTurn)
        XCTAssertTrue(JobFollow.follows(status: "waiting"))
    }

    func testProposedAndRejectedAreNotTasks() {
        XCTAssertNil(TaskLook(jobStatus: "proposed"))
        XCTAssertNil(TaskLook(jobStatus: "rejected"))
        XCTAssertNil(TaskLook(jobStatus: "something-new"))
        XCTAssertNil(TaskItem(job: job("proposed")))
        XCTAssertNil(TaskItem(job: job("rejected")))
        XCTAssertNil(TaskItem(card: card("proposed")))
        XCTAssertNil(TaskItem(card: card("rejected")))
    }

    func testANoteIsThePlainCheckCircle() {
        XCTAssertEqual(TaskLook(noteDone: false).state, .note)
        XCTAssertNil(TaskLook(noteDone: false).word)
        XCTAssertEqual(TaskLook(noteDone: true).word, "Done")
    }

    func testOnlyNeedsInputAndCouldNotFinishShowTheirWordInTheChat() {
        let shown = ["approved", "started", "waiting", "finished", "failed"].filter { TaskLook(jobStatus: $0)!.showsInChat }
        XCTAssertEqual(shown, ["waiting", "failed"])
    }

    func testTheTitleIsTheFirstLineCutAt80Characters() {
        XCTAssertEqual(TaskLook.title("\n  Fix the list  \nThen the tests"), "Fix the list")
        let long = String(repeating: "a", count: 120)
        XCTAssertEqual(TaskLook.title(long).count, 80)
        XCTAssertEqual(TaskLook.title(String(repeating: "b", count: 80)).count, 80)
        XCTAssertEqual(TaskLook.title(""), "")
    }

    func testTheAgeIsShort() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertEqual(TaskLook.age(now.addingTimeInterval(-20), now: now), "now")
        XCTAssertEqual(TaskLook.age(now.addingTimeInterval(-60), now: now), "1m")
        XCTAssertEqual(TaskLook.age(now.addingTimeInterval(-5 * 3600), now: now), "5h")
        XCTAssertEqual(TaskLook.age(now.addingTimeInterval(-3 * 86_400), now: now), "3d")
        XCTAssertEqual(TaskLook.age(now.addingTimeInterval(60), now: now), "now")
    }

    func testTheEventLineNamesTheHookKinds() {
        XCTAssertEqual(TaskLook.eventLine("needs"), "Waits for your answer")
        XCTAssertEqual(TaskLook.eventLine("stop"), "Finished its turn")
        XCTAssertEqual(TaskLook.eventLine("start failed: tmux"), "Could not start")
        XCTAssertEqual(TaskLook.eventLine("Ran the tests"), "Ran the tests")
        XCTAssertNil(TaskLook.eventLine("  "))
        XCTAssertNil(TaskLook.eventLine(nil))
    }

    // MARK: TaskItem

    func testTheJobOfACardWinsOverTheCard() {
        let item = TaskItem(card: card("started"), job: job("waiting"))
        XCTAssertEqual(item?.look.state, .needsInput)
        XCTAssertEqual(item?.session, "job-7")
        // Another job's data never changes the card.
        XCTAssertEqual(TaskItem(card: card("started"), job: job("waiting", id: 8))?.look.state, .working)
    }

    func testASessionOnlyWhileTheJobRunsOrWaits() {
        XCTAssertEqual(TaskItem(job: job("started"))?.session, "job-7")
        XCTAssertEqual(TaskItem(job: job("waiting"))?.session, "job-7")
        XCTAssertNil(TaskItem(job: job("finished"))?.session)
        XCTAssertNil(TaskItem(job: job("failed"))?.session)
        XCTAssertEqual(TaskItem(card: card("started"))?.session, "job-7")
        XCTAssertNil(TaskItem(card: card("finished"))?.session)
    }

    // MARK: Chat rows

    func testAProposedCardStillDrawsTheFullCardWithItsButtons() {
        let proposed = message(3, card: card("proposed"))
        XCTAssertFalse(TaskChatRow.isTaskLine(proposed))
        XCTAssertEqual(TaskChatRow.rows([proposed]), [.message(proposed)])
        // The full card of a proposed job is the stage with the approve buttons.
        XCTAssertEqual(JobLook(status: "proposed").stage, .needsOK)
        XCTAssertFalse(JobActivityTarget.opensSheet(forCardStatus: "proposed"))
    }

    func testARejectedCardKeepsItsLook() {
        let rejected = message(3, card: card("rejected"))
        XCTAssertEqual(TaskChatRow.rows([rejected]), [.message(rejected)])
    }

    func testAStartedCardDrawsALine() {
        for status in ["approved", "started", "waiting", "finished", "failed"] {
            let m = message(3, card: card(status))
            XCTAssertEqual(TaskChatRow.rows([m]), [.tasks([m])], status)
        }
    }

    func testConsecutiveTaskLinesMakeOneList() {
        let a = message(1, role: "user")
        let b = message(2, card: card("started", id: 10))
        let c = message(3, card: card("waiting", id: 11))
        let d = message(4, card: card("proposed", id: 12))
        let e = message(5, card: card("finished", id: 13))
        let rows = TaskChatRow.rows([a, b, c, d, e])
        XCTAssertEqual(rows, [.message(a), .tasks([b, c]), .message(d), .tasks([e])])
        // A row's id is its last message, so the scroll to the newest message finds it.
        XCTAssertEqual(rows.map(\.id), [1, 3, 4, 5])
    }

    // MARK: Today, groups

    func testTodayHasRunningJobsChangedJobsAndOpenNotesDueNow() {
        let now = TaskItem.parse("2026-12-10T15:00:00Z")!
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        func today(_ item: TaskItem?) -> Bool { TaskScope.today.includes(item!, now: now, calendar: calendar) }

        XCTAssertTrue(today(TaskItem(job: job("started", updatedAt: "2026-12-01T10:00:00Z"))))
        XCTAssertTrue(today(TaskItem(job: job("waiting", updatedAt: "2026-12-01T10:00:00Z"))))
        XCTAssertTrue(today(TaskItem(job: job("finished", updatedAt: "2026-12-10T08:00:00Z"))))
        XCTAssertFalse(today(TaskItem(job: job("finished", updatedAt: "2026-12-09T08:00:00Z"))))
        XCTAssertTrue(today(TaskItem(note: note(1))))
        XCTAssertTrue(today(TaskItem(note: note(2, due: "2026-12-10"))))
        XCTAssertTrue(today(TaskItem(note: note(3, due: "2026-12-01"))))
        XCTAssertFalse(today(TaskItem(note: note(4, due: "2026-12-11"))))
        XCTAssertTrue(today(TaskItem(note: note(5, done: true, finished: "2026-12-10T09:00:00Z"))))
        XCTAssertFalse(today(TaskItem(note: note(6, done: true, finished: "2026-12-08T09:00:00Z"))))
        XCTAssertTrue(TaskScope.all.includes(TaskItem(note: note(4, due: "2026-12-11")), now: now, calendar: calendar))
    }

    func testGroupsAreByRepoWithYourTasksLastAndNeedsInputFirst() {
        let items = [
            TaskItem(job: job("started", id: 1, repo: "alpha", updatedAt: "2026-12-10T10:00:00Z"))!,
            TaskItem(job: job("waiting", id: 2, repo: "alpha", updatedAt: "2026-12-10T09:00:00Z"))!,
            TaskItem(job: job("finished", id: 3, repo: "beta", updatedAt: "2026-12-10T11:00:00Z"))!,
            TaskItem(note: note(4)),
            TaskItem(note: note(5, repo: "alpha")),
        ]
        let groups = TaskGroup.make(items)
        XCTAssertEqual(groups.map(\.name), ["beta", "alpha", TaskGroup.ownName])
        XCTAssertEqual(groups[1].items.map(\.kind), [.job(2), .job(1), .note(5)])
        XCTAssertEqual(groups[2].items.map(\.kind), [.note(4)])
    }

    // MARK: Seen record

    func testTheNewCountComesOnlyFromTheSeenRecord() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "TaskUITests"))
        defaults.removePersistentDomain(forName: "TaskUITests")
        let mac = UUID()
        // No record: nothing to count, and a jobs list makes none.
        TaskSeenStore.observe([job("started", updatedAt: "t1")], mac: mac, defaults: defaults)
        XCTAssertNil(TaskSeenStore.record(mac: mac, job: 7, defaults: defaults))
        XCTAssertEqual(TaskSeenStore.open(mac: mac, job: 7, updatedAt: "t1", defaults: defaults), 0)
        // Two changes seen since the open count two; a repeat counts once.
        TaskSeenStore.observe([job("waiting", updatedAt: "t2")], mac: mac, defaults: defaults)
        TaskSeenStore.observe([job("waiting", updatedAt: "t2")], mac: mac, defaults: defaults)
        TaskSeenStore.observe([job("finished", updatedAt: "t3")], mac: mac, defaults: defaults)
        XCTAssertEqual(TaskSeenStore.record(mac: mac, job: 7, defaults: defaults)?.newCount, 2)
        XCTAssertEqual(TaskSeenStore.open(mac: mac, job: 7, updatedAt: "t3", defaults: defaults), 2)
        // Open again with no change: nothing new.
        XCTAssertEqual(TaskSeenStore.open(mac: mac, job: 7, updatedAt: "t3", defaults: defaults), 0)
        // Another Mac keeps its own record.
        XCTAssertNil(TaskSeenStore.record(mac: UUID(), job: 7, defaults: defaults))
        defaults.removePersistentDomain(forName: "TaskUITests")
    }

    // MARK: Verbs and decoding

    func testTheFourTaskVerbsAreAllowed() throws {
        for verb in ["tasks", "task-add", "task-finish", "task-del"] {
            XCTAssertTrue(AssistantRequest.verbs.contains(verb), verb)
        }
        XCTAssertEqual(try AssistantRequest.line("task-finish", [4]), "task-finish 4")
        XCTAssertTrue(try AssistantRequest.line("task-add", payload: ["title": "Buy milk"]).hasPrefix("task-add "))
        XCTAssertFalse(AssistantRequest.verbs.contains("task-edit"), "Phase 1 does not rename or move a task")
    }

    func testATaskDecodesFromTheMini() throws {
        let json = """
        {"tasks": [{"id": 3, "title": "Renew the registration", "repo": null, "repo_listed": null,
                    "due": "2026-12-31", "done": false, "channel": null,
                    "created_at": "2026-12-10T09:00:00-05:00", "finished_at": null}]}
        """
        let reply = try Assistant.decoder().decode(AssistantReply.Tasks.self, from: Data(json.utf8))
        XCTAssertEqual(reply.tasks.first?.title, "Renew the registration")
        XCTAssertEqual(reply.tasks.first?.due, "2026-12-31")
        XCTAssertEqual(reply.tasks.first?.done, false)
        let item = TaskItem(note: reply.tasks[0])
        XCTAssertEqual(item.kind, .note(3))
        XCTAssertNil(item.repo)
        XCTAssertNotNil(item.detail)
    }
}
