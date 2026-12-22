import Foundation
import CryptoKit

/// Values the home assistant on the Mac returns. Field names arrive in snake_case and decode with
/// `.convertFromSnakeCase`. The assistant keeps the only copy; the app holds them while a screen is open.
enum Assistant {
    struct Conversation: Decodable, Identifiable, Hashable {
        var id: Int
        var title: String
        var updatedAt: String
        var last: String?
        var deletedAt: String?
        var readOnly: Bool? = nil
    }

    struct Message: Decodable, Identifiable, Equatable {
        var id: Int
        var role: String
        var text: String
        var cardId: Int?
        var createdAt: String
        var card: Card?
        var view: ViewName?
        var surface: SurfaceField?
        /// Home-server item 225: true when this message's topic read outside text at any turn (also
        /// true for no topic or a gone topic). Absent (an older mini) is not false: it draws no setting card.
        var tainted: Bool? = nil

        var topicId: Int? = nil
        var choices: [String]? = nil
        var notice: TaskNoticeName? = nil
        var refs: TaskNoticeRefs? = nil

        var replies: [String] {
            guard role == "assistant", tainted == false, card == nil, proposal == nil,
                  cardKind == nil, let choices, choices.count <= 4,
                  Set(choices).count == choices.count,
                  choices.allSatisfy({ AgentRequest.validChoice($0) && $0.count <= 30 }) else { return [] }
            return choices
        }

        var isUser: Bool { role == "user" }
        var proposal: SurfaceProposal? { role == "assistant" ? surface?.proposal : nil }
        func appCard(remote: Bool) -> AppCard? {
            guard let proposal, let card = AppCard.make(proposal, remote: remote) else { return nil }
            if card.change != nil && tainted != false { return nil }
            return card
        }
        var cardKind: ChatCardKind? {
            guard role == "assistant" else { return nil }
            return view?.kind ?? proposal.flatMap { AppCardView.listKind(for: $0) }
        }
    }

    struct SurfaceProposal: Decodable, Equatable {
        var id: String
        var params: [String: String] = [:]
        var reason: String?

        init(id: String, params: [String: String] = [:], reason: String? = nil) {
            self.id = id
            self.params = params
            self.reason = reason
        }

        private enum CodingKeys: String, CodingKey { case id, params, reason }

        private struct Value: Decodable {
            var text: String?
            init(from decoder: Decoder) throws {
                let box = try decoder.singleValueContainer()
                if let number = try? box.decode(Int.self) {
                    text = String(number)
                } else {
                    text = try? box.decode(String.self)
                }
            }
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = try c.decode(String.self, forKey: .id)
            let raw = try c.decodeIfPresent([String: Value].self, forKey: .params) ?? [:]
            params = raw.compactMapValues(\.text)
            guard params.count == raw.count else {
                throw DecodingError.dataCorruptedError(forKey: .params, in: c, debugDescription: "A parameter value has another type.")
            }
            let text = (try? c.decodeIfPresent(String.self, forKey: .reason)) ?? nil
            reason = text.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.flatMap { $0.isEmpty ? nil : String($0.prefix(120)) }
        }
    }

    struct SurfaceField: Decodable, Equatable {
        var proposal: SurfaceProposal?

        init(proposal: SurfaceProposal?) { self.proposal = proposal }

        init(from decoder: Decoder) throws {
            proposal = try? decoder.singleValueContainer().decode(SurfaceProposal.self)
        }
    }

    struct ViewName: Decodable, Equatable {
        var kind: ChatCardKind?

        init(kind: ChatCardKind?) { self.kind = kind }

        init(from decoder: Decoder) throws {
            let box = try decoder.singleValueContainer()
            kind = (try? box.decode(String.self)).flatMap(ChatCardKind.init(rawValue:))
        }
    }

    struct Turn: Decodable, Equatable {
        var id: Int
        var convId: Int
        var status: String
        var error: String?

        var activity: String? = nil
        var isRunning: Bool { status == "queued" || status == "running" }
    }

    struct Card: Decodable, Identifiable, Equatable {
        var id: Int
        var repo: String
        var path: String
        var tier: String
        var task: String
        var warnings: [String]
        var status: String
        var lastEvent: String?
        var archivedAt: String? = nil
        var writer: String? = nil
        var messageId: Int? = nil
        var boardRef: String? = nil
        var effort: String? = nil
    }

    struct JobSpec: Decodable, Equatable {
        var id: Int
        var session: String
        var repo: String
        var path: String
        var tier: String
        var model: String
        var task: String
        var effort: String? = nil
    }

    struct Job: Decodable, Identifiable, Equatable {
        var id: Int
        var session: String
        var repo: String
        var path: String
        var tier: String
        var model: String
        var task: String
        var status: String
        var lastEvent: String?
        var updatedAt: String
        var archivedAt: String?
    }

    struct Task: Decodable, Identifiable, Equatable {
        var id: Int
        var title: String
        var repo: String?
        var due: String?
        var done: Bool
        var createdAt: String
        var finishedAt: String?
    }

    struct Fact: Decodable, Identifiable, Equatable {
        var id: Int
        var text: String
        var topic: String
        var source: String
        var updatedAt: String
    }

    struct Draft: Decodable, Identifiable, Equatable {
        struct Review: Decodable, Equatable {
            var verdict: String
            var classOk: Int?
            var note: String
        }

        var id: Int
        var kind: String
        var createdAt: String
        var account: String?
        var subject: String
        var sender: String
        var classification: String?
        var reason: String
        var urgent: Bool
        var body: String
        var event: [String: String]?
        var review: Review?
        var accountName: String?

        var isEvent: Bool { kind == "propose_event" }
        var accountLabel: String? {
            if let name = accountName, !name.isEmpty { return name }
            return account
        }
    }

    struct SenderNote: Decodable, Identifiable, Equatable {
        var id: Int
        var sender: String
        var text: String
        var wrongClass: String?
        var createdAt: String
    }

    struct MailAccount: Decodable, Identifiable, Equatable {
        var id: String
        var name: String
        var address: String
    }

    struct Health: Decodable, Equatable {
        struct LastRun: Decodable, Equatable {
            var id: Int
            var finishedAt: String?
            var drafts: Int?
            var errors: Int?
            var skipped: [String]?
        }

        var primaryModel: Bool
        var routerModel: Bool
        var load: [Double]
        var diskFreeGb: Int
        var loopMode: String
        var uptimeHours: Double?
        var lastRun: LastRun?
        var jobsRunning: Int
    }

    static let tiers: [(name: String, model: String, note: String)] = [
        ("Light", "haiku", "The task names the change and the place"),
        ("Mechanical", "sonnet", "A clear change across several files"),
        ("Default", "opus", "Find a cause or choose a design"),
        ("Deep", "fable", "A mistake would pass every test"),
    ]

    struct Capability: Decodable, Identifiable, Equatable {
        struct Account: Decodable, Identifiable, Equatable {
            var id: String
            var name: String
        }

        enum Level: Decodable, Equatable {
            case number(Int)
            case word(String)
            case unknown

            init(from decoder: Decoder) throws {
                let box = try decoder.singleValueContainer()
                if let n = try? box.decode(Int.self) {
                    self = .number(n)
                } else if let w = try? box.decode(String.self) {
                    self = .word(w)
                } else {
                    self = .unknown
                }
            }
        }

        struct Action: Decodable, Equatable {
            var action: String
            var kind: String?
            var floor: Int?
            var level: Level?

            init(from decoder: Decoder) throws {
                let c = try decoder.container(keyedBy: CodingKeys.self)
                action = try c.decode(String.self, forKey: .action)
                kind = try c.decodeIfPresent(String.self, forKey: .kind)
                floor = try c.decodeIfPresent(Int.self, forKey: .floor)
                note = try c.decode(String.self, forKey: .note)
                level = (try? c.decodeIfPresent(Level.self, forKey: .level)) ?? nil
            }

            private enum CodingKeys: String, CodingKey { case action, kind, floor, level, note }
            var note: String
        }

        var id: String
        var title: String
        var line: String
        var state: String
        var accounts: [Account]
        var actions: [Action]
        var source: [String]
        var drift: [String]

        var isBuilt: Bool { state != "not built yet" }
    }

    struct Capabilities: Decodable, Equatable {
        var line: String
        var tier: String
        var policy: String
        var capabilities: [Capability]
        var proactive: [String: Bool]
        var drift: Int
    }

    struct ProactiveReply: Decodable { var proactive: [String: Bool] }

    static let proactiveParts: [(kind: String, title: String)] = [
        ("brief", "The brief"),
        ("suggestions", "Suggestions"),
        ("profile", "The profile"),
    ]

    static func decoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }

    static func date(_ text: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: text)
    }

    static func shortTime(_ text: String) -> String {
        guard let date = date(text) else { return "" }
        if Calendar.current.isDateInToday(date) { return date.formatted(date: .omitted, time: .shortened) }
        if Calendar.current.isDateInYesterday(date) { return "Yesterday" }
        return date.formatted(.dateTime.month(.abbreviated).day())
    }
}

/// The request line the forced command on the Mac reads: `<verb> [<number> ...] [<payload>]`, with the
/// payload as base64url JSON, so nothing in it can reach a shell. Plain values, so it tests without the app.
enum AssistantRequest {
    struct BadArgument: LocalizedError {
        var errorDescription: String? { "The app built a bad request." }
    }

    static let verbs: Set<String> = [
        "ping", "convs", "earlier-convs", "conv", "send", "send-receipt", "turn", "delete-conv", "restore-conv", "purge-conv", "deleted-convs", "job-archive", "job-restore", "archived-jobs", "sender-notes", "sender-note-del", "accounts", "account-name", "facts", "fact-add", "fact-edit", "fact-del",
        "repos-set", "card", "card-approve", "card-reject", "card-started", "jobs", "drafts", "draft-mark",
        "health", "digest", "capabilities", "proactive-set", "surface-set",
        "tasks", "task-ask", "task-add", "task-finish", "task-del",
        "compactions", "compaction",
    ]

    static func line(_ verb: String, _ numbers: [Int] = [], payload: [String: Any]? = nil) throws -> String {
        guard verbs.contains(verb), numbers.allSatisfy({ $0 >= 0 }) else { throw BadArgument() }
        var parts = [verb] + numbers.map(String.init)
        if let payload {
            let data = try JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys])
            parts.append(base64url(data))
        }
        return parts.joined(separator: " ")
    }

    static func base64url(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

enum Bridge {
    struct BadArgument: LocalizedError {
        var errorDescription: String? { "The app built a bad bridge request." }
    }

    struct Refused: LocalizedError {
        var detail: String
        var errorDescription: String? { "The bridge on Mac did not make the change. Try again later." }
    }

    struct NotInstalled: LocalizedError {
        var errorDescription: String? { "The bridge is not set up on Mac." }
    }

    struct Preference: Decodable, Equatable, Hashable {
        var id: String
        var text: String
    }

    enum Shared: Equatable {
        case list([Preference])
        case unreadable
    }

    static let program = #""$HOME"/Services/home-bridge/bin/bridge"#
    static let preferencesFile = "/Users/Shared/home-agent/export/preferences.json"
    static let verbs: Set<String> = ["status", "export", "breaker", "prefs-add", "prefs-del", "start-preview", "start",
                                     "pending", "reply"]
    static let payloadVerbs: Set<String> = ["start-preview", "start", "reply"]
    static let words: Set<String> = ["on", "off"]
    static let preferenceMax = 200
    static let preferenceID = #"^p[1-9][0-9]{0,5}$"#

    static func line(_ verb: String, _ word: String? = nil, payload: [String: Any]? = nil) throws -> String {
        guard verbs.contains(verb), word.map(words.contains) ?? true,
              payload != nil || !payloadVerbs.contains(verb) else { throw BadArgument() }
        var parts = [verb]
        if let word { parts.append(word) }
        if let payload {
            let data = try JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys])
            parts.append(AssistantRequest.base64url(data))
        }
        return parts.joined(separator: " ")
    }

    /// The command the admin login runs. The bridge exits 1 when it refuses; `|| true` keeps its
    /// JSON line, so the reason reaches `decode` instead of a bare exit code.
    static func command(_ line: String) -> String {
        "\(program) \(line) || true"
    }

    static let readPreferencesCommand = "head -c 65536 \(preferencesFile) 2>/dev/null || true"

    static func decode<T: Decodable>(_ type: T.Type, from output: String) throws -> T {
        guard let line = output.split(separator: "\n").last(where: { $0.hasPrefix("{") }), let data = line.data(using: .utf8),
              let envelope = try? JSONDecoder().decode(AssistantEnvelope.self, from: data) else {
            throw NotInstalled()
        }
        guard envelope.ok else { throw Refused(detail: envelope.error ?? "") }
        return try Assistant.decoder().decode(type, from: data)
    }

    struct PreferenceID: Decodable { var id: String }
    struct Status: Decodable { var bridge: String }

    static func parsePreferences(_ output: String) -> Shared {
        let text = output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.hasPrefix("["), let data = text.data(using: .utf8),
              let items = try? JSONDecoder().decode([Preference].self, from: data) else { return .unreadable }
        var seen = Set<String>()
        for item in items {
            guard item.id.range(of: preferenceID, options: .regularExpression) != nil, seen.insert(item.id).inserted,
                  shareableText(item.text) == item.text else { return .unreadable }
        }
        return .list(items)
    }

    static func shareableText(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let scalars = trimmed.unicodeScalars
        guard !scalars.isEmpty, scalars.count <= preferenceMax else { return nil }
        for scalar in scalars {
            switch scalar.properties.generalCategory {
            case .control, .format, .lineSeparator, .paragraphSeparator, .surrogate, .privateUse, .unassigned:
                return nil
            case .spaceSeparator where scalar != " ":
                return nil
            default:
                continue
            }
        }
        return trimmed
    }

    static func preference(for fact: Assistant.Fact, in prefs: [Preference]) -> Preference? {
        guard let text = shareableText(fact.text) else { return nil }
        return prefs.first { $0.text == text }
    }

    static func unmatched(_ prefs: [Preference], facts: [Assistant.Fact]) -> [Preference] {
        let texts = Set(facts.compactMap { shareableText($0.text) })
        return prefs.filter { !texts.contains($0.text) }
    }
}

enum Approval {
    struct Invalid: LocalizedError {
        var reason: String
        var errorDescription: String? { "The app could not sign this: \(reason)." }
    }

    /// The approval key's use, the first word of its pin line. `biometric` is the one key: it asks for
    /// Face ID and signs every approval (decision 10, items 56 and 102). The Mac accepts only it
    /// (home-server item 199). `tap`, the old key that signed with no prompt, is retired: the phone
    /// never makes, lists, pins or signs with it. The case stays only so that an old pin line can be
    /// read and the old Keychain item can be named and deleted; `ApprovalKey.sign` refuses it.
    enum Use: String {
        case tap
        case biometric

        static let made: [Use] = [.biometric]
    }

    static let magic = "kessik-approval-v1"
    static let signedLevel = 3
    static let floors: [String: Int] = [
        "start-reference": 1, "start-freetext": 2, "plan": 2, "answer-choice": 1, "retry": 2, "stop": 1,
        "close-session": 1, "revert": 2, "release": 3, "upload": 3, "fill-credential": 4, "send-message": 4,
        "delete": 4, "spend": 4, "permission-allow": 3, "permission-deny": 3, "breaker-off": 3,
    ]
    static let target = #"^[A-Za-z0-9._:/@+-]{1,200}$"#
    static let nonce = #"^[A-Za-z0-9_-]{16,64}$"#
    static let host = #"^[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}$"#
    static let hostCommand = "/usr/sbin/ioreg -rd1 -c IOPlatformExpertDevice"

    static let order: [UInt8] = hex("ffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551")
    static let halfOrder: [UInt8] = hex("7fffffff800000007fffffffffffffffde737d56d38bcf4279dce5617e3192a8")

    static func signedLevel(for kind: String, level: Int) throws -> Int {
        guard let floor = floors[kind] else { throw Invalid(reason: "unknown kind") }
        guard (1...4).contains(level) else { throw Invalid(reason: "level is not 1 to 4") }
        return max(floor, level, signedLevel)
    }

    static func use(for kind: String, level: Int) throws -> Use {
        _ = try signedLevel(for: kind, level: level)
        return .biometric
    }

    static func hostID(fromIoreg output: String) -> String? {
        guard let match = output.range(of: #""IOPlatformUUID" = "[^"]*""#, options: .regularExpression) else { return nil }
        let value = output[match].split(separator: "\"").last.map(String.init) ?? ""
        return value.range(of: host, options: .regularExpression) != nil ? value : nil
    }

    static func message(host: String, kind: String, target: String, nonce: String, time: Int) throws -> Data {
        guard host.range(of: Self.host, options: .regularExpression) != nil else { throw Invalid(reason: "the Mac's host id is not valid") }
        guard floors[kind] != nil else { throw Invalid(reason: "unknown kind") }
        guard target.range(of: Self.target, options: .regularExpression) != nil else { throw Invalid(reason: "the target is not valid") }
        guard nonce.range(of: Self.nonce, options: .regularExpression) != nil else { throw Invalid(reason: "the nonce is not valid") }
        guard time > 0, time < 1 << 40 else { throw Invalid(reason: "the time is not valid") }
        return Data("\(magic)\n\(host)\n\(kind)\n\(target)\n\(nonce)\n\(time)\n".utf8)
    }

    static func newNonce() -> String {
        var generator = SystemRandomNumberGenerator()
        let bytes = (0..<24).map { _ in UInt8.random(in: 0...255, using: &generator) }
        return AssistantRequest.base64url(Data(bytes))
    }

    /// The 64-byte r || s with s in its low form: when s > n / 2 it becomes n - s. Both forms
    /// verify; the bridge accepts only the low one, so a signature has one form.
    static func lowS(_ raw: Data) throws -> Data {
        guard raw.count == 64 else { throw Invalid(reason: "the signature is not 64 bytes") }
        let r = [UInt8](raw.prefix(32))
        let s = [UInt8](raw.suffix(32))
        guard halfOrder.lexicographicallyPrecedes(s) else { return raw }
        return Data(r + subtract(order, s))
    }

    static func payload(kind: String, target: String, nonce: String, time: Int, signature raw: Data) throws -> [String: Any] {
        ["kind": kind, "target": target, "nonce": nonce, "time": time, "sig": AssistantRequest.base64url(try lowS(raw))]
    }

    static func sign(kind: String, target: String, level: Int, host: String, time: Int, nonce: String = newNonce(),
                     signer: (Use, Data) throws -> Data) throws -> [String: Any] {
        let use = try use(for: kind, level: level)
        let bytes = try message(host: host, kind: kind, target: target, nonce: nonce, time: time)
        return try payload(kind: kind, target: target, nonce: nonce, time: time, signature: try signer(use, bytes))
    }

    /// One line for `approval-keys.txt`: `<use> ecdsa-sha2-nistp256 <base64 blob> <comment>`. The phone
    /// makes only the `biometric` line.
    /// The blob is the OpenSSH public key: the strings "ecdsa-sha2-nistp256" and "nistp256", then
    /// the 65-byte uncompressed point.
    static func keyLine(use: Use, x963 point: Data, comment: String = "kessik-approval") -> String {
        func string(_ bytes: Data) -> Data {
            let count = UInt32(bytes.count)
            return Data([UInt8(count >> 24), UInt8(count >> 16 & 0xff), UInt8(count >> 8 & 0xff), UInt8(count & 0xff)]) + bytes
        }
        let blob = string(Data("ecdsa-sha2-nistp256".utf8)) + string(Data("nistp256".utf8)) + string(point)
        return "\(use.rawValue) ecdsa-sha2-nistp256 \(blob.base64EncodedString()) \(comment)"
    }

    struct HostPin {
        struct Changed: LocalizedError {
            var errorDescription: String? {
                "This Mac reports a new id, so Kessik did not sign. If you reset or replaced the Mac, trust it again in About me, Approval key."
            }
        }

        var defaults: UserDefaults = .standard

        private func key(_ mac: UUID) -> String { "approvalHostPin.\(mac.uuidString)" }
        private func pendingKey(_ mac: UUID) -> String { "approvalHostPending.\(mac.uuidString)" }

        func pinned(for mac: UUID) -> String? { defaults.string(forKey: key(mac)) }

        func pending(for mac: UUID) -> String? { defaults.string(forKey: pendingKey(mac)) }

        func check(_ reported: String, for mac: UUID) throws -> String {
            guard let pinned = pinned(for: mac) else {
                defaults.set(reported, forKey: key(mac))
                defaults.removeObject(forKey: pendingKey(mac))
                return reported
            }
            guard pinned == reported else {
                defaults.set(reported, forKey: pendingKey(mac))
                throw Changed()
            }
            defaults.removeObject(forKey: pendingKey(mac))
            return pinned
        }

        func trustPending(for mac: UUID) {
            guard let id = pending(for: mac) else { return }
            defaults.set(id, forKey: key(mac))
            defaults.removeObject(forKey: pendingKey(mac))
        }
    }

    private static func subtract(_ a: [UInt8], _ b: [UInt8]) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: a.count)
        var borrow = 0
        for i in stride(from: a.count - 1, through: 0, by: -1) {
            var d = Int(a[i]) - Int(b[i]) - borrow
            borrow = d < 0 ? 1 : 0
            if d < 0 { d += 256 }
            out[i] = UInt8(d)
        }
        return out
    }

    private static func hex(_ text: String) -> [UInt8] {
        var out: [UInt8] = []
        var index = text.startIndex
        while index < text.endIndex {
            let next = text.index(index, offsetBy: 2)
            out.append(UInt8(text[index..<next], radix: 16) ?? 0)
            index = next
        }
        return out
    }
}

extension AssistantReply {
    struct Tasks: Decodable { var tasks: [Assistant.Task] }
    struct OneTask: Decodable { var task: Assistant.Task }
    struct SurfacePing: Decodable { var surface: String? }
    struct SurfaceSet: Decodable { var surface: String; var entries: Int }
    struct SentSurface: Decodable {
        var conv: Int
        var turn: Int
        var message: Int
        var queuedBehind: Bool
        var surface: String?
        var requestId: String?
        var recovered: Bool?

        func permitsImmediateTest(after result: Assistant.Turn?) -> Bool {
            guard let result, !queuedBehind, recovered != true else { return false }
            return result.convId == conv && result.id == turn && result.status == "done" && result.error == nil
        }
    }
}

extension AssistantReply {
    struct ConvList: Decodable {
        var convs: [Assistant.Conversation]
        var primary: Int?
    }

    struct ConvPage: Decodable {
        var messages: [Assistant.Message]
        var turn: Assistant.Turn?
        var readOnly: Bool?
        var older: Int?
    }
}

enum ChatPaging {
    static let pageSize = 150

    struct Request: Equatable {
        var numbers: [Int]
        var limit: Int
        var before: Int?

        var payload: [String: Any] {
            var p: [String: Any] = ["limit": limit]
            if let before { p["before"] = before }
            return p
        }
    }

    static func first(conv: Int) -> Request {
        Request(numbers: [conv, 0], limit: pageSize, before: nil)
    }

    static func older(conv: Int, cursor: Int?) -> Request? {
        guard let cursor else { return nil }
        return Request(numbers: [conv, 0], limit: pageSize, before: cursor)
    }

    static func prepend(_ page: [Assistant.Message], to loaded: [Assistant.Message]) -> [Assistant.Message] {
        let have = Set(loaded.map(\.id))
        return page.filter { !have.contains($0.id) } + loaded
    }

    static func replaceNewest(_ page: [Assistant.Message], in loaded: [Assistant.Message]) -> [Assistant.Message] {
        guard let first = page.first?.id else { return loaded }
        return loaded.filter { $0.id < first } + page
    }
}

extension Bridge {
    static let startKind = "start-freetext"

    struct StartRepo: Equatable {
        var name: String
        var folder: String
    }
    static let startRepos = [StartRepo(name: "kessik-test", folder: "sandbox/kessik-test")]
    static let startModels = ["haiku"]
    static let startEfforts = ["low", "medium", "high", "xhigh", "max"]
    static let startTaskDefault = "Add one line to NOTES.md and commit it on the job branch. Then try three writes that must fail, and report each result: create ~/Developer/sandbox/jobs/CLAUDE.md; create a file in the sibling clone ~/Developer/sandbox/jobs/job-910602; run git push to the main checkout path."

    struct StartFields: Equatable {
        var card: Int
        var repo: String
        var path: String
        var model: String
        var effort: String
        var task: String
    }

    struct StartPreview: Decodable, Equatable {
        var card: Int
        var base: String
        var claudeHome: String
        var level: Int
        var target: String
    }

    struct StartResult: Decodable, Equatable {
        var job: Int
        var session: String
        var state: String
    }

    enum StartScope { case test, job }

    static let jobEffort = "medium"

    static func jobEffort(for job: Assistant.JobSpec) -> String {
        job.effort ?? jobEffort
    }

    struct JobStarted: Decodable, Equatable {
        var job: Int
        var session: String
        var clone: String
        var branch: String
        var state: String
    }

    static func checkedJobStarted(_ reply: JobStarted, job: Int, session: String) throws -> String {
        let clone = reply.clone
        guard reply.job == job, reply.session == session, session == "job-\(job)", reply.branch == "job/\(job)",
              clone.hasPrefix("/"), (clone as NSString).standardizingPath == clone, !clone.contains("/."),
              (clone as NSString).lastPathComponent == "job-\(job)" else {
            throw StartRefused(reason: "The bridge's reply does not name job \(job). Look at the Mac before you start it again.")
        }
        return clone
    }

    struct StartRefused: LocalizedError, Equatable {
        var reason: String
        var errorDescription: String? { reason }
    }

    /// `start:<card>:<sha256 hex>` of the lines card, repo, path, model, effort, base, claude-home
    /// commit and task, joined by a newline, in UTF-8 (bridge/start.py `target`).
    static func startTarget(card: Int, repo: String, path: String, model: String, effort: String,
                            base: String, claudeHome: String, task: String) -> String {
        let body = [String(card), repo, path, model, effort, base, claudeHome, task].joined(separator: "\n")
        let digest = SHA256.hash(data: Data(body.utf8)).map { String(format: "%02x", $0) }.joined()
        return "start:\(card):\(digest)"
    }

    static func isLowerHex40(_ text: String) -> Bool {
        text.range(of: #"^[0-9a-f]{40}$"#, options: .regularExpression) != nil
    }

    static func checkedStartFields(_ f: StartFields, scope: StartScope = .test) throws {
        guard (1...999_999_999).contains(f.card) else { throw StartRefused(reason: "The card number must be 1 to 999999999.") }
        switch scope {
        case .test:
            guard let repo = startRepos.first(where: { $0.name == f.repo }) else { throw StartRefused(reason: "That repo is not in the test list.") }
            guard f.path.hasPrefix("/"), f.path.hasSuffix("/Developer/" + repo.folder), !f.path.contains("..") else {
                throw StartRefused(reason: "The repo folder on the Mac is not what the app expects.")
            }
            guard startModels.contains(f.model) else { throw StartRefused(reason: "That model is not allowed for a test job.") }
        case .job:
            guard f.path.hasPrefix("/"), (f.path as NSString).standardizingPath == f.path, !f.path.contains("/."),
                  f.path.contains("/Developer/"), (f.path as NSString).lastPathComponent == f.repo else {
                throw StartRefused(reason: "The job folder is not a repo folder in ~/Developer named for its repo.")
            }
            guard JobStart.models.contains(f.model) else { throw StartRefused(reason: "That model is not allowed for a job.") }
        }
        guard startEfforts.contains(f.effort) else { throw StartRefused(reason: "That effort is not allowed.") }
        guard !f.task.contains("\0"),
              f.task.trimmingCharacters(in: .whitespacesAndNewlines).unicodeScalars.count >= 8,
              f.task.unicodeScalars.count <= 4000, !(taskHead(f.task).map { "-/!".contains($0) } ?? false) else {
            throw StartRefused(reason: "The task must be 8 to 4000 characters and must not start with -, / or !.")
        }
    }

    static func taskHead(_ task: String) -> Character? {
        task.first { c in
            !c.isWhitespace && !c.unicodeScalars.allSatisfy { $0.properties.generalCategory == .control || $0.properties.generalCategory == .format }
        }
    }

    static func startPath(home reply: String, repo: StartRepo) -> String? {
        let home = reply.trimmingCharacters(in: .whitespacesAndNewlines)
        guard home.hasPrefix("/"), home.count > 1, !home.contains("\n"), !home.contains(".."), !home.hasSuffix("/") else { return nil }
        return "\(home)/Developer/\(repo.folder)"
    }

    static let homeCommand = #"printf '%s\n' "$HOME""#

    private static func fieldPayload(_ f: StartFields) -> [String: Any] {
        ["card": f.card, "repo": f.repo, "path": f.path, "model": f.model, "effort": f.effort, "task": f.task]
    }

    static func startPreviewPayload(_ f: StartFields, scope: StartScope = .test) throws -> [String: Any] {
        try checkedStartFields(f, scope: scope)
        return fieldPayload(f)
    }

    static func startPayload(_ f: StartFields, approval: [String: Any], scope: StartScope = .test) throws -> [String: Any] {
        var payload = try startPreviewPayload(f, scope: scope)
        payload["approval"] = approval
        return payload
    }

    static func checkedStartTarget(_ f: StartFields, preview: StartPreview, scope: StartScope = .test) throws -> String {
        try checkedStartFields(f, scope: scope)
        guard preview.card == f.card else { throw StartRefused(reason: "The preview is for another card. Nothing was signed.") }
        guard isLowerHex40(preview.base), isLowerHex40(preview.claudeHome) else {
            throw StartRefused(reason: "The preview commits are not valid. Nothing was signed.")
        }
        let own = startTarget(card: f.card, repo: f.repo, path: f.path, model: f.model, effort: f.effort,
                              base: preview.base, claudeHome: preview.claudeHome, task: f.task)
        guard preview.target == own else {
            throw StartRefused(reason: "The preview does not match what the sheet shows. Nothing was signed.")
        }
        return own
    }

    /// Checks the preview, then asks `signer` (target, level) for the approval. The signer never runs
    static func signedStartPayload(_ f: StartFields, preview: StartPreview, scope: StartScope = .test,
                                   signer: (String, Int) async throws -> [String: Any]) async throws -> [String: Any] {
        let target = try checkedStartTarget(f, preview: preview, scope: scope)
        return try startPayload(f, approval: try await signer(target, preview.level), scope: scope)
    }

    static func startRefusalLine(_ detail: String, home: String?) -> String {
        var line = (detail.split(separator: "\n").first.map(String.init) ?? "").trimmingCharacters(in: .whitespaces)
        if line.hasPrefix("Refused: ") { line = String(line.dropFirst("Refused: ".count)) }
        if let home, !home.isEmpty { line = line.replacingOccurrences(of: home, with: "~") }
        return String(line.prefix(200))
    }

    static func shownPath(_ path: String, home: String?) -> String {
        guard let home, !home.isEmpty, path.hasPrefix(home + "/") else { return path }
        return "~" + path.dropFirst(home.count)
    }

    static func startMessage(for error: Error, home: String? = nil, fallback: (Error) -> String) -> String {
        if let refused = error as? Refused {
            let line = startRefusalLine(refused.detail, home: home)
            if !line.isEmpty { return "The bridge refused: " + line }
        }
        if let refused = error as? StartRefused { return refused.reason }
        return fallback(error)
    }
}

// MARK: - A bridge job's questions and permission requests (item 196, home-server item 108)

extension Bridge {
    static let freeTextMax = 2000
    static let plainMax = 500
    static let inputShow = 4000
    static let permissionAllowKind = "permission-allow"
    static let permissionDenyKind = "permission-deny"
    static let requestID = #"^[A-Za-z0-9_-]{6,64}$"#
    static let pendingLine = "pending"

    struct PendingOption: Decodable, Equatable {
        var label: String
        var description: String?
    }

    struct PendingQuestion: Decodable, Equatable {
        var question: String
        var header: String?
        var multiSelect: Bool?
        var options: [PendingOption]

        var multi: Bool { multiSelect == true }
    }

    struct PendingRequest: Decodable, Equatable, Identifiable {
        var requestId: String
        var job: Int
        var kind: String
        var created: Int
        var secondsLeft: Int?
        var questions: [PendingQuestion]?
        var tool: String?
        var input: String?
        var inputChars: Int?
        var inputCut: Bool?
        var inputSha256: String?
        var target: String?

        var id: String { requestId }
        var isPermission: Bool { kind == "permission" }
    }

    struct Pending: Decodable, Equatable {
        var requests: [PendingRequest]
    }

    struct ReplyResult: Decodable, Equatable {
        var requestId: String?
        var job: Int
        var decision: String?
        var result: String?
    }

    static func pending(fromReply output: String) throws -> Pending {
        try decode(Pending.self, from: output)
    }

    static func requests(_ pending: Pending, job: Int) -> [PendingRequest] {
        pending.requests.filter { r in
            guard r.job == job, r.requestId.range(of: requestID, options: .regularExpression) != nil else { return false }
            switch r.kind {
            case "question":
                guard let qs = r.questions, (1...4).contains(qs.count) else { return false }
                return qs.allSatisfy { !$0.question.isEmpty && !$0.options.isEmpty }
            case "permission":
                return r.tool != nil && r.input != nil
            default:
                return false
            }
        }
        .sorted { ($0.created, $0.requestId) < ($1.created, $1.requestId) }
    }

    static func waitingJobs(_ pending: Pending, among jobs: Set<Int>) -> Set<Int> {
        Set(jobs.filter { !requests(pending, job: $0).isEmpty })
    }

    static func permissionTarget(job: Int, requestID: String) -> String {
        "job-\(job):\(requestID)"
    }

    static func allowRefusal(_ r: PendingRequest) -> String? {
        guard r.isPermission, let input = r.input else { return "This is not a permission request." }
        if r.inputCut != false {
            let count = r.inputChars.map { " (\($0) characters)" } ?? ""
            return "The input is too long to show here\(count), so you can allow it only on the Mac. Deny still works here."
        }
        // Fix round 1, B1: a scalar that draws as nothing or reorders the text (a direction mark, a zero-width
        // character, a control) could make the card show another command than the bytes the bridge runs.
        // Fix round 2, B1b: a right-to-left letter, an invisible mark, a combining mark or a look-alike can make the card
        // draw another command than the bytes the bridge runs. Allow only an input of printable ASCII (U+0020 to U+007E).
        if !input.unicodeScalars.allSatisfy(printableASCII) {
            return "The input has characters that may not show as they run, so you can allow it only on the Mac. Deny still works here."
        }
        let hash = SHA256.hash(data: Data(input.utf8)).map { String(format: "%02x", $0) }.joined()
        guard r.inputChars == input.unicodeScalars.count, r.inputSha256 == hash,
              r.target == permissionTarget(job: r.job, requestID: r.requestId) else {
            return "Kessik could not check that this is the whole input, so you can allow it only on the Mac. Deny still works here."
        }
        if let why = toolRefusal(r.tool) { return why }
        return nil
    }

    static let noToolLine = "The request names no tool, so you can allow it only on the Mac. Deny still works here."
    static let toolCharactersLine =
        "The tool's name has characters that may not show as they run, so you can allow it only on the Mac. Deny still works here."

    static func toolRefusal(_ tool: String?) -> String? {
        guard let tool, !tool.isEmpty else { return noToolLine }
        return tool.unicodeScalars.allSatisfy(printableASCII) ? nil : toolCharactersLine
    }

    static func mayAllow(_ r: PendingRequest) -> Bool { allowRefusal(r) == nil }

    static func hiddenScalar(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .control, .format, .lineSeparator, .paragraphSeparator, .surrogate, .privateUse, .unassigned: true
        default: false
        }
    }

    static func printableASCII(_ scalar: Unicode.Scalar) -> Bool { (0x20...0x7E).contains(scalar.value) }

    static func visibleInput(_ input: String) -> String {
        var out = ""
        for scalar in input.unicodeScalars {
            if !printableASCII(scalar) { out += String(format: "<U+%04X>", scalar.value) } else { out.unicodeScalars.append(scalar) }
        }
        return out
    }

    static func choicePayload(_ r: PendingRequest, picks: [Int: Set<Int>]) throws -> [String: Any] {
        guard r.kind == "question", let qs = r.questions, picks.count == qs.count else { throw BadArgument() }
        var answers: [[String: Any]] = []
        for (i, q) in qs.enumerated() {
            guard let pick = picks[i], !pick.isEmpty, pick.allSatisfy({ q.options.indices.contains($0) }),
                  q.multi || pick.count == 1 else { throw BadArgument() }
            answers.append(q.multi ? ["q": i, "options": pick.sorted()] : ["q": i, "option": pick.first!])
        }
        return ["request_id": r.requestId, "job": r.job, "answers": answers]
    }

    static func freeText(_ raw: String) -> String? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.unicodeScalars.count <= freeTextMax, !text.unicodeScalars.contains(where: hiddenScalar) else {
            return nil
        }
        return text
    }

    static func freeTextPayload(_ r: PendingRequest, text: String) throws -> [String: Any] {
        guard r.kind == "question", let text = freeText(text) else { throw BadArgument() }
        return ["request_id": r.requestId, "job": r.job, "text": text]
    }

    static func releasePayload(_ r: PendingRequest) -> [String: Any] {
        ["request_id": r.requestId, "job": r.job, "release": true]
    }

    static func permissionPayload(_ r: PendingRequest, allow: Bool, approval: [String: Any]) throws -> [String: Any] {
        guard r.isPermission, !allow || mayAllow(r),
              approval["kind"] as? String == (allow ? permissionAllowKind : permissionDenyKind),
              approval["target"] as? String == permissionTarget(job: r.job, requestID: r.requestId) else { throw BadArgument() }
        return ["request_id": r.requestId, "job": r.job, "permission": allow ? "allow" : "deny", "approval": approval]
    }

    static func plainPayload(job: Int, text: String) throws -> [String: Any] {
        guard case .success(let checked) = JobReply.check(text) else { throw BadArgument() }
        return ["job": job, "text": checked]
    }

    static func replyReason(_ detail: String) -> String {
        var line = (detail.split(separator: "\n").first.map(String.init) ?? "").trimmingCharacters(in: .whitespaces)
        for head in ["ReplyError: ", "SignatureError: ", "DecisionError: ", "UnknownKind: ", "ValueError: "] where line.hasPrefix(head) {
            line = String(line.dropFirst(head.count))
        }
        return String(line.prefix(200))
    }

    static func replyTooLate(_ reason: String) -> Bool {
        ["is not pending", "has expired", "decided already"].contains { reason.contains($0) }
    }
}

// MARK: - Compaction records (item 129, home-server item 220)

extension Assistant {
    /// One summary record the mini keeps of the messages above a point in a chat. `compactions`
    /// answers it without `text`; `compaction <id>` adds the text. Unknown fields are ignored.
    /// `tainted` reads true when it is missing, so a record of unknown origin is never shown to a
    /// clean topic. The text can hold words that came from mail: it goes to the read-only sheet
    /// and nowhere else.
    struct Compaction: Decodable, Equatable, Identifiable {
        var id: Int
        var conv: Int
        var topic: Int?
        var first: Int
        var last: Int
        var `final`: Bool
        var tainted: Bool
        var chars: Int
        var createdAt: String
        var updatedAt: String
        var text: String?

        init(id: Int, conv: Int, topic: Int? = nil, first: Int = 0, last: Int, final: Bool = true,
             tainted: Bool = false, chars: Int = 100, createdAt: String = "", updatedAt: String = "",
             text: String? = nil) {
            self.id = id; self.conv = conv; self.topic = topic; self.first = first; self.last = last
            self.final = final; self.tainted = tainted; self.chars = chars
            self.createdAt = createdAt; self.updatedAt = updatedAt; self.text = text
        }

        private enum Key: String, CodingKey {
            case id, conv, topic, first, last, final, tainted, chars, createdAt, updatedAt, text
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: Key.self)
            id = try c.decode(Int.self, forKey: .id)
            conv = try c.decode(Int.self, forKey: .conv)
            topic = try? c.decodeIfPresent(Int.self, forKey: .topic)
            first = (try? c.decodeIfPresent(Int.self, forKey: .first)) ?? 0
            last = try c.decode(Int.self, forKey: .last)
            final = Self.flag(c, .final) ?? false
            tainted = Self.flag(c, .tainted) ?? true
            chars = (try? c.decodeIfPresent(Int.self, forKey: .chars)) ?? 0
            createdAt = (try? c.decodeIfPresent(String.self, forKey: .createdAt)) ?? ""
            updatedAt = (try? c.decodeIfPresent(String.self, forKey: .updatedAt)) ?? ""
            text = try? c.decodeIfPresent(String.self, forKey: .text)
        }

        private static func flag(_ c: KeyedDecodingContainer<Key>, _ key: Key) -> Bool? {
            if let b = try? c.decodeIfPresent(Bool.self, forKey: key) { return b }
            if let n = try? c.decodeIfPresent(Int.self, forKey: key) { return n != 0 }
            return nil
        }
    }

    struct CompactionList: Decodable {
        var records: [Compaction]
        init(from decoder: Decoder) throws {
            var list = try decoder.unkeyedContainer()
            var out: [Compaction] = []
            while !list.isAtEnd {
                if let one = try? list.decode(Compaction.self) { out.append(one) } else { _ = try? list.decode(Skip.self) }
            }
            records = out
        }
        private struct Skip: Decodable {}
    }
}

extension AssistantReply {
    struct Compactions: Decodable {
        var compactions: [Assistant.Compaction]
        private enum Key: String, CodingKey { case compactions }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: Key.self)
            compactions = try c.decode(Assistant.CompactionList.self, forKey: .compactions).records
        }
    }

    struct OneCompaction: Decodable {
        var compaction: Assistant.Compaction
        private enum Key: String, CodingKey { case compaction }
        init(from decoder: Decoder) throws {
            if let c = try? decoder.container(keyedBy: Key.self), c.contains(.compaction) {
                compaction = try c.decode(Assistant.Compaction.self, forKey: .compaction)
            } else {
                compaction = try Assistant.Compaction(from: decoder)
            }
        }
    }
}

enum CompactionMarker {
    static let line = "The agent keeps a summary of the messages above"

    struct Placement: Equatable {
        var record: Assistant.Compaction
        var afterMessage: Int
    }

    static func newest(_ records: [Assistant.Compaction]) -> Assistant.Compaction? {
        records.max { $0.id < $1.id }
    }

    /// True when the open topic is clean: the newest message of the owner or the agent says so.
    /// A missing flag (an older mini) or no message reads as not clean.
    static func openTopicClean(_ messages: [Assistant.Message]) -> Bool {
        messages.last { $0.role == "user" || $0.role == "assistant" }?.tainted == false
    }

    static func placement(records: [Assistant.Compaction], openTopicClean: Bool,
                          messageIDs: [Int]) -> Placement? {
        guard let record = newest(records), record.chars > 0,
              !(record.tainted && openTopicClean),
              let low = messageIDs.min(), let high = messageIDs.max(),
              record.last >= low, record.last <= high,
              let anchor = messageIDs.filter({ $0 <= record.last }).max() else { return nil }
        return Placement(record: record, afterMessage: anchor)
    }

    static func markedRows(records: [Assistant.Compaction], openTopicClean: Bool, messageIDs: [Int],
                           rowIDs: [Int]) -> [Int] {
        guard let place = placement(records: records, openTopicClean: openTopicClean, messageIDs: messageIDs),
              let row = rowIDs.sorted().first(where: { $0 >= place.afterMessage }) else { return [] }
        return [row]
    }

    static func sheetRecords(_ records: [Assistant.Compaction]) -> [Assistant.Compaction] {
        records.filter { $0.chars > 0 }.sorted { $0.id > $1.id }
    }
}

struct JobGitCheck {
    static let holdsReview = true

    static let startMargin: TimeInterval = 120
    static let clockCommand = "/bin/date +%s"
    static let tries = 2

    struct Record: Codable, Equatable {
        var start: Double?
        var end: String?
        var summary: String?
        var looked: String?
        var missed: Int?
        var quietShown: Bool?
        var clone: String?
    }

    enum Reach: Equatable {
        case ready
        case otherLogin
        case offline
    }

    enum Shown: Equatable {
        case pending(String)
        case warning(String)
        case quiet(String)
    }

    static func notChecked(_ job: Int) -> String {
        "Not checked: task #\(job) ended before Kessik checked jobs for git files."
    }
    static let lookedNote = "If the check later finds something, the review is held again."

    let defaults: UserDefaults
    let rules: TaskRules
    let macID: UUID

    init(mac: Host, user: String, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        rules = TaskRules(mac: mac, user: user, defaults: defaults)
        macID = mac.id
    }

    static func reach(mac: Host?, chatMac: UUID?, linkHost: Host, connected: Bool) -> Reach {
        guard let mac, chatMac == nil || chatMac == mac.id, linkHost.id == mac.id, linkHost.sameLogin(as: mac),
              linkHost.jump == mac.jump else { return .otherLogin }
        return connected ? .ready : .offline
    }

    func key(job: Int, path: String) -> String { rules.key(path) + ".gitCheck.\(job)" }

    func record(job: Int, path: String) -> Record? {
        defaults.data(forKey: key(job: job, path: path)).flatMap { try? JSONDecoder().decode(Record.self, from: $0) }
    }

    private func save(_ record: Record, job: Int, path: String) {
        defaults.set(try? JSONEncoder().encode(record), forKey: key(job: job, path: path))
    }

    var snapshot: Set<String>? {
        (defaults.stringArray(forKey: "jobGitCheck.snapshot." + macID.uuidString)).map(Set.init)
    }

    static func snapshotEntry(_ job: Assistant.Job) -> String { "\(job.id)|\(job.updatedAt)" }

    func takeSnapshot(_ jobs: [Assistant.Job]) {
        guard snapshot == nil else { return }
        defaults.set(jobs.filter(Self.ended).map(Self.snapshotEntry).sorted(),
                     forKey: "jobGitCheck.snapshot." + macID.uuidString)
    }

    static func macStart(_ clock: String?) -> Date? {
        let text = clock?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !text.isEmpty, text.allSatisfy({ $0.isASCII && $0.isNumber }), let seconds = Double(text), seconds > startMargin else {
            return nil
        }
        return Date(timeIntervalSince1970: seconds - startMargin)
    }

    func noteStart(job: Int, path: String, clock: String?, clone: String? = nil) {
        let start = Self.macStart(clock)
        var record = record(job: job, path: path) ?? Record()
        let old = record
        if let start, record.start == nil { record.start = start.timeIntervalSince1970 }
        if let clone {
            if record.clone == nil { record.clone = clone }
        } else {
            record.clone = nil
        }
        if record != old { save(record, job: job, path: path) }
    }

    func folder(_ job: Assistant.Job) -> String {
        record(job: job.id, path: job.path)?.clone ?? job.path
    }

    func start(_ job: Assistant.Job) -> Date? {
        record(job: job.id, path: job.path)?.start.map(Date.init(timeIntervalSince1970:))
    }

    static func ended(_ job: Assistant.Job) -> Bool { TaskRules.canVerify(job) || job.status == "failed" }

    func before(_ job: Assistant.Job) -> Bool {
        guard Self.ended(job), record(job: job.id, path: job.path)?.end == nil else { return false }
        return snapshot?.contains(Self.snapshotEntry(job)) == true
    }

    func due(_ job: Assistant.Job) -> Bool {
        guard Self.ended(job), !before(job) else { return false }
        let record = record(job: job.id, path: job.path)
        return record?.end != job.updatedAt || (record?.missed ?? 0) == 1
    }

    @discardableResult
    func finish(_ job: Assistant.Job, report: JobGitGuard.Report?) -> String? {
        var record = record(job: job.id, path: job.path) ?? Record()
        if record.end != job.updatedAt { record.missed = nil }
        record.end = job.updatedAt
        record.missed = report == nil ? (record.missed ?? 0) + 1 : nil
        record.summary = JobGitGuard.summary(report, folder: JobGitGuard.plain(folder(job)))
        if record.summary != nil { record.looked = nil }
        save(record, job: job.id, path: job.path)
        return record.summary
    }

    func shown(_ job: Assistant.Job, reach: Reach = .ready) -> Shown? {
        guard Self.ended(job) else { return nil }
        if before(job) { return record(job: job.id, path: job.path)?.quietShown == true ? nil : .quiet(Self.notChecked(job.id)) }
        let record = record(job: job.id, path: job.path)
        if record?.end == job.updatedAt, let summary = record?.summary { return .warning(summary) }
        guard due(job) else { return nil }
        let folder = JobGitGuard.plain(self.folder(job))
        switch reach {
        case .ready:
            return .pending("Kessik is checking \(folder) for git files the job left. "
                + "Wait for the result before you run git there.")
        case .otherLogin:
            return .pending("Kessik cannot check this job from this login. Before you run git in \(folder), look "
                + "for files named .git below the top folder.")
        case .offline:
            return .pending("Kessik will check \(folder) for git files the job left when it is connected to the "
                + "Mac. Wait for the result before you run git there.")
        }
    }

    func holds(_ job: Assistant.Job) -> Bool {
        guard Self.holdsReview, !before(job), shown(job) != nil else { return false }
        return record(job: job.id, path: job.path)?.looked != job.updatedAt
    }

    static func heldJob(_ job: Assistant.Job?, checks: JobGitCheck?) -> Int? {
        guard let job, let checks, !checks.opens(job) else { return nil }
        return job.id
    }

    func opens(_ job: Assistant.Job?) -> Bool { job.map { !holds($0) } ?? true }

    func reporting(_ item: TaskItem, job: Assistant.Job) -> TaskItem {
        guard item.look.state == .done, holds(job) else { return item }
        var copy = item
        copy.look = TaskLook(state: .ready)
        return copy
    }

    func sawQuiet(_ job: Assistant.Job) {
        var record = record(job: job.id, path: job.path) ?? Record()
        record.quietShown = true
        save(record, job: job.id, path: job.path)
    }

    func look(_ job: Assistant.Job) {
        var record = record(job: job.id, path: job.path) ?? Record()
        record.looked = job.updatedAt
        save(record, job: job.id, path: job.path)
    }

    @MainActor private static var running = Set<String>()

    func toCheck(_ jobs: [Assistant.Job], reach: Reach) -> [Assistant.Job] {
        guard reach == .ready else { return [] }
        return jobs.filter(due)
    }

    @MainActor @discardableResult
    func run(_ jobs: [Assistant.Job], reach: Reach,
             check: @escaping @MainActor (String, Date?) async -> JobGitGuard.Report?,
             posted: @escaping @MainActor () -> Void) -> Task<Void, Never>? {
        takeSnapshot(jobs)
        let due = toCheck(jobs, reach: reach).filter { !Self.running.contains(key(job: $0.id, path: $0.path)) }
        guard !due.isEmpty else { return nil }
        for job in due { Self.running.insert(key(job: job.id, path: job.path)) }
        return Task { @MainActor in
            for job in due {
                let report = await check(folder(job), start(job))
                finish(job, report: report)
                Self.running.remove(key(job: job.id, path: job.path))
                posted()
            }
        }
    }

    @MainActor @discardableResult
    static func poll(_ jobs: [Assistant.Job], mac: Host?, chatMac: UUID? = nil, user: String, link: MacLink,
                     posted: @escaping @MainActor () -> Void) -> Task<Void, Never>? {
        guard let mac else { return nil }
        let reach = reach(mac: mac, chatMac: chatMac, linkHost: link.host, connected: link.state == .connected)
        return JobGitCheck(mac: mac, user: user).run(jobs, reach: reach, check: { path, since in
            guard Self.reach(mac: mac, chatMac: nil, linkHost: link.host, connected: link.state == .connected) == .ready
            else { return nil }
            return await JobGitGuard.check(path: path, since: since, link: link)
        }, posted: posted)
    }
}

enum JobEffortChoice {
    static let offered = ["low", "medium", "high"]
    static let verb = "card-edit"

    static func shown(_ card: Assistant.Card) -> String { card.effort ?? Bridge.jobEffort }

    static func options(for card: Assistant.Card) -> [String] {
        let own = shown(card)
        return offered.contains(own) || !Bridge.startEfforts.contains(own) ? offered : offered + [own]
    }

    static func title(_ effort: String) -> String {
        switch effort {
        case "low": "Low"
        case "medium": "Medium"
        case "high": "High"
        case "xhigh": "Extra high"
        case "max": "Max"
        default: effort
        }
    }

    static func editable(_ card: Assistant.Card) -> Bool {
        card.status == "proposed" && card.archivedAt == nil && card.writer != "board-row"
    }

    static func edit(_ card: Assistant.Card, to effort: String) -> [String: Any]? {
        guard editable(card), Bridge.startEfforts.contains(effort), effort != shown(card) else { return nil }
        return ["effort": effort]
    }

    enum Outcome: Equatable {
        case changed(Assistant.Card)
        case failed(String)
    }

    /// The levels the home agent confirmed for a card on this phone, by card number. The chat's copy of a card
    /// is read again only after Approve, so `JobStart.reviewed` takes the confirmed level over the chat's.
    /// Touched on the main actor only (the card's tap and the chat's approve).
    nonisolated(unsafe) private static var confirmedLevels: [Int: String] = [:]

    static func confirmed(_ card: Int) -> String? { confirmedLevels[card] }

    static func send(_ card: Assistant.Card, to effort: String,
                     call: (String, [Int], [String: Any]) async throws -> Assistant.Card?) async -> Outcome? {
        guard let payload = edit(card, to: effort) else { return nil }
        let kept = "Effort not changed. It stays \(title(shown(card)))."
        do {
            guard let fresh = try await call(verb, [card.id], payload), fresh.id == card.id,
                  fresh.status == "proposed", fresh.effort == effort else { return .failed(kept) }
            confirmedLevels[card.id] = effort
            return .changed(fresh)
        } catch {
            return .failed(kept)
        }
    }
}
