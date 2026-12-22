import Foundation

/// Every fixed value of the protocol that the client uses, in one place.
///
/// PENDING RATIFICATION: the item 74 sign-off leaves these open for the owner: the wire value
/// `kessik-agent`, the size caps (request, reply, text), the activity label set and the error
/// codes. Change them here only, and only after the protocol document changes.
enum AgentWire {
    static let protocolName = "kessik-agent"
    static let knownVersions: Set<Int> = [1]
    static let chatVerbs = ["hello", "convs", "conv", "send", "turn", "health"]
    static let chatGroup = "chat"

    static let requestCap = 16_384
    static let replyCap = 1_048_576
    static let textCap = 8_000
    static let smallestReplyLimit = 65_536

    static let choiceCount = 4
    static let choiceLength = 30
    static let nameLength = 60
    static let noteLength = 200
    static let titleLength = 80
    static let healthDetailLength = 120
    static let errorLength = 300
    static let messagesPerPage = 200
    static let largestNumber = 999_999_999

    static let activityWords: [String: String] = [
        "thinking": "Thinking",
        "working": "Working",
        "reading": "Reading",
        "searching": "Searching",
        "checking": "Checking",
        "saving": "Saving",
    ]

    static let errorCodes: Set<String> = [
        "unknown-verb", "bad-request", "too-large", "not-found", "unsupported", "approval-refused", "busy", "internal",
    ]
}

struct AgentLimits: Decodable, Equatable {
    var request: Int?
    var text: Int?
    var reply: Int?

    var requestCap: Int { min(AgentWire.requestCap, max(request ?? AgentWire.requestCap, 0)) }
    var textCap: Int { min(AgentWire.textCap, max(text ?? AgentWire.textCap, 0)) }
    var replyCap: Int { min(AgentWire.replyCap, max(reply ?? AgentWire.replyCap, 0)) }

    static let protocolCaps = AgentLimits(request: AgentWire.requestCap, text: AgentWire.textCap, reply: AgentWire.replyCap)
}

struct AgentDataStatement: Decodable, Equatable {
    var leavesMachine: Bool
    var note: String
}

struct AgentHello: Decodable, Equatable {
    var `protocol`: String?
    var version: Int?
    var name: String?
    var groups: [String]?
    var verbs: [String]?
    var limits: AgentLimits?
    var data: AgentDataStatement?

    var shownName: String {
        let trimmed = AgentText.shown(name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Agent" : trimmed
    }

    var caps: AgentLimits { limits ?? .protocolCaps }
}

extension AgentHello {
    private enum CodingKeys: String, CodingKey {
        case `protocol`, version, name, groups, verbs, limits, data
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(protocol: try container.decodeIfPresent(String.self, forKey: .protocol),
                  version: try container.decodeIfPresent(Int.self, forKey: .version),
                  name: try container.decodeIfPresent(String.self, forKey: .name),
                  groups: try container.decodeIfPresent([String].self, forKey: .groups),
                  verbs: try container.decodeIfPresent([String].self, forKey: .verbs),
                  limits: try container.decodeIfPresent(AgentLimits.self, forKey: .limits),
                  data: try? container.decodeIfPresent(AgentDataStatement.self, forKey: .data))
    }
}

enum AgentText {
    static func isFormat(_ scalar: Unicode.Scalar) -> Bool {
        scalar.properties.generalCategory == .format
    }

    static func shown(_ text: String) -> String {
        var scalars = String.UnicodeScalarView()
        scalars.append(contentsOf: text.unicodeScalars.filter { !isFormat($0) || $0.value == 0x200D })
        return String(scalars)
    }
}

struct AgentHealth: Decodable, Equatable {
    enum Status: String, Decodable {
        case ok, degraded, down
    }

    var status: Status
    var detail: String?
}

enum AgentCheckFailure: Error, Equatable {
    /// Check 1: SSH did not connect, or the host key did not match.
    case noConnection(String)
    /// Check 2: no JSON object, `ok` false, or the wrong `protocol`.
    case notAnAgent
    /// Check 2: the reply was over the size cap.
    case tooLarge
    /// Check 3: a version higher than this client knows.
    case newerVersion
    /// Check 3: a version this client does not know, lower than its own.
    case unknownVersion
    /// Check 4: the chat group or a required verb is missing.
    case missingVerbs([String])
    /// Check 5: the agent's limits are too small to work with.
    case limitsTooSmall
    /// Check 6: no data statement.
    case noDataStatement
    /// Check 7: the health verb failed or the agent says it is down.
    case down

    var reason: String {
        switch self {
        case .noConnection(let message): message
        case .notAnAgent: "This Mac did not answer as a Kessik agent."
        case .tooLarge: "The agent sent a reply that is too large."
        case .newerVersion: "This agent speaks a newer protocol. Update Kessik to chat with it."
        case .unknownVersion: "This agent speaks a protocol version that Kessik does not know."
        case .missingVerbs: "This agent does not offer chat."
        case .limitsTooSmall: "This agent's limits are too small for chat."
        case .noDataStatement: "This agent does not say where your data goes, so Chat stays off."
        case .down: "The agent says it is down. Chat stays off until it is back."
        }
    }
}

/// The capability check as a pure function of the replies, steps 2 to 7 of the document. Step 1,
/// the host key, is the SSH layer's check: a changed key never gets this far.
enum AgentCapability {
    /// Checks a hello reply (steps 2 to 6). It returns the hello when it passes.
    static func check(hello: AgentHello) -> Result<AgentHello, AgentCheckFailure> {
        guard hello.protocol == AgentWire.protocolName else { return .failure(.notAnAgent) }
        guard let version = hello.version else { return .failure(.notAnAgent) }
        if (hello.name?.count ?? 0) > AgentWire.nameLength || (hello.data?.note.count ?? 0) > AgentWire.noteLength {
            return .failure(.notAnAgent)
        }
        if !AgentWire.knownVersions.contains(version) {
            let highest = AgentWire.knownVersions.max() ?? 0
            return .failure(version > highest ? .newerVersion : .unknownVersion)
        }
        let verbs = Set(hello.verbs ?? [])
        var missing = AgentWire.chatVerbs.filter { !verbs.contains($0) }
        if !(hello.groups ?? []).contains(AgentWire.chatGroup) { missing.insert(AgentWire.chatGroup, at: 0) }
        guard missing.isEmpty else { return .failure(.missingVerbs(missing)) }
        if let limits = hello.limits {
            if let reply = limits.reply, reply < AgentWire.smallestReplyLimit { return .failure(.limitsTooSmall) }
            if let request = limits.request, request < 1_024 { return .failure(.limitsTooSmall) }
            if let text = limits.text, text < 1 { return .failure(.limitsTooSmall) }
        }
        guard let data = hello.data, !data.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .failure(.noDataStatement)
        }
        return .success(hello)
    }

    /// Checks the health line (step 7). Degraded still passes; down does not.
    static func check(health: AgentHealth) -> Result<AgentHealth, AgentCheckFailure> {
        health.status == .down ? .failure(.down) : .success(health)
    }
}

struct AgentConfig: Codable, Equatable {
    var macID: UUID
    var user: String
    var seenNote: String
    var confirmedLeaves: Bool

    static let defaultsKey = "agent.config"

    static func load(_ defaults: UserDefaults = .standard) -> AgentConfig? {
        guard let data = defaults.data(forKey: defaultsKey) else { return nil }
        return try? JSONDecoder().decode(AgentConfig.self, from: data)
    }

    static func save(_ config: AgentConfig?, _ defaults: UserDefaults = .standard) {
        if let config, let data = try? JSONEncoder().encode(config) {
            defaults.set(data, forKey: defaultsKey)
        } else {
            defaults.removeObject(forKey: defaultsKey)
        }
    }
}

enum AgentGate: Equatable {
    case on(AgentHello)
    case off(String)

    static func decide(check: Result<AgentHello, AgentCheckFailure>, config: AgentConfig?) -> AgentGate {
        guard let config else { return .off("No agent is connected.") }
        switch check {
        case .failure(let failure):
            return .off(failure.reason)
        case .success(let hello):
            guard let data = hello.data else { return .off(AgentCheckFailure.noDataStatement.reason) }
            if data.note != config.seenNote {
                return .off("This agent changed what it says about your data. Open the agent settings to review it.")
            }
            if data.leavesMachine && !config.confirmedLeaves {
                return .off("This agent says it sends data off your Mac. Open the agent settings to review it.")
            }
            return .on(hello)
        }
    }

    var isOn: Bool {
        if case .on = self { return true }
        return false
    }
}
