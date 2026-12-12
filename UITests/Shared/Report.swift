import XCTest

/// Writes a result line to the test log and keeps it with the test's own result.
func report(_ line: String, in test: XCTestCase) {
    print(line)
    let attachment = XCTAttachment(string: line)
    attachment.lifetime = .keepAlways
    test.add(attachment)
}

extension XCTestCase {
    /// Keeps a picture of the screen with the test's result.
    func keepScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
