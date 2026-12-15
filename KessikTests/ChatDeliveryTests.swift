import XCTest
@testable import Kessik

@MainActor
final class DeliveryEvidenceTests: XCTestCase {
    func testGeneratedReplyPrecedesIndependentEvidence() async throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let mac = Host(name: "Fixture", hostname: "example.invalid", username: "owner")
        let rules = TaskRules(mac: mac, user: "agent", defaults: defaults)
        let job = Assistant.Job(id: 7, session: "job-7", repo: "demo", path: "/work/demo", tier: "Light",
                                model: "example", task: ReadmeTest.task(18), status: "waiting",
                                lastEvent: "stop", updatedAt: "2026-01-01T00:00:00Z")
        let item = try XCTUnwrap(TaskItem(job: job))
        rules.track(job: 7, path: job.path, message: 18, digest: "fixture-digest")
        let start = ProcessInfo.processInfo.systemUptime
        try await Task.sleep(for: .milliseconds(15))
        let reply = try AssistantLink.decode(AssistantReply.Conv.self, from: """
        {"ok":true,"messages":[{"id":19,"role":"assistant","text":"I finished and all tests passed",\
        "created_at":"2026-01-01T00:00:00Z"}],"turn":{"id":52,"conv_id":17,"status":"done"}}
        """)
        let received = ProcessInfo.processInfo.systemUptime
        XCTAssertEqual(reply.turn?.status, "done")
        XCTAssertFalse(rules.reporting(item, job: job).verified)
        XCTAssertFalse(rules.verify(job, actual: try XCTUnwrap(reply.messages.first?.text)))
        XCTAssertFalse(rules.reporting(item, job: job).verified)
        try await Task.sleep(for: .milliseconds(500))
        XCTAssertTrue(rules.verify(job, actual: "fixture-digest"))
        XCTAssertTrue(rules.reporting(item, job: job).verified)
        let checked = ProcessInfo.processInfo.systemUptime
        print("SYNTHETIC EVIDENCE reply_ms=\((received-start)*1000) verified_ms=\((checked-start)*1000)")
    }
}

@MainActor
final class ChatDeliveryTests: XCTestCase {
    private func page(_ ids: [Int], status: String = "done", conv: Int = 17, turn: Int = 52) -> AssistantReply.ConvPage {
        .init(messages: ids.map {
            Assistant.Message(id: $0, role: $0 == 10 ? "user" : "assistant", text: "Fixture", createdAt: "")
        }, turn: Assistant.Turn(id: turn, convId: conv, status: status))
    }

    func testRejectsStaleSnapshotsAndUnorderedDeltas() throws {
        let receipt = ChatDelivery.Receipt(message: 10, turn: 52, text: "Fixture")
        func check(_ snapshot: AssistantReply.ConvPage) throws {
            try ChatDelivery.validate(snapshot, conv: 17, after: 8, last: 8, minimumTurn: 52, receipt: receipt)
        }
        try check(page([10, 12]))
        try check(page([10], status: "running"))
        for invalid in [page([10], conv: 18), page([10], turn: 51), page([10, 10]),
                        page([9]), page([10, 9]), page([9, 12]), page([8, 10])] {
            XCTAssertThrowsError(try check(invalid))
        }
        XCTAssertThrowsError(try ChatDelivery.validate(page([9]), conv: 17, after: nil, last: 12,
                                                       minimumTurn: nil, receipt: nil))
    }

    func testOnlyFixedActivityCodesDescribeRunningTurns() throws {
        var turn = try XCTUnwrap(page([], status: "running").turn)
        turn.activity = "reading"
        XCTAssertEqual(ChatDelivery.label(turn), "Reading")
        turn.activity = "All tests passed"
        XCTAssertEqual(ChatDelivery.label(turn), "Thinking")
        turn.status = "queued"
        XCTAssertEqual(ChatDelivery.label(turn), "Queued on the Mac")
        turn.status = "done"
        XCTAssertEqual(ChatDelivery.label(turn), "Waiting for a reply")
    }

    func testReadRateAndBackoffAreBounded() {
        XCTAssertEqual(ChatDelivery.delay(step: 0, failures: 0), .zero)
        XCTAssertEqual(ChatDelivery.delay(step: 5, failures: 0), .milliseconds(1500))
        XCTAssertEqual(ChatDelivery.delay(step: 400, failures: 0), .milliseconds(1500))
        XCTAssertEqual(ChatDelivery.delay(step: 1, failures: 3), .seconds(4))
        XCTAssertEqual(ChatDelivery.delay(step: 1, failures: 50), .seconds(30))
    }

    func testOldReadCannotCommitAfterReturnOrAccountChange() async throws {
        for changeAccount in [false, true] {
            let reader = ChatDelivery()
            reader.setVisible(true)
            let mac = Host(name: "Example", hostname: "example.invalid", username: "example")
            let source = AssistantListAccount(mac, "agent")
            var account = source
            var ids: [Int] = []
            var completions = 0
            var held: CheckedContinuation<Void, Never>?
            func follow(_ id: Int) {
                reader.follow(conv: 17, after: nil, last: 0, current: { source == account }, read: { _ in
                    if id == 10 { await withCheckedContinuation { held = $0 } }
                    return self.page([id])
                }, apply: { snapshot, _ in ids += snapshot.messages.map(\.id) },
                failed: { _, _ in XCTFail() }, finished: { _ in completions += 1 })
            }
            follow(10)
            for _ in 0..<100 where held == nil { await Task.yield() }
            let release = try XCTUnwrap(held)
            if changeAccount {
                account = AssistantListAccount(mac, "other")
            } else {
                reader.setVisible(false)
                follow(11)
                reader.setVisible(true)
                follow(12)
            }
            release.resume()
            try await Task.sleep(for: .milliseconds(80))
            XCTAssertEqual(ids, changeAccount ? [] : [12])
            XCTAssertEqual(completions, changeAccount ? 0 : 1)
        }
    }

    func testAcceptedSendSurvivesReadFailureWithNoGrant() async throws {
        let reader = ChatDelivery()
        reader.setVisible(true)
        reader.beginSend()
        reader.endSend(.init(message: 10, turn: 52, text: "Fixture"))
        var calls = 0
        var applied = 0
        var ended = false
        reader.follow(conv: 17, after: nil, last: 0, current: { true }, read: { cursor in
            calls += 1
            XCTAssertNil(cursor)
            if calls == 1 { throw ConnectionLost() }
            return self.page([10, 11])
        }, apply: { _, _ in applied += 1 }, failed: { _, expired in
            XCTAssertFalse(expired)
            XCTAssertEqual(reader.receipt?.message, 10)
        }, finished: { turn in
            XCTAssertNil(turn)
            ended = true
        })
        for _ in 0..<100 where !ended { try await Task.sleep(for: .milliseconds(25)) }
        XCTAssertTrue(ended)
        XCTAssertEqual(calls, 2)
        XCTAssertEqual(applied, 1)
        XCTAssertNil(reader.receipt)
        XCTAssertFalse(reader.interrupted)
    }
}
