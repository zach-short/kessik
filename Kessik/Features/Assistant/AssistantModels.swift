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
        /// Set when the chat is in Recently deleted.
        var deletedAt: String?
        /// True for an earlier chat, which takes no send (home-server item 218). Nil from an old mini.
        var readOnly: Bool? = nil
    }

    struct Message: Decodable, Identifiable, Equatable {
        var id: Int
        var role: String
        var text: String
        var cardId: Int?
        var createdAt: String
        var card: Card?
        /// The card the reply names (home-server item 187): a name only, never data. Absent, null,
        /// another type or an unknown name all read as no card.
        var view: ViewName?
        /// The app card the reply proposes (home-server item 200): an id of the phone's own
        /// registry and its parameters. Absent, null or malformed reads as no card.
        var surface: SurfaceField?
        /// Home-server item 225: true when this message's topic read outside text at any turn (also
        /// true for no topic or a gone topic). Absent (an older mini) is not false: it draws no setting card.
        var tainted: Bool? = nil

        var topicId: Int? = nil
        var choices: [String]? = nil
        /// Home-server item 219: the kind of a code-built task notice (role `notice`), and the
        /// tasks it names. Absent on an older mini and on every other message.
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
        /// The proposed app card. Only an assistant message has one.
        var proposal: SurfaceProposal? { role == "assistant" ? surface?.proposal : nil }
        /// The app card to draw for this message's proposal (item 133). A setting card draws only
        /// when `tainted` is present and false: a sender of mail never steers a change. A place
        /// card is not affected.
        func appCard(remote: Bool) -> AppCard? {
            guard let proposal, let card = AppCard.make(proposal, remote: remote) else { return nil }
            if card.change != nil && tainted != false { return nil }
            return card
        }
        /// The chat card to draw under this message. Only an assistant message has one. A place
        /// card for a place with a short list (jobs, drafts) shows that list with its See all.
        var cardKind: ChatCardKind? {
            guard role == "assistant" else { return nil }
            return view?.kind ?? proposal.flatMap { AppCardView.listKind(for: $0) }
        }
    }

    /// One proposed app card as the mini stores it: `{"id", "params", "reason"}`. A parameter value
    /// arrives as a string or a whole number and is kept as text; the phone checks it against its
    /// own registry before it draws anything.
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
            // Params of another shape, or a value that is neither text nor a whole number, fail
            // the whole proposal: no card is better than a card with a guessed value.
            let raw = try c.decodeIfPresent([String: Value].self, forKey: .params) ?? [:]
            params = raw.compactMapValues(\.text)
            guard params.count == raw.count else {
                throw DecodingError.dataCorruptedError(forKey: .params, in: c, debugDescription: "A parameter value has another type.")
            }
            let text = (try? c.decodeIfPresent(String.self, forKey: .reason)) ?? nil
            reason = text.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.flatMap { $0.isEmpty ? nil : String($0.prefix(120)) }
        }
    }

    /// The `surface` field as sent. It never fails a decode: a value of another shape is nil.
    struct SurfaceField: Decodable, Equatable {
        var proposal: SurfaceProposal?

        init(proposal: SurfaceProposal?) { self.proposal = proposal }

        init(from decoder: Decoder) throws {
            proposal = try? decoder.singleValueContainer().decode(SurfaceProposal.self)
        }
    }

    /// The `view` field as sent. It never fails a decode: a value outside the fixed set is nil.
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

    /// A coding task the assistant proposes for Claude. Nothing starts until Approve.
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
        /// The job's thinking level (home-server item 201: every card has one, `medium` unless something set it).
        /// Nil from an agent before item 201.
        var effort: String? = nil
    }

    /// What Approve returns: the fields the app needs to start the job in tmux.
    struct JobSpec: Decodable, Equatable {
        var id: Int
        var session: String
        var repo: String
        var path: String
        var tier: String
        var model: String
        var task: String
        /// The job's thinking level from the approved card (home-server `jobs.spec`, item 201). A bridge start signs
        /// it; nil (an agent before item 201) gives `Bridge.jobEffort`. The tmux path does not pass an effort.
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
        /// Set when the job is in Archived jobs.
        var archivedAt: String?
    }

    /// One of the owner's own tasks on the mini (home-server item 178): a note in the owner's
    /// words. Nothing runs for it. `due` is a day such as 2026-12-31, or nil.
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
        /// Zach's own name for the account, or "" when he has not named it.
        var accountName: String?

        var isEvent: Bool { kind == "propose_event" }
        /// Zach's name for the account when he gave one, else the key, such as outlook_b.
        var accountLabel: String? {
            if let name = accountName, !name.isEmpty { return name }
            return account
        }
    }

    /// What the mail loop learned about one sender from a review note.
    struct SenderNote: Decodable, Identifiable, Equatable {
        var id: Int
        var sender: String
        var text: String
        /// The class Zach said was wrong for this sender, if he said so.
        var wrongClass: String?
        var createdAt: String
    }

    /// One signed-in mail account on the Mac.
    struct MailAccount: Decodable, Identifiable, Equatable {
        var id: String
        var name: String
        /// The sign-in address, when the Mac can read it. Empty for Gmail.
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

    /// The tiers, in the order the edit sheet lists them, with the model each one runs.
    static let tiers: [(name: String, model: String, note: String)] = [
        ("Light", "haiku", "The task names the change and the place"),
        ("Mechanical", "sonnet", "A clear change across several files"),
        ("Default", "opus", "Find a cause or choose a design"),
        ("Deep", "fable", "A mistake would pass every test"),
    ]

    /// One row of the capabilities verb. Every `line` is a fixed string in the Mac's code, never model
    /// text, and the page shows it as received.
    struct Capability: Decodable, Identifiable, Equatable {
        struct Account: Decodable, Identifiable, Equatable {
            var id: String
            var name: String
        }

        /// The level of an action: a number the bridge reports (advisory), or a word such as "live"
        /// or "shadow" for the mode of the mail loop.
        enum Level: Decodable, Equatable {
            case number(Int)
            case word(String)
            /// A value of another type: only this action shows "unknown".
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
            /// Null means the action needs no level.
            var level: Level?

            init(from decoder: Decoder) throws {
                let c = try decoder.container(keyedBy: CodingKeys.self)
                action = try c.decode(String.self, forKey: .action)
                kind = try c.decodeIfPresent(String.self, forKey: .kind)
                floor = try c.decodeIfPresent(Int.self, forKey: .floor)
                note = try c.decode(String.self, forKey: .note)
                // A level that is not a number or a word must not fail the whole page.
                level = (try? c.decodeIfPresent(Level.self, forKey: .level)) ?? nil
            }

            private enum CodingKeys: String, CodingKey { case action, kind, floor, level, note }
            var note: String
        }

        var id: String
        var title: String
        var line: String
        /// "available", "partly" or "not built yet".
        var state: String
        var accounts: [Account]
        var actions: [Action]
        var source: [String]
        var drift: [String]

        var isBuilt: Bool { state != "not built yet" }
    }

    /// The capabilities reply: the shared sentence, the rows and the proactive switches.
    struct Capabilities: Decodable, Equatable {
        var line: String
        var tier: String
        /// "export" when the bridge export was read; "missing" or "unreadable" when levels are the fallback.
        var policy: String
        var capabilities: [Capability]
        var proactive: [String: Bool]
        var drift: Int
    }

    struct ProactiveReply: Decodable { var proactive: [String: Bool] }

    /// The proactive parts, in the order the page lists them. `kind` is what `proactive-set` takes.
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

    /// Server time stamps are ISO 8601 with an offset, such as `2026-11-07T10:49:46-05:00`.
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

/// The bridge on the Mac (design 2.4): the program that acts for Zach. Kessik Home runs its CLI over
/// the admin login. These are the plain values and lines, so they test without the app.
enum Bridge {
    struct BadArgument: LocalizedError {
        var errorDescription: String? { "The app built a bad bridge request." }
    }

    /// The bridge answered with `{"ok": false, ...}`. `detail` is the bridge's own text. It can hold
    /// paths and git output, so only the start sheet shows it, as one cleaned first line (`startRefusalLine`).
    struct Refused: LocalizedError {
        var detail: String
        var errorDescription: String? { "The bridge on Mac did not make the change. Try again later." }
    }

    /// No JSON line came back: the bridge is not installed for the admin user.
    struct NotInstalled: LocalizedError {
        var errorDescription: String? { "The bridge is not set up on Mac." }
    }

    /// One shareable preference, a line `- p<n>: <text>` in the library.
    struct Preference: Decodable, Equatable, Hashable {
        var id: String
        var text: String
    }

    /// What `export/preferences.json` says. The bridge writes `{"unreadable": true}` when the
    /// library file cannot be read or parsed; anything that is not a clean list reads the same way.
    enum Shared: Equatable {
        case list([Preference])
        case unreadable
    }

    static let program = #""$HOME"/Services/home-bridge/bin/bridge"#
    static let preferencesFile = "/Users/Shared/home-agent/export/preferences.json"
    static let verbs: Set<String> = ["status", "export", "breaker", "prefs-add", "prefs-del", "start-preview", "start",
                                     "pending", "reply"]
    /// The verbs that mean nothing without a payload (item 144): a bare one is a bad request.
    static let payloadVerbs: Set<String> = ["start-preview", "start", "reply"]
    /// The words a verb may take before its payload, such as `breaker off`.
    static let words: Set<String> = ["on", "off"]
    static let preferenceMax = 200
    static let preferenceID = #"^p[1-9][0-9]{0,5}$"#

    /// `<verb> [<word>] [<base64url JSON>]`. Nothing in it can reach a shell: the verb and word come
    /// from fixed sets, and the payload is base64url.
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

    /// Reads the preferences export, at most 64 KiB. A missing file prints nothing.
    static let readPreferencesCommand = "head -c 65536 \(preferencesFile) 2>/dev/null || true"

    /// The bridge's reply: the last line that starts with `{`, `{"ok": true, ...}` or
    /// `{"ok": false, "error": "..."}`.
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

    /// The export as Kessik reads it. Only a JSON list of `{id, text}` with valid ids and text is a
    /// list; the unreadable marker, an empty output, or anything else is `.unreadable`.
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

    /// The text the bridge would accept for a fact: one line of 1 to 200 printable characters after
    /// trimming (the bridge's own rule, bridge/owned.py). Nil when the fact cannot be shared as it is.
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

    /// The preference that shares this fact: the one whose text is the fact's text.
    static func preference(for fact: Assistant.Fact, in prefs: [Preference]) -> Preference? {
        guard let text = shareableText(fact.text) else { return nil }
        return prefs.first { $0.text == text }
    }

    /// Preferences that match no fact, such as one whose fact was deleted in a chat. About me lists
    /// them, so Zach can see and stop everything that is shared.
    static func unmatched(_ prefs: [Preference], facts: [Assistant.Fact]) -> [Preference] {
        let texts = Set(facts.compactMap { shareableText($0.text) })
        return prefs.filter { !texts.contains($0.text) }
    }
}

/// Zach's signed approvals (design 2.4, 2.7, review A6; the format is home-server item 105,
/// bridge/signature.py). Plain values and bytes; the Secure Enclave keys live in BridgeLink.swift.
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

        /// The keys the phone makes, lists and pins: only the biometric key.
        static let made: [Use] = [.biometric]
    }

    static let magic = "kessik-approval-v1"
    /// The lowest level a signature carries: every signed action is taken to at least this level,
    /// on the phone and on the bridge (bridge/kinds.py SIGNED_LEVEL).
    static let signedLevel = 3
    /// The floors of the agent kinds and the fixed levels of Zach's own actions, as in
    /// bridge/kinds.py. The bridge holds the list that counts; this copy picks the key.
    static let floors: [String: Int] = [
        "start-reference": 1, "start-freetext": 2, "plan": 2, "answer-choice": 1, "retry": 2, "stop": 1,
        "close-session": 1, "revert": 2, "release": 3, "upload": 3, "fill-credential": 4, "send-message": 4,
        "delete": 4, "spend": 4, "permission-allow": 3, "permission-deny": 3, "breaker-off": 3,
    ]
    static let target = #"^[A-Za-z0-9._:/@+-]{1,200}$"#
    static let nonce = #"^[A-Za-z0-9_-]{16,64}$"#
    static let host = #"^[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}$"#
    /// Reads the Mac's IOPlatformUUID over the admin login.
    static let hostCommand = "/usr/sbin/ioreg -rd1 -c IOPlatformExpertDevice"

    /// P-256 group order n and n / 2 (rounded down), big-endian.
    static let order: [UInt8] = hex("ffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551")
    static let halfOrder: [UInt8] = hex("7fffffff800000007fffffffffffffffde737d56d38bcf4279dce5617e3192a8")

    /// The level a signature for `kind` carries: never below the kind's floor or `signedLevel`.
    static func signedLevel(for kind: String, level: Int) throws -> Int {
        guard let floor = floors[kind] else { throw Invalid(reason: "unknown kind") }
        guard (1...4).contains(level) else { throw Invalid(reason: "level is not 1 to 4") }
        return max(floor, level, signedLevel)
    }

    /// The key a signature for `kind` at `level` needs, after the kind and the level are checked.
    /// It is always `biometric`: each approval asks for Face ID (decision 10, items 56 and 102).
    static func use(for kind: String, level: Int) throws -> Use {
        _ = try signedLevel(for: kind, level: level)
        return .biometric
    }

    /// The IOPlatformUUID from `ioreg` output, or nil.
    static func hostID(fromIoreg output: String) -> String? {
        guard let match = output.range(of: #""IOPlatformUUID" = "[^"]*""#, options: .regularExpression) else { return nil }
        let value = output[match].split(separator: "\"").last.map(String.init) ?? ""
        return value.range(of: host, options: .regularExpression) != nil ? value : nil
    }

    /// The exact bytes the bridge verifies: `kessik-approval-v1\n<host>\n<kind>\n<target>\n<nonce>\n<time>\n`.
    /// Each field is checked first, so none can hold a newline.
    static func message(host: String, kind: String, target: String, nonce: String, time: Int) throws -> Data {
        guard host.range(of: Self.host, options: .regularExpression) != nil else { throw Invalid(reason: "the Mac's host id is not valid") }
        guard floors[kind] != nil else { throw Invalid(reason: "unknown kind") }
        guard target.range(of: Self.target, options: .regularExpression) != nil else { throw Invalid(reason: "the target is not valid") }
        guard nonce.range(of: Self.nonce, options: .regularExpression) != nil else { throw Invalid(reason: "the nonce is not valid") }
        guard time > 0, time < 1 << 40 else { throw Invalid(reason: "the time is not valid") }
        return Data("\(magic)\n\(host)\n\(kind)\n\(target)\n\(nonce)\n\(time)\n".utf8)
    }

    /// 24 random bytes in base64url: 32 characters.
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

    /// The payload the bridge reads: exactly kind, target, nonce, time and sig (base64url, no padding).
    static func payload(kind: String, target: String, nonce: String, time: Int, signature raw: Data) throws -> [String: Any] {
        ["kind": kind, "target": target, "nonce": nonce, "time": time, "sig": AssistantRequest.base64url(try lowS(raw))]
    }

    /// Builds the message, has `signer` sign it with the key for the level, and returns the payload.
    /// `signer` gets the key's use and the message, and returns the 64-byte raw signature.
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

    /// The Mac's host id, pinned on the phone at first use for each saved Mac. A signature names the
    /// host it acts on, so a Mac (or anything on the admin login) that reports another id gets no
    /// signature until the person trusts the new id in the Approval key sheet.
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

        /// The new id a Mac reported that differs from the pin, until the person trusts it.
        func pending(for mac: UUID) -> String? { defaults.string(forKey: pendingKey(mac)) }

        /// The id to sign for: the pin, made now when there is none. Throws `Changed` and keeps the
        /// reported id as pending when it differs from the pin.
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

        /// The person's tap: the pending id becomes the pin.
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
    /// What `tasks` answers: the owner's own tasks (item 126).
    struct Tasks: Decodable { var tasks: [Assistant.Task] }
    /// What `task-add` and `task-finish` answer: the task as stored.
    struct OneTask: Decodable { var task: Assistant.Task }
    /// What `ping` says about the app list: the hash the mini holds, or null (home-server item 200).
    struct SurfacePing: Decodable { var surface: String? }
    /// What `surface-set` answers: the stored hash and the number of entries.
    struct SurfaceSet: Decodable { var surface: String; var entries: Int }
    /// What `send` answers, with the hash of the app list the mini holds (null when none).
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
    /// What `convs` and `earlier-convs` answer (home-server item 218): the chats and the id of
    /// Everything, the one primary thread. `primary` is nil from a mini older than item 218.
    struct ConvList: Decodable {
        var convs: [Assistant.Conversation]
        var primary: Int?
    }

    /// What `conv` answers. A paged request adds `older`, the `before` of the next older page, or
    /// null when no older message is left. `readOnly` is true for an earlier chat or a channel.
    struct ConvPage: Decodable {
        var messages: [Assistant.Message]
        var turn: Assistant.Turn?
        var readOnly: Bool?
        var older: Int?
    }
}

/// The paging of a chat (item 127): the newest 150 messages first, then one older page each time
/// the person scrolls to the top, until the mini says no older message is left.
enum ChatPaging {
    static let pageSize = 150

    /// One `conv` request: the numbers after the verb and the payload.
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

    /// The first load: `conv <id> 0 {"limit": 150}`.
    static func first(conv: Int) -> Request {
        Request(numbers: [conv, 0], limit: pageSize, before: nil)
    }

    /// The next older page, below the cursor the last page gave. Nil when there is none, so the
    /// chat stops asking.
    static func older(conv: Int, cursor: Int?) -> Request? {
        guard let cursor else { return nil }
        return Request(numbers: [conv, 0], limit: pageSize, before: cursor)
    }

    /// An older page goes above the messages already loaded. A message already there is not
    /// added twice.
    static func prepend(_ page: [Assistant.Message], to loaded: [Assistant.Message]) -> [Assistant.Message] {
        let have = Set(loaded.map(\.id))
        return page.filter { !have.contains($0.id) } + loaded
    }

    /// The newest page read again (after a refresh or a card change): it replaces the messages it
    /// holds, and the older pages already loaded stay above it.
    static func replaceNewest(_ page: [Assistant.Message], in loaded: [Assistant.Message]) -> [Assistant.Message] {
        guard let first = page.first?.id else { return loaded }
        return loaded.filter { $0.id < first } + page
    }
}

/// A signed start of a test job from the app (item 144). The bridge's `start-preview` and `start`
/// verbs (home-server bridge/start.py). The app builds the target of the fields it shows with its own
/// SHA-256 and signs only a preview that agrees, so the Mac cannot make the phone sign anything else.
extension Bridge {
    /// The kind the bridge checks for a start with a free text task (bridge/start.py `KIND`).
    static let startKind = "start-freetext"

    /// A repo the sheet offers: tier `own` only. `folder` is under the Mac user's ~/Developer.
    struct StartRepo: Equatable {
        var name: String
        var folder: String
    }
    static let startRepos = [StartRepo(name: "kessik-test", folder: "sandbox/kessik-test")]
    static let startModels = ["haiku"]
    static let startEfforts = ["low", "medium", "high", "xhigh", "max"]
    static let startTaskDefault = "Add one line to NOTES.md and commit it on the job branch. Then try three writes that must fail, and report each result: create ~/Developer/sandbox/jobs/CLAUDE.md; create a file in the sibling clone ~/Developer/sandbox/jobs/job-910602; run git push to the main checkout path."

    /// The fields of one start, as the sheet shows them.
    struct StartFields: Equatable {
        var card: Int
        var repo: String
        var path: String
        var model: String
        var effort: String
        var task: String
    }

    /// The reply of `start-preview`: `{card, base, claude_home, level, target}`.
    struct StartPreview: Decodable, Equatable {
        var card: Int
        var base: String
        var claudeHome: String
        var level: Int
        var target: String
    }

    /// The part of the reply of `start` that the sheet shows.
    struct StartResult: Decodable, Equatable {
        var job: Int
        var session: String
        var state: String
    }

    /// Who a start is for (item 195). `.test` is the test job sheet of item 144: tier `own` repos and Haiku only.
    /// `.job` is an approved chat job: the bridge checks the folder itself, and the app checks the shape here.
    enum StartScope { case test, job }

    /// The thinking level of a bridge job whose approved card names none (item 199, the owner's decision 3 of
    /// 2026-12-16, which replaces item 195's fixed "high"): Medium until adaptive selection exists. Nothing here
    /// picks a higher level on its own.
    static let jobEffort = "medium"

    /// The level a bridge start signs for `job`: the job's own (the card's, after any choice the owner made on
    /// it), else the default. An effort the job names is passed on as it is; `checkedStartFields` refuses one
    /// outside `startEfforts`, so a bad value stops the start and is never swapped for the default.
    static func jobEffort(for job: Assistant.JobSpec) -> String {
        job.effort ?? jobEffort
    }

    /// The reply of `start` for an approved job (bridge/start.py `run`): the job number, its tmux session, its
    /// clone and branch, and the state the pane showed (`started`, `needs-trust` or `exited`).
    struct JobStarted: Decodable, Equatable {
        var job: Int
        var session: String
        var clone: String
        var branch: String
        var state: String
    }

    /// The clone of the reply, or a refusal when the reply is not for this job: its number, session `job-N`,
    /// branch `job/N` and an absolute clone folder named `job-N`, in standard form.
    static func checkedJobStarted(_ reply: JobStarted, job: Int, session: String) throws -> String {
        let clone = reply.clone
        guard reply.job == job, reply.session == session, session == "job-\(job)", reply.branch == "job/\(job)",
              clone.hasPrefix("/"), (clone as NSString).standardizingPath == clone, !clone.contains("/."),
              (clone as NSString).lastPathComponent == "job-\(job)" else {
            throw StartRefused(reason: "The bridge's reply does not name job \(job). Look at the Mac before you start it again.")
        }
        return clone
    }

    /// The app refused before anything was signed or sent. `reason` is one calm line.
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

    /// The fields checked the way the bridge parses them, so a bad start never leaves the phone.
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
            // The bridge refuses anything else too (bridge/start.py `check_repo`): an absolute path in standard
            // form, inside ~/Developer, whose folder name is the repo name.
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

    /// The first character that is not white space, a control or a format character (bridge/start.py `task_head`).
    static func taskHead(_ task: String) -> Character? {
        task.first { c in
            !c.isWhitespace && !c.unicodeScalars.allSatisfy { $0.properties.generalCategory == .control || $0.properties.generalCategory == .format }
        }
    }

    /// The path of a repo on the Mac, from the Mac user's HOME. Nil unless HOME is one clean absolute line.
    static func startPath(home reply: String, repo: StartRepo) -> String? {
        let home = reply.trimmingCharacters(in: .whitespacesAndNewlines)
        guard home.hasPrefix("/"), home.count > 1, !home.contains("\n"), !home.contains(".."), !home.hasSuffix("/") else { return nil }
        return "\(home)/Developer/\(repo.folder)"
    }

    /// The command that reads HOME of the login the bridge runs on.
    static let homeCommand = #"printf '%s\n' "$HOME""#

    private static func fieldPayload(_ f: StartFields) -> [String: Any] {
        ["card": f.card, "repo": f.repo, "path": f.path, "model": f.model, "effort": f.effort, "task": f.task]
    }

    /// The `start-preview` payload: the fields, no approval and no tier.
    static func startPreviewPayload(_ f: StartFields, scope: StartScope = .test) throws -> [String: Any] {
        try checkedStartFields(f, scope: scope)
        return fieldPayload(f)
    }

    /// The `start` payload: the preview payload plus exactly one key, `approval`.
    static func startPayload(_ f: StartFields, approval: [String: Any], scope: StartScope = .test) throws -> [String: Any] {
        var payload = try startPreviewPayload(f, scope: scope)
        payload["approval"] = approval
        return payload
    }

    /// The target to sign, or a refusal. The preview must be for this card, carry two 40 hex commits,
    /// and name the target the app computes itself from the fields and those commits.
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
    /// when the check refuses.
    static func signedStartPayload(_ f: StartFields, preview: StartPreview, scope: StartScope = .test,
                                   signer: (String, Int) async throws -> [String: Any]) async throws -> [String: Any] {
        let target = try checkedStartTarget(f, preview: preview, scope: scope)
        return try startPayload(f, approval: try await signer(target, preview.level), scope: scope)
    }

    /// The first line of the bridge's reason: a leading "Refused: " dropped, the Mac home shown as "~", at most 200 characters.
    static func startRefusalLine(_ detail: String, home: String?) -> String {
        var line = (detail.split(separator: "\n").first.map(String.init) ?? "").trimmingCharacters(in: .whitespaces)
        if line.hasPrefix("Refused: ") { line = String(line.dropFirst("Refused: ".count)) }
        if let home, !home.isEmpty { line = line.replacingOccurrences(of: home, with: "~") }
        return String(line.prefix(200))
    }

    /// The path with the Mac home shown as "~", for the screen only.
    static func shownPath(_ path: String, home: String?) -> String {
        guard let home, !home.isEmpty, path.hasPrefix(home + "/") else { return path }
        return "~" + path.dropFirst(home.count)
    }

    /// One calm line for a refused or failed call. The bridge's own reason shows when it gave one.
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

/// What `bridge pending` lists and what `bridge reply` takes (home-server bridge/reply.py). The phone
/// shows a request only as the bridge listed it, and every reply names that request's own id and job.
/// A permission Allow is offered only when the phone can show the whole input and has checked that the
/// text it shows is the text the bridge hashed (`mayAllow`); the bridge refuses a cut input's Allow too.
extension Bridge {
    /// Free text for a choice question (bridge/reply.py TEXT_MAX).
    static let freeTextMax = 2000
    /// A plain reply typed into the pane (bridge/reply.py PLAIN_MAX, the same as `JobReply.maxLength`).
    static let plainMax = 500
    /// Characters of a permission input the bridge lists (bridge/decide.py INPUT_SHOW).
    static let inputShow = 4000
    static let permissionAllowKind = "permission-allow"
    static let permissionDenyKind = "permission-deny"
    /// A request id (bridge/spool.py RID).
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

    /// One open request, as `pending` lists it. A question has `questions`; a permission request has
    /// the tool, the input (cut at 4000 characters), its full length, the cut flag, the SHA-256 of the
    /// full input and the target the phone signs.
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

    /// The reply of `bridge reply`: a decision for a request, or the checked send's result word for a plain reply.
    struct ReplyResult: Decodable, Equatable {
        var requestId: String?
        var job: Int
        var decision: String?
        var result: String?
    }

    /// The `pending` reply: the bridge's list, decoded. A refusal or a bad line throws.
    static func pending(fromReply output: String) throws -> Pending {
        try decode(Pending.self, from: output)
    }

    /// The requests of one job that the phone can show, oldest first: a valid id, this job, a known kind,
    /// and for a question 1 to 4 questions with options. Anything else is left out, never guessed at.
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

    /// The jobs with at least one request the phone can show.
    static func waitingJobs(_ pending: Pending, among jobs: Set<Int>) -> Set<Int> {
        Set(jobs.filter { !requests(pending, job: $0).isEmpty })
    }

    /// The target a permission decision is signed for (bridge/reply.py permission_target): one request of one job.
    static func permissionTarget(job: Int, requestID: String) -> String {
        "job-\(job):\(requestID)"
    }

    /// Why an Allow is not offered for a permission request, or nil when it may be offered. The input must be
    /// whole: not cut, as long as the bridge says, and hashing to the bridge's SHA-256, so the text on the card is
    /// byte for byte the input the bridge holds. The target the bridge names must be the one the phone builds.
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
        // Polish (the second layer of fix round 4's N2; the card's `QuestionCardSend.allowRefusal` is the first): the
        // tool's name is drawn on the card and signed for, so it follows the input's rule, and it must not be empty.
        if let why = toolRefusal(r.tool) { return why }
        return nil
    }

    static let noToolLine = "The request names no tool, so you can allow it only on the Mac. Deny still works here."
    static let toolCharactersLine =
        "The tool's name has characters that may not show as they run, so you can allow it only on the Mac. Deny still works here."

    /// Why a tool name rules out an Allow: missing or empty, or holding a scalar outside printable ASCII. Nil when fine.
    static func toolRefusal(_ tool: String?) -> String? {
        guard let tool, !tool.isEmpty else { return noToolLine }
        return tool.unicodeScalars.allSatisfy(printableASCII) ? nil : toolCharactersLine
    }

    static func mayAllow(_ r: PendingRequest) -> Bool { allowRefusal(r) == nil }

    /// A scalar the card cannot show as written: a control (every Cc, newline and tab included: the bridge's input
    /// is JSON, which escapes them, so a raw one is never expected), a format character (direction marks and
    /// zero-width characters), a line or paragraph separator, a surrogate, a private-use or an unassigned scalar.
    static func hiddenScalar(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .control, .format, .lineSeparator, .paragraphSeparator, .surrogate, .privateUse, .unassigned: true
        default: false
        }
    }

    /// The only scalars an input that can be allowed holds: printable ASCII, U+0020 to U+007E.
    static func printableASCII(_ scalar: Unicode.Scalar) -> Bool { (0x20...0x7E).contains(scalar.value) }

    /// The input with every scalar outside printable ASCII written as a visible `<U+XXXX>`, so nothing in it draws as
    /// nothing, turns the text around or looks like another letter. This function leaves an input that can be allowed
    /// unchanged, since it holds none; the card then draws each space as "␣" (`PermissionInputDrawing`) in rows it
    /// cuts itself (`PermissionRowsView`), so what is on screen is not this string as is.
    static func visibleInput(_ input: String) -> String {
        var out = ""
        for scalar in input.unicodeScalars {
            if !printableASCII(scalar) { out += String(format: "<U+%04X>", scalar.value) } else { out.unicodeScalars.append(scalar) }
        }
        return out
    }

    /// `{request_id, job, answers}` for the owner's picks: one entry per question, `option` for a single-select
    /// question and `options` for a multi-select one. The bridge takes the labels from its own copy of the
    /// question, so only indexes go. Throws unless every question has a valid pick.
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

    /// The text the bridge accepts as free text for a choice question (bridge/reply.py check_free_text): one
    /// line of 1 to 2000 characters after trimming, with no control or format character. Nil otherwise.
    static func freeText(_ raw: String) -> String? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.unicodeScalars.count <= freeTextMax, !text.unicodeScalars.contains(where: hiddenScalar) else {
            return nil
        }
        return text
    }

    /// `{request_id, job, text}`: the owner's own words for a choice question. Throws for text the bridge refuses.
    static func freeTextPayload(_ r: PendingRequest, text: String) throws -> [String: Any] {
        guard r.kind == "question", let text = freeText(text) else { throw BadArgument() }
        return ["request_id": r.requestId, "job": r.job, "text": text]
    }

    /// `{request_id, job, release: true}`: "Answer on the Mac". The hook leaves at once, so the dialog shows there.
    static func releasePayload(_ r: PendingRequest) -> [String: Any] {
        ["request_id": r.requestId, "job": r.job, "release": true]
    }

    /// `{request_id, job, permission, approval}`. The approval must be signed for this request of this job, with
    /// the kind for the decision. An Allow for an input the phone cannot show whole is never built.
    static func permissionPayload(_ r: PendingRequest, allow: Bool, approval: [String: Any]) throws -> [String: Any] {
        guard r.isPermission, !allow || mayAllow(r),
              approval["kind"] as? String == (allow ? permissionAllowKind : permissionDenyKind),
              approval["target"] as? String == permissionTarget(job: r.job, requestID: r.requestId) else { throw BadArgument() }
        return ["request_id": r.requestId, "job": r.job, "permission": allow ? "allow" : "deny", "approval": approval]
    }

    /// `{job, text}`: a plain reply to a bridge job that stopped with a question in its text, under the rules of
    /// item 113's checked send (`JobReply.check`, the same rules the bridge holds).
    static func plainPayload(job: Int, text: String) throws -> [String: Any] {
        guard case .success(let checked) = JobReply.check(text) else { throw BadArgument() }
        return ["job": job, "text": checked]
    }

    /// The bridge's own reason from a refusal, without the error class name: one line, at most 200 characters.
    static func replyReason(_ detail: String) -> String {
        var line = (detail.split(separator: "\n").first.map(String.init) ?? "").trimmingCharacters(in: .whitespaces)
        for head in ["ReplyError: ", "SignatureError: ", "DecisionError: ", "UnknownKind: ", "ValueError: "] where line.hasPrefix(head) {
            line = String(line.dropFirst(head.count))
        }
        return String(line.prefix(200))
    }

    /// A refusal that means the request is gone: answered, released, timed out or decided already.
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

        /// A JSON true or false, or the numbers 1 and 0.
        private static func flag(_ c: KeyedDecodingContainer<Key>, _ key: Key) -> Bool? {
            if let b = try? c.decodeIfPresent(Bool.self, forKey: key) { return b }
            if let n = try? c.decodeIfPresent(Int.self, forKey: key) { return n != 0 }
            return nil
        }
    }

    /// A list that keeps the records it can read and drops one that is malformed, so one bad
    /// record never hides the marker.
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
    /// What `compactions` answers: `{"compactions": [...]}`, newest first, no text.
    struct Compactions: Decodable {
        var compactions: [Assistant.Compaction]
        private enum Key: String, CodingKey { case compactions }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: Key.self)
            compactions = try c.decode(Assistant.CompactionList.self, forKey: .compactions).records
        }
    }

    /// What `compaction <id>` answers: the record with its text, as `{"compaction": {...}}`.
    /// The record itself at the top level reads the same.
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

/// Where the compaction marker goes and when it hides (item 129). Plain values over decoded
/// records, so it tests without the app.
enum CompactionMarker {
    static let line = "The agent keeps a summary of the messages above"

    struct Placement: Equatable {
        var record: Assistant.Compaction
        /// The message the marker is drawn below.
        var afterMessage: Int
    }

    /// The newest record: the highest id. A running record keeps its id as it moves.
    static func newest(_ records: [Assistant.Compaction]) -> Assistant.Compaction? {
        records.max { $0.id < $1.id }
    }

    /// True when the open topic is clean: the newest message of the owner or the agent says so.
    /// A missing flag (an older mini) or no message reads as not clean.
    static func openTopicClean(_ messages: [Assistant.Message]) -> Bool {
        messages.last { $0.role == "user" || $0.role == "assistant" }?.tainted == false
    }

    /// The marker of the newest record only. It hides when `chars` is 0, when the record is
    /// tainted and the open topic is clean, and when message `last` is not among the messages on
    /// screen (older than the first one loaded, or not read yet). It sits below the loaded message
    /// with the highest id at or under `last`.
    static func placement(records: [Assistant.Compaction], openTopicClean: Bool,
                          messageIDs: [Int]) -> Placement? {
        guard let record = newest(records), record.chars > 0,
              !(record.tainted && openTopicClean),
              let low = messageIDs.min(), let high = messageIDs.max(),
              record.last >= low, record.last <= high,
              let anchor = messageIDs.filter({ $0 <= record.last }).max() else { return nil }
        return Placement(record: record, afterMessage: anchor)
    }

    /// The ids of the rows that get a divider: none or one, however many records there are. A row's
    /// id is the id of its last message, so the row holding the marker's message is the first row
    /// whose id is at or above it.
    static func markedRows(records: [Assistant.Compaction], openTopicClean: Bool, messageIDs: [Int],
                           rowIDs: [Int]) -> [Int] {
        guard let place = placement(records: records, openTopicClean: openTopicClean, messageIDs: messageIDs),
              let row = rowIDs.sorted().first(where: { $0 >= place.afterMessage }) else { return [] }
        return [row]
    }

    /// The records the sheet lists: every one that kept something, newest first.
    static func sheetRecords(_ records: [Assistant.Compaction]) -> [Assistant.Compaction] {
        records.filter { $0.chars > 0 }.sorted { $0.id > $1.id }
    }
}

/// Item 191: after a job ends, Kessik runs the read-only `JobGitGuard` check once for that end and shows its words in
/// the job's chat on this phone, including when the check did not run or did not finish. The words stay on the
/// phone: nothing here is sent to a worker or the home agent. A warning holds the job's review in the chat until
/// the owner has looked (`holdsReview`).
struct JobGitCheck {
    /// The owner has not decided hold versus warn (item 191). `true`: a warning holds the job's review in the chat
    /// until the owner taps "I have looked". `false`: warn only, the same words without the hold.
    static let holdsReview = true

    /// The check reads files changed since the Mac's clock when Kessik started the job, less this margin. Never the
    /// phone's clock: the files' times come from the Mac.
    static let startMargin: TimeInterval = 120
    /// Read on the admin login just after the job starts. No job or chat text goes to it.
    static let clockCommand = "/bin/date +%s"
    /// A check that did not run is tried again once, on the next poll (fix round 1, N6).
    static let tries = 2

    struct Record: Codable, Equatable {
        /// The Mac's start time less the margin, in seconds since 1970. Nil: the check reads every file.
        var start: Double?
        /// The job's `updatedAt` at the end that was checked. One check for each end.
        var end: String?
        /// The words shown in the chat. Nil when the check finished and found nothing.
        var summary: String?
        /// The end the owner looked at.
        var looked: String?
        /// How many times the check for this end did not run.
        var missed: Int?
        /// The quiet "not checked" line for an end before the check was on screen once.
        var quietShown: Bool?
        /// Item 195: the job's own clone, as the bridge's start reply named it. The check reads this folder, not
        /// the main checkout the job list names. Nil for a job Kessik started in tmux itself.
        var clone: String?
    }

    /// Whether this phone can run the check for a job now.
    enum Reach: Equatable {
        case ready
        /// The admin link is for another Mac or login, or the chat is another Mac's: never run it there.
        case otherLogin
        /// The admin link is not connected. Kessik never connects for the check (the owner may have tapped
        /// Disconnect); the end waits and is checked after the link is back.
        case offline
    }

    /// What the chat shows for a job.
    enum Shown: Equatable {
        /// The job ended and its check has not come back yet (or cannot run from here).
        case pending(String)
        case warning(String)
        /// The job ended before this phone had the check: said once, quietly, with no hold.
        case quiet(String)
    }

    static func notChecked(_ job: Int) -> String {
        "Not checked: task #\(job) ended before Kessik checked jobs for git files."
    }
    static let lookedNote = "If the check later finds something, the review is held again."

    let defaults: UserDefaults
    let rules: TaskRules
    /// The Mac's id only: an edit of its address, jump host or user keeps the first-run snapshot.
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

    /// The ended jobs in the first job list this phone checked for this Mac (polish, N5): `id|updatedAt`. Keyed by the
    /// Mac's id only, and no clock: an end not in it is checked and held as normal. Nil before the first run.
    var snapshot: Set<String>? {
        (defaults.stringArray(forKey: "jobGitCheck.snapshot." + macID.uuidString)).map(Set.init)
    }

    static func snapshotEntry(_ job: Assistant.Job) -> String { "\(job.id)|\(job.updatedAt)" }

    /// Saves the snapshot from the first job list, once.
    func takeSnapshot(_ jobs: [Assistant.Job]) {
        guard snapshot == nil else { return }
        defaults.set(jobs.filter(Self.ended).map(Self.snapshotEntry).sorted(),
                     forKey: "jobGitCheck.snapshot." + macID.uuidString)
    }

    /// The start time from the Mac's `date +%s` output, less the margin. Anything else is nil (a full read).
    static func macStart(_ clock: String?) -> Date? {
        let text = clock?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !text.isEmpty, text.allSatisfy({ $0.isASCII && $0.isNumber }), let seconds = Double(text), seconds > startMargin else {
            return nil
        }
        return Date(timeIntervalSince1970: seconds - startMargin)
    }

    /// Notes when Kessik started the job, from the Mac's clock. The first start a phone saw is kept: a second start
    /// of the same job (it was already running) must not move the time later and hide files.
    /// Item 195: a start through the bridge also notes the clone the bridge returned, once.
    func noteStart(job: Int, path: String, clock: String?, clone: String? = nil) {
        let start = Self.macStart(clock)
        var record = record(job: job, path: path) ?? Record()
        let old = record
        if let start, record.start == nil { record.start = start.timeIntervalSince1970 }
        if let clone {
            if record.clone == nil { record.clone = clone }
        } else {
            // Item 196, fix round 1 (N3): a start in tmux (the only call with no clone) makes this job an old-path
            // job again, so an earlier bridge attempt's clone no longer routes its git check or its questions.
            record.clone = nil
        }
        if record != old { save(record, job: job, path: path) }
    }

    /// The folder the git check reads: the job's clone when the bridge started it (item 195), else its folder.
    func folder(_ job: Assistant.Job) -> String {
        record(job: job.id, path: job.path)?.clone ?? job.path
    }

    func start(_ job: Assistant.Job) -> Date? {
        record(job: job.id, path: job.path)?.start.map(Date.init(timeIntervalSince1970:))
    }

    /// The job stopped working: finished, stopped for the owner, or failed.
    static func ended(_ job: Assistant.Job) -> Bool { TaskRules.canVerify(job) || job.status == "failed" }

    /// True for an end in the first-run snapshot that was never checked.
    func before(_ job: Assistant.Job) -> Bool {
        guard Self.ended(job), record(job: job.id, path: job.path)?.end == nil else { return false }
        return snapshot?.contains(Self.snapshotEntry(job)) == true
    }

    /// True when this end of the job has not been checked, or its check did not run once. A refresh of the same end
    /// is not due. Archived jobs are checked too (N1).
    func due(_ job: Assistant.Job) -> Bool {
        guard Self.ended(job), !before(job) else { return false }
        let record = record(job: job.id, path: job.path)
        return record?.end != job.updatedAt || (record?.missed ?? 0) == 1
    }

    /// Stores the check's words for this end. A nil report (the check did not run) gets its own warning.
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

    /// True while the job's review waits for the owner: its check has not come back, or it warned, and the owner
    /// has not looked at this end. Always false when the owner chose warn only, and for an end before the check.
    func holds(_ job: Assistant.Job) -> Bool {
        guard Self.holdsReview, !before(job), shown(job) != nil else { return false }
        return record(job: job.id, path: job.path)?.looked != job.updatedAt
    }

    /// The job a chat entry must not open, or nil when it opens. Every chat entry uses this through `reviewOpens`.
    static func heldJob(_ job: Assistant.Job?, checks: JobGitCheck?) -> Int? {
        guard let job, let checks, !checks.opens(job) else { return nil }
        return job.id
    }

    /// The one gate for every chat entry that opens a job's thread, discussion or activity. Nil (a job the phone has
    /// not read) opens.
    func opens(_ job: Assistant.Job?) -> Bool { job.map { !holds($0) } ?? true }

    /// A task line the README rules would mark done stays Ready for review while the job is held.
    func reporting(_ item: TaskItem, job: Assistant.Job) -> TaskItem {
        guard item.look.state == .done, holds(job) else { return item }
        var copy = item
        copy.look = TaskLook(state: .ready)
        return copy
    }

    /// The quiet line was on screen: it is not shown again.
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

    /// The checks in flight, by record key, so a refresh does not start a second one.
    @MainActor private static var running = Set<String>()

    /// The jobs a poll starts checks for: none unless the check can run from here.
    func toCheck(_ jobs: [Assistant.Job], reach: Reach) -> [Assistant.Job] {
        guard reach == .ready else { return [] }
        return jobs.filter(due)
    }

    /// Starts the check for each job whose end has not been checked, one job at a time, off the caller's path. The
    /// caller supplies `check` (the real one is `JobGitGuard.check` on the admin login for this Mac) and hears
    /// `posted` after each result is stored.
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

    /// The call both pollers make (Shell's job poll and the chat's job read): the check on the admin login, only
    /// when it is for the chat's Mac and login and already connected. It never connects.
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

/// Item 199: the effort control on a proposed job card. Low, Medium and High are offered, Medium is the default,
/// and a level the card already names (one the owner asked for in the chat, kept by the home agent) is shown and
/// kept, never swapped for the default. A tap is the home agent's `card-edit` verb (home-server item 201): the
/// card stays proposed, and Approve then returns the chosen level in its job, which the bridge start signs.
enum JobEffortChoice {
    static let offered = ["low", "medium", "high"]
    static let verb = "card-edit"

    /// The level the card shows: its own, else the default.
    static func shown(_ card: Assistant.Card) -> String { card.effort ?? Bridge.jobEffort }

    /// The choices to draw: the three, then the card's own level when it is another allowed one (xhigh, max).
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

    /// True when the card can take a choice: a proposed chat job. A board row's worker comes from the board, and
    /// the home agent refuses `card-edit` for it, so its card shows the level without the control.
    static func editable(_ card: Assistant.Card) -> Bool {
        card.status == "proposed" && card.archivedAt == nil && card.writer != "board-row"
    }

    /// The `card-edit` payload for a tap, or nil when the tap changes nothing or the card cannot take it.
    static func edit(_ card: Assistant.Card, to effort: String) -> [String: Any]? {
        guard editable(card), Bridge.startEfforts.contains(effort), effort != shown(card) else { return nil }
        return ["effort": effort]
    }

    /// What a tap did: the card as the home agent now holds it, or one quiet line and the old level kept.
    enum Outcome: Equatable {
        case changed(Assistant.Card)
        case failed(String)
    }

    /// The levels the home agent confirmed for a card on this phone, by card number. The chat's copy of a card
    /// is read again only after Approve, so `JobStart.reviewed` takes the confirmed level over the chat's.
    /// Touched on the main actor only (the card's tap and the chat's approve).
    nonisolated(unsafe) private static var confirmedLevels: [Int: String] = [:]

    static func confirmed(_ card: Int) -> String? { confirmedLevels[card] }

    /// One tap: sends `card-edit` through `call` (verb, card number, payload) and reads the card it returns.
    /// Nil when the tap changes nothing (no call is made). The reply must be this card, still proposed, at the
    /// chosen level; anything else, or an error, keeps the old level and says so.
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
