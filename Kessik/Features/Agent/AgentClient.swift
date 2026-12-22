import Foundation
import Citadel

// The client side of the open agent protocol (docs/agent-protocol.md, item 74). Item 75. One request
// is one command on the agent's SSH login, whose key is forced to the agent's entry point. Every
// reply is hostile text: the client checks its size and shape, shows it as plain text, and never
// runs, opens or follows anything from it. This client speaks only the chat group. It has no path
// that approves anything.

@MainActor
protocol AgentTransport: AnyObject {
    func connect() async throws -> Int
    func run(_ line: String, maxBytes: Int) async throws -> Data
    func close()
}

enum AgentError: LocalizedError, Equatable {
    case tooLarge
    case malformed
    case refused(code: String?)
    case notAllowed
    case chatOff
    case statementChanged
    case emptyText
    case textTooLong
    case offline(String)

    static let notAnswering = "The agent is not answering. Check that the Mac is on and try again."

    var errorDescription: String? {
        switch self {
        case .tooLarge: "The agent sent a reply that is too large."
        case .malformed: "The agent sent a reply that Kessik cannot read."
        case .refused(let code):
            switch code {
            case "busy": "The agent is busy. Try again in a moment."
            case "too-large": "The message is too long for this agent."
            case "not-found": "The agent could not find that chat."
            default: "The agent did not take the request."
            }
        case .notAllowed: "Kessik does not send that request."
        case .chatOff: "Chat is off for this agent."
        case .statementChanged: "This agent changed what it says about your data. Open the agent settings to review it."
        case .emptyText: "Write a message first."
        case .textTooLong: "The message is too long. Make it shorter and send it again."
        case .offline(let message): message
        }
    }
}

// MARK: Replies

struct AgentConversation: Decodable, Equatable, Identifiable {
    var id: Int
    var title: String?
    var updatedAt: String?
    var last: String?
}

struct AgentMessage: Decodable, Equatable, Identifiable {
    enum Role: String, Decodable {
        case user, assistant
    }

    var id: Int
    var role: Role
    var text: String
    var createdAt: String?
}

struct AgentTurn: Decodable, Equatable {
    enum Status: String, Decodable {
        case queued, running, done, error
    }

    var id: Int
    var convId: Int
    var status: Status
    var error: String?
    var activity: String?
    var choices: [String]?

    var finished: Bool { status == .done || status == .error }

    var activityWords: String? { activity.flatMap { AgentWire.activityWords[$0] } }

    var replyChoices: [String] { status == .done ? (choices ?? []) : [] }
}

struct AgentConversationPage: Decodable, Equatable {
    var messages: [AgentMessage]
    var turn: AgentTurn?
    var more: Bool?
}

struct AgentSent: Decodable, Equatable {
    var conv: Int
    var turn: Int
    var message: Int
    var queuedBehind: Bool?
}

private struct ConvsReply: Decodable { var convs: [AgentConversation] }
private struct TurnReply: Decodable { var turn: AgentTurn? }
private struct HealthReply: Decodable { var health: AgentHealth }

// MARK: Wire

enum AgentRequest {
    static func line(_ verb: String, _ numbers: [Int] = [], payload: [String: Any]? = nil,
                     allowed: Set<String>, cap: Int = AgentWire.requestCap) throws -> String {
        guard AgentWire.chatVerbs.contains(verb), allowed.contains(verb) else { throw AgentError.notAllowed }
        guard numbers.allSatisfy({ (0...AgentWire.largestNumber).contains($0) }) else { throw AgentError.notAllowed }
        var parts = [verb] + numbers.map(String.init)
        if let payload {
            let data = try JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys])
            parts.append(base64url(data))
        }
        let line = parts.joined(separator: " ")
        guard line.utf8.count <= cap else { throw AgentError.textTooLong }
        guard matchesGrammar(line) else { throw AgentError.notAllowed }
        return line
    }

    static func matchesGrammar(_ line: String) -> Bool {
        line.range(of: #"^[a-z][a-z0-9-]{0,31}( [0-9]{1,9})*( [A-Za-z0-9_-]+)?$"#, options: .regularExpression) != nil
    }

    static func base64url(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func parse<T: Decodable>(_ type: T.Type, from data: Data, cap: Int) throws -> T {
        guard data.count <= cap else { throw AgentError.tooLarge }
        guard let text = String(data: data, encoding: .utf8) else { throw AgentError.malformed }
        guard let line = text.split(separator: "\n", omittingEmptySubsequences: true)
            .last(where: { $0.hasPrefix("{") }), let lineData = line.data(using: .utf8) else {
            throw AgentError.malformed
        }
        guard let object = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any] else {
            throw AgentError.malformed
        }
        guard let ok = object["ok"] as? NSNumber, CFGetTypeID(ok) == CFBooleanGetTypeID() else {
            throw AgentError.malformed
        }
        guard ok.boolValue else {
            let code = (object["code"] as? String).flatMap { AgentWire.errorCodes.contains($0) ? $0 : nil }
            throw AgentError.refused(code: code)
        }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        do {
            return try decoder.decode(type, from: lineData)
        } catch {
            throw AgentError.malformed
        }
    }

    static func validChoice(_ choice: String) -> Bool {
        let trimmed = choice.trimmingCharacters(in: .whitespaces)
        return !trimmed.isEmpty && choice.count <= AgentWire.choiceLength
            && !choice.unicodeScalars.contains {
                CharacterSet.controlCharacters.contains($0) || CharacterSet.newlines.contains($0) || AgentText.isFormat($0)
            }
    }

    /// Checks a turn against the caps. A turn over them is refused whole.
    static func validate(_ turn: AgentTurn) throws {
        let choices = turn.choices ?? []
        guard choices.count <= AgentWire.choiceCount, choices.allSatisfy(validChoice) else { throw AgentError.malformed }
        if let error = turn.error, error.count > AgentWire.errorLength { throw AgentError.malformed }
    }
}

// MARK: Client

@MainActor
final class AgentClient {
    let transport: AgentTransport
    private(set) var caps = AgentLimits.protocolCaps
    private(set) var allowed: Set<String> = ["hello"]
    private(set) var chatReady = false
    private(set) var lastFailure: AgentCheckFailure?
    private var checkedConnection: Int?
    private var checkedData: AgentDataStatement?

    init(transport: AgentTransport) {
        self.transport = transport
    }

    func check() async -> Result<AgentHello, AgentCheckFailure> {
        let result = await runCheck()
        switch result {
        case .success(let hello):
            lastFailure = nil
            checkedData = hello.data
        case .failure(let failure):
            lastFailure = failure
            chatReady = false
            allowed = ["hello"]
        }
        return result
    }

    private func runCheck() async -> Result<AgentHello, AgentCheckFailure> {
        chatReady = false
        allowed = ["hello"]
        caps = .protocolCaps
        checkedConnection = nil
        let connection: Int
        do {
            connection = try await transport.connect()
        } catch AgentError.offline(let message) {
            return .failure(.noConnection(message))
        } catch {
            return .failure(.noConnection(AgentError.notAnswering))
        }
        let hello: AgentHello
        do {
            hello = try await call(AgentHello.self, "hello")
        } catch AgentError.tooLarge {
            return .failure(.tooLarge)
        } catch AgentError.offline(let message) {
            return .failure(.noConnection(message))
        } catch {
            return .failure(.notAnAgent)
        }
        let checked = AgentCapability.check(hello: hello)
        guard case .success = checked else { return checked }
        caps = hello.caps
        allowed = Set(AgentWire.chatVerbs).intersection(hello.verbs ?? [])
        do {
            let health = try await self.health()
            if case .failure(let failure) = AgentCapability.check(health: health) {
                allowed = ["hello"]
                return .failure(failure)
            }
        } catch AgentError.offline(let message) {
            allowed = ["hello"]
            return .failure(.noConnection(message))
        } catch {
            allowed = ["hello"]
            return .failure(.down)
        }
        checkedConnection = connection
        chatReady = true
        return .success(hello)
    }

    func health() async throws -> AgentHealth {
        let health = try await call(HealthReply.self, "health").health
        if let detail = health.detail, detail.count > AgentWire.healthDetailLength { throw AgentError.malformed }
        return health
    }

    func conversations() async throws -> [AgentConversation] {
        try await requireChat()
        let convs = try await call(ConvsReply.self, "convs").convs
        guard convs.allSatisfy({ ($0.title?.count ?? 0) <= AgentWire.titleLength }) else { throw AgentError.malformed }
        return convs
    }

    func conversation(_ id: Int, after: Int = 0) async throws -> AgentConversationPage {
        try await requireChat()
        let page = try await call(AgentConversationPage.self, "conv", after > 0 ? [id, after] : [id])
        guard page.messages.count <= AgentWire.messagesPerPage else { throw AgentError.malformed }
        if let turn = page.turn { try AgentRequest.validate(turn) }
        return page
    }

    func send(_ text: String, conv: Int?) async throws -> AgentSent {
        try await requireChat()
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw AgentError.emptyText }
        guard trimmed.count <= caps.textCap else { throw AgentError.textTooLong }
        let payload: [String: Any] = ["conv": conv.map { $0 as Any } ?? NSNull(), "text": trimmed]
        return try await call(AgentSent.self, "send", payload: payload)
    }

    func turn(_ id: Int) async throws -> AgentTurn? {
        try await requireChat()
        let turn = try await call(TurnReply.self, "turn", [id]).turn
        if let turn { try AgentRequest.validate(turn) }
        return turn
    }

    func close() { transport.close() }

    private func requireChat() async throws {
        guard chatReady else { throw AgentError.chatOff }
        let connection: Int
        do {
            connection = try await transport.connect()
        } catch let error as AgentError {
            throw error
        } catch {
            throw AgentError.offline(AgentError.notAnswering)
        }
        guard connection != checkedConnection else { return }
        let before = checkedData
        guard case .success(let hello) = await check() else {
            chatReady = false
            allowed = ["hello"]
            throw AgentError.chatOff
        }
        guard hello.data == before else {
            chatReady = false
            allowed = ["hello"]
            throw AgentError.statementChanged
        }
    }

    private func call<T: Decodable>(_ type: T.Type, _ verb: String, _ numbers: [Int] = [],
                                    payload: [String: Any]? = nil) async throws -> T {
        let line = try AgentRequest.line(verb, numbers, payload: payload, allowed: allowed, cap: caps.requestCap)
        let data: Data
        do {
            data = try await transport.run(line, maxBytes: caps.replyCap)
        } catch let error as AgentError {
            throw error
        } catch {
            throw AgentError.offline(AgentError.notAnswering)
        }
        return try AgentRequest.parse(type, from: data, cap: caps.replyCap)
    }
}

// MARK: SSH

/// checks the host key on every connection (check 1).
@MainActor
final class SSHAgentTransport: AgentTransport {
    let host: Host
    private var client: SSHClient?
    private var connection = 0
    private var closed = false

    static func host(for mac: Host, user: String) -> Host {
        var host = mac
        host.username = user.trimmingCharacters(in: .whitespaces)
        host.startCommand = nil
        return host
    }

    init(mac: Host, user: String) {
        host = Self.host(for: mac, user: user)
    }

    deinit {
        let old = client
        Task { try? await old?.close() }
    }

    func connect() async throws -> Int {
        guard !closed else { throw AgentError.offline(AgentError.notAnswering) }
        if let client, client.isConnected { return connection }
        drop()
        do {
            let client = try await SSHClient.connect(to: host, typed: nil)
            guard !closed else {
                try? await client.close()
                throw AgentError.offline(AgentError.notAnswering)
            }
            self.client = client
            connection += 1
            return connection
        } catch let error as AgentError {
            throw error
        } catch {
            throw AgentError.offline(SSHSession.message(for: error, host: host))
        }
    }

    func run(_ line: String, maxBytes: Int) async throws -> Data {
        guard !closed, let client, client.isConnected else { throw AgentError.offline(AgentError.notAnswering) }
        do {
            return try await withTimeout(20) { try await Self.read(client, line, maxBytes: maxBytes) }
        } catch AgentError.tooLarge {
            drop()
            throw AgentError.tooLarge
        } catch {
            if error is TimedOut || !client.isConnected { drop() }
            throw AgentError.offline(SSHSession.message(for: error, host: host))
        }
    }

    private nonisolated static func read(_ client: SSHClient, _ line: String, maxBytes: Int) async throws -> Data {
        var out = Data()
        var errBytes = 0
        do {
            let stream = try await client.executeCommandStream(line)
            for try await chunk in stream {
                switch chunk {
                case .stdout(let buffer):
                    guard out.count + buffer.readableBytes <= maxBytes else { throw AgentError.tooLarge }
                    out.append(contentsOf: buffer.readableBytesView)
                case .stderr(let buffer):
                    errBytes += buffer.readableBytes
                    guard errBytes <= maxBytes else { throw AgentError.tooLarge }
                }
            }
        } catch AgentError.tooLarge {
            throw AgentError.tooLarge
        } catch {
            if out.isEmpty { throw error }
        }
        return out
    }

    func close() {
        closed = true
        drop()
    }

    private func drop() {
        let old = client
        client = nil
        Task { try? await old?.close() }
    }
}

#if DEBUG
@MainActor
final class FakeAgentTransport: AgentTransport {
    static var isOn: Bool {
        #if targetEnvironment(simulator)
        if UITestMode.isOn { return true }
        #endif
        return SampleFlag.on("-KessikFakeAgent")
    }

    static let note = "Chats stay on this Mac and go only to a local model."
    static var choices: [String]?

    static let shared = FakeAgentTransport()

    static let mac = Host(id: UUID(uuidString: "0A6E0000-0000-4000-8000-000000000075") ?? UUID(),
                          name: "Test Mac", hostname: "test-mac.example", username: "me")

    private var messages: [[String: Any]] = [
        ["id": 1, "role": "user", "text": "What is on the list for today?"],
        ["id": 2, "role": "assistant", "text": "Two things: water the plants and read the draft."],
    ]
    func connect() async throws -> Int { 1 }

    func run(_ line: String, maxBytes: Int) async throws -> Data {
        let verb = line.split(separator: " ").first.map(String.init) ?? ""
        let reply: [String: Any]
        switch verb {
        case "hello":
            reply = ["ok": true, "protocol": AgentWire.protocolName, "version": 1, "name": "Test agent",
                     "groups": ["chat"], "verbs": AgentWire.chatVerbs,
                     "limits": ["request": 16384, "text": 8000, "reply": 1_048_576],
                     "data": ["leaves_machine": false, "note": Self.note]]
        case "health":
            reply = ["ok": true, "health": ["status": "ok", "detail": "Ready"]]
        case "convs":
            reply = ["ok": true, "convs": [["id": 1, "title": "Today", "last": messages.last?["text"] ?? ""]]]
        case "conv":
            reply = ["ok": true, "messages": messages,
                     "turn": ["id": 1, "conv_id": 1, "status": "done", "choices": Self.choices ?? ["Thanks", "Anything else?"]]]
        case "send":
            let next = messages.count + 1
            messages.append(["id": next, "role": "user", "text": Self.text(of: line)])
            messages.append(["id": next + 1, "role": "assistant", "text": "Noted."])
            reply = ["ok": true, "conv": 1, "turn": 2, "message": next, "queued_behind": false]
        case "turn":
            reply = ["ok": true, "turn": ["id": 2, "conv_id": 1, "status": "done", "choices": ["Thanks"]]]
        default:
            reply = ["ok": false, "error": "unknown verb", "code": "unknown-verb"]
        }
        return try JSONSerialization.data(withJSONObject: reply)
    }

    func close() {}

    private static func text(of line: String) -> String {
        guard var payload = line.split(separator: " ").last.map(String.init) else { return "" }
        payload = payload.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        payload += String(repeating: "=", count: (4 - payload.count % 4) % 4)
        guard let data = Data(base64Encoded: payload),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return "" }
        return object["text"] as? String ?? ""
    }
}
#endif
