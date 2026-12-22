#if DEBUG && targetEnvironment(simulator) && KESSIK_HOME
import XCTest

@MainActor
final class SuggestedActionChallengeTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() { continueAfterFailure = false }

    override func tearDown() {
        app?.terminate()
        app = nil
    }

    private let taskID = "chat.suggestion.task.91"
    private let projectID = "chat.suggestion.project.sample-app"
    private let draftID = "chat.suggestion.draft.12"
    private let draftsID = "chat.suggestion.drafts"
    private let starting = "What should I look at first this morning?"
    private let reply = "Check task 91 first"
    private let jobTitle = "Tidy the settings page"

    private func launch(_ fixture: String = "chatSuggestions") {
        app = XCUIApplication.kessik(["-KessikFixture", fixture])
        app.launch()
    }

    private func button(_ id: String) -> XCUIElement { app.buttons[id] }

    private func text(_ label: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", label)).firstMatch
    }

    private func appears(_ element: XCUIElement, _ what: String, timeout: TimeInterval = 12) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), "Not on screen: \(what)")
    }

    private var taskPage: XCUIElement { app.descendants(matching: .any)["task.brief"] }
    private var draftsPage: XCUIElement { app.navigationBars["Shadow drafts"] }
    private var tasksTitle: XCUIElement { app.staticTexts["tasks-page-title"] }

    private func tapReady(_ id: String) {
        appears(button(id), id, timeout: 20)
        XCTAssertTrue(button(id).isHittable, "\(id) is covered")
        button(id).tap()
    }

    private func checkNothingSent(_ context: String) {
        for label in ["Approve", "Reject", "Stop", "Send reply", "Dispatch", "Start the job"] {
            XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", label)).firstMatch.exists,
                           "\(context): control \"\(label)\" on screen")
        }
    }

    private func checkConversation(_ context: String, buttons: [String]? = nil) {
        appears(text(starting), "starting question after \(context)")
        XCTAssertTrue(text(reply).exists, "reply missing after \(context)")
        for id in buttons ?? [taskID, projectID, draftID] {
            XCTAssertTrue(button(id).waitForExistence(timeout: 8), "\(id) missing after \(context)")
        }
    }

    // MARK: Valid destinations

    func testTaskButtonOpensThatTaskAndBackReturnsToTheChat() {
        launch()
        tapReady(taskID)
        appears(taskPage, "task page")
        XCTAssertTrue(app.staticTexts[jobTitle].firstMatch.exists, "wrong task: no \(jobTitle)")
        XCTAssertEqual(app.buttons["Edit project appearance"].firstMatch.value as? String, "sample-app",
                       "wrong project on the task page")
        XCTAssertFalse(draftsPage.exists)
        XCTAssertFalse(tasksTitle.exists)
        checkNothingSent("task page")
        app.buttons["Back"].firstMatch.tap()
        checkConversation("backing out of the task")
        XCTAssertFalse(taskPage.exists)
    }

    func testProjectButtonOpensTheTasksOfThatProjectOnly() {
        launch()
        tapReady(projectID)
        appears(tasksTitle, "Tasks page")
        appears(app.buttons["sample-app, All"].firstMatch, "project chip sample-app")
        appears(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", jobTitle)).firstMatch, "job row")
        XCTAssertFalse(text("sample-site").exists, "another project is on the page")
        XCTAssertFalse(taskPage.exists)
        XCTAssertFalse(draftsPage.exists)
        checkNothingSent("project page")
        app.buttons["Chat"].firstMatch.tap()
        checkConversation("returning to Chat from the project's tasks")
    }

    func testDraftButtonOpensTheDraftsPageAndBackReturnsToTheChat() {
        launch()
        tapReady(draftID)
        appears(draftsPage, "Shadow drafts page")
        XCTAssertFalse(taskPage.exists)
        XCTAssertFalse(tasksTitle.exists)
        XCTAssertEqual(draftsPage.buttons["BackButton"].label, String(starting.dropLast()),
                       "the drafts page does not lead back to the starting conversation")
        checkNothingSent("drafts page")
        app.buttons["BackButton"].firstMatch.tap()
        checkConversation("backing out of drafts")
    }

    func testDraftsButtonOpensTheDraftsPage() {
        launch("chatSuggestionDrafts")
        tapReady(draftsID)
        appears(draftsPage, "Shadow drafts page")
        XCTAssertFalse(taskPage.exists)
        XCTAssertFalse(tasksTitle.exists)
        checkNothingSent("drafts page")
        app.buttons["BackButton"].firstMatch.tap()
        appears(text("Anything in the mail?"), "starting question")
        appears(button(draftsID), "drafts button after backing out")
    }

    // MARK: Double tap

    func testDoubleTapOpensOnePageAndOneBackReturns() {
        launch()
        appears(button(taskID), taskID, timeout: 20)
        button(taskID).doubleTap()
        appears(taskPage, "task page")
        Thread.sleep(forTimeInterval: 1.5)
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "task.brief").count, 1)
        checkNothingSent("after a double tap")
        app.buttons["Back"].firstMatch.tap()
        checkConversation("one Back after a double tap")
        XCTAssertFalse(taskPage.exists, "a second page was stacked by the double tap")
    }

    // MARK: Sensitivity

    func testPageOpenedCheckIsTooWeakAndThisCheckIsNot() {
        launch()
        tapReady(projectID)
        appears(tasksTitle, "Tasks page")
        let weakPasses = !button(taskID).exists
        let strongPasses = taskPage.exists && app.staticTexts[jobTitle].firstMatch.exists
        XCTAssertTrue(weakPasses, "the weak check should pass on the wrong page")
        XCTAssertFalse(strongPasses, "the strong check must reject the wrong page")
    }
}
#endif
