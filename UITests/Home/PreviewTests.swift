import XCTest

@MainActor
final class PreviewTests: XCTestCase {
    func testLiveTaskStaysInChatThroughCompletion() {
        let app = XCUIApplication.kessik(["-KessikFixture", "liveChatTask"])
        app.launch()
        defer { app.terminate() }
        func line(_ label: String) -> XCUIElement {
            app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS 'Check the layout'", label)).firstMatch
        }
        let report = line("Progress: Checked the empty state.")
        XCTAssertTrue(report.waitForExistence(timeout: 10))
        XCTAssertTrue(report.label.contains("Working"))
        XCTAssertTrue(line("Needs input").waitForExistence(timeout: 8))
        XCTAssertFalse(report.exists)
        let paused = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS 'Some task updates are unavailable'")).firstMatch
        XCTAssertTrue(paused.waitForExistence(timeout: 6))
        XCTAssertTrue(line("Needs input").exists)
        let review = line("Ready for review")
        XCTAssertTrue(review.waitForExistence(timeout: 8))
        XCTAssertFalse(paused.exists)
        XCTAssertFalse(line("Needs input").exists)
        XCTAssertFalse(line("Verified").exists)
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Check the layout'")).count, 1)
        review.tap()
        XCTAssertTrue(app.buttons["Mark done"].waitForExistence(timeout: 5))
    }

    func testQuietHeaderNavigation() { checkNavigation(tabs: false) }
    func testOptionalBottomNavigation() { checkNavigation(tabs: true) }

    private func checkNavigation(tabs: Bool) {
        let app = XCUIApplication.kessik(["-KessikFixture", "sampleTasks", "-KessikPreviewHome",
                                         "-appearance", "dark", "-chat.showTabBar", tabs ? "YES" : "NO"])
        app.launch()
        defer { app.terminate() }
        let home = app.buttons["Home"].firstMatch
        let chat = app.buttons["Chat"].firstMatch
        let tasks = app.buttons["Tasks"].firstMatch
        let send = app.buttons["Send"].firstMatch
        let hero = app.buttons["Show landscape full screen"]
        guard hero.waitForExistence(timeout: 10) else { return XCTFail("Missing Home") }
        let menu = app.buttons["Open the menu"].firstMatch
        let controls = [menu, home, chat, tasks]
        let centers = controls.map { CGPoint(x: $0.frame.midX, y: $0.frame.midY) }
        func checkPositions(_ current: XCUIElement) {
            for (index, control) in controls.enumerated() {
                XCTAssertTrue(control.isHittable)
                XCTAssertEqual(control.frame.midX, centers[index].x, accuracy: 1)
                XCTAssertEqual(control.frame.midY, centers[index].y, accuracy: 1)
                XCTAssertGreaterThanOrEqual(control.frame.width, 44)
            }
            XCTAssertTrue(current.isSelected)
        }
        XCTAssertLessThan(home.frame.midX, chat.frame.midX)
        XCTAssertLessThan(chat.frame.midX, tasks.frame.midX)
        XCTAssertEqual(tasks.frame.midY > app.frame.midY, tabs)
        checkPositions(home)
        keepScreenshot(tabs ? "profile-tabs-home" : "profile-nav-home")
        tasks.tap()
        guard app.buttons["Task options"].firstMatch.waitForExistence(timeout: 5) else { return XCTFail("Missing Tasks") }
        checkPositions(tasks)
        keepScreenshot(tabs ? "profile-tabs-tasks" : "profile-nav-tasks")
        chat.tap()
        guard send.waitForExistence(timeout: 5) else { return XCTFail("Chat opened Home") }
        checkPositions(chat)
        keepScreenshot(tabs ? "profile-tabs-chat" : "profile-nav-chat")
        if !tabs {
            app.textFields.firstMatch.tap()
            app.typeText("Save this draft")
            XCTAssertTrue(send.isEnabled)
        }
        home.tap()
        XCTAssertTrue(hero.waitForExistence(timeout: 4))
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        chat.tap()
        XCTAssertTrue(send.waitForExistence(timeout: 5))
        if !tabs { XCTAssertTrue(send.isEnabled) }
        tasks.tap()
        XCTAssertTrue(app.buttons["Task options"].firstMatch.waitForExistence(timeout: 5))
        home.tap()
        XCTAssertTrue(hero.waitForExistence(timeout: 4))
    }

    func testQuietConversationAndGallery() {
        let app = XCUIApplication.kessik(["-KessikFixture", "sampleTasks", "-appearance", "light", "-chat.showTabBar", "NO"])
        app.launch()
        defer { app.terminate() }
        let send = app.buttons["Send"].firstMatch
        guard send.waitForExistence(timeout: 12) else { return XCTFail("Missing composer") }
        let tasks = app.buttons["Tasks"].firstMatch
        XCTAssertTrue(tasks.isHittable)
        XCTAssertLessThan(tasks.frame.midY, app.frame.height * 0.25)
        XCTAssertGreaterThan(send.frame.midY, app.frame.height * 0.86)
        XCTAssertTrue(app.buttons["Chat"].firstMatch.isSelected)
        keepScreenshot("profile-quiet")
        app.buttons["Open the menu"].firstMatch.tap()
        app.buttons["Settings"].firstMatch.tap()
        let gallery = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Design gallery'")).firstMatch
        guard gallery.waitForExistence(timeout: 5) else { return XCTFail("No gallery") }
        if !gallery.isHittable { app.swipeUp() }
        gallery.tap()
        let larger = app.switches["Larger preview text"].firstMatch
        guard larger.waitForExistence(timeout: 6) else { return XCTFail("Missing size control") }
        keepScreenshot("profile-gallery")
        larger.tap()
        keepScreenshot("profile-gallery-large")
        let retry = app.buttons["Try again"].firstMatch
        for _ in 0..<4 where !retry.isHittable { app.swipeUp() }
        XCTAssertTrue(retry.isHittable)
        retry.tap()
        XCTAssertTrue(app.staticTexts["Tasks are up to date."].firstMatch.waitForExistence(timeout: 4))
        let spacing = app.staticTexts["Spacing in points"].firstMatch
        for _ in 0..<5 where !spacing.isHittable { app.swipeUp() }
        XCTAssertTrue(spacing.isHittable)
        keepScreenshot("profile-gallery-spacing")
    }

    private func openLandscapeEditor(_ app: XCUIApplication) {
        let expand = app.buttons["Show landscape full screen"]
        guard expand.waitForExistence(timeout: 10) else { return XCTFail("Missing landscape") }
        expand.tap()
        app.buttons["Edit landscape"].tap()
    }

    func testLandscapeFromSettings() {
        let app = XCUIApplication.kessik(["-KessikFixture", "sampleTasks", "-KessikPreviewHome"])
        app.launch()
        defer { app.terminate() }
        let menu = app.buttons["Open the menu"].firstMatch
        guard menu.waitForExistence(timeout: 10) else { return XCTFail("Missing menu") }
        menu.tap()
        app.buttons["Settings"].firstMatch.tap()
        app.buttons["Landscape"].firstMatch.tap()
        let plain = app.buttons["None"].firstMatch
        XCTAssertTrue(plain.waitForExistence(timeout: 5))
        keepScreenshot("profile-nav-settings")
        plain.tap()
        XCTAssertTrue(plain.waitForNonExistence(timeout: 5))
        app.buttons["Back"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Add landscape"].firstMatch.waitForExistence(timeout: 5))
    }

    func testDailySceneReturnsToManualSelection() {
        let app = XCUIApplication.kessik(["-KessikFixture", "sampleTasks", "-KessikPreviewHome", "-appearance", "light"])
        app.launch()
        defer { app.terminate() }
        openLandscapeEditor(app)
        let daily = app.switches["Change scene daily"].firstMatch
        XCTAssertTrue(daily.waitForExistence(timeout: 4))
        if !daily.isHittable { app.swipeUp() }
        daily.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        XCTAssertEqual(daily.value as? String, "1")
        let plain = app.buttons["None"].firstMatch
        if !plain.isHittable { app.swipeDown() }
        plain.tap()
        XCTAssertTrue(plain.waitForNonExistence(timeout: 4))
        let add = app.buttons["Add landscape"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        XCTAssertEqual(add.value as? String, "None")
        add.tap()
        XCTAssertTrue(daily.waitForExistence(timeout: 4))
        XCTAssertEqual(daily.value as? String, "0")
    }

    func testPersonalAppearance() {
        let app = XCUIApplication.kessik(["-KessikFixture", "sampleTasks", "-KessikPreviewHome", "-appearance", "dark"])
        app.launch()
        defer { app.terminate() }
        let menu = app.buttons["Open the menu"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        menu.tap()
        app.buttons["Chat appearance"].tap()
        app.buttons["Surprise me"].tap()
        app.buttons["Crown"].tap()
        keepScreenshot("personal-choices")
        let field = app.textFields["Agent name"]
        field.tap()
        field.typeText("Scout")
        app.buttons["Close appearance"].tap()
        XCTAssertTrue(app.staticTexts["Scout"].firstMatch.waitForExistence(timeout: 4))
        let project = app.buttons["kessik"].firstMatch
        project.press(forDuration: 1)
        app.buttons["Edit appearance"].firstMatch.tap()
        let nickname = app.textFields["Project nickname"]
        nickname.tap()
        nickname.typeText("Garden")
        app.buttons["Close appearance"].tap()
        XCTAssertTrue(app.buttons["Garden"].firstMatch.waitForExistence(timeout: 4))
        keepScreenshot("personal-drawer")
    }

    func testChannelMenuAndAttachmentButton() {
        let app = XCUIApplication.kessik(["-KessikFixture", "sampleTasks", "-KessikPreviewHome"])
        app.launch()
        defer { app.terminate() }
        let add = app.buttons["Add attachment"]
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        XCTAssertFalse(add.isEnabled)
        XCTAssertFalse(app.buttons["Quick actions"].exists)
        app.buttons["Open the menu"].firstMatch.tap()
        let everything = app.buttons["Everything"].firstMatch
        XCTAssertTrue(everything.waitForExistence(timeout: 4))
        everything.press(forDuration: 1)
        app.buttons["Edit appearance"].firstMatch.tap()
        app.buttons["Close appearance"].tap()
        everything.press(forDuration: 1)
        app.buttons["Show all tasks"].firstMatch.tap()
        XCTAssertTrue(app.buttons["New note"].waitForExistence(timeout: 5))
    }

    func testProjectChannelMenu() {
        let app = XCUIApplication.kessik(["-KessikFixture", "longTasks"])
        app.launch()
        defer { app.terminate() }
        let project = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'sample-app,'")).firstMatch
        XCTAssertTrue(project.waitForExistence(timeout: 10))
        project.tap()
        XCTAssertEqual(project.value as? String, "Closed")
        project.tap()
        XCTAssertEqual(project.value as? String, "Open")
        project.press(forDuration: 1)
        app.buttons["Edit appearance"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["sample-app"].waitForExistence(timeout: 4))
        app.buttons["Close appearance"].tap()
        project.press(forDuration: 1)
        app.buttons["Show project tasks"].firstMatch.tap()
        XCTAssertTrue(app.buttons["sample-app, All"].waitForExistence(timeout: 4))
    }

    func testFullScreenLandscape() {
        let app = XCUIApplication.kessik(["-KessikFixture", "sampleTasks", "-KessikPreviewHome"])
        app.launch()
        defer { app.terminate() }
        let expand = app.buttons["Show landscape full screen"]
        guard expand.waitForExistence(timeout: 10) else { return XCTFail("Missing landscape") }
        let scene = expand.value as? String
        expand.tap()
        let close = app.buttons["Close full-screen landscape"]
        guard close.waitForExistence(timeout: 4) else { return XCTFail("Missing full-screen landscape") }
        XCTAssertEqual(close.value as? String, scene)
        let edit = app.buttons["Edit landscape"]
        XCTAssertTrue(edit.isHittable)
        keepScreenshot("profile-landscape-controls")
        app.buttons["Clear display"].tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 4))
        XCTAssertFalse(edit.exists)
        keepScreenshot("profile-landscape-clear")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(close.waitForExistence(timeout: 4))
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 4))
        XCTAssertTrue(app.buttons["Open task"].isHittable)
        XCTAssertEqual(expand.value as? String, scene)
    }

    /// Compare only the water and sky on the iPhone 17. The clock and avatar also move.
    func testLiveLandscapeMotion() throws {
        try XCTSkipIf(UIAccessibility.isReduceMotionEnabled || ProcessInfo.processInfo.isLowPowerModeEnabled)
        let app = XCUIApplication.kessik(["-KessikFixture", "sampleTasks", "-KessikPreviewHome",
                                         "-appearance", "dark"])
        app.launch()
        defer { app.terminate() }
        guard app.buttons["Open task"].waitForExistence(timeout: 10) else { return XCTFail("Missing home") }

        func patch(_ bounds: CGRect) throws -> Data {
            let image = XCUIScreen.main.screenshot().image
            let pixels = bounds.applying(CGAffineTransform(scaleX: image.scale, y: image.scale))
            let area = try XCTUnwrap(image.cgImage?.cropping(to: pixels))
            return try XCTUnwrap(UIImage(cgImage: area).pngData())
        }

        func check(_ bounds: CGRect, name: String) throws {
            let start = try patch(bounds)
            Thread.sleep(forTimeInterval: 1.2)
            XCTAssertNotEqual(start, try patch(bounds), name)
        }

        try check(CGRect(x: 144, y: 261, width: 156, height: 39), name: "Harbor water")
        openLandscapeEditor(app)
        app.buttons["Northern Lights"].tap()
        app.buttons["Close full-screen landscape"].tap()
        let scene = app.buttons["Show landscape full screen"]
        XCTAssertTrue(scene.waitForExistence(timeout: 5))
        XCTAssertEqual(scene.value as? String, "Northern Lights")
        try check(CGRect(x: 72, y: 62, width: 52, height: 62), name: "Aurora")
        keepScreenshot("profile-aurora")
        openLandscapeEditor(app)
        let preview = app.buttons["Northern Lights"]
        XCTAssertTrue(preview.waitForExistence(timeout: 4))
        let tile = preview.frame
        try check(CGRect(x: tile.minX+12, y: tile.minY+8, width: 68, height: 42), name: "Selected aurora")
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(preview.waitForNonExistence(timeout: 4))
        XCTAssertTrue(app.buttons["Close full-screen landscape"].waitForExistence(timeout: 4))
        try check(CGRect(x: 72, y: 135, width: 142, height: 200), name: "Full-screen aurora")
        keepScreenshot("expanded-aurora")
    }

    func testTaskFieldsAndAskAgent() {
        let app = XCUIApplication.kessik(["-KessikFixture", "sampleAll", "-appearance", "light"])
        app.launch()
        defer { app.terminate() }
        let search = app.buttons["Search tasks"].firstMatch
        guard search.waitForExistence(timeout: 8) else { return XCTFail("Missing task search") }
        search.tap()
        let query = app.textFields["Search tasks"].firstMatch
        XCTAssertTrue(query.waitForExistence(timeout: 4))
        query.tap()
        app.typeText("zznomatches")
        XCTAssertTrue(app.staticTexts["No matches"].firstMatch.waitForExistence(timeout: 4))
        keepScreenshot("tasks-search")
        app.buttons["Close search"].firstMatch.tap()
        app.buttons["New note"].firstMatch.tap()
        let note = app.textFields["Write a note"].firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 4))
        note.tap()
        app.typeText("Review the release")
        XCTAssertTrue(app.buttons["Save"].firstMatch.isEnabled)
        keepScreenshot("tasks-personal-note")
        app.buttons["Cancel"].firstMatch.tap()
        let ask = app.buttons["Ask agent"].firstMatch
        XCTAssertTrue(ask.waitForExistence(timeout: 4))
        ask.tap()
        let send = app.buttons["Send"].firstMatch
        XCTAssertTrue(send.waitForExistence(timeout: 5))
        app.typeText("What changed?")
        XCTAssertTrue(send.isEnabled)
        XCTAssertEqual(app.textFields.firstMatch.value as? String, "What changed?")
        keepScreenshot("tasks-ask-agent")
    }

    func testTaskFlow() throws {
        let app = XCUIApplication.kessik(["-KessikFixture", "sampleAll", "-KessikPreviewQuestions", "-appearance", "dark"])
        app.launch()
        defer { app.terminate() }
        let editor = app.buttons["New note"]
        XCTAssertTrue(editor.waitForExistence(timeout: 8))
        let question = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Which changes should I include?'")).firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        keepScreenshot("profile-tasklist")
        question.tap()
        XCTAssertTrue(app.buttons["Review setup"].waitForExistence(timeout: 4))
        XCTAssertFalse(app.buttons["Send the reply to the task"].exists)
        keepScreenshot("profile-answer")
        app.buttons["Back"].firstMatch.tap()
        editor.tap()
        let field = app.textFields["Write a note"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 3))
        field.tap()
        field.typeText("Review the release")
        keepScreenshot("profile-note")
        app.buttons["Save"].firstMatch.tap()
        let saved = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Review the release'")).firstMatch
        XCTAssertTrue(saved.waitForExistence(timeout: 4))
        saved.swipeLeft(velocity: .fast)
        if app.buttons["Delete"].exists { app.buttons["Delete"].tap() }
        let undo = app.buttons["Undo"].firstMatch
        XCTAssertTrue(undo.waitForExistence(timeout: 2))
        keepScreenshot("profile-undo")
        undo.tap()
        XCTAssertTrue(saved.waitForExistence(timeout: 2))
        saved.swipeLeft(velocity: .fast)
        if app.buttons["Delete"].exists { app.buttons["Delete"].tap() }
        XCTAssertTrue(undo.waitForExistence(timeout: 2))
        XCTAssertTrue(undo.waitForNonExistence(timeout: 5))
        XCTAssertFalse(saved.exists)
        app.buttons["Ask agent"].firstMatch.tap()
        XCTAssertTrue(editor.waitForNonExistence(timeout: 4))
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        keepScreenshot("profile-chatwait")
    }

    func testCloseTaskInChat() {
        let app = XCUIApplication.kessik(["-KessikFixture", "sampleTasks"])
        app.launch()
        defer { app.terminate() }
        let field = app.descendants(matching: .any).matching(NSPredicate(format: "placeholderValue == 'Message'")).firstMatch
        guard field.waitForExistence(timeout: 10) else { return XCTFail("No chat field") }
        field.tap()
        app.typeText("Close this task it is no longer relevant")
        app.buttons["Send"].firstMatch.tap()
        let option = app.buttons["Stop and archive"].firstMatch
        guard option.waitForExistence(timeout: 6) else {
            keepScreenshot("profile-close-missing")
            return XCTFail("No task choice")
        }
        keepScreenshot("profile-close")
        option.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Closed sample task'"))
            .firstMatch.waitForExistence(timeout: 4))
        XCTAssertFalse(option.exists)
    }

    func testProjectSearchOpensAnEditableQuestion() {
        let app = XCUIApplication.kessik(["-KessikFixture", "sampleTasks", "-KessikPreviewHome", "-appearance", "light"])
        app.launch()
        defer { app.terminate() }
        let menu = app.buttons["Open the menu"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        menu.tap()
        let search = app.buttons["Search projects"].firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        keepScreenshot("profile-projectmenu")
        search.tap()
        let field = app.textFields["Find a project"]
        XCTAssertTrue(field.waitForExistence(timeout: 3))
        field.tap()
        app.typeText("kess")
        XCTAssertFalse(app.buttons["Ask about sandbox"].exists)
        let ask = app.buttons["Ask about kessik"]
        XCTAssertTrue(ask.waitForExistence(timeout: 3))
        ask.tap()
        let draft = app.descendants(matching: .any).matching(
            NSPredicate(format: "value == 'What should we work on next in kessik?'")).firstMatch
        XCTAssertTrue(draft.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Send"].firstMatch.isEnabled)
        keepScreenshot("profile-projectdraft")
    }

    func testArchivedHomeShowsCurrentProjectEvidence() {
        let app = XCUIApplication.kessik(["-KessikFixture", "sampleTasks", "-KessikPreviewHome",
                                          "-KessikPreviewNext", "-appearance", "dark"])
        app.launch()
        defer { app.terminate() }
        let first = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Check the mobile checkout flow'")).firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        let next = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Restore the draft'")).firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 4))
        XCTAssertLessThan(first.frame.minY, next.frame.minY)
        XCTAssertTrue(first.label.contains("Pinned"))
        XCTAssertFalse(app.staticTexts["Pick up where you left off"].exists)
        XCTAssertFalse(app.buttons["Open task"].exists)
        keepScreenshot("profile-suggestions")
        first.tap()
        let draft = app.descendants(matching: .any).matching(
            NSPredicate(format: "value CONTAINS 'In sample-site'")).firstMatch
        XCTAssertTrue(draft.waitForExistence(timeout: 5))
    }

    func testTaskApprovalSettings() {
        let app = XCUIApplication.kessik(["-KessikFixture", "sampleTasks", "-KessikPreviewHome"])
        app.launch()
        defer { app.terminate() }
        let menu = app.buttons["Open the menu"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        menu.tap()
        app.buttons["Settings"].firstMatch.tap()
        let approvals = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Task approvals'")).firstMatch
        guard approvals.waitForExistence(timeout: 5) else {
            keepScreenshot("profile-noapprovals")
            return XCTFail("Missing task approval settings")
        }
        approvals.tap()
        let option = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Allow README tests'")).firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 5))
        keepScreenshot("profile-rules")
        let project = app.buttons["task-rules-project-kessik"].firstMatch
        guard project.waitForExistence(timeout: 4) else { return XCTFail("Missing project override") }
        if !project.isHittable { app.swipeUp() }
        project.tap()
        let inherited = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Use default'")).firstMatch
        XCTAssertTrue(inherited.waitForExistence(timeout: 4))
        keepScreenshot("profile-ruleoverride")
    }

    func testWaitingQuestionFromChat() {
        let app = XCUIApplication.kessik(["-KessikFixture", "sampleTasks", "-KessikPreviewQuestions"])
        app.launch()
        defer { app.terminate() }
        let field = app.descendants(matching: .any).matching(NSPredicate(format: "placeholderValue == 'Message'")).firstMatch
        guard field.waitForExistence(timeout: 10) else { return XCTFail("Missing chat field") }
        field.tap()
        app.typeText("What needs my input?")
        app.buttons["Send"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Which task do you want to review?"].waitForExistence(timeout: 5))
        let question = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Which changes should I include?'")).firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        question.tap()
        XCTAssertTrue(app.buttons["Review setup"].waitForExistence(timeout: 6))
        XCTAssertFalse(app.buttons["Send the reply to the task"].exists)
        keepScreenshot("profile-fromchat")
    }

    func testDrawerKeepsHomeStill() {
        let app = XCUIApplication.kessik(["-KessikFixture", "sampleTasks", "-KessikPreviewHome", "-appearance", "dark"])
        app.launch()
        defer { app.terminate() }
        let scene = app.buttons["Show landscape full screen"].firstMatch
        XCTAssertTrue(scene.waitForExistence(timeout: 8))
        let initial = scene.frame
        app.buttons["Open the menu"].firstMatch.tap()
        let close = app.buttons["Close the menu"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 4))
        keepScreenshot("profile-drawer")
        XCTAssertEqual(scene.frame, initial)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.90, dy: 0.5)).tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 4))
        keepScreenshot("profile-after-drawer")
        XCTAssertEqual(scene.frame, initial)
    }

    func testDrawerKeepsTasksAligned() {
        let app = XCUIApplication.kessik(["-KessikFixture", "sampleAll", "-appearance", "dark"])
        app.launch()
        defer { app.terminate() }
        let title = app.staticTexts["tasks-page-title"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 8))
        XCTAssertEqual(title.label, "Tasks")
        let control = app.buttons["Task options"].firstMatch
        XCTAssertTrue(control.waitForExistence(timeout: 8))
        let before = title.frame
        let controlBefore = control.frame
        app.buttons["Open the menu"].firstMatch.tap()
        let close = app.buttons["Close the menu"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 4))
        keepScreenshot("profile-tasksdrawer")
        XCTAssertEqual(title.frame, before)
        XCTAssertEqual(control.frame, controlBefore)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.90, dy: 0.5)).tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 4))
        keepScreenshot("profile-after-drawer")
        XCTAssertEqual(title.frame, before)
        XCTAssertEqual(control.frame, controlBefore)
    }

    func testSessionsFromMenu() {
        let app = XCUIApplication.kessik(["-KessikFixture", "sampleAll", "-appearance", "dark"])
        app.launch()
        defer { app.terminate() }
        let menu = app.buttons["Open the menu"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["Sessions"].firstMatch.exists)
        keepScreenshot("profile-twotabs")
        menu.tap()
        let sessions = app.buttons["Sessions"].firstMatch
        XCTAssertTrue(sessions.waitForExistence(timeout: 4))
        sessions.tap()
        let back = app.buttons["Back"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        app.swipeDown()
        XCTAssertTrue(back.isHittable)
        keepScreenshot("profile-sessionpage")
        back.tap()
        XCTAssertTrue(back.waitForNonExistence(timeout: 4))
        XCTAssertTrue(app.buttons["Task options"].firstMatch.isHittable)
    }

    func testDrawerPages() {
        let app = XCUIApplication.kessik(["-KessikFixture", "drawerPages", "-appearance", "dark"])
        app.launch()
        defer { app.terminate() }
        let menu = app.buttons["Open the menu"].firstMatch
        for name in ["Remote", "Shadow drafts", "Settings", "About me"] {
            XCTAssertTrue(menu.waitForExistence(timeout: 8))
            menu.tap()
            if name == "Remote" { app.buttons["More"].firstMatch.tap() }
            let link = app.buttons[name].firstMatch
            XCTAssertTrue(link.waitForExistence(timeout: 4))
            link.tap()
            let back = app.buttons["Back"].firstMatch
            guard back.waitForExistence(timeout: 5) else {
                keepScreenshot("profile-missing-back")
                return XCTFail("Missing Back on \(name)")
            }
            if name == "About me" {
                XCTAssertFalse(app.staticTexts["About me is locked. Face ID opens it."].exists)
                XCTAssertFalse(XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Cancel"].exists)
            }
            app.swipeDown()
            XCTAssertTrue(back.isHittable)
            keepScreenshot("profile-page-" + name.replacingOccurrences(of: " ", with: ""))
            back.tap()
            XCTAssertTrue(back.waitForNonExistence(timeout: 4))
        }
    }

    func testQuietJumpKeepsSendInPlace() {
        let app = XCUIApplication.kessik(["-KessikFixture", "longChat", "-appearance", "dark", "-chat.showTabBar", "NO"])
        app.launch()
        defer { app.terminate() }
        let last = app.staticTexts["Message 150."].firstMatch
        XCTAssertTrue(last.waitForExistence(timeout: 12))
        let send = app.buttons["Send"].firstMatch
        let before = send.frame
        app.scrollPageUp()
        app.scrollPageUp()
        let jump = app.buttons["Jump to latest message"].firstMatch
        guard jump.waitForExistence(timeout: 4) else { return XCTFail("No jump after reading history") }
        XCTAssertFalse(last.isHittable)
        XCTAssertLessThan(jump.frame.maxX, send.frame.minX)
        XCTAssertEqual(send.frame.midY, before.midY, accuracy: 1)
        jump.tap()
        XCTAssertTrue(last.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertTrue(jump.waitForNonExistence(timeout: 3))
        XCTAssertEqual(send.frame.midY, before.midY, accuracy: 1)
        XCTAssertLessThan(last.frame.maxY + 8, send.frame.minY)
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        keepScreenshot("profile-quiet-dark")
    }

    func testChatReselectionShowsLatestAboveComposer() {
        let app = XCUIApplication.kessik(["-KessikFixture", "longChat", "-appearance", "dark", "-chat.showTabBar", "YES"])
        app.launch()
        defer { app.terminate() }
        let last = app.staticTexts["Message 150."].firstMatch
        XCTAssertTrue(last.waitForExistence(timeout: 10))
        app.scrollPageUp()
        app.scrollPageUp()
        XCTAssertFalse(last.isHittable)
        let chat = app.buttons["Chat"].firstMatch
        XCTAssertTrue(chat.wait(for: \.isHittable, toEqual: true, timeout: 4))
        chat.tap()
        XCTAssertTrue(last.wait(for: \.isHittable, toEqual: true, timeout: 5))
        let field = app.descendants(matching: .any).matching(NSPredicate(format: "placeholderValue == 'Message'")).firstMatch
        let gap = field.frame.minY - last.frame.maxY
        XCTAssertGreaterThan(gap, 0)
        XCTAssertLessThan(gap, 65)
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        keepScreenshot("chat-retap")
    }

    func testKeyboardShowsLatest() {
        let app = XCUIApplication.kessik(["-KessikFixture", "longChat", "-appearance", "dark"])
        app.launch()
        defer { app.terminate() }
        let last = app.staticTexts["Message 150."].firstMatch
        XCTAssertTrue(last.waitForExistence(timeout: 10))
        app.scrollPageUp()
        let field = app.descendants(matching: .any).matching(NSPredicate(format: "placeholderValue == 'Message'")).firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 4))
        field.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(last.waitForExistence(timeout: 4))
        keepScreenshot("profile-keyboard")
        let gap = field.frame.minY - last.frame.maxY
        XCTAssertTrue(last.isHittable)
        XCTAssertGreaterThan(gap, 0)
        XCTAssertLessThan(gap, 65)
    }

    func testTaskEnd() {
        let app = XCUIApplication.kessik(["-KessikFixture", "sampleAll", "-appearance", "dark"])
        app.launch()
        defer { app.terminate() }
        XCTAssertTrue(app.buttons["New note"].waitForExistence(timeout: 8))
        app.swipeUp()
        app.swipeUp()
        let done = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Done,'")).firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 4))
        XCTAssertTrue(done.isHittable)
        keepScreenshot("profile-taskend")
        done.tap()
        app.swipeUp()
        keepScreenshot("profile-taskexpanded")
    }

    func testSceneWeather() {
        let app = XCUIApplication.kessik(["-KessikFixture", "sampleTasks", "-KessikPreviewHome", "-appearance", "dark"])
        app.launch()
        defer { app.terminate() }
        for effect in ["Clouds", "Rain", "Snow", "Clear"] {
            openLandscapeEditor(app)
            let button = app.buttons[effect]
            XCTAssertTrue(button.waitForExistence(timeout: 4))
            button.tap()
            XCTAssertTrue(button.isSelected)
            if effect == "Snow" { keepScreenshot("profile-weather") }
            app.buttons["Done"].firstMatch.tap()
            XCTAssertTrue(button.waitForNonExistence(timeout: 4))
            app.buttons["Close full-screen landscape"].tap()
            keepScreenshot("profile-sky-" + effect)
        }
    }

    func testHomeScenes() {
        let app = XCUIApplication.kessik(["-KessikFixture", "sampleTasks", "-KessikPreviewHome",
                                         "-appearance", "dark"])
        app.launch()
        defer { app.terminate() }
        let scene = app.buttons["Show landscape full screen"]
        guard app.buttons["Open task"].waitForExistence(timeout: 10) else { return XCTFail("Missing home task") }
        keepScreenshot("profile-harbor")
        for (choice, name) in [("Red Canyon", "canyon"), ("Northern Lights", "lights"),
                               ("Bamboo Grove", "grove"), ("Midnight City", "city"),
                               ("Coral Bay", "coast"), ("Tuscany", "hills"), ("None", "plain")] {
            openLandscapeEditor(app)
            let option = app.buttons[choice]
            guard option.waitForExistence(timeout: 4) else { return XCTFail("Missing scene \(choice)") }
            if name == "canyon" { keepScreenshot("profile-scenes") }
            if !option.isHittable { app.swipeUp() }
            let tile = option.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.35))
            tile.tap()
            XCTAssertTrue(option.waitForNonExistence(timeout: 4))
            if choice != "None" { app.buttons["Close full-screen landscape"].tap() }
            let current = choice == "None" ? app.buttons["Add landscape"] : scene
            XCTAssertEqual(current.value as? String, choice)
            keepScreenshot("profile-" + name)
        }
        app.buttons["Open task"].tap()
        let back = app.buttons["Back"]
        guard back.waitForExistence(timeout: 5) else { return XCTFail("Missing task") }
        keepScreenshot("profile-activity")
        back.tap()
        app.buttons["All tasks"].firstMatch.tap()
        guard app.buttons["Task options"].waitForExistence(timeout: 5) else { return XCTFail("Missing task list") }
        keepScreenshot("profile-tasks")
        app.buttons["Home"].firstMatch.tap()
        XCTAssertEqual(app.buttons["Add landscape"].value as? String, "None")
    }

    func testHomeAndTasksShareBarPosition() {
        let app = XCUIApplication.kessik(["-KessikFixture", "sampleTasks", "-KessikPreviewHome", "-chat.showTabBar", "YES"])
        app.launch()
        defer { app.terminate() }
        let message = app.buttons["Message Kessik"]
        guard message.waitForExistence(timeout: 10) else { return XCTFail("Missing Home composer") }
        let center = app.buttons["Chat"].firstMatch.frame.midY
        let draftY = message.frame.midY
        app.buttons["All tasks"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Task options"].waitForExistence(timeout: 5))
        XCTAssertFalse(message.exists)
        let chat = app.buttons["Chat"].firstMatch
        XCTAssertEqual(chat.frame.midY, center, accuracy: 1)
        app.buttons["Home"].firstMatch.tap()
        XCTAssertTrue(message.waitForExistence(timeout: 5))
        XCTAssertEqual(message.frame.midY, draftY, accuracy: 1)
    }

    func testHomeChat() {
        let app = XCUIApplication.kessik(["-KessikFixture", "geometryChat", "-KessikPreviewHome",
                                         "-appearance", "light"])
        app.launch()
        defer { app.terminate() }
        let message = app.buttons["Message Kessik"]
        guard message.waitForExistence(timeout: 12) else { return XCTFail("Missing home") }
        keepScreenshot("profile-light")
        message.tap()
        let field = app.textFields.firstMatch
        guard field.waitForExistence(timeout: 5) else { return XCTFail("No chat field") }
        app.typeText("An unsent draft")
        XCTAssertTrue(app.buttons["Send"].firstMatch.isEnabled)
        keepScreenshot("profile-compose")
    }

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
        app.buttons["Back"].firstMatch.tap()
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
        let app = XCUIApplication.kessik(["-KessikFixture", "longChat", "-chat.showTabBar", "YES"])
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

    func testCompletedTaskStaysReadyUntilReviewed() {
        let app = XCUIApplication.kessik(["-KessikFixture", "jobsList"])
        app.launch()
        defer { app.terminate() }
        let result = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Sample job number 2:")).firstMatch
        guard result.waitForExistence(timeout: 10) else { return XCTFail("Missing completed task") }
        result.tap()
        let mark = app.buttons["Mark done"]
        XCTAssertTrue(mark.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Open the terminal"].exists)
        keepScreenshot("profile-review")
        app.buttons["Back"].tap()
        guard result.waitForExistence(timeout: 5) else { return XCTFail("Opening counted as review") }
        result.tap()
        XCTAssertTrue(mark.waitForExistence(timeout: 5))
    }

    func testArchiveNavigation() {
        let app = XCUIApplication.kessik(["-KessikFixture", "jobsList"])
        app.launch()
        defer { app.terminate() }
        let jobs = app.buttons["Task options"]
        guard jobs.waitForExistence(timeout: 12) else { return XCTFail("Missing tasks") }
        jobs.tap()
        let archive = app.buttons["Archived tasks"]
        guard archive.waitForExistence(timeout: 5) else { return XCTFail("Cannot tap the archive") }
        archive.tap()
        let page = app.navigationBars["Archived tasks"]
        XCTAssertTrue(page.waitForExistence(timeout: 6))
        XCTAssertFalse(app.buttons["Start a test job"].exists)
        page.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(jobs.waitForExistence(timeout: 6))
    }

    func testOfflineRecovery() {
        let app = XCUIApplication.kessik(["-KessikFixture", "jobsList"])
        app.launch()
        defer { app.terminate() }
        let options = app.buttons["Task options"]
        guard options.waitForExistence(timeout: 12) else { return XCTFail("Missing tasks") }
        options.tap()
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
                XCTAssertFalse(app.staticTexts["No tasks yet. Add one below, or ask for work in the chat."].exists)
                XCTAssertFalse(app.staticTexts["No archived tasks."].exists)
            }
            XCTAssertFalse(app.staticTexts["drafts to review"].exists)
            keepScreenshot(scenario)
            app.terminate()
        }
    }
}

extension PreviewTests {
    func testCloseNamedWorkerAfterMissingID() {
        let app = XCUIApplication.kessik(["-KessikFixture", "sampleTasks"])
        app.launch()
        defer { app.terminate() }
        let field = app.descendants(matching: .any).matching(NSPredicate(format: "placeholderValue == 'Message'")).firstMatch
        guard field.waitForExistence(timeout: 10) else { return XCTFail("No chat field") }
        func send(_ text: String) {
            field.tap()
            app.typeText(text)
            app.buttons["Send"].firstMatch.tap()
        }
        let option = app.buttons["Stop and archive"].firstMatch
        send("Close worker 143")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'could not verify task #143'"))
            .firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(option.exists)
        send("Close worker 45")
        guard option.waitForExistence(timeout: 5) else { return XCTFail("No confirmation") }
        XCTAssertTrue(app.staticTexts["sandbox · #45"].firstMatch.exists)
        let done = app.staticTexts["Closed sample task #45."].firstMatch
        XCTAssertFalse(done.exists)
        option.tap()
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        XCTAssertFalse(option.exists)
    }
}
