import XCTest

/// The public edition launches in test mode and shows its content, with no lock cover and no
/// splash or first-run flow in front of it.
final class SmokeTests: XCTestCase {
    func testLaunchesInTestMode() {
        let app = XCUIApplication.kessik()
        app.launch()
        XCTAssertTrue(app.buttons["Sessions"].firstMatch.waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["Unlock"].exists)
        keepScreenshot("public-smoke")
    }
}
