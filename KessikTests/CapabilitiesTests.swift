import XCTest
@testable import Kessik

/// The agent page (item 131): the rows, the source icons, the fixed rows and the status line.
final class CapabilitiesTests: XCTestCase {
    private func row(_ id: String, state: String = "available", line: String = "A line.",
                     accounts: [String] = [], drift: [String] = []) -> Assistant.Capability {
        Assistant.Capability(id: id, title: id.capitalized, line: line, state: state,
                             accounts: accounts.map { .init(id: $0, name: $0) },
                             actions: [], source: [], drift: drift)
    }

    func testMailSourcesAreEnvelopesAndICloudIsACloudAtMostThree() {
        let mail = row("mail", accounts: ["gmail", "icloud", "work", "school"])
        let symbols = CapabilitiesView.sources(for: mail).map(\.symbol)
        XCTAssertEqual(symbols, ["envelope.fill", "icloud.fill", "envelope.fill"])
    }

    func testKnownRowsGetTheirIconAndUnknownIdsAGenericOne() {
        XCTAssertEqual(CapabilitiesView.sources(for: row("calendar")).map(\.symbol), ["calendar"])
        XCTAssertEqual(CapabilitiesView.sources(for: row("code-jobs")).map(\.symbol), ["apple.terminal.fill"])
        XCTAssertEqual(CapabilitiesView.sources(for: row("something-new")).map(\.symbol), ["square.grid.2x2.fill"])
    }

    func testTheRowWithReposShowsACountNotChips() {
        let boards = row("boards", accounts: (1...14).map { "repo-\($0)" })
        XCTAssertTrue(CapabilitiesView.isProjects(boards))
        XCTAssertFalse(CapabilitiesView.isProjects(row("code-jobs")))
        XCTAssertFalse(CapabilitiesView.isProjects(row("mail", accounts: ["gmail"])))
        XCTAssertEqual(CapabilitiesView.projectCount(14), "14 projects")
        XCTAssertEqual(CapabilitiesView.projectCount(1), "1 project")
        XCTAssertTrue(CapabilitiesView.spoken(boards).contains("14 projects"))
    }

    func testFixedRowsHideTheMinisRowsUnlessTheyReportDrift() {
        let rows = [row("mail"), row("payments", state: "not built yet", line: "Cannot spend money."),
                    row("sign-in", state: "not built yet", drift: ["a tool may sign in"]), row("unknown-id")]
        XCTAssertEqual(CapabilitiesView.visibleRows(rows).map(\.id), ["mail", "sign-in", "unknown-id"])
        XCTAssertEqual(CapabilitiesView.neverRows.map(\.title), ["Payments", "Passwords"])
        let payments = CapabilitiesView.neverRows[0]
        XCTAssertEqual(CapabilitiesView.reason(for: payments, in: rows), "Cannot spend money.")
        XCTAssertEqual(CapabilitiesView.reason(for: payments, in: []), "No tool for this exists.")
    }

    func testVoiceOverReadsTitleLineThenSources() {
        let mail = row("mail", line: "Reads your mail.", accounts: ["gmail", "icloud"])
        XCTAssertEqual(CapabilitiesView.spoken(mail), "Mail. Reads your mail. Sources: gmail, icloud")
        let later = row("messages", state: "not built yet", line: "Cannot read your messages yet.")
        XCTAssertTrue(CapabilitiesView.spoken(later).hasSuffix("Not built yet"))
    }

    func testStatusLineMergesTheConnectionAndTheModels() {
        XCTAssertEqual(CapabilitiesView.statusText(.connected, health: nil), "The Mac answers.")
        XCTAssertEqual(CapabilitiesView.modelsText(primary: true, router: true), "Local models ready.")
        XCTAssertEqual(CapabilitiesView.modelsText(primary: true, router: false), "Local router model down.")
        XCTAssertEqual(CapabilitiesView.modelsText(primary: false, router: false), "Local models down.")
    }

    func testTheTasksBadgeCountsOnlyJobsThatWaitAndOnlyOnTasks() {
        let jobs = TaskSamples.jobs
        // A waiting job that only finished its turn (last event stop) does not need the owner.
        let waiting = jobs.filter { $0.status == "waiting" && $0.lastEvent != "stop" }.count
        XCTAssertLessThan(waiting, jobs.filter { $0.status == "waiting" }.count)
        XCTAssertGreaterThan(waiting, 0)
        XCTAssertEqual(ShellTaskBadge.waiting(jobs), waiting)
        XCTAssertEqual(ShellTaskBadge.waiting([]), 0)
        XCTAssertEqual(ShellTaskBadge.count(for: .tasks, waiting: 3), 3)
        XCTAssertEqual(ShellTaskBadge.count(for: .chat, waiting: 3), 0)
        XCTAssertEqual(ShellTaskBadge.count(for: .work, waiting: 3), 0)
    }

    func testTheCentreButtonNamesTheAgentAndKeepsTheConnectionState() {
        XCTAssertEqual(ShellStatusTone.centreLabel(.connected), "Kessik, Connected to your Mac")
        XCTAssertEqual(ShellStatusTone.centreLabel(.needsLogin), "Kessik, Your Mac needs a login")
        XCTAssertEqual(ShellStatusTone.centreLabel(.macNotAnswering), "Kessik, Mac offline")
    }

    func testThePrivacyLineNamesNoPerson() {
        XCTAssertEqual(CapabilitiesView.privacyLine, "Health records, passwords and messages stay on your Mac mini.")
    }
}
