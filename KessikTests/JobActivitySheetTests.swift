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
