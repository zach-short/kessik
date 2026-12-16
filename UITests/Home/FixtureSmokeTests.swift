#if DEBUG && targetEnvironment(simulator) && KESSIK_HOME
import XCTest

/// Row 185: each new fixture opens to the screen it promises, so rows 181, 182 and 184 can run their
/// own checks. One test a fixture, each asserting the element on screen. Made-up data only.
///
/// Launch arguments: `-KessikUITest -KessikFixture <name>`.
@MainActor
final class FixtureSmokeTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        app?.terminate()
        app = nil
    }

    private func launch(_ fixture: String) {
        app = XCUIApplication.kessik(["-KessikFixture", fixture])
        app.launch()
    }

    private func any(_ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    private func rows(_ text: String) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text))
    }

    private func expect(_ texts: [String], file: StaticString = #filePath, line: UInt = #line) {
        for text in texts {
            XCTAssertTrue(any(text).waitForExistence(timeout: 15), "Not on screen: \(text)", file: file, line: line)
        }
    }

    // MARK: Row 182: a completed task page with the worker's screen

    private static let task = "Fix the sort order in the task list"

    /// Opens the fixture's one task from the Tasks tab and waits for its page.
    private func openTask(_ fixture: String, file: StaticString = #filePath, line: UInt = #line) {
        launch(fixture)
        let row = rows(Self.task).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20), "No task row", file: file, line: line)
        row.tap()
        XCTAssertTrue(app.descendants(matching: .any)["task.brief"].waitForExistence(timeout: 15),
                      "No task page", file: file, line: line)
    }

    func testWorkerPass() {
        openTask("workerPass")
        expect(["Checks on screen: swift test passed.", "Changed: Sources/Sort.swift."])
    }

    func testWorkerSkipped() {
        openTask("workerSkipped")
        expect(["npm test skipped or ran no tests"])
    }

    func testWorkerLaterFailed() {
        openTask("workerLaterFailed")
        expect(["swift test passed", "swift build -c release failed"])
    }

    func testWorkerPartial() {
        openTask("workerPartial")
        expect(["Did not apply: Sources/Filter.swift."])
    }

    func testWorkerPlainStop() {
        openTask("workerPlainStop")
        expect(["No check or change on the worker's screen."])
    }

    func testWorkerApproval() {
        openTask("workerApproval")
        expect(["Needs you: the worker asks permission", "git push origin main"])
    }

    func testWorkerNoScreen() {
        openTask("workerNoScreen")
        expect(["No check could be read."])
        XCTAssertFalse(any("Checks on screen").exists)
    }

    // MARK: Row 184: a chat reply with one-tap suggestions

    func testChatSuggestions() {
        launch("chatSuggestions")
        for id in ["chat.suggestion.task.91", "chat.suggestion.project.sample-app", "chat.suggestion.draft.12"] {
            XCTAssertTrue(app.buttons[id].waitForExistence(timeout: 20), "No button \(id)")
        }
    }

    func testChatSuggestionDrafts() {
        launch("chatSuggestionDrafts")
        XCTAssertTrue(app.buttons["chat.suggestion.drafts"].waitForExistence(timeout: 20))
    }

    // MARK: Row 181: two same-title tasks in two projects, and an archived task

    func testSameTitleTasks() {
        launch("sameTitleTasks")
        XCTAssertTrue(any("Archived task #93").waitForExistence(timeout: 20))
        XCTAssertTrue(rows("Worker #91").firstMatch.exists)
        XCTAssertTrue(rows("Worker #92").firstMatch.exists)
        XCTAssertEqual(rows(Self.task).count, 2)
        app.buttons["Tasks"].firstMatch.tap()
        let tasks = rows(Self.task)
        XCTAssertTrue(tasks.firstMatch.waitForExistence(timeout: 10))
        XCTAssertGreaterThanOrEqual(tasks.count, 2)
        XCTAssertFalse(any("Rotate the build log every week").exists)
    }
}
#endif
