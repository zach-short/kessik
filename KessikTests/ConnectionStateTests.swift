import XCTest
@testable import Kessik

/// The shared connection status (design row 15, review A13). All values are synthetic.
@MainActor
final class ConnectionStateTests: XCTestCase {
    func testDeriveFromLinkAndNetwork() {
        typealias S = ConnectionStatus
        XCTAssertEqual(S.derive(link: .connected, phoneOnline: true), .connected)
        XCTAssertEqual(S.derive(link: .connected, phoneOnline: false), .connected)
        XCTAssertEqual(S.derive(link: .connecting, phoneOnline: true), .connecting)
        XCTAssertEqual(S.derive(link: .needsPassword, phoneOnline: true), .needsLogin)
        XCTAssertEqual(S.derive(link: .failed("raw error 10.0.0.1"), phoneOnline: true), .macNotAnswering)
        XCTAssertEqual(S.derive(link: .failed("x"), phoneOnline: false), .phoneOffline)
        XCTAssertEqual(S.derive(link: .needsPassword, phoneOnline: false), .phoneOffline)
    }

    func testHealthShowsOnlyWhenSomethingIsWrong() {
        XCTAssertFalse(ConnectionStatus.connected.isProblem)
        XCTAssertFalse(ConnectionStatus.connecting.isProblem)
        XCTAssertTrue(ConnectionStatus.needsLogin.isProblem)
        XCTAssertTrue(ConnectionStatus.phoneOffline.isProblem)
        XCTAssertTrue(ConnectionStatus.macNotAnswering.isProblem)
        let state = ConnectionState(status: .connected)
        XCTAssertFalse(state.showsHealth)
        state.update(link: .failed("x"), phoneOnline: true)
        XCTAssertTrue(state.showsHealth)
    }

    func testPageKeepsItsOwnSentenceWhileConnected() {
        let state = ConnectionState(status: .connected)
        let page = state.pageState(ready: .ready("2 jobs run now. 5 are done."))
        XCTAssertEqual(page.kind, .ready)
        XCTAssertEqual(page.sentence, "2 jobs run now. 5 are done.")
    }

    func testPageShowsOneConnectionSentenceWhenNotConnected() {
        let ready = PageState.ready("3 sessions on Mac.")
        let state = ConnectionState(status: .macNotAnswering)
        XCTAssertEqual(state.pageState(ready: ready).kind, .error)
        state.update(link: .connecting, phoneOnline: true)
        XCTAssertEqual(state.pageState(ready: ready).kind, .loading)
        XCTAssertEqual(state.pageState(ready: ready).sentence, "Connecting to Mac...")
        state.update(link: .needsPassword, phoneOnline: true)
        XCTAssertEqual(state.pageState(ready: ready).kind, .offline)
        XCTAssertFalse(state.pageState(ready: ready).sentence.contains("3 sessions"))
    }

    func testSentencesHoldNoAddressOrRawError() {
        let all: [ConnectionStatus] = [.connecting, .needsLogin, .phoneOffline, .macNotAnswering]
        for status in all {
            let text = status.sentence ?? ""
            XCTAssertFalse(text.isEmpty)
            XCTAssertNil(text.range(of: #"\d+\.\d+\.\d+\.\d+"#, options: .regularExpression))
            XCTAssertFalse(text.lowercased().contains("failed"))
        }
        XCTAssertNil(ConnectionStatus.connected.sentence)
    }
}
