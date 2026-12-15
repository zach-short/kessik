#if DEBUG && targetEnvironment(simulator) && KESSIK_HOME
import XCTest

@MainActor
final class TaskAskInteractionTests: XCTestCase {
    private let app = XCUIApplication.kessik(["-KessikFixture", "jobsList", "-KessikAskLostReply"])
    private let first = "Task 1 is in progress."
    private let second = "Task 1 now needs a decision."

    func testFollowUpAfterLostReplyAndTaskSwitch() throws {
        continueAfterFailure = false
        app.launch()
        defer { app.terminate() }
        XCTAssertEqual(try debugState(app)["fixture"] as? String, "jobsList")

        open(1)
        ask("How is it going?")
        // The mini saved the answer but the phone did not receive it.
        tap(app.buttons["task.ask.retry"].firstMatch)
        checkVisible(first)
        XCTAssertFalse(app.staticTexts[second].exists, "Retry created a second turn")
        ask("And now?")
        checkVisible(second)
        let photo = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        photo.name = "Task conversation after recovery"
        photo.lifetime = .keepAlways
        add(photo)
        close()

        // Both tasks have the same project. The project cannot serve as the history key.
        open(4)
        checkVisible("Task 4 needs your input.")
        XCTAssertFalse(app.staticTexts[first].exists)
        XCTAssertFalse(app.staticTexts[second].exists)
        close()

        open(1)
        checkVisible(second)
        XCTAssertFalse(app.staticTexts["Task 4 needs your input."].exists)
        for text in ["How is it going?", first, "And now?", second] {
            XCTAssertEqual(app.staticTexts.matching(NSPredicate(format: "label == %@", text)).count, 1,
                           "Missing or duplicated history: \(text)")
        }
    }

    private var field: XCUIElement {
        let inputs = NSPredicate(format: "elementType == %d OR elementType == %d",
                                 XCUIElement.ElementType.textView.rawValue, XCUIElement.ElementType.textField.rawValue)
        return app.descendants(matching: .any).matching(inputs).firstMatch
    }

    private func tap(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 6) && element.isHittable && element.isEnabled,
                      "Cannot use \(element)")
        element.tap()
    }

    private func open(_ number: Int) {
        let title = "Sample job number \(number): make one small change and check it"
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch)
        tap(app.buttons["task.ask.open"].firstMatch)
        XCTAssertTrue(field.waitForExistence(timeout: 6) && field.isHittable)
    }

    private func ask(_ question: String) {
        tap(field)
        app.typeText(question)
        XCTAssertEqual(field.value as? String, question)
        tap(app.buttons["Send"].firstMatch)
    }

    private func checkVisible(_ text: String) {
        let answer = app.staticTexts[text].firstMatch
        XCTAssertTrue(answer.waitForExistence(timeout: 6) && answer.isHittable)
        XCTAssertLessThan(answer.frame.maxY, field.frame.minY, "Composer hides the latest answer")
    }

    private func close() {
        tap(app.buttons["task.ask.back"].firstMatch)
        XCTAssertTrue(app.buttons["task.ask.open"].firstMatch.waitForExistence(timeout: 6))
        tap(app.buttons["Back"].firstMatch)
    }
}
#endif
