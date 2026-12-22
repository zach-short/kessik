import XCTest

func report(_ line: String, in test: XCTestCase) {
    print(line)
    let attachment = XCTAttachment(string: line)
    attachment.lifetime = .keepAlways
    test.add(attachment)
}

extension XCTestCase {
    func keepScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
