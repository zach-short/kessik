import XCTest

@MainActor
final class PreviewTests: XCTestCase {
    func testChatAppearance() throws {
        let app = XCUIApplication.kessik(["-KessikFixture", "geometryChat", "-KessikPreviewQuestion", "-KessikSampleCapabilities"])
        app.launch()
        defer { app.terminate() }
        let center = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Kessik,")).firstMatch
        guard center.waitForExistence(timeout: 12) else { return XCTFail("Missing agent") }
        center.tap()
        let edit = app.buttons["Edit chat appearance"]
        guard edit.waitForExistence(timeout: 5) else { return XCTFail("Missing appearance control") }
        edit.tap()
        let orb = app.buttons["Orb mark"]
        guard orb.waitForExistence(timeout: 5) else { return XCTFail("Missing picker") }
        orb.tap()
        let teal = app.buttons["Teal"]
        teal.tap()
        app.buttons["Prompt mark"].tap()
        orb.tap()
        XCTAssertTrue(teal.isSelected)
        keepScreenshot("profile-picker")
        app.buttons["Close appearance"].tap()
        XCTAssertEqual(edit.value as? String, "Orb, teal")
        keepScreenshot("profile-agent")
        edit.swipeDown()
        let option = app.buttons["Reply: Add a README usage example"].firstMatch
        guard option.waitForExistence(timeout: 5) else { return XCTFail("Chat did not return") }
        keepScreenshot("profile-chat")
        XCTAssertTrue(option.isHittable)
        option.tap()
        XCTAssertTrue(app.buttons["Send"].firstMatch.isEnabled)
        keepScreenshot("profile-send")
    }

    func testProjectListAppearance() {
        let app = XCUIApplication.kessik(["-KessikFixture", "sampleCapabilities", "-appearance", "light"])
        app.launch()
        defer { app.terminate() }
        let boards = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Boards and repos")).firstMatch
        guard boards.waitForExistence(timeout: 12) else { return XCTFail("Missing projects") }
        if !boards.isHittable { app.scrollPageDown() }
        boards.tap()
        let edit = app.buttons["Edit appearance for notes-app"]
        guard edit.waitForExistence(timeout: 6) else { return XCTFail("Missing project") }
        edit.tap()
        app.buttons["Orbit mark"].tap()
        app.buttons["Violet"].tap()
        app.buttons["Close appearance"].tap()
        XCTAssertEqual(edit.value as? String, "Orbit, violet")
        keepScreenshot("profile-projects")
    }

    func testProjectAppearance() {
        let app = XCUIApplication.kessik(["-KessikFixture", "sampleThread", "-appearance", "light"])
        app.launch()
        defer { app.terminate() }
        let edit = app.buttons["Edit project appearance"]
        guard edit.waitForExistence(timeout: 12) else { return XCTFail("Missing project control") }
        edit.tap()
        app.buttons["Pixel mark"].tap()
        app.buttons["Close appearance"].tap()
        keepScreenshot("profile-thread")
        edit.tap()
        XCTAssertTrue(app.buttons["Pixel mark"].isSelected)
        XCTAssertTrue(app.buttons["Rose"].isSelected)
    }

    func testWorkingAppearance() {
        let app = XCUIApplication.kessik(["-KessikFixture", "thinking", "-appearance", "light"])
        app.launch()
        defer { app.terminate() }
        let label = app.descendants(matching: .any)["The assistant is answering"].firstMatch
        XCTAssertTrue(label.waitForExistence(timeout: 12))
        keepScreenshot("profile-thinking")
    }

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
