import Foundation

// The capability check of the open agent protocol (docs/agent-protocol.md, item 74, section
// "What a client must check before it enables Chat"). Item 75. This file holds the wire constants,
// the hello reply, the check and its calm reasons. It has no network code, so it tests alone.

/// Every fixed value of the protocol that the client uses, in one place.
///
/// PENDING RATIFICATION: the item 74 sign-off leaves these open for the owner: the wire value
/// `kessik-agent`, the size caps (request, reply, text), the activity label set and the error
/// codes. Change them here only, and only after the protocol document changes.
enum AgentWire {
    /// The fixed `protocol` value of a hello reply. Pending ratification.
    static let protocolName = "kessik-agent"
    /// The protocol versions this client speaks. Version 1 is docs/agent-protocol.md.
    static let knownVersions: Set<Int> = [1]
    /// The verbs of the required chat group. Pending ratification with the document.
    static let chatVerbs = ["hello", "convs", "conv", "send", "turn", "health"]
    /// The group every agent must list.
    static let chatGroup = "chat"

    /// The longest request line, in bytes. Pending ratification.
    static let requestCap = 16_384
    /// The longest reply, in bytes. A longer reply is refused, never cut. Pending ratification.
    static let replyCap = 1_048_576
    /// The longest message text, in characters. Pending ratification.
    static let textCap = 8_000
    /// The smallest reply limit an agent may set that this client can work with (check 5).
    static let smallestReplyLimit = 65_536

    /// Quick-reply choices in one turn, and the length of each. Pending ratification.
    static let choiceCount = 4
    static let choiceLength = 30
    /// Text lengths from the document. A longer value makes the reply malformed.
    static let nameLength = 60
    static let noteLength = 200
    static let titleLength = 80
    static let healthDetailLength = 120
    static let errorLength = 300
    /// The most messages one `conv` reply may hold.
    static let messagesPerPage = 200
    /// The largest number a request line may carry (1 to 9 digits).
    static let largestNumber = 999_999_999

    /// The activity labels of version 1, with the client's own words. Pending ratification. A
    /// label not in this list is ignored, as the document says.
    static let activityWords: [String: String] = [
        "thinking": "Thinking",
        "working": "Working",
        "reading": "Reading",
        "searching": "Searching",
        "checking": "Checking",
        "saving": "Saving",
    ]

    /// The error codes of version 1. Pending ratification. The client shows its own words for a
    /// refusal and never shows the agent's error text.
    static let errorCodes: Set<String> = [
        "unknown-verb", "bad-request", "too-large", "not-found", "unsupported", "approval-refused", "busy", "internal",
    ]
}

/// The `limits` of a hello reply. A missing value means the protocol cap.
struct AgentLimits: Decodable, Equatable {
    var request: Int?
    var text: Int?
    var reply: Int?

    /// The lower of the client's cap and the agent's cap, for each item.
    var requestCap: Int { min(AgentWire.requestCap, max(request ?? AgentWire.requestCap, 0)) }
    var textCap: Int { min(AgentWire.textCap, max(text ?? AgentWire.textCap, 0)) }
    var replyCap: Int { min(AgentWire.replyCap, max(reply ?? AgentWire.replyCap, 0)) }

    static let protocolCaps = AgentLimits(request: AgentWire.requestCap, text: AgentWire.textCap, reply: AgentWire.replyCap)
}

/// The data statement of a hello reply: whether the agent sends content off the machine.
struct AgentDataStatement: Decodable, Equatable {
    var leavesMachine: Bool
    var note: String
}

/// A hello reply. Fields the client does not know are ignored. Optional fields stay optional
/// here, so the check can name the one that is missing.
struct AgentHello: Decodable, Equatable {
    var `protocol`: String?
    var version: Int?
    var name: String?
    var groups: [String]?
    var verbs: [String]?
    var limits: AgentLimits?
    var data: AgentDataStatement?

    /// The name to show: the agent's own name, else a plain word.
    var shownName: String {
        let trimmed = AgentText.shown(name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Agent" : trimmed
    }

    /// The caps that apply to this agent.
    var caps: AgentLimits { limits ?? .protocolCaps }
}

extension AgentHello {
    private enum CodingKeys: String, CodingKey {
        case `protocol`, version, name, groups, verbs, limits, data
    }

    /// A `data` object without a true or false `leaves_machine` or without a text `note` reads as
    /// no data statement, so the check gives the data statement reason, not "not an agent".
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

/// Text from the agent, made safe to show: format characters (bidi overrides and isolates,
/// invisible marks) are taken out, except the zero width joiner that emoji need.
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

/// The health line of the `health` verb.
struct AgentHealth: Decodable, Equatable {
    enum Status: String, Decodable {
        case ok, degraded, down
    }

    var status: Status
    var detail: String?
}

/// Why the check failed, with one calm line for the user. The order follows the document.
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
        // Text over its length is a malformed reply. It is refused, not cut.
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
            // A missing value means the protocol cap. A value the client cannot work with fails.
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

/// What the user agreed to in the agent's settings. Chat turns on only with this saved.
struct AgentConfig: Codable, Equatable {
    /// The saved Mac the agent runs on.
    var macID: UUID
    /// The agent's own login user on that Mac (its key is forced to the entry point).
    var user: String
    /// The data note the user saw before Chat turned on.
    var seenNote: String
    /// True when the user confirmed an agent that sends data off the machine.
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

/// Whether Chat is on, from the check and what the user agreed to.
enum AgentGate: Equatable {
    case on(AgentHello)
    case off(String)

    /// Chat is on only when the check passed, the user saw the data statement, and, when data
    /// leaves the machine, the user confirmed it.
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
