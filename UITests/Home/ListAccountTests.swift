#if DEBUG && targetEnvironment(simulator)
import notify
import XCTest

@MainActor
final class ListAccountTests: XCTestCase {
    func testJobsAccount() throws {
        try capture("jobsAccount", title: "Tasks", original: "Fixture starting job",
                    replacement: "Fixture waiting job")
    }

    func testArchiveAccount() throws {
        try capture("archiveAccount", title: "Archived tasks", original: "Fixture archived failure",
                    replacement: "Fixture archived replacement")
    }

    func testDraftsAccount() throws {
        try capture("draftsAccount", title: "Shadow drafts", original: "Fixture reply",
                    replacement: "Fixture invitation")
    }

    private func capture(_ scenario: String, title: String, original: String, replacement: String) throws {
        let signal = UUID().uuidString
        let app = XCUIApplication.kessik(["-KessikListRead", scenario])
        app.launchEnvironment["KessikListSignal"] = signal
        app.launch()
        defer { app.terminate() }

        func advance(_ step: Int, to stage: String) throws -> Bool {
            XCTAssertEqual(notify_post("com.example.kessik.\(signal).\(step)"), 0, "Signal \(step)")
            let name = "\(scenario)-\(stage)"
            let match = NSPredicate(format: "identifier == 'debug.state' AND value CONTAINS %@", name)
            guard app.otherElements.matching(match).firstMatch.waitForExistence(timeout: 15) else {
                return false
            }
            return try debugState(app)["fixture"] as? String == name
        }

        func label(_ text: String) -> XCUIElement {
            let predicate = NSPredicate(format: "label CONTAINS %@ AND identifier != 'debug.state'", text)
            let matches = app.descendants(matching: .any).matching(predicate)
            // A draft button can combine its subject with the sender and body.
            if text == "Fixture reply" {
                return matches.matching(NSPredicate(
                    format: "NOT (label CONTAINS %@) AND NOT (label CONTAINS %@)",
                    "Fixture reply with", "Fixture reply on account B"
                )).firstMatch
            }
            return matches.firstMatch
        }

        let bar = title == "Tasks" ? app.buttons["Task options"] : app.navigationBars[title]
        let item = label(original)
        let other = label(replacement)
        let errorElement = label("Synthetic initial read failure.")
        let retry = app.buttons.matching(NSPredicate(format: "label IN %@", ["Try again", "Retry"])).firstMatch

        func observe() -> [String: Bool] {
            let drafts = scenario == "draftsAccount"
            let plural = drafts && app.staticTexts["drafts to review"].exists
            let hasRetry = retry.exists
            return [
                "failure": errorElement.exists, "originalRow": item.exists, "replacementRow": other.exists,
                "zeroCount": plural && app.staticTexts["0"].exists,
                "oneCount": drafts && app.staticTexts["1"].exists && app.staticTexts["draft to review"].exists,
                "twoCount": plural && app.staticTexts["2"].exists,
                "retry": hasRetry, "retryEnabled": hasRetry && retry.isEnabled && retry.isHittable
            ]
        }

        let filled = item.waitForExistence(timeout: 15) && bar.waitForExistence(timeout: 10)
        keepScreenshot("\(scenario)-filled")
        XCTAssertTrue(filled, "Missing initial account A row on \(title)")
        XCTAssertFalse(errorElement.exists || other.exists, "Unexpected initial response")
        guard filled else { return }

        let pending = try advance(1, to: "a-pending")
        keepScreenshot("\(scenario)-a-pending")
        XCTAssertTrue(pending && bar.exists, "Missing account A refresh on \(title)")
        XCTAssertFalse(errorElement.exists, "Failure before account switch")
        guard pending else { return }

        let bError = try advance(2, to: "b-error")
        let failed = errorElement.waitForExistence(timeout: 15)
        let atError = observe()
        keepScreenshot("\(scenario)-b-error")
        XCTAssertTrue(bError && failed && bar.exists, "Missing account B failure on \(title)")
        guard bError && failed else { return }

        let late = try advance(3, to: "late")
        keepScreenshot("\(scenario)-late")
        let afterLate = observe()
        let page = bar.exists
        let observation: [String: Any] = [
            "scenario": scenario, "title": title, "page": page, "filled": filled,
            "pending": pending, "bError": bError, "late": late,
            "atError": atError, "afterLate": afterLate
        ]
        let data = try JSONSerialization.data(withJSONObject: observation, options: .sortedKeys)
        let json = String(decoding: data, as: UTF8.self)
        print("LIST_ACCOUNT \(json)")
        let attachment = XCTAttachment(string: json)
        attachment.name = "list-account-\(scenario)"
        attachment.lifetime = .keepAlways
        add(attachment)
        XCTAssertTrue(late && page, "Missing late account A response on \(title)")
    }
}
#endif
