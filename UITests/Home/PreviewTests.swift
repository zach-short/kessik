import XCTest

@MainActor
final class PreviewTests: XCTestCase {
    func testBottomPull() throws {
        let app = XCUIApplication.kessik(["-KessikFixture", "longChat"])
        app.launch()
        defer { app.terminate() }
        let last = app.staticTexts["Message 150."].firstMatch
        let send = app.buttons["Send"].firstMatch
        XCTAssertTrue(last.waitForExistence(timeout: 12))
        for i in 0...2 {
            if i > 0 { app.scrollPageDown() }
            let state = try debugState(app)
            print("BOTTOM", i, state, last.frame.maxY, send.frame.minY)
            keepScreenshot("bottom-\(i)")
            XCTAssertLessThan(last.frame.maxY + 8, send.frame.minY)
            if i > 0 { XCTAssertEqual(state["minimized"] as? Bool, true) }
        }
        app.scrollPageUp()
        let state = try debugState(app)
        XCTAssertEqual(state["minimized"] as? Bool, false)
    }

    func testProjectQuestion() throws {
        let app = XCUIApplication.kessik(["-KessikFixture", "geometryChat", "-KessikPreviewQuestion"])
        app.launch()
        defer { app.terminate() }
        let option = app.buttons["Reply: Add a README usage example"].firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 12))
        let send = app.buttons["Send"].firstMatch
        _ = try debugState(app)
        keepScreenshot("project-question")
        XCTAssertTrue(option.isHittable)
        XCTAssertLessThan(option.frame.maxY, send.frame.minY)
        app.scrollPageDown()
        _ = try debugState(app)
        XCTAssertLessThan(option.frame.maxY, send.frame.minY)
        XCTAssertTrue(app.buttons["Reply: Link NOTES.md in the README"].isHittable)
        app.buttons["Reply: Remove the README greeting"].tap()
        // No Mac is saved in test mode. A normal send therefore restores the choice as a draft.
        let field = app.descendants(matching: .any).matching(NSPredicate(format: "value == %@", "Remove the README greeting")).firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, "Remove the README greeting")
    }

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
