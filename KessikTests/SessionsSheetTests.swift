import XCTest
@testable import Kessik

/// The grouping, the sentence and the lines of the Sessions sheet (item 62). Synthetic Macs and
/// sessions only.
final class SessionsSheetTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func mac(_ name: String) -> Host {
        Host(name: name, hostname: "\(name.lowercased()).example.test", username: "user")
    }

    private func session(_ name: String, _ state: SessionState, changed: Date? = nil) -> TmuxSession {
        var status = SessionStatus(state: state, source: .agentStatus, changed: changed)
        if state == .unknown { status = .unknown }
        return TmuxSession(name: name, path: "/work/\(name)", windows: 1, attached: false,
                           created: now.addingTimeInterval(-3600), status: status)
    }

    private func answer(_ host: Host, _ sessions: [TmuxSession]) -> MacSessions {
        MacSessions(id: host.id, macName: host.name, outcome: .sessions(sessions))
    }

    private func silent(_ host: Host) -> MacSessions {
        MacSessions(id: host.id, macName: host.name, outcome: .notReachable(MacSessions.didNotAnswer))
    }

    func testGroupsInOrderAcrossTwoMacs() {
        let a = mac("Mini"), b = mac("Book")
        let results = [
            a.id: answer(a, [session("one", .needsInput), session("two", .working), session("three", .shell)]),
            b.id: answer(b, [session("four", .yourTurn), session("five", .unknown), session("six", .working)]),
        ]
        let groups = SessionGrouping.make(macs: [a, b], results: results, lastKnown: [:], archived: [],
                                          activeID: a.id, jobs: nil, channel: nil)
        XCTAssertEqual(groups.needsInput.map(\.session.name), ["one"])
        XCTAssertEqual(groups.working.map(\.session.name), ["two", "six"])
        XCTAssertEqual(groups.yourTurn.map(\.session.name), ["four", "five"])
        XCTAssertEqual(groups.shells.map(\.session.name), ["three"])
        XCTAssertEqual(groups.macCount, 2)
        XCTAssertEqual(groups.statusSentence, "6 sessions on 2 Macs. 1 needs you.")
    }

    func testSameSessionNameOnTwoMacsKeepsTwoRows() {
        let a = mac("Mini"), b = mac("Book")
        let results = [a.id: answer(a, [session("app", .working)]), b.id: answer(b, [session("app", .working)])]
        let groups = SessionGrouping.make(macs: [a, b], results: results, lastKnown: [:], archived: [],
                                          activeID: a.id, jobs: nil, channel: nil)
        XCTAssertEqual(Set(groups.working.map(\.id)).count, 2)
    }

    func testRowIdIgnoresState() {
        let a = mac("Mini")
        let before = SessionEntry(macID: a.id, macName: a.name, session: session("app", .working))
        let after = SessionEntry(macID: a.id, macName: a.name, session: session("app", .yourTurn))
        XCTAssertEqual(before.id, after.id)
    }

    func testMacThatDoesNotAnswerMovesItsSessionsToEarlier() {
        let a = mac("Mini"), b = mac("Book")
        let results = [a.id: answer(a, [session("one", .working)]), b.id: silent(b)]
        let groups = SessionGrouping.make(macs: [a, b], results: results, lastKnown: [b.id: [session("old", .working)]],
                                          archived: [], activeID: a.id, jobs: nil, channel: nil)
        XCTAssertEqual(groups.didNotAnswer, ["Book"])
        XCTAssertEqual(groups.macCount, 1)
        XCTAssertEqual(groups.working.map(\.session.name), ["one"])
        XCTAssertEqual(groups.earlier.count, 1)
        XCTAssertEqual(SessionLine.text(for: groups.earlier[0], now: now), "Mac not reachable · Book")
        XCTAssertEqual(groups.statusSentence, "1 session on 1 Mac.")
    }

    func testArchivedSessionsListInEarlierWithTheLimit() throws {
        let a = mac("Mini")
        let archived = (0..<8).map { index in
            ArchivedSession(name: "old\(index)", path: "/work/old\(index)", sessionId: "", origin: "you", archivedAt: 1_700_000_000 + index)
        }
        let groups = SessionGrouping.make(macs: [a], results: [a.id: answer(a, [])], lastKnown: [:], archived: archived,
                                          activeID: a.id, jobs: nil, channel: nil)
        XCTAssertEqual(groups.earlier.count, SessionGrouping.earlierArchivedLimit)
        XCTAssertEqual(groups.statusSentence, "No sessions. Start one to run Claude.")
    }

    func testChannelFilterAndJobProvider() {
        struct Jobs: SessionJobProviding {
            func job(forSession name: String, path: String, mac: String) -> SessionJob? {
                name == "one" ? SessionJob(title: "repo: fix it", readyForReview: true) : nil
            }
        }
        let a = mac("Mini")
        let results = [a.id: answer(a, [session("one", .yourTurn), session("two", .yourTurn)])]
        let groups = SessionGrouping.make(macs: [a], results: results, lastKnown: [:], archived: [], activeID: a.id,
                                          jobs: Jobs(), channel: { $0.name == "one" })
        XCTAssertEqual(groups.yourTurn.count, 1)
        XCTAssertEqual(groups.yourTurn[0].title, "repo: fix it")
        XCTAssertTrue(groups.yourTurn[0].readyForReview)
    }

    func testNoTmuxMacCountsAsAnswered() {
        let a = mac("Mini")
        let groups = SessionGrouping.make(macs: [a], results: [a.id: MacSessions(id: a.id, macName: a.name, outcome: .noTmux)],
                                          lastKnown: [:], archived: [], activeID: a.id, jobs: nil, channel: nil)
        XCTAssertEqual(groups.macCount, 1)
        XCTAssertTrue(groups.didNotAnswer.isEmpty)
    }

    func testTwoNeedYou() {
        var groups = SessionGroups()
        let a = mac("Mini")
        groups.needsInput = [SessionEntry(macID: a.id, macName: a.name, session: session("x", .needsInput)),
                             SessionEntry(macID: a.id, macName: a.name, session: session("y", .needsInput))]
        groups.macCount = 1
        XCTAssertEqual(groups.statusSentence, "2 sessions on 1 Mac. 2 need you.")
    }

    func testLinesUseTheShortMacNameAndAge() {
        let a = mac("Mini")
        let stopped = SessionEntry(macID: a.id, macName: a.name,
                                   session: session("x", .yourTurn, changed: now.addingTimeInterval(-7 * 60)))
        XCTAssertEqual(SessionLine.text(for: stopped, now: now), "Stopped 7 min ago · Mini")
        XCTAssertFalse(SessionLine.text(for: stopped, now: now).contains("example.test"))
        XCTAssertEqual(SessionAge.text(now.addingTimeInterval(-30), now: now), "just now")
        XCTAssertEqual(SessionAge.text(now.addingTimeInterval(-7200), now: now), "2 h ago")
        XCTAssertEqual(SessionAge.text(now.addingTimeInterval(-3 * 86_400), now: now), "3 d ago")
    }

    func testReachLines() {
        let tail = Host(name: "Book", hostname: "book.example.ts.net", username: "user")
        let wifi = Host(name: "Mini", hostname: "mini.local", username: "user")
        XCTAssertEqual(MacReach.of(answered: true, host: tail, phoneTailscaleUp: false).line, "Reachable")
        XCTAssertEqual(MacReach.of(answered: false, host: tail, phoneTailscaleUp: false).line, "Tailscale is off on this phone")
        XCTAssertEqual(MacReach.of(answered: false, host: tail, phoneTailscaleUp: true).line, "Asleep or off the network")
        XCTAssertEqual(MacReach.of(answered: false, host: wifi, phoneTailscaleUp: false).line, "Asleep or off the network")
        XCTAssertTrue(TailnetName.isTailnetAddress("100.101.5.6"))
        XCTAssertFalse(TailnetName.isTailnetAddress("100.200.5.6"))
        XCTAssertFalse(TailnetName.isTailnetAddress("192.168.1.2"))
    }

    // MARK: Reading the Macs (fix round 1)

    private struct NoAuth: Authenticator {
        func authenticate(reason: String) async throws {}
    }

    private func gate(required: Bool) -> LoginGate {
        LoginGate(isRequired: { required }, authenticator: NoAuth(), readKey: { nil }, readSavedPassword: { _ in nil })
    }

    @MainActor
    func testNoReadAndNoLoginWhenTheActiveMacIsNotConnected() async {
        let a = mac("Mini")
        let store = AppStore(hosts: [a])
        let link = MacLink(host: a)
        let model = SessionsModel()
        XCTAssertFalse(model.loaded)
        await model.refresh(store: store, link: link)
        XCTAssertEqual(link.state, .needsPassword)
        XCTAssertEqual(model.reach[a.id], .notLoggedIn)
        XCTAssertTrue(model.loaded)
        if case .notReachable = model.results[a.id]?.outcome {} else { XCTFail("expected a miss") }
    }

    @MainActor
    func testDisconnectStaysDisconnectedAfterARefresh() async {
        let a = mac("Mini")
        let link = MacLink(host: a)
        link.disconnect()
        let model = SessionsModel()
        await model.refresh(store: AppStore(hosts: [a]), link: link)
        await model.refresh(store: AppStore(hosts: [a]), link: link, full: false)
        XCTAssertEqual(link.state, .needsPassword)
    }

    @MainActor
    func testLoadedIsSetAfterALightPass() async {
        let a = mac("Mini")
        let model = SessionsModel()
        await model.refresh(store: AppStore(hosts: [a]), link: MacLink(host: a), full: false)
        XCTAssertTrue(model.loaded)
        XCTAssertFalse(model.refreshing)
    }

    @MainActor
    func testFaceIDSkipsTheBackgroundReadOfOtherMacs() async {
        let a = mac("Mini"), b = mac("Book")
        let model = SessionsModel()
        model.gate = gate(required: true)
        XCTAssertFalse(model.mayReadOthersInBackground)
        await model.refresh(store: AppStore(hosts: [a, b]), link: MacLink(host: a))
        XCTAssertEqual(model.gated, [b.id])
        XCTAssertEqual(model.reach[b.id], .needsFaceID)
        let groups = SessionGrouping.make(macs: [a, b], results: model.results, lastKnown: [:], archived: [],
                                          activeID: a.id, gated: model.gated, loggedOut: model.loggedOut, jobs: nil, channel: nil)
        XCTAssertEqual(groups.needFaceID, ["Book"])
        XCTAssertEqual(groups.notLoggedIn, ["Mini"])
        XCTAssertTrue(groups.didNotAnswer.isEmpty)
        XCTAssertTrue(groups.earlier.isEmpty)
    }

    @MainActor
    func testLightCallDuringAFullPassUpdatesAtOnce() async {
        let a = mac("Mini")
        let store = AppStore(hosts: [a])
        let link = MacLink(host: a)
        let model = SessionsModel()
        model.refreshing = true
        await model.refresh(store: store, link: link, full: false)
        XCTAssertEqual(model.reach[a.id], .notLoggedIn)
        XCTAssertTrue(model.loggedOut.contains(a.id))
    }

    @MainActor
    func testGateOffAllowsTheBackgroundRead() {
        let model = SessionsModel()
        model.gate = gate(required: false)
        XCTAssertTrue(model.mayReadOthersInBackground)
    }

    @MainActor
    func testArchiveClearsWhenTheActiveMacChanges() async {
        let a = mac("Mini"), b = mac("Book")
        let store = AppStore(hosts: [a, b])
        let link = MacLink(host: a)
        let model = SessionsModel()
        model.gate = gate(required: true)
        model.archived = [ArchivedSession(name: "old", path: "/work/old", sessionId: "", origin: "you", archivedAt: 1_700_000_000)]
        model.archivedFor = a.id
        await model.refresh(store: store, link: link)
        XCTAssertEqual(model.archived.count, 1)
        store.useMac(b)
        link.use(b)
        await model.refresh(store: store, link: link)
        XCTAssertTrue(model.archived.isEmpty)
    }
}
