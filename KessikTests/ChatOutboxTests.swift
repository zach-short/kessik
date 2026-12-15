import XCTest
@testable import Kessik

/// The hand-off from the shell's chat box to a chat (Kessik Home only).
@MainActor
final class ChatOutboxTests: XCTestCase {
    private let macA = UUID()
    private let macB = UUID()

    func testPreparingAProjectQuestionNeverSendsOrReplacesADraft() {
        let box = ChatOutbox()
        box.prepareProjectQuestion("sample-app")
        XCTAssertEqual(box.draftProject, "sample-app")
        XCTAssertEqual(box.draft, "What should we work on next in sample-app?")
        XCTAssertNil(box.pending)
        box.prepareProjectQuestion("another-app")
        XCTAssertEqual(box.draft, "What should we work on next in sample-app?")
        XCTAssertNotNil(box.notice)
        XCTAssertEqual(box.draftProject, "sample-app")
        box.draft = ""
        XCTAssertNil(box.draftProject)
        box.submit("Already sent")
        box.prepareProjectQuestion("another-app")
        XCTAssertTrue(box.draft.isEmpty)
        XCTAssertEqual(box.pending?.text, "Already sent")
    }

    func testASendWithNoChatOpenStartsANewChatThatTakesIt() {
        let outbox = ChatOutbox()
        outbox.submit("Hello")
        XCTAssertEqual(ChatOutbox.decide(top: nil, activeMac: macA), .startNew)
        let fresh = ChatTarget(convID: nil, mac: macA)
        outbox.route(to: fresh.instance)
        XCTAssertEqual(outbox.take(for: fresh.instance), "Hello")
        XCTAssertNil(outbox.pending, "a message never outlives one hand-off")
    }

    func testAnOldChatOpenedLaterDoesNotTakeAStaleMessage() {
        let outbox = ChatOutbox()
        let old = ChatTarget(convID: 7, mac: macA)
        outbox.submit("Aimed elsewhere")
        outbox.route(to: ChatTarget(convID: nil, mac: macA).instance)
        XCTAssertNil(outbox.take(for: old.instance))
        // Nothing took it: it goes back to the box with a notice.
        let id = outbox.pending!.id
        outbox.expire(id)
        XCTAssertNil(outbox.pending)
        XCTAssertEqual(outbox.draft, "Aimed elsewhere")
        XCTAssertEqual(outbox.notice, ChatOutbox.lostNotice)
        XCTAssertNil(outbox.take(for: old.instance))
    }

    func testAChatOnTheActiveMacTakesTheSendAndAChatOnAnotherMacDoesNot() {
        let top = ChatTarget(convID: 3, mac: macA)
        XCTAssertEqual(ChatOutbox.decide(top: top, activeMac: macA), .deliver(top.instance))
        XCTAssertEqual(ChatOutbox.decide(top: top, activeMac: macB), .startNew)
    }

    func testAReplyInFlightBouncesTheTextWithTheNotice() {
        let outbox = ChatOutbox()
        outbox.submit("Second question")
        let chat = ChatTarget(convID: 3, mac: macA)
        outbox.route(to: chat.instance)
        let body = outbox.take(for: chat.instance)
        outbox.bounce(try! XCTUnwrap(body))
        XCTAssertEqual(outbox.draft, "Second question")
        XCTAssertEqual(outbox.notice, "Wait for the reply to finish.")
    }

    func testAFailedSendKeepsBothTheFailedAndTheNewText() {
        let outbox = ChatOutbox()
        outbox.draft = "New text"
        outbox.restore("Failed text")
        XCTAssertEqual(outbox.draft, "Failed text\nNew text")
    }

    func testExpireIgnoresAnOtherMessage() {
        let outbox = ChatOutbox()
        outbox.submit("A")
        outbox.expire(UUID())
        XCTAssertEqual(outbox.pending?.text, "A")
    }

    func testPagesWithTheirOwnFieldHideTheBox() {
        XCTAssertTrue(AssistantRoute.drafts.hidesSharedBox)
        XCTAssertTrue(AssistantRoute.facts.hidesSharedBox)
        // A pushed chat is an earlier chat (item 127): read only, so the box steps aside.
        XCTAssertTrue(AssistantRoute.chat(ChatTarget(convID: nil, mac: nil)).hidesSharedBox)
        XCTAssertFalse(AssistantRoute.jobs.hidesSharedBox)
    }

    func testASecondSendNeverReplacesAWaitingOne() {
        let outbox = ChatOutbox()
        outbox.submit("First")
        outbox.submit("Second")
        XCTAssertEqual(outbox.pending?.text, "First")
        XCTAssertEqual(outbox.draft, "Second")
        XCTAssertEqual(outbox.notice, ChatOutbox.waitNotice)
    }

    func testARepeatedNoticeGetsANewID() {
        let outbox = ChatOutbox()
        outbox.bounce("A")
        let first = outbox.noticeID
        outbox.bounce("B", notice: ChatOutbox.waitNotice)
        XCTAssertNotEqual(first, outbox.noticeID)
    }
}
