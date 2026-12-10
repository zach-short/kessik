import NIOCore
import XCTest
@testable import Kessik

/// The Sessions page and the terminal show no hostname, no IP address and no raw error (design
/// 6.1, rule 8). `SSHSession.calm` is the one filter. Synthetic hosts only.
@MainActor
final class CalmSessionsTests: XCTestCase {
    private let host = Host(name: "Mac", hostname: "192.168.1.20", username: "me")
    private let timeout = ChannelError.connectTimeout(.seconds(10))

    func testATimeoutNamesTheMacNotItsAddress() {
        let text = SSHSession.calm(SSHSession.message(for: timeout, host: host), host: host)
        XCTAssertFalse(text.contains("192.168.1.20"), text)
        XCTAssertTrue(text.hasPrefix("Mac did not answer."), text)
    }

    func testAHostnameInsideTheTextIsReplaced() {
        let named = Host(name: "Mac", hostname: "my-mac.local", username: "me")
        let text = SSHSession.calm("The connection to my-mac.local was lost.", host: named)
        XCTAssertEqual(text, "The connection to Mac was lost.")
    }

    func testARawErrorTailBecomesOneSentence() {
        XCTAssertEqual(SSHSession.calm("Connection failed: NIOConnectionError(...)", host: host),
                       "Could not connect to Mac.")
    }

    func testAMessageWithNoAddressIsKept() {
        let text = "The Mac refused the login. Check the username and password."
        XCTAssertEqual(SSHSession.calm(text, host: host), text)
    }

    func testAnEmptyHostnameChangesNothing() {
        XCTAssertEqual(SSHSession.calm("Try again.", host: .unset), "Try again.")
    }

    func testTheNotConnectedStatusesHaveOneSentenceWithNoAddress() {
        for status in [ConnectionStatus.needsLogin, .macNotAnswering, .phoneOffline, .connecting] {
            let sentence = status.sentence ?? ""
            XCTAssertFalse(sentence.isEmpty)
            XCTAssertNil(sentence.range(of: #"\d+\.\d+\.\d+\.\d+"#, options: .regularExpression), sentence)
        }
    }
}
