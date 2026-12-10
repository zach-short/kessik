import XCTest
@testable import Kessik

/// The public agent client (item 75) against a fake agent that answers from synthetic fixtures.
/// Chat must stay off for every bad hello, replies over the caps are refused and not cut, a card is
/// display text only, and nothing in the client can approve.
@MainActor
final class AgentClientTests: XCTestCase {
    /// A fake agent. It answers each verb from `replies`, records every line, and never connects.
    final class FakeTransport: AgentTransport {
        var replies: [String: Data] = [:]
        var lines: [String] = []
        var failure: Error?
        /// The number of the open connection. A test bumps it to act out a drop and a reconnect.
        var connection = 1

        func connect() async throws -> Int {
            if let failure { throw failure }
            return connection
        }

        func run(_ line: String, maxBytes: Int) async throws -> Data {
            lines.append(line)
            if let failure { throw failure }
            let verb = String(line.split(separator: " ").first ?? "")
            let data = replies[verb] ?? Data(#"{"ok": false, "error": "unknown verb", "code": "unknown-verb"}"#.utf8)
            // The real transport stops at the cap; the fake hands back everything, so the parser's
            // own cap is what is tested.
            return data
        }

        func close() {}

        var verbs: [String] { lines.map { String($0.split(separator: " ").first ?? "") } }
    }

    nonisolated static func json(_ object: [String: Any]) -> Data {
        // swiftlint:disable:next force_try
        try! JSONSerialization.data(withJSONObject: object)
    }

    nonisolated static func hello(version: Int = 1, verbs: [String] = AgentWire.chatVerbs, groups: [String] = ["chat"],
                      leaves: Bool = false, note: String? = "Chats stay on this machine.",
                      limits: [String: Int] = ["request": 16384, "text": 8000, "reply": 1_048_576]) -> Data {
        var object: [String: Any] = ["ok": true, "protocol": "kessik-agent", "version": version, "name": "Test agent",
                                     "groups": groups, "verbs": verbs, "limits": limits]
        if let note { object["data"] = ["leaves_machine": leaves, "note": note] }
        return json(object)
    }

    nonisolated static let healthOK = json(["ok": true, "health": ["status": "ok", "detail": "Ready"]])

    private func agent(hello: Data = AgentClientTests.hello(), health: Data = AgentClientTests.healthOK) -> (AgentClient, FakeTransport) {
        let fake = FakeTransport()
        fake.replies = ["hello": hello, "health": health]
        return (AgentClient(transport: fake), fake)
    }

    private func config(note: String = "Chats stay on this machine.", confirmed: Bool = false) -> AgentConfig {
        AgentConfig(macID: UUID(), user: "agent", seenNote: note, confirmedLeaves: confirmed)
    }

    // MARK: The capability check

    func testGoodHelloTurnsChatOn() async {
        let (client, fake) = agent()
        let result = await client.check()
        guard case .success(let hello) = result else { return XCTFail("\(result)") }
        XCTAssertEqual(hello.shownName, "Test agent")
        XCTAssertTrue(client.chatReady)
        XCTAssertEqual(fake.verbs, ["hello", "health"])
        XCTAssertTrue(AgentGate.decide(check: result, config: config()).isOn)
    }

    func testNewerVersionLeavesChatOff() async {
        let (client, fake) = agent(hello: Self.hello(version: 2))
        let result = await client.check()
        XCTAssertEqual(result, .failure(.newerVersion))
        XCTAssertEqual(AgentCheckFailure.newerVersion.reason, "This agent speaks a newer protocol. Update Kessik to chat with it.")
        XCTAssertFalse(client.chatReady)
        XCTAssertFalse(AgentGate.decide(check: result, config: config()).isOn)
        XCTAssertEqual(fake.verbs, ["hello"], "No other verb after a failed hello")
    }

    func testMissingRequiredVerbLeavesChatOff() async {
        let (client, _) = agent(hello: Self.hello(verbs: ["hello", "convs", "conv", "send", "health"]))
        let result = await client.check()
        XCTAssertEqual(result, .failure(.missingVerbs(["turn"])))
        XCTAssertFalse(client.chatReady)
    }

    func testMissingChatGroupLeavesChatOff() async {
        let (client, _) = agent(hello: Self.hello(groups: ["jobs"]))
        let checked = await client.check()
        XCTAssertEqual(checked, .failure(.missingVerbs(["chat"])))
    }

    func testWrongProtocolNameLeavesChatOff() {
        var hello = AgentHello(protocol: "other", version: 1, groups: ["chat"], verbs: AgentWire.chatVerbs,
                               data: AgentDataStatement(leavesMachine: false, note: "x"))
        XCTAssertEqual(AgentCapability.check(hello: hello), .failure(.notAnAgent))
        hello.protocol = "kessik-agent"
        XCTAssertEqual(AgentCapability.check(hello: hello), .success(hello))
    }

    func testMalformedHelloLeavesChatOff() async {
        for reply in ["not json at all", #"["ok", true]"#, #"{"ok": 1, "protocol": "kessik-agent"}"#,
                      #"{"ok": true, "protocol": "kessik-agent", "version": "1"}"#, "", #"{"ok": false, "error": "no"}"#] {
            let (client, _) = agent(hello: Data(reply.utf8))
            let result = await client.check()
            XCTAssertEqual(result, .failure(.notAnAgent), reply)
            XCTAssertFalse(client.chatReady, reply)
        }
    }

    func testOversizeHelloIsRefusedNotCut() async {
        let padding = String(repeating: "a", count: AgentWire.replyCap)
        let (client, _) = agent(hello: Data(("{\"ok\": true, \"pad\": \"" + padding + "\"}").utf8))
        let checked = await client.check()
        XCTAssertEqual(checked, .failure(.tooLarge))
        XCTAssertFalse(client.chatReady)
    }

    func testMissingDataStatementLeavesChatOff() async {
        let (client, _) = agent(hello: Self.hello(note: nil))
        let checked = await client.check()
        XCTAssertEqual(checked, .failure(.noDataStatement))
    }

    func testSmallReplyLimitLeavesChatOff() async {
        let (client, _) = agent(hello: Self.hello(limits: ["reply": 1000]))
        let checked = await client.check()
        XCTAssertEqual(checked, .failure(.limitsTooSmall))
    }

    func testLongNameIsMalformed() {
        let hello = AgentHello(protocol: "kessik-agent", version: 1, name: String(repeating: "n", count: 61), groups: ["chat"],
                               verbs: AgentWire.chatVerbs, data: AgentDataStatement(leavesMachine: false, note: "x"))
        XCTAssertEqual(AgentCapability.check(hello: hello), .failure(.notAnAgent))
    }

    func testDownAgentLeavesChatOff() async {
        let (client, _) = agent(health: Self.json(["ok": true, "health": ["status": "down", "detail": "Model off"]]))
        let checked = await client.check()
        XCTAssertEqual(checked, .failure(.down))
        XCTAssertFalse(client.chatReady)
    }

    func testDegradedAgentStillPasses() async {
        let (client, _) = agent(health: Self.json(["ok": true, "health": ["status": "degraded"]]))
        let checked = await client.check()
        guard case .success = checked else { return XCTFail() }
    }

    func testOfflineAgentLeavesChatOff() async {
        let (client, fake) = agent()
        fake.failure = URLError(.timedOut)
        let checked = await client.check()
        guard case .failure(.noConnection) = checked else { return XCTFail() }
        XCTAssertFalse(client.chatReady)
    }

    // MARK: The gate and the data statement

    func testDataLeavingTheMachineNeedsConfirmation() async {
        let (client, _) = agent(hello: Self.hello(leaves: true))
        let result = await client.check()
        XCTAssertFalse(AgentGate.decide(check: result, config: config()).isOn)
        XCTAssertTrue(AgentGate.decide(check: result, config: config(confirmed: true)).isOn)
    }

    func testChangedDataStatementTurnsChatOff() async {
        let (client, _) = agent(hello: Self.hello(note: "Chats now go to a hosted model."))
        let result = await client.check()
        XCTAssertFalse(AgentGate.decide(check: result, config: config()).isOn)
    }

    func testNoConfigMeansChatOff() {
        let hello = AgentHello(protocol: "kessik-agent", version: 1, groups: ["chat"], verbs: AgentWire.chatVerbs,
                               data: AgentDataStatement(leavesMachine: false, note: "x"))
        XCTAssertFalse(AgentGate.decide(check: .success(hello), config: nil).isOn)
    }

    // MARK: Chat

    func testNoChatTextBeforeTheCheckPasses() async {
        let (client, fake) = agent(hello: Self.hello(version: 9))
        _ = await client.check()
        do {
            _ = try await client.send("Hello", conv: nil)
            XCTFail("send must refuse while Chat is off")
        } catch {
            XCTAssertEqual(error as? AgentError, .chatOff)
        }
        XCTAssertFalse(fake.verbs.contains("send"))
    }

    func testSendBuildsOneLineInTheGrammar() async throws {
        let (client, fake) = agent()
        fake.replies["send"] = Self.json(["ok": true, "conv": 7, "turn": 13, "message": 44, "queued_behind": false])
        _ = await client.check()
        let sent = try await client.send("  Hello; rm -rf $HOME `x`\n", conv: nil)
        XCTAssertEqual(sent, AgentSent(conv: 7, turn: 13, message: 44, queuedBehind: false))
        let line = try XCTUnwrap(fake.lines.last)
        XCTAssertTrue(AgentRequest.matchesGrammar(line), line)
        let payload = String(line.split(separator: " ")[1])
        XCTAssertFalse(payload.contains("="))
        var base64 = payload.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
        let decoded = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(Data(base64Encoded: base64))) as? [String: Any])
        XCTAssertEqual(decoded["text"] as? String, "Hello; rm -rf $HOME `x`")
        XCTAssertTrue(decoded["conv"] is NSNull)
        XCTAssertEqual(decoded.count, 2, "The payload holds the text and the conversation, nothing else")
    }

    func testTooLongTextIsRefusedBeforeSending() async {
        let (client, fake) = agent(hello: Self.hello(limits: ["request": 16384, "text": 10, "reply": 1_048_576]))
        _ = await client.check()
        do {
            _ = try await client.send(String(repeating: "x", count: 11), conv: 1)
            XCTFail()
        } catch {
            XCTAssertEqual(error as? AgentError, .textTooLong)
        }
        XCTAssertFalse(fake.verbs.contains("send"))
    }

    func testOnlyChatVerbsCanBeBuilt() {
        let all = Set(AgentWire.chatVerbs + ["job-approve", "jobs", "x-run"])
        for verb in ["job-approve", "job-reject", "jobs", "x-run", "card-approve"] {
            XCTAssertThrowsError(try AgentRequest.line(verb, [5], allowed: all), verb)
        }
        XCTAssertThrowsError(try AgentRequest.line("turn", [-1], allowed: all))
        XCTAssertThrowsError(try AgentRequest.line("turn", [1_000_000_000], allowed: all))
        XCTAssertEqual(try AgentRequest.line("conv", [7, 41], allowed: all), "conv 7 41")
    }

    func testVerbTheAgentDoesNotListIsNeverCalled() async {
        let (client, fake) = agent(hello: Self.hello(verbs: AgentWire.chatVerbs))
        _ = await client.check()
        XCTAssertThrowsError(try AgentRequest.line("job-approve", [1], allowed: client.allowed))
        XCTAssertEqual(fake.verbs, ["hello", "health"])
    }

    func testRefusalIsNotRetriedAndShowsOwnWords() async {
        let (client, fake) = agent()
        fake.replies["convs"] = Self.json(["ok": false, "error": "ValueError: /secret/path leaked", "code": "internal"])
        _ = await client.check()
        do {
            _ = try await client.conversations()
            XCTFail()
        } catch {
            XCTAssertEqual(error as? AgentError, .refused(code: "internal"))
            XCTAssertFalse(error.localizedDescription.contains("/secret"))
        }
        XCTAssertEqual(fake.verbs.filter { $0 == "convs" }.count, 1)
    }

    func testOversizeChatReplyIsRefusedNotCut() async {
        let (client, fake) = agent(hello: Self.hello(limits: ["request": 16384, "text": 8000, "reply": 65_536]))
        _ = await client.check()
        let text = String(repeating: "b", count: 70_000)
        fake.replies["conv"] = Self.json(["ok": true, "messages": [["id": 1, "role": "assistant", "text": text]]])
        do {
            _ = try await client.conversation(1)
            XCTFail()
        } catch {
            XCTAssertEqual(error as? AgentError, .tooLarge)
        }
    }

    func testCardIsIgnored() async throws {
        let (client, fake) = agent()
        fake.replies["conv"] = Self.json(["ok": true, "messages": [
            ["id": 1, "role": "assistant", "text": "Ready to publish.",
             "card": ["title": "Publish the release", "detail": "Level 3", "approve": "job-approve 5", "action": "open https://example.com"]],
        ], "turn": NSNull()])
        _ = await client.check()
        let page = try await client.conversation(1)
        XCTAssertEqual(page.messages, [AgentMessage(id: 1, role: .assistant, text: "Ready to publish.", createdAt: nil)])
        XCTAssertEqual(fake.verbs, ["hello", "health", "conv"], "A card calls nothing")
    }

    // MARK: A new connection runs the check again

    func testReconnectRunsTheCheckAgainBeforeSending() async throws {
        let (client, fake) = agent()
        fake.replies["send"] = Self.json(["ok": true, "conv": 1, "turn": 2, "message": 3])
        _ = await client.check()
        _ = try await client.send("One", conv: 1)
        XCTAssertEqual(fake.verbs, ["hello", "health", "send"])
        fake.connection = 2
        _ = try await client.send("Two", conv: 1)
        XCTAssertEqual(fake.verbs, ["hello", "health", "send", "hello", "health", "send"])
    }

    func testReconnectToANewerAgentTurnsChatOff() async {
        let (client, fake) = agent()
        _ = await client.check()
        fake.connection = 2
        fake.replies["hello"] = Self.hello(version: 2)
        do {
            _ = try await client.send("Hello", conv: 1)
            XCTFail()
        } catch {
            XCTAssertEqual(error as? AgentError, .chatOff)
        }
        XCTAssertEqual(client.lastFailure, .newerVersion)
        XCTAssertFalse(client.chatReady)
        XCTAssertFalse(fake.verbs.contains("send"))
    }

    func testReconnectWithChangedNoteTurnsChatOff() async {
        let (client, fake) = agent()
        _ = await client.check()
        fake.connection = 2
        fake.replies["hello"] = Self.hello(leaves: true, note: "Chats go to a hosted model.")
        do {
            _ = try await client.turn(1)
            XCTFail()
        } catch {
            XCTAssertEqual(error as? AgentError, .statementChanged)
        }
        XCTAssertFalse(client.chatReady)
        XCTAssertFalse(fake.verbs.contains("turn"))
    }

    func testModelTurnsOffWhenTheRecheckFails() async {
        let defaults = UserDefaults(suiteName: "AgentClientTests-\(UUID().uuidString)")!
        let mac = Host(name: "Test", hostname: "test.example", username: "me")
        AgentConfig.save(AgentConfig(macID: mac.id, user: "agent", seenNote: "Chats stay on this machine.", confirmedLeaves: false), defaults)
        let fake = FakeTransport()
        fake.replies = ["hello": Self.hello(), "health": Self.healthOK, "convs": Self.json(["ok": true, "convs": []])]
        let model = AgentChatModel(defaults: defaults) { _, _ in fake }
        await model.connect(hosts: [mac])
        XCTAssertEqual(model.phase, .ready)
        fake.connection = 2
        fake.replies["hello"] = Self.hello(version: 2)
        let sent = await model.send("Hello")
        XCTAssertFalse(sent, "The view keeps a message that did not go out")
        XCTAssertEqual(model.phase, .off(AgentCheckFailure.newerVersion.reason))
        XCTAssertFalse(fake.verbs.contains("send"))
    }

    // MARK: Text from the agent

    func testDataWithoutLeavesMachineGivesTheDataReason() async {
        let data = Self.json(["ok": true, "protocol": "kessik-agent", "version": 1, "groups": ["chat"],
                              "verbs": AgentWire.chatVerbs, "data": ["note": "Stays here."]])
        let (client, _) = agent(hello: data)
        let checked = await client.check()
        XCTAssertEqual(checked, .failure(.noDataStatement))
    }

    func testFormatCharactersAreRefusedInChoicesAndStrippedFromText() {
        XCTAssertFalse(AgentRequest.validChoice("Yes\u{202E}on"))
        XCTAssertFalse(AgentRequest.validChoice("Ok\u{2066}"))
        XCTAssertTrue(AgentRequest.validChoice("Yes"))
        XCTAssertEqual(AgentText.shown("pay\u{202E}evil\u{2069}\u{200B}"), "payevil")
    }

    func testChoicesAreTextOnlyAndCapped() async throws {
        let (client, fake) = agent()
        _ = await client.check()
        fake.replies["turn"] = Self.json(["ok": true, "turn": ["id": 2, "conv_id": 1, "status": "done", "activity": "searching",
                                                               "choices": ["Approve", "Not now"]]])
        let read = try await client.turn(2)
        let turn = try XCTUnwrap(read)
        XCTAssertEqual(turn.replyChoices, ["Approve", "Not now"])
        XCTAssertEqual(turn.activityWords, "Searching")

        // A chip that says Approve is only the user's text: it goes out as an ordinary send.
        fake.replies["send"] = Self.json(["ok": true, "conv": 1, "turn": 3, "message": 9])
        _ = try await client.send(turn.replyChoices[0], conv: 1)
        XCTAssertEqual(fake.verbs.last, "send")
        XCTAssertFalse(fake.verbs.contains { $0.contains("approve") })

        for bad in [["a", "b", "c", "d", "e"], [String(repeating: "c", count: 31)], ["two\nlines"]] {
            fake.replies["turn"] = Self.json(["ok": true, "turn": ["id": 2, "conv_id": 1, "status": "done", "choices": bad]])
            do {
                _ = try await client.turn(2)
                XCTFail("\(bad)")
            } catch {
                XCTAssertEqual(error as? AgentError, .malformed)
            }
        }
    }

    func testUnknownActivityIsIgnoredAndChoicesWaitForDone() throws {
        let turn = AgentTurn(id: 1, convId: 1, status: .running, error: nil, activity: "launching", choices: ["Yes"])
        XCTAssertNil(turn.activityWords)
        XCTAssertEqual(turn.replyChoices, [])
    }

    func testReplyAfterLoginNoiseUsesLastJSONLine() throws {
        let data = Data("Welcome\n{\"ok\": true, \"turn\": null}\n".utf8)
        struct TurnOnly: Decodable { var turn: AgentTurn? }
        XCTAssertNil(try AgentRequest.parse(TurnOnly.self, from: data, cap: 1_000).turn)
    }

    // MARK: The chat model

    func testModelStaysOffWithoutAgentAndOnAfterAdopt() async {
        let defaults = UserDefaults(suiteName: "AgentClientTests-\(UUID().uuidString)")!
        let fake = FakeTransport()
        fake.replies = ["hello": Self.hello(), "health": Self.healthOK,
                        "convs": Self.json(["ok": true, "convs": []])]
        let model = AgentChatModel(defaults: defaults) { _, _ in fake }
        let mac = Host(name: "Test", hostname: "test.example", username: "me")
        await model.connect(hosts: [mac])
        XCTAssertEqual(model.phase, .noAgent)

        let client = AgentClient(transport: fake)
        let checked = await client.check()
        guard case .success(let hello) = checked else { return XCTFail() }
        await model.adopt(AgentConfig(macID: mac.id, user: "agent", seenNote: hello.data!.note, confirmedLeaves: false),
                          client: client, hello: hello)
        XCTAssertEqual(model.phase, .ready)
        XCTAssertNotNil(AgentConfig.load(defaults))

        model.remove()
        XCTAssertEqual(model.phase, .noAgent)
        XCTAssertNil(AgentConfig.load(defaults))
    }

    func testModelStaysOffForNewerAgentOnReconnect() async {
        let defaults = UserDefaults(suiteName: "AgentClientTests-\(UUID().uuidString)")!
        let mac = Host(name: "Test", hostname: "test.example", username: "me")
        AgentConfig.save(AgentConfig(macID: mac.id, user: "agent", seenNote: "Chats stay on this machine.", confirmedLeaves: false), defaults)
        let fake = FakeTransport()
        fake.replies = ["hello": Self.hello(version: 2), "health": Self.healthOK]
        let model = AgentChatModel(defaults: defaults) { _, _ in fake }
        await model.connect(hosts: [mac])
        XCTAssertEqual(model.phase, .off(AgentCheckFailure.newerVersion.reason))
        await model.send("Hello")
        XCTAssertFalse(fake.verbs.contains("send"))
    }
}
