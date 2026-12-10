import XCTest
@testable import Kessik

final class PillComposerTests: XCTestCase {
    func testSendIncrementsCountOnce() {
        XCTAssertEqual(PillComposer.nextSentCount(0, text: "Hello"), 1)
        XCTAssertEqual(PillComposer.nextSentCount(4, text: "  Hello  "), 5)
    }

    func testEmptyFieldDoesNotIncrementCount() {
        XCTAssertEqual(PillComposer.nextSentCount(2, text: ""), 2)
        XCTAssertEqual(PillComposer.nextSentCount(2, text: " \n  "), 2)
    }

    func testTrailingButtonMorphsBetweenVoiceAndSend() {
        XCTAssertEqual(PillComposer.trailing(text: "", hasVoice: true), .voice)
        XCTAssertEqual(PillComposer.trailing(text: "Hi", hasVoice: true), .send(enabled: true))
        XCTAssertEqual(PillComposer.trailing(text: "", hasVoice: false), .send(enabled: false))
    }
}
