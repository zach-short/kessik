import XCTest

@MainActor
final class PreviewTests: XCTestCase {
    func testArchiveNavigation() {
        let app = XCUIApplication.kessik(["-KessikFixture", "jobsList"])
        app.launch()
        defer { app.terminate() }
        let jobs = app.navigationBars["Jobs"]
        guard jobs.waitForExistence(timeout: 12) else { return XCTFail("Missing Jobs") }
        app.scrollPageDown()
        let archive = app.buttons["Archived jobs"]
        if app.alerts.firstMatch.exists {
            print("ARCHIVE_ALERT", app.alerts.firstMatch.debugDescription.prefix(400))
        }
        guard archive.isHittable else { return XCTFail("Cannot tap the archive") }
        archive.tap()
        let page = app.navigationBars["Archived jobs"]
        XCTAssertTrue(page.waitForExistence(timeout: 6))
        XCTAssertFalse(app.buttons["Start a test job"].exists)
        page.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(jobs.waitForExistence(timeout: 6))
    }

    func testOfflineRecovery() {
        let app = XCUIApplication.kessik(["-KessikFixture", "jobsList"])
        app.launch()
        defer { app.terminate() }
        let preview = app.buttons["Preview job recovery"]
        guard preview.waitForExistence(timeout: 12) else { return XCTFail("Missing preview") }
        preview.tap()
        let check = app.buttons["Check again"]
        guard check.waitForExistence(timeout: 8) else { return XCTFail("Missing recovery control") }
        check.tap()
        check.tap()
        let result = app.buttons["Open result"]
        guard result.waitForExistence(timeout: 6) else { return XCTFail("Missing result") }
        keepScreenshot("recovery-ready")
        result.tap()
        XCTAssertTrue(app.navigationBars["NOTES.md"].waitForExistence(timeout: 6))
    }

    func testNoFalseCount() {
        for scenario in ["draftsEmpty", "draftsFailure", "jobsFailure", "archiveFailure"] {
            let app = XCUIApplication.kessik(["-KessikListRead", scenario])
            app.launch()
            if scenario == "draftsEmpty" {
                XCTAssertTrue(app.staticTexts["No shadow drafts yet."].waitForExistence(timeout: 12))
            } else {
                XCTAssertTrue(app.buttons["Try again"].waitForExistence(timeout: 12))
                XCTAssertFalse(app.staticTexts["No shadow drafts yet."].exists)
                XCTAssertFalse(app.staticTexts["No jobs yet."].exists)
                XCTAssertFalse(app.staticTexts["No archived jobs."].exists)
            }
            XCTAssertFalse(app.staticTexts["drafts to review"].exists)
            keepScreenshot(scenario)
            app.terminate()
        }
    }
}
