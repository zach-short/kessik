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
