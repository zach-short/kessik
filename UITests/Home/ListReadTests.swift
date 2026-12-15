#if DEBUG
import XCTest

/// The success controls check the meaning of the labels used to score the failure captures.
@MainActor
final class ListReadTests: XCTestCase {
    private enum Page: String {
        case jobs, archive, drafts

        var title: String {
            switch self {
            case .jobs: "Tasks"
            case .archive: "Archived tasks"
            case .drafts: "Shadow drafts"
            }
        }

        var emptyText: String {
            switch self {
            case .jobs: "No tasks yet."
            case .archive: "No archived tasks."
            case .drafts: "No shadow drafts yet."
            }
        }

        var firstRow: String {
            switch self {
            case .jobs: "Fixture starting job"
            case .archive: "Fixture archived failure"
            case .drafts: "Fixture reply"
            }
        }
    }

    private enum Read: String {
        case failure = "Failure"
        case empty = "Empty"
        case filled = "Filled"
    }

    func testJobsFailure() throws { try capture(.jobs, .failure) }
    func testJobsEmpty() throws { try capture(.jobs, .empty) }
    func testJobsFilled() throws { try capture(.jobs, .filled) }
    func testArchiveFailure() throws { try capture(.archive, .failure) }
    func testArchiveEmpty() throws { try capture(.archive, .empty) }
    func testArchiveFilled() throws { try capture(.archive, .filled) }
    func testDraftsFailure() throws { try capture(.drafts, .failure) }
    func testDraftsEmpty() throws { try capture(.drafts, .empty) }
    func testDraftsFilled() throws { try capture(.drafts, .filled) }

    private func capture(_ page: Page, _ read: Read) throws {
        let scenario = page.rawValue + read.rawValue
        let app = XCUIApplication.kessik(["-KessikListRead", scenario])
        app.launch()
        defer { app.terminate() }

        func label(_ text: String) -> XCUIElement {
            app.descendants(matching: .any)
                .matching(NSPredicate(format: "label CONTAINS %@ AND identifier != 'debug.state'", text))
                .firstMatch
        }

        let failure = label("Synthetic initial read failure.")
        let empty = label(page.emptyText)
        let filled = label(page.firstRow)
        let expected = switch read {
        case .failure: failure
        case .empty: empty
        case .filled: filled
        }
        let reached = expected.waitForExistence(timeout: 15)
        let onPage = page == .jobs ? app.buttons["Task options"].exists : app.navigationBars[page.title].exists
        let hasFailure = failure.exists
        let hasEmpty = empty.exists
        let hasRow = filled.exists
        let zero = page == .drafts && app.staticTexts["0"].exists && app.staticTexts["drafts to review"].exists
        let one = page == .drafts && app.staticTexts["1"].exists && app.staticTexts["draft to review"].exists
        let retry = app.buttons.matching(NSPredicate(format: "label IN %@", ["Try again", "Retry"])).firstMatch
        let hasRetry = retry.exists
        let observation: [String: Any] = [
            "scenario": scenario, "title": page.title, "page": onPage,
            "failure": hasFailure, "empty": hasEmpty, "filled": hasRow,
            "zeroCount": zero, "oneCount": one,
            "retry": hasRetry, "retryEnabled": hasRetry && retry.isEnabled && retry.isHittable
        ]
        let data = try JSONSerialization.data(withJSONObject: observation, options: .sortedKeys)
        let json = String(decoding: data, as: UTF8.self)
        print("LIST_READ \(json)")
        let attachment = XCTAttachment(string: json)
        attachment.name = "list-read-\(scenario)"
        attachment.lifetime = .keepAlways
        add(attachment)
        keepScreenshot(scenario)

        XCTAssertTrue(onPage, "Expected the \(page.title) navigation bar")
        XCTAssertTrue(reached, "Missing content for \(scenario)")
        XCTAssertEqual(hasFailure, read == .failure, scenario)
        XCTAssertEqual(hasRow, read == .filled, scenario)
        XCTAssertEqual(hasEmpty, read == .empty, scenario)
        if page == .drafts {
            XCTAssertFalse(zero, scenario)
            XCTAssertEqual(one, read == .filled, scenario)
        }
    }
}
#endif

#if DEBUG && targetEnvironment(simulator)
import notify
import XCTest

@MainActor
final class ListRefreshTests: XCTestCase {
    func testEmptyTaskRefresh() {
        checkEmptyRefresh("jobsEmptyRefresh", name: "tasks", title: "No tasks yet")
    }

    func testEmptyDraftRefresh() {
        checkEmptyRefresh("draftsEmptyRefresh", name: "drafts", title: "No shadow drafts yet")
    }

    private func checkEmptyRefresh(_ scenario: String, name: String, title: String) {
        let signal = UUID().uuidString
        let app = XCUIApplication.kessik(["-KessikListRead", scenario])
        app.launchEnvironment["KessikListSignal"] = signal
        app.launch()
        defer { app.terminate() }

        let loading = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Loading " + name)).firstMatch
        let empty = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
        for step in 1...3 {
            let pending = step != 2
            XCTAssertTrue((pending ? loading : empty).waitForExistence(timeout: 10))
            XCTAssertFalse((pending ? empty : loading).exists)
            keepScreenshot(scenario + "-\(step)")
            XCTAssertEqual(notify_post("com.example.kessik.\(signal).\(step)"), 0)
        }
        XCTAssertTrue(empty.waitForExistence(timeout: 10))
        XCTAssertFalse(loading.exists)
    }

    func testJobsRefreshFailure() throws {
        try capture("jobsRefreshFailure", title: "Tasks", row: "Fixture starting job", empty: "No tasks yet.")
    }

    func testArchiveRefreshFailure() throws {
        try capture("archiveRefreshFailure", title: "Archived tasks", row: "Fixture archived failure",
                    empty: "No archived tasks.")
    }

    func testDraftsRefreshFailure() throws {
        try capture("draftsRefreshFailure", title: "Shadow drafts", row: "Fixture reply",
                    empty: "No shadow drafts yet.")
    }

    private func capture(_ scenario: String, title: String, row: String, empty: String) throws {
        let signal = UUID().uuidString
        let app = XCUIApplication.kessik(["-KessikListRead", scenario])
        app.launchEnvironment["KessikListSignal"] = signal
        app.launch()
        defer { app.terminate() }

        func post(_ step: Int) {
            XCTAssertEqual(notify_post("com.example.kessik.\(signal).\(step)"), 0, "Signal \(step)")
        }

        func held(_ step: Int) throws -> Bool {
            let name = "\(scenario)-held-\(step)"
            let match = NSPredicate(format: "identifier == 'debug.state' AND value CONTAINS %@", name)
            guard app.otherElements.matching(match).firstMatch.waitForExistence(timeout: 15) else {
                return false
            }
            return try debugState(app)["fixture"] as? String == name
        }

        func label(_ text: String) -> XCUIElement {
            app.descendants(matching: .any)
                .matching(NSPredicate(format: "label CONTAINS %@ AND identifier != 'debug.state'", text))
                .firstMatch
        }

        func zero() -> Bool {
            scenario == "draftsRefreshFailure" && app.staticTexts["0"].exists
                && app.staticTexts["drafts to review"].exists
        }

        let bar = title == "Tasks" ? app.buttons["Task options"] : app.navigationBars[title]
        let item = label(row)
        let errorElement = label("Synthetic refresh read failure.")
        let held1 = try held(1)
        let page = bar.waitForExistence(timeout: 10)
        let loading = label("Loading").exists
        let pendingRow = item.exists
        let pendingEmpty = label(empty).exists
        let pendingZero = zero()
        keepScreenshot("\(scenario)-pending")
        XCTAssertTrue(held1 && page, "First request on \(title)")
        XCTAssertFalse(pendingRow || errorElement.exists, "First response arrived before release")
        guard held1 && page else { return }

        post(1)
        let filled = item.waitForExistence(timeout: 15)
        keepScreenshot("\(scenario)-filled")
        XCTAssertTrue(filled && bar.exists, "Missing successful read on \(title)")
        XCTAssertFalse(errorElement.exists, "Refresh failed before request")
        guard filled else { return }

        post(2)
        let held2 = try held(2)
        let refreshingRow = item.exists
        let refreshingEmpty = label(empty).exists
        let refreshingZero = zero()
        keepScreenshot("\(scenario)-refreshing")
        XCTAssertTrue(held2 && bar.exists, "Refresh request on \(title)")
        XCTAssertFalse(errorElement.exists, "Refresh failed before release")
        guard held2 else { return }

        post(3)
        let failed = errorElement.waitForExistence(timeout: 15)
        let retry = app.buttons.matching(NSPredicate(format: "label IN %@", ["Retry", "Try again"])).firstMatch
        let hasRetry = retry.exists
        let observation: [String: Any] = [
            "scenario": scenario, "title": title, "page": page && bar.exists,
            "held1": held1, "held2": held2, "loading": loading, "pendingRow": pendingRow,
            "pendingEmpty": pendingEmpty, "pendingZeroCount": pendingZero,
            "filled": filled, "refreshingRow": refreshingRow, "refreshingEmpty": refreshingEmpty,
            "refreshingZeroCount": refreshingZero, "failure": failed, "row": item.exists,
            "empty": label(empty).exists, "zeroCount": zero(), "retry": hasRetry,
            "retryEnabled": hasRetry && retry.isEnabled && retry.isHittable,
            "stale": label("may be out of date").exists
        ]
        keepScreenshot("\(scenario)-failed")
        let data = try JSONSerialization.data(withJSONObject: observation, options: .sortedKeys)
        let json = String(decoding: data, as: UTF8.self)
        print("LIST_REFRESH \(json)")
        let attachment = XCTAttachment(string: json)
        attachment.name = "list-refresh-\(scenario)"
        attachment.lifetime = .keepAlways
        add(attachment)
        XCTAssertTrue(failed && bar.exists, "Missing refresh failure on \(title)")
    }
}
#endif
