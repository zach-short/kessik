import XCTest
@testable import Kessik

/// The optimistic start, the stored summary and the Needs input haptic of the Sessions sheet
/// (item 88). Synthetic Macs and sessions only.
@MainActor
final class SessionsOptimisticTests: XCTestCase {
    private func mac(_ name: String) -> Host {
        Host(name: name, hostname: "\(name.lowercased()).example.test", username: "user")
    }

    private func session(_ name: String, _ state: SessionState) -> TmuxSession {
        TmuxSession(name: name, path: "/work/\(name)", windows: 1, attached: false, created: .now,
                    status: SessionStatus(state: state, source: .agentStatus))
    }

    private func groups(_ model: SessionsModel, _ macs: [Host]) -> SessionGroups {
        SessionGrouping.make(macs: macs, results: model.results, lastKnown: model.lastKnown, archived: [],
                             activeID: macs.first?.id, jobs: nil, channel: nil, starting: model.starting)
    }

    private func scratchDefaults() -> UserDefaults {
        let name = "SessionsOptimisticTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        addTeardownBlock { defaults.removePersistentDomain(forName: name) }
        return defaults
    }

    func testStartingRowShowsAtOnceInWorking() {
        let a = mac("Mini")
        let model = SessionsModel(defaults: nil)
        model.results[a.id] = MacSessions(id: a.id, macName: a.name, outcome: .sessions([session("old", .working)]))
        model.beginStart(name: "app", path: "/work/app", on: a)
        let working = groups(model, [a]).working
        XCTAssertEqual(working.map(\.session.name), ["app", "old"])
        XCTAssertTrue(working[0].starting)
        XCTAssertEqual(SessionLine.text(for: working[0]), "Starting · Mini")
    }

    func testStartingRowIsReplacedOnceOnRefresh() {
        let a = mac("Mini")
        let model = SessionsModel(defaults: nil)
        let row = model.beginStart(name: "app", path: "/work/app", on: a)
        model.results[a.id] = MacSessions(id: a.id, macName: a.name, outcome: .sessions([session("app", .yourTurn)]))

        // Before the model settles, the grouping already draws one row, the real one.
        let before = groups(model, [a])
        XCTAssertTrue(before.working.isEmpty)
        XCTAssertEqual(before.yourTurn.map(\.id), [row.id])
        XCTAssertFalse(before.yourTurn[0].starting)

        model.settleStarts()
        XCTAssertTrue(model.starting.isEmpty)
        XCTAssertEqual(model.startedLive, 1)
        model.settleStarts()
        XCTAssertEqual(model.startedLive, 1, "a second check does not count the session again")
        XCTAssertEqual(groups(model, [a]).liveCount, 1)
    }

    func testFailedStartRemovesTheRow() {
        let a = mac("Mini")
        let model = SessionsModel(defaults: nil)
        let row = model.beginStart(name: "app", path: "/work/app", on: a)
        XCTAssertEqual(groups(model, [a]).working.count, 1)
        model.endStart(row.id)
        XCTAssertTrue(groups(model, [a]).working.isEmpty)
        XCTAssertEqual(model.startedLive, 0)
    }

    func testStartingRowStaysUntilTheSessionShows() {
        let a = mac("Mini")
        let model = SessionsModel(defaults: nil)
        model.beginStart(name: "app", path: "/work/app", on: a)
        model.results[a.id] = MacSessions(id: a.id, macName: a.name, outcome: .sessions([]))
        model.settleStarts()
        XCTAssertEqual(model.starting.count, 1)
    }

    func testStoredSummaryKeepsNamesAndStatesOnly() throws {
        let a = mac("Mini")
        let summary = StoredSessions(lastKnown: [a.id: [session("app", .needsInput), session("zsh", .shell)]], macs: [a])
        let defaults = scratchDefaults()
        summary.save(to: defaults)
        let data = try XCTUnwrap(defaults.data(forKey: StoredSessions.key))
        let text = String(decoding: data, as: UTF8.self)
        XCTAssertFalse(text.contains("/work"), "no folder is stored")
        XCTAssertEqual(StoredSessions.load(from: defaults), summary)

        let model = SessionsModel(defaults: defaults)
        XCTAssertEqual(model.stored, summary)
        let shown = try XCTUnwrap(model.stored).groups(macs: [a], channel: nil)
        XCTAssertEqual(shown.needsInput.map(\.session.name), ["app"])
        XCTAssertEqual(shown.shells.map(\.session.name), ["zsh"])
        XCTAssertTrue(shown.needsInput.allSatisfy(\.stored))
        XCTAssertEqual(SessionLine.text(for: shown.needsInput[0]), "Needs input · Mini")
    }

    func testStoredSummaryDropsAMacThatIsNoLongerSaved() {
        let a = mac("Mini"), b = mac("Book")
        let summary = StoredSessions(lastKnown: [a.id: [session("app", .working)], b.id: [session("web", .working)]], macs: [a, b])
        let shown = summary.groups(macs: [a], channel: nil)
        XCTAssertEqual(shown.working.map(\.session.name), ["app"])
    }

    func testRefreshStoresTheSummary() async {
        let a = mac("Mini")
        let defaults = scratchDefaults()
        let model = SessionsModel(defaults: defaults)
        model.lastKnown[a.id] = [session("app", .working)]
        await model.refresh(store: AppStore(hosts: [a]), link: MacLink(host: a), full: false)
        XCTAssertEqual(StoredSessions.load(from: defaults)?.macs.first?.sessions.map(\.name), ["app"])
        XCTAssertEqual(model.passes, 1)
    }

    func testNeedsInputWarnsOnlyAfterTheFirstPass() {
        let first = NeedsInputSignal(pass: 0, ids: [])
        let loaded = NeedsInputSignal(pass: 1, ids: ["a"])
        XCTAssertFalse(NeedsInputSignal.shouldWarn(old: first, new: loaded))
        XCTAssertTrue(NeedsInputSignal.shouldWarn(old: loaded, new: NeedsInputSignal(pass: 2, ids: ["a", "b"])))
        XCTAssertFalse(NeedsInputSignal.shouldWarn(old: loaded, new: NeedsInputSignal(pass: 2, ids: ["a"])))
        XCTAssertFalse(NeedsInputSignal.shouldWarn(old: loaded, new: NeedsInputSignal(pass: 2, ids: [])))
    }
}
