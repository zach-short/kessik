import XCTest
import Citadel
@testable import Kessik

/// The tab setup flows for Remote, Assistant and Tailscale, and their live checks (design 7).
/// Synthetic data only. This file runs in both test bundles: the Assistant part runs in Kessik
/// Home only, and the public part proves the public edition has no Assistant flow.
@MainActor
final class SetupFlowTests: XCTestCase {
    private let host = Host(name: "Studio", hostname: "mac-mini.local", port: 22, username: "me")

    private struct Raw: LocalizedError {
        var errorDescription: String? { "Connection failed: mac-mini.local:22 refused the connection" }
    }

    // MARK: Editions

    func testThePublicEditionHasNoAssistantFlow() {
        #if KESSIK_HOME
        XCTAssertEqual(TabSetup.allCases.map(\.rawValue), ["remote", "assistant", "tailscale"])
        #else
        XCTAssertEqual(TabSetup.allCases.map(\.rawValue), ["remote", "tailscale"])
        XCTAssertFalse(TabSetup.allCases.contains { $0.title.contains("Assistant") })
        #endif
    }

    // MARK: Remote

    func testRemoteStatesMapToOneSentenceEach() {
        XCTAssertEqual(RemoteCheck.classify(.connected(trusted: true), host: host), .works)
        XCTAssertEqual(RemoteCheck.classify(.connected(trusted: false), host: host), .needsAccess)
        XCTAssertEqual(RemoteCheck.classify(.failed(RemoteLink.notInstalled), host: host), .notInstalled)
        XCTAssertEqual(RemoteCheck.classify(.failed(RemoteLink.notRunning), host: host), .notRunning)
        XCTAssertEqual(RemoteCheck.classify(.failed(RemoteLink.closed), host: host), .notRunning)
        XCTAssertEqual(RemoteCheck.classify(.failed(RemoteLink.denied), host: host), .refused)
        XCTAssertEqual(RemoteCheck.classify(.connecting, host: host), .notRunning)
        XCTAssertEqual(RemoteCheck.classify(.idle, host: host), .notRunning)
        XCTAssertEqual(RemoteCheck.classify(.failed(MacLink.NeedsLogin().errorDescription!), host: host), .needsLogin)
    }

    func testRemoteSentencesHoldNoCommandOrHostname() {
        let all: [RemoteCheck] = [.works, .needsAccess, .notInstalled, .notRunning, .refused, .noMac, .needsLogin]
        for check in all {
            XCTAssertFalse(check.sentence.contains("scripts/"), check.sentence)
            XCTAssertFalse(check.sentence.contains("`"), check.sentence)
        }
        let other = RemoteCheck.classify(.failed(Raw().errorDescription!), host: host)
        XCTAssertFalse(other.sentence.contains("mac-mini"), other.sentence)
    }

    func testRemoteCheckNeedsAMacAndALogin() async {
        var connected = false
        let connect: () async -> RemoteLink.State = {
            connected = true
            return .connected(trusted: true)
        }
        let noMac = await RemoteCheck.run(hasMac: false, canLogIn: true, host: host, connect: connect)
        XCTAssertEqual(noMac, .noMac)
        let noLogin = await RemoteCheck.run(hasMac: true, canLogIn: false, host: host, connect: connect)
        XCTAssertEqual(noLogin, .needsLogin)
        XCTAssertFalse(connected, "no connect without a Mac and a login")
        let works = await RemoteCheck.run(hasMac: true, canLogIn: true, host: host, connect: connect)
        XCTAssertEqual(works, .works)
    }

    // MARK: Tailscale

    private func reach(_ reachable: Set<String>) -> (String, Int) async -> Bool {
        { address, _ in reachable.contains(address) }
    }

    func testTailscaleNamesWhatIsMissing() async {
        let none = await TailscaleCheck.evaluate(hostname: "mac-mini.local", port: 22, output: "", reach: reach([]))
        XCTAssertEqual(none, .macMissing)
        let phoneOff = await TailscaleCheck.evaluate(hostname: "mac-mini.local", port: 22,
                                                     output: "100.101.102.103\n", reach: reach([]))
        XCTAssertEqual(phoneOff, .phoneMissing)
        let ready = await TailscaleCheck.evaluate(hostname: "mac-mini.local", port: 22,
                                                  output: "Last login\n100.101.102.103\n",
                                                  reach: reach(["100.101.102.103"]))
        XCTAssertEqual(ready, .ready(address: "100.101.102.103"))
    }

    func testTailscaleSeesAnAddressThatIsAlreadyTailscale() async {
        let same = await TailscaleCheck.evaluate(hostname: "100.101.102.103", port: 22, output: "100.101.102.103",
                                                 reach: reach(["100.101.102.103"]))
        XCTAssertEqual(same, .works)
        let name = await TailscaleCheck.evaluate(hostname: "studio.example.ts.net", port: 22, output: "",
                                                 reach: reach(["studio.example.ts.net"]))
        XCTAssertEqual(name, .works)
        let nameOff = await TailscaleCheck.evaluate(hostname: "studio.example.ts.net", port: 22, output: "",
                                                    reach: reach([]))
        XCTAssertEqual(nameOff, .phoneMissing)
    }

    func testTailscaleSentencesHoldNoAddress() {
        let all: [TailscaleCheck] = [.works, .ready(address: "100.101.102.103"), .switched, .macMissing,
                                     .phoneMissing, .noMac, .needsLogin]
        for check in all {
            XCTAssertFalse(check.sentence.contains("100."), check.sentence)
            XCTAssertFalse(check.sentence.contains(".local"), check.sentence)
        }
    }

    func testTailscaleCheckLogsInOnlyWhenItCan() async {
        var fetched = false
        let fetch: () async throws -> String = {
            fetched = true
            return "100.101.102.103"
        }
        let noMac = await TailscaleCheck.run(hasMac: false, canLogIn: true, host: host, fetch: fetch, reach: reach([]))
        XCTAssertEqual(noMac, .noMac)
        let noLogin = await TailscaleCheck.run(hasMac: true, canLogIn: false, host: host, fetch: fetch, reach: reach([]))
        XCTAssertEqual(noLogin, .needsLogin)
        XCTAssertFalse(fetched)
        let lost = await TailscaleCheck.run(hasMac: true, canLogIn: true, host: host,
                                            fetch: { throw MacLink.NeedsLogin() }, reach: reach([]))
        XCTAssertEqual(lost, .needsLogin)
        let raw = await TailscaleCheck.run(hasMac: true, canLogIn: true, host: host,
                                           fetch: { throw Raw() }, reach: reach([]))
        XCTAssertFalse(raw.sentence.contains("mac-mini"), raw.sentence)
    }

    func testSwitchingKeepsEverythingButTheAddress() {
        var saved = host
        saved.startCommand = "tmux"
        let moved = TailscaleCheck.switching(saved, to: "100.101.102.103")
        XCTAssertEqual(moved.hostname, "100.101.102.103")
        XCTAssertEqual(moved.name, saved.name)
        XCTAssertEqual(moved.username, saved.username)
        XCTAssertEqual(moved.port, saved.port)
        XCTAssertEqual(moved.startCommand, saved.startCommand)
        XCTAssertEqual(moved.id, saved.id)
    }

    // MARK: Assistant (Kessik Home only)

    #if KESSIK_HOME
    func testAssistantCheckNamesWhatIsMissing() async {
        let noMac = await AssistantCheck.run(hasMac: false, host: host, ping: {}, modelReady: { true })
        XCTAssertEqual(noMac, .noMac)
        let refused = await AssistantCheck.run(hasMac: true, host: host,
                                               ping: { throw SSHClientError.allAuthenticationOptionsFailed },
                                               modelReady: { true })
        XCTAssertEqual(refused, .userRefused)
        let missing = await AssistantCheck.run(hasMac: true, host: host,
                                               ping: { throw AssistantLink.Refused(message: "not the assistant") },
                                               modelReady: { true })
        XCTAssertEqual(missing, .notInstalled)
        let loading = await AssistantCheck.run(hasMac: true, host: host, ping: {}, modelReady: { false })
        XCTAssertEqual(loading, .modelNotReady)
        let works = await AssistantCheck.run(hasMac: true, host: host, ping: {}, modelReady: { true })
        XCTAssertEqual(works, .works)
    }

    func testAHealthFailureAfterAGoodPingStillWorks() async {
        let works = await AssistantCheck.run(hasMac: true, host: host, ping: {}, modelReady: { throw Raw() })
        XCTAssertEqual(works, .works)
    }

    func testAssistantSentencesHoldNoHostnameOrCommand() async {
        let raw = await AssistantCheck.run(hasMac: true, host: host, ping: { throw Raw() }, modelReady: { true })
        XCTAssertFalse(raw.sentence.contains("mac-mini"), raw.sentence)
        let all: [AssistantCheck] = [.works, .modelNotReady, .notInstalled, .userRefused, .noMac]
        for check in all {
            XCTAssertFalse(check.sentence.contains("make "), check.sentence)
            XCTAssertFalse(check.sentence.contains("`"), check.sentence)
        }
    }
    #endif
}
