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

@MainActor
final class ChatReceiptTests: XCTestCase {
    private struct Offline: Error {}

    private func answer(_ id: String?, recovered: Bool?, conv: Int = 8) -> AssistantReply.SentSurface {
        .init(conv: conv, turn: 24, message: 16, queuedBehind: false, requestId: id, recovered: recovered)
    }

    private var done: Assistant.Turn { .init(id: 24, convId: 8, status: "done") }

    func testOnlyTheCompletedSendCanStartTheRequestedTest() {
        var sent = answer("test", recovered: false)
        XCTAssertTrue(sent.permitsImmediateTest(after: done))
        XCTAssertFalse(sent.permitsImmediateTest(after: nil))
        for status in ["queued", "running", "error", "unknown"] {
            XCTAssertFalse(sent.permitsImmediateTest(after: .init(id: 24, convId: 8, status: status)))
        }
        XCTAssertFalse(sent.permitsImmediateTest(after: .init(id: 24, convId: 8, status: "done", error: "Interrupted")))
        XCTAssertFalse(sent.permitsImmediateTest(after: .init(id: 25, convId: 8, status: "done")))
        XCTAssertFalse(sent.permitsImmediateTest(after: .init(id: 24, convId: 9, status: "done")))
        sent.queuedBehind = true
        XCTAssertFalse(sent.permitsImmediateTest(after: done))
    }

    func testLostAcknowledgementReadsOnlyTheReceiptAndNeverGrantsAStart() async throws {
        let box = ChatOutbox()
        let id = UUID()
        let key = id.uuidString.lowercased()
        let payload = ChatOutbox.sendPayload("A private request", shown: nil, primary: nil)
        var calls = [String]()
        let sent = try await box.deliver(payload, id: id, account: "one", current: { true }) { verb, data in
            calls.append(verb)
            XCTAssertEqual(data["request_id"] as? String, key)
            if verb == "send" { throw Offline() }
            XCTAssertEqual(Set(data.keys), ["conv", "request_id"])
            XCTAssertTrue(data["conv"] is NSNull)
            XCTAssertTrue(try AssistantRequest.line(verb, payload: data).hasPrefix("send-receipt "))
            return self.answer(key, recovered: true)
        }
        XCTAssertEqual(calls, ["send", "send-receipt"])
        XCTAssertEqual(sent.turn, 24)
        XCTAssertFalse(sent.permitsImmediateTest(after: done))
    }

    func testManualRetryKeepsItsIDOnlyForTheSameRequestAndLogin() async throws {
        for (account, text, chat) in [("one", "hello", 8), ("two", "hello", 8), ("one", "other", 8), ("one", "hello", 9)] {
            let box = ChatOutbox()
            let original = UUID()
            let next = UUID()
            do {
                _ = try await box.deliver(ChatOutbox.sendPayload("hello", shown: 8, primary: nil),
                                          id: original, account: "one", current: { true }) { _, _ in throw Offline() }
                XCTFail("No receipt")
            } catch is Offline {}
            let retry = account == "one" && chat == 8 && text == "hello"
            let sent = try await box.deliver(ChatOutbox.sendPayload(text, shown: chat, primary: nil),
                                             id: next, account: account, current: { true }) { verb, data in
                XCTAssertEqual(verb, "send")
                let key = (retry ? original : next).uuidString.lowercased()
                XCTAssertEqual(data["request_id"] as? String, key)
                return self.answer(key, recovered: false, conv: chat)
            }
            let completion = Assistant.Turn(id: 24, convId: chat, status: "done")
            XCTAssertEqual(sent.permitsImmediateTest(after: completion), !retry)
        }
    }

    func testUnconfirmedPrimaryRetryKeepsIdentityWhenChatOpens() async throws {
        let box = ChatOutbox()
        let id = UUID()
        do {
            _ = try await box.deliver(ChatOutbox.sendPayload("hello", shown: nil, primary: nil),
                                      id: id, account: "one", current: { true }) { _, _ in throw Offline() }
            XCTFail("No receipt")
        } catch is Offline {}
        let sent = try await box.deliver(ChatOutbox.sendPayload("hello", shown: 8, primary: 8),
                                         id: UUID(), account: "one", current: { true }) { _, data in
            XCTAssertEqual(data["request_id"] as? String, id.uuidString.lowercased())
            return self.answer(id.uuidString.lowercased(), recovered: true)
        }
        XCTAssertFalse(sent.permitsImmediateTest(after: done))
    }

    func testRejectsWrongReceiptAndDoesNotReconnectAfterLoginChanges() async throws {
        for mode in ["login", "id", "conv", "old"] {
            let box = ChatOutbox()
            let id = UUID()
            var current = true
            var calls = [String]()
            do {
                _ = try await box.deliver(ChatOutbox.sendPayload("hello", shown: 8, primary: nil),
                                          id: id, account: "one", current: { current }) { verb, _ in
                    calls.append(verb)
                    if verb == "send" {
                        current = mode != "login"
                        throw Offline()
                    }
                    if mode == "old" { return self.answer(nil, recovered: nil) }
                    return self.answer(mode == "id" ? "wrong" : id.uuidString.lowercased(),
                                       recovered: true, conv: mode == "conv" ? 9 : 8)
                }
                XCTFail("An unconfirmed receipt cannot restore a message.")
            } catch {}
            XCTAssertEqual(calls, mode == "login" ? ["send"] : ["send", "send-receipt"])
        }
    }
}
