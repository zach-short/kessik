#if DEBUG && targetEnvironment(simulator) && KESSIK_HOME
import XCTest

@MainActor
final class FourScreenTests: XCTestCase {
    private let completedTask = "Sample job number 2: make one small change and check it"

    private struct Capture {
        let picture: Picture
        let frames: [String: CGRect]
    }

    func testChatPaddingFocusesField() {
        for edge: CGFloat in [0, 1] {
            withApp(["-KessikFixture", "shortChat"]) { app in
                let send = app.buttons["Send"].firstMatch
                guard send.waitForExistence(timeout: 10) else { return XCTFail("Missing chat box") }
                XCTAssertFalse(send.isEnabled)
                // The Send slot spans the height of the single-line box.
                send.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: edge))
                    .withOffset(CGVector(dx: -100, dy: edge == 0 ? 5 : -5)).tap()
                guard app.keyboards.firstMatch.waitForExistence(timeout: 5) else {
                    return XCTFail("Tapping the padding should focus the chat box")
                }
                app.typeText("Draft")
                XCTAssertTrue(send.isEnabled)
            }
        }
    }

    func testArchiveFromTaskOptions() throws {
        try withApp(["-KessikFixture", "jobsList"]) { app in
            let options = app.buttons["Task options"]
            guard options.waitForExistence(timeout: 12), options.isHittable else {
                return XCTFail("Task options must be reachable without scrolling past the composer")
            }
            options.tap()
            let archive = app.buttons["Archived tasks"]
            guard archive.waitForExistence(timeout: 5), archive.isHittable else {
                return XCTFail("The archive must be reachable from Tasks")
            }
            archive.tap()
            XCTAssertTrue(app.navigationBars["Archived tasks"].waitForExistence(timeout: 6))
            XCTAssertFalse(text("Sample job number", in: app).exists)
            keepScreenshot("jobs-archive-destination")
        }
    }

    func testSelectedScreensRepeat() throws {
        let first = try visit(1)
        let second = try visit(2)
        for name in first.keys.sorted() {
            let a = try XCTUnwrap(first[name])
            let b = try XCTUnwrap(second[name])
            let difference = a.picture.difference(b.picture)
            report(String(format: "FOUR_SCREEN %@ picture difference %.5f%%", name, difference * 100), in: self)
            XCTAssertLessThanOrEqual(difference, pictureLimit, "\(name) picture changed between launches")
            XCTAssertEqual(a.frames.keys, b.frames.keys)
            for (label, frame) in a.frames {
                let next = try XCTUnwrap(b.frames[label])
                let before = [frame.minX, frame.minY, frame.width, frame.height]
                let after = [next.minX, next.minY, next.width, next.height]
                for (left, right) in zip(before, after) {
                    XCTAssertEqual(left, right, accuracy: 1, "\(name) \(label) frame changed")
                }
            }
        }
    }

    private func visit(_ index: Int) throws -> [String: Capture] {
        let chat = try withApp(["-KessikFixture", "shortChat"]) { app in
            let composer = NSPredicate(format: "label == %@ OR value == %@ OR placeholderValue == %@",
                                       "Message", "Message", "Message")
            let textField = app.textFields.matching(composer).firstMatch
            let capture = try capture("chat", index, in: app, keys: [
                "response": text("water the plants", in: app),
                "lastMessage": app.staticTexts["Thanks."].firstMatch,
                "composer": textField.exists ? textField : app.textViews.matching(composer).firstMatch,
                "tab": app.buttons["Chat"].firstMatch,
            ])
            XCTAssertFalse(app.keyboards.firstMatch.exists)
            return capture
        }
        let (jobs, activity) = try withApp(["-KessikFixture", "jobsList"]) { app in
            let completed = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", completedTask)).firstMatch
            let jobs = try capture("jobs", index, in: app, keys: [
                "title": app.staticTexts["Tasks"].firstMatch,
                "completedJob": completed,
                "archive": app.buttons["Task options"].firstMatch,
            ])
            XCTAssertTrue(completed.isHittable)
            completed.tap()
            let activity = try capture("activity", index, in: app, keys: [
                "repoTitle": text("sample-app", in: app),
                "taskTitle": app.staticTexts[completedTask].firstMatch,
                "completed": app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Ready for review,")).firstMatch,
            ])
            XCTAssertFalse(app.buttons["Open the terminal"].firstMatch.exists)
            return (jobs, activity)
        }
        let drafts = try withApp(["-KessikListRead", "draftsFilled"]) { app in
            try capture("drafts", index, in: app, keys: [
                "title": app.navigationBars["Shadow drafts"].firstMatch,
                "count": app.staticTexts["1"].firstMatch,
                "countLabel": app.staticTexts["draft to review"].firstMatch,
                "draft": text("Fixture reply", in: app),
            ])
        }
        return ["chat": chat, "jobs": jobs, "activity": activity, "drafts": drafts]
    }

    private func withApp<T>(_ arguments: [String], perform: (XCUIApplication) throws -> T) rethrows -> T {
        let app = XCUIApplication.kessik(arguments)
        app.launch()
        defer { app.terminate() }
        return try perform(app)
    }

    private func text(_ words: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@ AND identifier != 'debug.state'", words)).firstMatch
    }

    private func capture(_ name: String, _ index: Int, in app: XCUIApplication,
                         keys: [String: XCUIElement]) throws -> Capture {
        for label in keys.keys.sorted() {
            let element = try XCTUnwrap(keys[label])
            XCTAssertTrue(element.waitForExistence(timeout: 10), "\(name) is missing \(label)")
        }
        let (_, still) = try waitForState(UIState(name, shows: ""), in: app)
        XCTAssertTrue(still, "\(name) did not come to rest")
        let frames = keys.mapValues(\.frame)
        for (label, frame) in frames {
            XCTAssertFalse(frame.isEmpty || !app.frame.intersects(frame), "\(name) \(label) is outside the screen")
        }
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "four-\(name)-\(index)"
        attachment.lifetime = .keepAlways
        add(attachment)
        let points = frames.mapValues { [$0.minX, $0.minY, $0.width, $0.height].map { Double($0) } }
        let data = try JSONSerialization.data(withJSONObject: points, options: .sortedKeys)
        report("FOUR_SCREEN \(name) \(index) frames \(String(decoding: data, as: UTF8.self))", in: self)
        return Capture(picture: Picture(screenshot), frames: frames)
    }
}
#endif
