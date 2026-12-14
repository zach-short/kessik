#if DEBUG && targetEnvironment(simulator) && KESSIK_HOME
import XCTest

@MainActor
final class FourScreenTests: XCTestCase {
    private let completedTask = "Sample job number 2: make one small change and check it"

    private struct Capture {
        let picture: Picture
        let frames: [String: CGRect]
    }

    func testJobsArchiveLinkAtScrollEnd() throws {
        try withApp(["-KessikFixture", "jobsList"]) { app in
            let jobs = app.navigationBars["Jobs"].firstMatch
            let destination = app.navigationBars["Archived jobs"].firstMatch
            let archive = app.buttons.matching(identifier: "Archived jobs")
            let completed = text("Sample job number 2:", in: app)
            guard jobs.waitForExistence(timeout: 15),
                  completed.waitForExistence(timeout: 10),
                  try debugState(app)["fixture"] as? String == "jobsList",
                  !destination.exists else {
                return XCTFail("Synthetic Jobs root did not load")
            }

            // jobsList never installs a ListReadFixture host. UITestMode gives
            // the app an empty host store, so the archive route performs no read.
            let (_, initiallyStill) = try waitForState(UIState("jobsArchiveTop", shows: ""), in: app)
            guard initiallyStill else { return XCTFail("Jobs root did not settle") }
            _ = try archivePosition("before", archive: archive, in: app)

            var clear = false
            for attempt in 1...3 {
                app.scrollPageDown()
                let (_, still) = try waitForState(UIState("jobsArchiveBottom", shows: ""), in: app)
                let position = try archivePosition("scrolled-\(attempt)", archive: archive, in: app)
                if still && position {
                    clear = true
                    break
                }
            }
            guard clear, jobs.exists, !destination.exists, !app.alerts.firstMatch.exists,
                  !app.keyboards.firstMatch.exists,
                  try debugState(app)["fixture"] as? String == "jobsList",
                  try archivePosition("before-tap", archive: archive, in: app) else {
                return XCTFail("Archive tap withheld. The Jobs root or an unobstructed archive row was not verified.")
            }

            archive.firstMatch.tap()
            guard destination.waitForExistence(timeout: 10) else {
                keepScreenshot("jobs-archive-missing-destination")
                return XCTFail("The Archived jobs navigation bar did not appear")
            }
            let (_, still) = try waitForState(UIState("jobsArchiveDestination", shows: ""), in: app)
            keepScreenshot("jobs-archive-destination")
            XCTAssertTrue(still, "The archive did not settle")
            XCTAssertFalse(jobs.exists, "The Jobs root remained visible")
            XCTAssertFalse(text("Sample job number", in: app).exists, "Active synthetic jobs appeared in the archive")
            XCTAssertFalse(app.buttons["Start a test job"].exists)
            let data = try JSONSerialization.data(withJSONObject: ["title": points(destination.frame)])
            report("JOBS_ARCHIVE destination \(String(decoding: data, as: UTF8.self))", in: self)
        }
    }

    private func archivePosition(_ stage: String, archive: XCUIElementQuery, in app: XCUIApplication) throws -> Bool {
        let screen = app.frame
        let title = app.navigationBars["Jobs"].firstMatch.frame
        let composer = NSPredicate(format: "label == %@ OR value == %@ OR placeholderValue == %@",
                                   "Message", "Message", "Message")
        let field = app.textFields.matching(composer).firstMatch
        let editor = field.exists ? field : app.textViews.matching(composer).firstMatch
        let editorFrame = editor.exists ? editor.frame : .zero
        let controls = ["Chat", "Tasks", "Work", "sessions-corner"].compactMap { name -> (String, CGRect)? in
            let button = app.buttons[name].firstMatch
            guard button.exists, !button.frame.isEmpty, screen.intersects(button.frame) else { return nil }
            return (name, button.frame)
        }
        // The single-line composer pill is 58 pt tall and centers the field.
        // Include extra space outside the hit frames of the tab controls.
        let chromeTop = controls.reduce(editorFrame.midY - 31) { min($0, $1.1.minY - 8) }
        let row = archive.count == 1 ? archive.firstMatch.frame : .zero
        let hittable = !row.isEmpty && archive.firstMatch.isHittable
        let clear = !title.isEmpty && !editorFrame.isEmpty && !controls.isEmpty && hittable
            && screen.contains(row) && row.minY > title.maxY && row.maxY < chromeTop
        let frames = Dictionary(uniqueKeysWithValues: controls).merging(
            ["rootTitle": title, "composerField": editorFrame, "archive": row, "screen": screen],
            uniquingKeysWith: { old, _ in old }
        )
        let data = try JSONSerialization.data(withJSONObject: [
            "frames": frames.mapValues(points), "bottomChromeTop": Double(chromeTop),
            "hittable": hittable, "clear": clear,
        ], options: .sortedKeys)
        keepScreenshot("jobs-archive-\(stage)")
        report("JOBS_ARCHIVE \(stage) \(String(decoding: data, as: UTF8.self))", in: self)
        return clear
    }

    private func points(_ rect: CGRect) -> [Double] {
        [rect.minX, rect.minY, rect.width, rect.height].map { Double($0) }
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
            let completed = app.buttons.containing(.staticText, identifier: completedTask).firstMatch
            let jobs = try capture("jobs", index, in: app, keys: [
                "title": app.navigationBars["Jobs"].firstMatch,
                "completedJob": completed,
                "archive": app.buttons["Archived jobs"].firstMatch,
            ])
            XCTAssertTrue(completed.isHittable)
            completed.tap()
            let activity = try capture("activity", index, in: app, keys: [
                "repoTitle": app.staticTexts["sample-app"].firstMatch,
                "taskTitle": app.staticTexts[completedTask].firstMatch,
                "completed": app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Done,")).firstMatch,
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
