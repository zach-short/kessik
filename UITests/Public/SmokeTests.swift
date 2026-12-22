import XCTest

final class SmokeTests: XCTestCase {
    func testLaunchesInTestMode() {
        let app = XCUIApplication.kessik()
        app.launch()
        XCTAssertTrue(app.buttons["Sessions"].firstMatch.waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["Unlock"].exists)
        keepScreenshot("public-smoke")
    }
}
