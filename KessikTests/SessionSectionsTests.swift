import XCTest
@testable import Kessik

/// The three groups of the Sessions sheet (item 138): Working, Your turn, then Earlier, newest
/// first in each. Synthetic Macs and sessions only.
final class SessionSectionsTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func mac(_ name: String) -> Host {
        Host(name: name, hostname: "\(name.lowercased()).example.test", username: "user")
    }

    private func entry(_ host: Host, _ name: String, _ state: SessionState,
                       changed: TimeInterval? = nil, created: TimeInterval = -7200) -> SessionEntry {
        var status = SessionStatus(state: state, source: .agentStatus, changed: changed.map { now.addingTimeInterval($0) })
        if state == .unknown { status = .unknown }
        let session = TmuxSession(name: name, path: "/work/\(name)", windows: 1, attached: false,
                                  created: now.addingTimeInterval(created), status: status)
        return SessionEntry(macID: host.id, macName: host.name, session: session)
    }

    private func names(_ list: [SessionEntry]) -> [String] { list.map(\.session.name) }

    func testGroupsAreWorkingYourTurnAndEarlier() {
        let a = mac("Mini")
        var groups = SessionGroups()
        groups.working = [entry(a, "build", .working, changed: -60)]
        groups.needsInput = [entry(a, "ask", .needsInput, changed: -30)]
        groups.yourTurn = [entry(a, "done", .yourTurn, changed: -600), entry(a, "quiet", .unknown)]
        groups.shells = [entry(a, "zsh", .shell)]
        let sections = SessionSections(groups)
        XCTAssertEqual(names(sections.working), ["build"])
        XCTAssertEqual(names(sections.yourTurn), ["ask", "done"])
        XCTAssertEqual(names(sections.earlier).sorted(), ["quiet", "zsh"])
    }

    func testUnknownStateGoesToEarlier() {
        let a = mac("Mini")
        var groups = SessionGroups()
        groups.yourTurn = [entry(a, "quiet", .unknown)]
        let sections = SessionSections(groups)
        XCTAssertTrue(sections.yourTurn.isEmpty)
        XCTAssertEqual(names(sections.earlier), ["quiet"])
    }

    func testNewestFirstAcrossMacs() {
        let a = mac("Mini"), b = mac("Book")
        var groups = SessionGroups()
        groups.working = [entry(a, "old", .working, changed: -3600),
                          entry(b, "new", .working, changed: -10),
                          entry(a, "mid", .working, changed: -300)]
        groups.yourTurn = [entry(a, "stopped", .yourTurn, changed: -900),
                           entry(b, "fresh", .yourTurn, changed: -5)]
        groups.shells = [entry(a, "older", .shell, created: -9000), entry(b, "newer", .shell, created: -100)]
        let sections = SessionSections(groups)
        XCTAssertEqual(names(sections.working), ["new", "mid", "old"])
        XCTAssertEqual(names(sections.yourTurn), ["fresh", "stopped"])
        XCTAssertEqual(names(sections.earlier), ["newer", "older"])
    }

    func testNoChangeTimeSortsByStartAndTiesKeepTheMacOrder() {
        let a = mac("Mini"), b = mac("Book")
        var groups = SessionGroups()
        groups.yourTurn = [entry(a, "first", .yourTurn, created: -100),
                           entry(b, "second", .yourTurn, created: -100),
                           entry(a, "started", .yourTurn, created: -10)]
        XCTAssertEqual(names(SessionSections(groups).yourTurn), ["started", "first", "second"])
    }

    func testStartingRowsStayAtTheTopOfWorking() {
        let a = mac("Mini")
        var starting = entry(a, "new-one", .working, created: -99_999)
        starting.starting = true
        var groups = SessionGroups()
        groups.working = [starting, entry(a, "busy", .working, changed: -1)]
        XCTAssertEqual(names(SessionSections(groups).working), ["new-one", "busy"])
    }

    func testGroupingFromTheMacsKeepsEverySession() {
        let a = mac("Mini"), b = mac("Book")
        let results = [
            a.id: MacSessions(id: a.id, macName: a.name, outcome: .sessions([
                entry(a, "w", .working, changed: -1).session, entry(a, "u", .unknown).session])),
            b.id: MacSessions(id: b.id, macName: b.name, outcome: .sessions([
                entry(b, "q", .needsInput, changed: -2).session, entry(b, "s", .shell).session]))
        ]
        let groups = SessionGrouping.make(macs: [a, b], results: results, lastKnown: [:], archived: [],
                                          activeID: a.id, jobs: nil, channel: nil)
        let sections = SessionSections(groups)
        XCTAssertEqual(sections.working.count + sections.yourTurn.count + sections.earlier.count, groups.liveCount)
        XCTAssertEqual(sections.earlier.map(\.macName).sorted(), ["Book", "Mini"])
    }
}
