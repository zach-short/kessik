#if DEBUG && targetEnvironment(simulator) && KESSIK_HOME
import XCTest

@MainActor
final class BoardChatInteractionTests: XCTestCase {
    private var app: XCUIApplication!

    func testProjectTypoShortNameAndFollowUp() throws {
        try launch("request")
        defer { app.terminate() }

        for text in ["Open work is kessik", "Kes board", "Show the board"] {
            let field = app.descendants(matching: .any).matching(NSPredicate(
                format: "elementType == %d OR elementType == %d",
                XCUIElement.ElementType.textView.rawValue, XCUIElement.ElementType.textField.rawValue)).firstMatch
            XCTAssertTrue(field.waitForExistence(timeout: 6) && field.isHittable)
            field.tap()
            app.typeText(text)
            XCTAssertEqual(field.value as? String, text)
            let send = app.buttons["Send"].firstMatch
            XCTAssertTrue(send.isHittable && send.isEnabled)
            send.tap()
            if text == "Show the board" {
                // The explicit command must open this same project without a second tap.
                checkBoard()
            } else {
                XCTAssertTrue(app.staticTexts[text].firstMatch.waitForExistence(timeout: 6),
                              "A previous action must not pass for a fresh response")
                checkAction()
            }
        }
    }

    func testExistingGuidanceOpensBoardWithoutRetyping() throws {
        try launch("legacy")
        defer { app.terminate() }
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        checkAction()
        action.tap()
        checkBoard()
    }

    private func launch(_ mode: String) throws {
        continueAfterFailure = false
        app = .kessik(["-KessikFixture", "emptyChat", "-KessikBoardChat", mode])
        app.launch()
        XCTAssertEqual(try debugState(app)["fixture"] as? String, "emptyChat")
    }

    private var action: XCUIElement { app.buttons["chat.board.open"].firstMatch }

    private func checkAction() {
        XCTAssertTrue(action.waitForExistence(timeout: 6) && action.isHittable && action.isEnabled)
        XCTAssertEqual(action.label, "Open board for kessik")
        XCTAssertFalse(app.navigationBars["Choose a project"].exists)
    }

    private func checkBoard() {
        XCTAssertTrue(app.navigationBars["kessik"].waitForExistence(timeout: 6))
        XCTAssertFalse(app.navigationBars["Choose a project"].exists)
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@",
                                                  "Keep unsent questions after a disconnect")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 6) && row.isHittable)
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Sort the inventory list'")).firstMatch.exists)
        let photo = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        photo.name = "Selected project board"
        photo.lifetime = .keepAlways
        add(photo)
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["kessik"].waitForNonExistence(timeout: 6))
    }
}
#endif
