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

    // Item 100: the send circle sits inside the pill with one margin on top, bottom and right.

    func testSendCircleIsInsetTheSameOnEverySide() {
        let layout = PillComposer.Layout.self
        let slot = PillComposer.slotSize(.send)
        XCTAssertEqual(layout.inset, 6)
        XCTAssertLessThan(layout.circle, layout.height, "the circle is smaller than the pill")
        // The circle is centered in a slot as high as the pill and flush with its right end,
        // so the gap to the top, the bottom and the right edge is the same.
        XCTAssertEqual(slot, layout.height)
        XCTAssertEqual((slot - layout.circle) / 2, layout.inset)
        XCTAssertEqual(layout.circle + 2 * layout.inset, layout.height)
    }

    func testPillEndsAreRound() {
        XCTAssertEqual(PillComposer.corner, PillComposer.Layout.height / 2)
    }

    func testEveryButtonKeepsAFullTarget() {
        for control in [PillComposer.Control.add, .mic, .voice, .send] {
            XCTAssertGreaterThanOrEqual(PillComposer.slotSize(control), 44, "\(control)")
        }
    }

    func testAddAndMicSlotsMatchTheSendSlot() {
        // The + (item 68) and mic (item 69) slots drop in with no change to height or inset.
        XCTAssertEqual(PillComposer.slotSize(.add), PillComposer.slotSize(.send))
        XCTAssertEqual(PillComposer.slotSize(.mic), PillComposer.slotSize(.send))
        XCTAssertEqual(PillComposer.controls(text: "Hi", hasAdd: true, hasMic: true, hasVoice: false),
                       [.add, .mic, .send], "+ leads, mic sits just before send")
    }

    func testAccessoryTextStopsBeforeAccessibilitySizes() {
        XCTAssertFalse(PillComposer.accessoryTextLimit.isAccessibilitySize)
    }

    func testTextClearsTheRoundEnd() {
        XCTAssertGreaterThanOrEqual(PillComposer.Layout.textLeading, PillComposer.Layout.inset)
    }

    func testSendFillFollowsTheGivenAccent() {
        XCTAssertEqual(PillComposer.sendFill(enabled: true), Theme.accent)
        XCTAssertEqual(PillComposer.sendFill(enabled: true, accent: .blue), .blue)
        XCTAssertEqual(PillComposer.sendFill(enabled: false, accent: .blue), Theme.surfaceRaised)
    }
}
