#if DEBUG && targetEnvironment(simulator) && KESSIK_HOME
import XCTest

/// Item 184: an independent check that one tap on a chat suggestion reaches the place it promises.
///
/// Fixtures (row 185, made-up data): `chatSuggestions` is a chat whose last reply names task 91,
/// project sample-app and draft 12; `chatSuggestionDrafts` names the drafts list. The one job is
/// #91 "Tidy the settings page" in sample-app; the repo list is sample-app and sample-site.
///
/// Each case reads the destination from the screen, not from the button's own label:
///   - task: the task page ("task.brief") with the job's title and its project in the header. A
///     page that merely opened would not pass.
///   - project: the Tasks tab filtered to sample-app (page title, project chip "sample-app, All",
///     the job row), with no sample-site.
///   - draft and drafts: the "Shadow drafts" page whose back button names the starting chat.
/// The expected values live only in this file. Every case also checks that nothing was sent,
/// approved, stopped or replied to, and that backing out returns to the same conversation.
///
/// Limits (the fixtures cannot do these, and this row may not add to them):
///   - A stale card, a stale account and a target removed after the reply are NOT run. No fixture
///     changes the account or removes a target, and a send is refused in sample mode ("Choose a Mac
///     first.": the text stays in the composer, no message is added), so the reply can never stop
///     being the last. The product's guards for these are unexercised here. Denominator: the cases
///     below, 0 of 3 stale cases.
///   - Draft 12 and the drafts list land on the same page. In sample mode that page cannot load its
///     list ("Could not load drafts"), so which draft is open is not observable: only the page.
///   - One job and one account: a task swapped for another task cannot be told from the right one
///     by title, only a swap across kinds (task, project, drafts) is caught.
///   - Real network reads, a second account and the real drafts list are not exercised.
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

    /// Nothing that would reach a worker or the Mac is on screen after a tap.
    private func checkNothingSent(_ context: String) {
        for label in ["Approve", "Reject", "Stop", "Send reply", "Dispatch", "Start the job"] {
            XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", label)).firstMatch.exists,
                           "\(context): control \"\(label)\" on screen")
        }
    }

    /// The starting conversation is back: the same question, the reply and all three buttons.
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

    /// A check that only asks "did the chat's buttons go away" is satisfied by a swapped
    /// destination. Here the project button stands in for a task button whose target was swapped:
    /// the weak check passes, the strong check of this file fails.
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
