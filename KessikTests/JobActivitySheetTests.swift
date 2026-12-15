import XCTest
@testable import Kessik

/// What a tap on a job opens (item 104): the activity sheet, with the terminal link only for a
/// running or waiting job that has a session.
@MainActor
final class JobActivitySheetTests: XCTestCase {
    private func job(_ status: String) -> Assistant.Job {
        Assistant.Job(id: 7, session: "job-7", repo: "demo-app", path: "/work/demo-app", tier: "2",
                      model: "sonnet", task: "Fix the sort order", status: status, lastEvent: nil,
                      updatedAt: "2026-12-10T10:00:00Z", archivedAt: nil)
    }

    private func card(_ status: String) -> Assistant.Card {
        Assistant.Card(id: 7, repo: "demo-app", path: "/work/demo-app", tier: "2",
                       task: "Fix the sort order", warnings: [], status: status, lastEvent: nil)
    }

    func testTheTerminalLinkShowsForARunningOrWaitingJobWithASession() {
        for status in ["started", "waiting"] {
            let target = JobActivityTarget(job: job(status))
            XCTAssertTrue(target.activity.hasSession, status)
            XCTAssertEqual(target.terminal?.tmuxName, "job-7", status)
        }
    }

    func testNoTerminalLinkForAFinishedFailedOrNotStartedJob() {
        for status in ["finished", "failed", "approved", "rejected", "proposed"] {
            let target = JobActivityTarget(job: job(status))
            XCTAssertFalse(target.activity.hasSession, status)
            XCTAssertNil(target.terminal, status)
        }
    }

    func testNoTerminalLinkWhenTheJobHasNoSessionName() {
        var running = job("started")
        running.session = ""
        XCTAssertNil(JobActivityTarget(job: running).terminal)
    }

    func testAJobCardTargetNamesTheSessionOnlyWhileTheJobRuns() {
        XCTAssertEqual(JobActivityTarget(card: card("started")).terminal?.tmuxName, "job-7")
        XCTAssertEqual(JobActivityTarget(card: card("waiting")).terminal?.tmuxName, "job-7")
        XCTAssertNil(JobActivityTarget(card: card("finished")).terminal)
        XCTAssertNil(JobActivityTarget(card: card("failed")).terminal)
    }

    func testATapIsATargetValueNotALaunch() {
        // A tap builds the sheet's target. It carries the job and its activity; a terminal
        // launch exists only as a value the sheet's link reads.
        let target = JobActivityTarget(job: job("started"))
        XCTAssertEqual(target.id, 7)
        XCTAssertEqual(target.title, "demo-app")
        XCTAssertEqual(target.activity.look.stage, .working)
    }

    func testAProposedOrDeclinedCardOpensNoSheet() {
        XCTAssertFalse(JobActivityTarget.opensSheet(forCardStatus: "proposed"))
        XCTAssertFalse(JobActivityTarget.opensSheet(forCardStatus: "rejected"))
        for status in ["approved", "started", "waiting", "finished", "failed"] {
            XCTAssertTrue(JobActivityTarget.opensSheet(forCardStatus: status), status)
        }
    }
}


@MainActor
final class TaskQuestionTests: XCTestCase {
    private let reply = """
    ⏺ Which view should open?
    1. The project
       summary
    2. The list
    3. Another view
    ✻ Cooked for 31s
    ───────────────────────────
    """
    private let setup = """
    Teach auto mode about your environment?
    ❯ Also scan shell history   on
    Also scan your other repos  off
    Continue
    space to toggle · esc to cancel
    """

    func testSetupAndQuestionStaySeparate() throws {
        let pane = reply + "\n" + setup
        let question = try XCTUnwrap(TaskQuestion.read(pane))
        XCTAssertEqual(question.title, "Which view should open?")
        XCTAssertEqual(question.options, ["The project summary", "The list", "Another view"])
        XCTAssertTrue(question.setup)
        XCTAssertEqual(JobReply.classify(pane).state, .unknown)
        XCTAssertNil(JobAsk(screen: pane))
        XCTAssertFalse(ClaudeSetup.visible([ClaudeSetup.title]))
        XCTAssertFalse(ClaudeSetup.visible((setup + "\nNew reply\n❯ ").components(separatedBy: "\n")))
        XCTAssertTrue(TaskQuestion.read(setup)?.setup == true)
    }

    func testNumberedTextCannotSendKeysOrOverrideMenu() {
        XCTAssertEqual(TaskQuestion.read(reply)?.options.count, 3)
        XCTAssertNil(TaskQuestion.read("⏺ All done.\n1. Item\n2. Other"))
        XCTAssertNil(TaskQuestion.read("❯ Which one?\n1. First\n2. Second"))
        let menu = "Allow this edit?\n❯ 1. Yes\n  2. No\nEsc to cancel"
        XCTAssertTrue(TaskQuestion.read(menu)?.permission == true)
        XCTAssertNil(TaskQuestion.read("What next?\n1. Only one"))
    }

    func testReaderPreservesFailureAndReply() {
        let rows = [ReaderBlock(id: "a", kind: .tool, text: "a"), ReaderBlock(id: "b", kind: .tool, text: "b"),
                    ReaderBlock(id: "c", kind: .tool, text: "c", failed: true),
                    ReaderBlock(id: "d", kind: .reply, text: "Question?")]
        let groups = ReaderGroup.make(rows)
        XCTAssertEqual(groups.map(\.id), ["a", "c", "d"])
        XCTAssertEqual(groups.flatMap(\.blocks), rows)
    }
}

@MainActor
final class TaskDiscussionTests: XCTestCase {
    private func discussion() -> TaskDiscussion {
        let card = Assistant.Card(id: 7, repo: "demo", path: "/work/demo", tier: "2",
                                  task: "Check sorting", warnings: [], status: "started", lastEvent: nil)
        return TaskDiscussion(account: AssistantListAccount(nil, "agent"), target: JobActivityTarget(card: card))
    }

    func testDraftDoesNotFollowAnotherTaskOrLogin() {
        let chat = discussion()
        chat.draft = "Private question"
        var target = JobActivityTarget(card: .init(id: 7, repo: "demo", path: "/work/demo", tier: "2",
                                                   task: "Check sorting", warnings: [], status: "waiting", lastEvent: "needs"))
        XCTAssertTrue(chat.matches(target, account: chat.account))
        XCTAssertFalse(chat.matches(target, account: AssistantListAccount(nil, "different")))
        target.id = 8
        XCTAssertFalse(chat.matches(target, account: chat.account))
        target.id = chat.job
        target.task = "Unrelated"
        XCTAssertFalse(chat.matches(target, account: chat.account))
        target.task = chat.task
        target.title = "other"
        XCTAssertFalse(chat.matches(target, account: chat.account))
    }

    func testDoubleTapCannotQueueASecondQuestion() async throws {
        let chat = discussion()
        let first = try XCTUnwrap(TaskDiscussion.Question("Progress?"))
        let second = try XCTUnwrap(TaskDiscussion.Question("And now?"))
        await chat.run(nil, isCurrent: { true }) { _ in .init(job: 7, repo: "demo", turns: []) }
        await chat.run(first, isCurrent: { true }) { _ in
            await chat.run(second, isCurrent: { true }) { _ in
                XCTFail("A second request started")
                throw CancellationError()
            }
            let turn = TaskDiscussion.Turn(requestId: first.id, question: first.text, answer: "Started.")
            return .init(job: 7, repo: "demo", turns: [turn])
        }
        XCTAssertEqual(chat.turns?.map(\.id), [first.id])
    }

    func testOnlyAsksAboutTheSelectedTask() throws {
        let chat = discussion()
        let question = try XCTUnwrap(TaskDiscussion.Question("  Did it finish?\n"))
        let history = chat.payload(nil)
        XCTAssertEqual(Set(history.keys), ["job", "repo"])
        XCTAssertEqual(history["job"] as? Int, 7)
        XCTAssertEqual(history["repo"] as? String, "demo")
        let request = chat.payload(question)
        XCTAssertEqual(Set(request.keys), ["job", "repo", "question", "request_id"])
        XCTAssertEqual(request["question"] as? String, "Did it finish?")
        XCTAssertEqual(request["request_id"] as? String, question.id.uuidString)
        let line = try AssistantRequest.line("task-ask", payload: request)
        XCTAssertTrue(line.hasPrefix("task-ask "))
        XCTAssertEqual(line.split(separator: " ").count, 2)
        XCTAssertFalse(line.contains("finish"))
        XCTAssertNil(TaskDiscussion.Question(" \n"))
        let limit = String(repeating: "a\u{0301}", count: 500)
        XCTAssertNotNil(TaskDiscussion.Question(limit))
        XCTAssertNil(TaskDiscussion.Question(limit + "a"))
    }

    func testDecodesOldAndNewStatusSnapshots() throws {
        let json = """
            {"ok":true,"repo":"demo","job":7,"turns":[
            {"request_id":"780caf15-fcda-420a-891e-e1d337d96e32","question":"Done?","answer":"Working.",
             "observed_at":"2026-12-15T13:59:47+00:00","historical":true},
            {"request_id":"28b02b8d-c969-4992-a2b2-a912184727d7","question":"Now?","answer":"Stopped."}]}
            """
        let answer = try AssistantLink.decode(TaskDiscussion.Reply.self, from: json.replacingOccurrences(of: "\n", with: ""))
        XCTAssertEqual(answer.turns.map(\.answer), ["Working.", "Stopped."])
        XCTAssertEqual(answer.turns.first?.historical, true)
        XCTAssertNotNil(answer.turns.first?.observedAt.flatMap(Assistant.date))
    }

    func testLostAnswerCanRecoverByReadingOrRetryingTheSameRequest() async throws {
        for retry in [false, true] {
            let chat = discussion()
            let question = try XCTUnwrap(TaskDiscussion.Question("What changed?"))
            await chat.run(nil, isCurrent: { true }) { _ in .init(job: 7, repo: "demo", turns: []) }
            await chat.run(question, isCurrent: { true }) { _ in throw CancellationError() }
            XCTAssertEqual(chat.pending, question)
            XCTAssertNotNil(chat.error)
            await chat.run(retry ? chat.pending : nil, isCurrent: { true }) { body in
                XCTAssertEqual(body["request_id"] as? String, retry ? question.id.uuidString : nil)
                let turn = TaskDiscussion.Turn(requestId: question.id, question: question.text, answer: "Started.")
                return .init(job: 7, repo: "demo", turns: [turn])
            }
            XCTAssertNil(chat.pending)
            XCTAssertNil(chat.error)
            XCTAssertEqual(chat.turns?.count, 1)
        }
    }

    func testNoCrossTaskOrLateAccountResponses() async throws {
        let chat = discussion()
        var active = true
        let question = try XCTUnwrap(TaskDiscussion.Question("Any progress?"))
        let turn = TaskDiscussion.Turn(requestId: question.id, question: question.text, answer: "Private result")
        for bad in [TaskDiscussion.Reply(job: 8, repo: "demo", turns: [turn]),
                    .init(job: 7, repo: "other", turns: [turn]),
                    .init(job: 7, repo: "demo", turns: [turn, turn])] {
            await chat.run(nil, isCurrent: { true }) { _ in bad }
            XCTAssertNotNil(chat.error)
            XCTAssertNil(chat.turns)
        }
        await chat.run(nil, isCurrent: { active }) { _ in
            active = false
            return .init(job: 7, repo: "demo", turns: [turn])
        }
        XCTAssertNil(chat.turns)
        await chat.run(nil, isCurrent: { active }) { _ in
            XCTFail("Account changed")
            throw CancellationError()
        }
    }

    func testRejectsMissingOrWrongQuestionReceipt() async throws {
        let chat = discussion()
        let question = try XCTUnwrap(TaskDiscussion.Question("Any progress?"))
        await chat.run(nil, isCurrent: { true }) { _ in .init(job: 7, repo: "demo", turns: []) }
        for bad in [TaskDiscussion.Turn(requestId: question.id, question: "Other text", answer: "Bad"),
                    .init(requestId: UUID(), question: question.text, answer: "Bad")] {
            await chat.run(question, isCurrent: { true }) { _ in
                .init(job: 7, repo: "demo", turns: [bad])
            }
            XCTAssertNotNil(chat.error)
            XCTAssertEqual(chat.turns?.count, 0)
            XCTAssertEqual(chat.pending, question)
        }
    }

    func testOldServerDoesNotFallbackToSendingWork() async {
        let chat = discussion()
        var calls = 0
        await chat.run(nil, isCurrent: { true }) { _ in
            calls += 1
            throw AssistantLink.Refused(message: "ValueError: unknown verb 'task-ask'")
        }
        XCTAssertEqual(calls, 1)
        XCTAssertNil(chat.turns)
        XCTAssertTrue(chat.error?.contains("Update") == true)
    }
}
