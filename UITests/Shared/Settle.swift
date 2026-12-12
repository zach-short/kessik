import XCTest

/// Waits until `element` exists and its frame is the same in `steady` reads in a row, and returns
/// that frame. Fails the test after `timeout` seconds.
@discardableResult
func settle(_ element: XCUIElement, steady: Int = 3, timeout: TimeInterval = 10,
            file: StaticString = #filePath, line: UInt = #line) -> CGRect {
    let end = Date().addingTimeInterval(timeout)
    guard element.waitForExistence(timeout: timeout) else {
        XCTFail("No element to settle: \(element)", file: file, line: line)
        return .null
    }
    var last = element.frame
    var same = 1
    while same < steady {
        guard Date() < end else {
            XCTFail("The frame did not settle: \(element)", file: file, line: line)
            break
        }
        Thread.sleep(forTimeInterval: 0.05)
        let next = element.frame
        same = next == last ? same + 1 : 1
        last = next
    }
    return last
}
