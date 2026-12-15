#if DEBUG && targetEnvironment(simulator) && KESSIK_HOME
import XCTest

/// Also runs after WalkTests when measuring a full walk plus diagnosis.
@MainActor
final class ZZChatEndTests: XCTestCase {
    func testLastMessage() throws {
        let app = XCUIApplication.kessik(["-KessikFixture", "longChat"])
        app.launch()
        defer { app.terminate() }
        let tail = app.staticTexts["Message 150."].firstMatch
        let send = app.buttons["Send"].firstMatch
        let loaded = tail.waitForExistence(timeout: 8) && send.waitForExistence(timeout: 4)
        guard loaded else {
            keepScreenshot("missing-state")
            return XCTFail("UNVERIFIED longChat needs Message 150. and Send")
        }
        let (_, still) = try waitForState(UIState("longChat", shows: "Message 150."), in: app)
        let bubble = tail.frame.insetBy(dx: 0, dy: -8)
        let composer = send.frame
        let gap = composer.minY - bubble.maxY
        keepScreenshot("last-message")
        report("longChat bubble=\(bubble) send=\(composer) gap=\(gap) pt still=\(still)", in: self)
        guard still, !bubble.isEmpty, !composer.isEmpty, app.frame.contains(composer) else {
            return XCTFail("UNVERIFIED unstable or missing geometry")
        }
        XCTAssertGreaterThan(gap, 0, "Chat ends under composer. Message 150. needs \(1-gap) more pt")
        XCTAssertTrue(app.frame.contains(bubble) && tail.isHittable, "Message 150. outside usable Chat")
    }
}
#endif
