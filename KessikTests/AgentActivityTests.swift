import SwiftUI
import XCTest
@testable import Kessik

/// The agent activity view of item 95 (Kessik Home only): the state line, the missing-field rule,
/// the terminal link and that the view starts nothing.
@MainActor
final class AgentActivityTests: XCTestCase {
    private let updated = "2026-12-10T10:00:00-05:00"

    private var now: Date {
        ISO8601DateFormatter().date(from: "2026-12-10T10:04:30-05:00")!
    }

    private func line(_ status: String, updatedAt: String? = nil) -> String {
        AgentActivity(status: status, updatedAt: updatedAt).stateLine(now: now)
    }

    func testEachStateDrawsItsWordAndHowLongAgo() {
        XCTAssertEqual(line("proposed", updatedAt: updated), "Ready to start")
        XCTAssertEqual(line("rejected", updatedAt: updated), "Declined")
        XCTAssertEqual(line("approved", updatedAt: updated), "Starting, 4 min ago")
        XCTAssertEqual(line("started", updatedAt: updated), "Working, 4 min ago")
        XCTAssertEqual(line("waiting", updatedAt: updated), "Needs you, 4 min ago")
        XCTAssertEqual(line("finished", updatedAt: updated), "Done, 4 min ago")
        XCTAssertEqual(line("failed", updatedAt: updated), "Could not start, 4 min ago")
    }

    func testAgoUsesTheLargestWholeUnit() {
        let base = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertEqual(AgentActivity.ago(base, now: base.addingTimeInterval(20)), "just now")
        XCTAssertEqual(AgentActivity.ago(base, now: base.addingTimeInterval(125)), "2 min ago")
        XCTAssertEqual(AgentActivity.ago(base, now: base.addingTimeInterval(7300)), "2 h ago")
        XCTAssertEqual(AgentActivity.ago(base, now: base.addingTimeInterval(200_000)), "2 d ago")
        XCTAssertEqual(AgentActivity.ago(base, now: base.addingTimeInterval(-50)), "just now",
                       "a clock that runs behind never shows a negative time")
    }

    func testAMissingFieldDrawsNothing() {
        // No time: the line is the word alone. An unreadable time is the same as no time.
        XCTAssertEqual(line("started"), "Working")
        XCTAssertEqual(line("started", updatedAt: "yesterday"), "Working")
        // No step: no step line. Empty or blank text is no step.
        XCTAssertNil(AgentActivity(status: "started").step)
        XCTAssertNil(AgentActivity(status: "started", currentStep: "").step)
        XCTAssertNil(AgentActivity(status: "started", currentStep: "  \n").step)
        XCTAssertEqual(AgentActivity(status: "started", currentStep: " Editing the settings page ").step,
                       "Editing the settings page")
    }

    func testTheTerminalLinkShowsOnlyWithASession() {
        XCTAssertFalse(AgentActivity(status: "started").hasSession)
        XCTAssertFalse(AgentActivity(status: "started", session: "").hasSession)
        XCTAssertTrue(AgentActivity(status: "started", session: "job-7").hasSession)
        let job = Assistant.Job(id: 7, session: "job-7", repo: "notes-app", path: "/tmp/repo", tier: "Mechanical",
                                model: "sonnet", task: "Tidy the page", status: "started", lastEvent: "Reading",
                                updatedAt: updated, archivedAt: nil)
        XCTAssertTrue(AgentActivity(job: job).hasSession)
        XCTAssertEqual(AgentActivity(job: job).step, "Reading")
        // A card has no session field, so the card never offers the link.
        let card = Assistant.Card(id: 7, repo: "notes-app", path: "/tmp/repo", tier: "Mechanical",
                                  task: "Tidy the page", warnings: [], status: "started", lastEvent: nil)
        XCTAssertFalse(AgentActivity(card: card).hasSession)
        XCTAssertEqual(AgentActivity(card: card).place, "notes-app")
    }

    /// The view has one closure, the terminal link. Building and drawing it, in either form, calls
    /// nothing; nothing in it starts, approves or pushes a job.
    /// Drawing the view in either form calls nothing. The view can start, approve or push nothing:
    /// its only action input is the terminal closure, and this test shows that drawing does not call it.
    func testDrawingTheViewCallsNothing() {
        var calls = 0
        for form in [AgentActivityView.Form.full, .compact] {
            let view = AgentActivityView(activity: AgentActivity(status: "waiting", currentStep: "Asking a question",
                                                                 updatedAt: updated, place: "notes-app",
                                                                 session: "job-7"),
                                         form: form, onOpenTerminal: { calls += 1 })
            let host = UIHostingController(rootView: view)
            host.view.frame = CGRect(x: 0, y: 0, width: 360, height: 200)
            host.view.layoutIfNeeded()
        }
        XCTAssertEqual(calls, 0)
    }

    func testTheCardUsesTheLookOfItsStatus() {
        for status in ["proposed", "approved", "started", "waiting", "finished", "failed", "rejected"] {
            XCTAssertEqual(AgentActivity(status: status).look, JobLook(status: status), status)
        }
    }
}
