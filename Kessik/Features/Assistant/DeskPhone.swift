import Foundation

/// Wire format, models, and pure helpers for `kessik-phone`, the SSH protocol for Kessik Desk.
/// Every value here is pure data so it tests without SSH or a simulator host.
enum DeskPhone {
    static let defaultProgram = "kessik-phone"
    static let protocolVersion = 1

    static let readVerbs: Set<String> = ["status", "projects", "tasks", "task", "pending"]
    static let writeVerbs: Set<String> = ["send", "reply", "stop"]
    static let allVerbs: Set<String> = readVerbs.union(writeVerbs)

    enum SendKind: String, Codable, CaseIterable, Equatable, Hashable {
        case steer
        case ask

        var label: String {
            switch self {
            case .steer: "Steer"
            case .ask: "Ask"
            }
        }

        var detail: String {
            switch self {
            case .steer: "Changes the assignment (enters active turn or starts one)"
            case .ask: "Question only — waits for the current turn and will not change work"
            }
        }
    }

    enum RuntimeMode: String, Codable, CaseIterable, Equatable, Hashable {
        case approvalRequired = "approval-required"
        case autoAcceptEdits = "auto-accept-edits"
        case auto = "auto"
        case fullAccess = "full-access"

        var label: String {
            switch self {
            case .approvalRequired: "Approval required"
            case .autoAcceptEdits: "Auto-accept edits"
            case .auto: "Auto"
            case .fullAccess: "Full access"
            }
        }
    }

    // MARK: - Errors

    struct ProtocolError: Error, LocalizedError, Equatable {
        var code: String
        var message: String
        var retryable: Bool
        var questionIDs: [String] = []

        var errorDescription: String? { message.isEmpty ? code : message }

        var isUncertainOutcome: Bool { code == "no_reply" }
        var isNotRunning: Bool { code == "not_running" }
        var isWaitingOnQuestion: Bool { code == "waiting_on_question" }
        var isRequestIDReused: Bool { code == "request_id_reused" }
    }

    enum WireError: Error, LocalizedError, Equatable {
        case badArgument(String)
        case noJSONLine
        case malformedReply(String)
        case protocolError(ProtocolError)

        var errorDescription: String? {
            switch self {
            case .badArgument(let why): "Could not build the Kessik Desk request: \(why)."
            case .noJSONLine: "Kessik Desk did not finish replying."
            case .malformedReply(let why): "Kessik Desk returned an unreadable reply: \(why)."
            case .protocolError(let err): err.message.isEmpty ? err.code : err.message
            }
        }

        /// True when the program may or may not have applied the command, so resending with the
        /// exact same `request_id` is safe and required to recover the receipt.
        var isUncertain: Bool {
            switch self {
            case .noJSONLine: true
            case .protocolError(let err): err.isUncertainOutcome
            default: false
            }
        }
    }

    // MARK: - Request encoding

    /// Builds `<verb>` or `<verb> <base64url(sorted-keys JSON)>`.
    /// Keys are sorted recursively at every dictionary level by `JSONSerialization`.
    static func line(_ verb: String, payload: [String: Any]? = nil) throws -> String {
        guard allVerbs.contains(verb) else {
            throw WireError.badArgument("unknown verb '\(verb)'")
        }
        guard let payload else { return verb }
        guard JSONSerialization.isValidJSONObject(payload) else {
            throw WireError.badArgument("payload is not valid JSON")
        }
        let data = try JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys])
        return "\(verb) \(AssistantRequest.base64url(data))"
    }

    /// Quotes the program path safely and appends the already shell-safe `<verb> [<base64url>]`.
    static func command(_ line: String, program: String? = nil) throws -> String {
        let raw = program?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let exe = raw.isEmpty ? defaultProgram : raw
        guard !exe.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else {
            throw WireError.badArgument("program path contains control characters")
        }
        let quoted: String
        if exe == defaultProgram {
            quoted = defaultProgram
        } else {
            quoted = "'" + exe.replacingOccurrences(of: "'", with: "'\\''") + "'"
        }
        return "\(quoted) \(line)"
    }

    /// Extracts the verb from an encoded request line (`<verb> [<payload>]`).
    static func verb(of line: String) -> String {
        String(line.split(separator: " ", maxSplits: 1).first ?? "")
    }

    /// True if `line` invokes one of the read-only verbs (`status`, `projects`, `tasks`, `task`, `pending`).
    static func isReadLine(_ line: String) -> Bool {
        readVerbs.contains(verb(of: line))
    }

    /// Decodes a base64url payload from an encoded request line (primarily for inspection/tests).
    static func decodePayload(from line: String) -> [String: Any]? {
        let parts = line.split(separator: " ", maxSplits: 1)
        guard parts.count == 2 else { return nil }
        var b64 = String(parts[1])
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = b64.count % 4
        if remainder != 0 { b64 += String(repeating: "=", count: 4 - remainder) }
        guard let data = Data(base64Encoded: b64) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    // MARK: - Payload builders

    static func tasksPayload(project: String? = nil, after: Int? = nil) -> [String: Any]? {
        var payload: [String: Any] = [:]
        if let project, !project.isEmpty { payload["project"] = project }
        if let after { payload["after"] = after }
        return payload.isEmpty ? nil : payload
    }

    static func taskPayload(task: String, after: Int? = nil) -> [String: Any] {
        var payload: [String: Any] = ["task": task]
        if let after { payload["after"] = after }
        return payload
    }

    static func pendingPayload(task: String? = nil) -> [String: Any]? {
        guard let task, !task.isEmpty else { return nil }
        return ["task": task]
    }

    static func sendPayload(requestID: String, task: String, kind: SendKind, text: String) -> [String: Any] {
        [
            "request_id": requestID,
            "task": task,
            "kind": kind.rawValue,
            "text": text,
        ]
    }

    static func createTaskPayload(
        requestID: String,
        project: String,
        text: String,
        title: String? = nil,
        model: ModelSpec? = nil,
        runtimeMode: RuntimeMode? = nil
    ) -> [String: Any] {
        var payload: [String: Any] = [
            "request_id": requestID,
            "project": project,
            "text": text,
        ]
        if let title, !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            payload["title"] = title.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let model {
            var dict: [String: Any] = ["model": model.model]
            if let instance = model.instance, !instance.isEmpty { dict["instance"] = instance }
            payload["model"] = dict
        }
        if let runtimeMode {
            payload["runtime_mode"] = runtimeMode.rawValue
        }
        return payload
    }

    static func replyApprovalPayload(
        requestID: String,
        task: String,
        questionID: String,
        decision: String
    ) -> [String: Any] {
        [
            "request_id": requestID,
            "task": task,
            "question_id": questionID,
            "decision": decision,
        ]
    }

    static func replySingleAnswerPayload(
        requestID: String,
        task: String,
        questionID: String,
        answer: AnswerValue
    ) -> [String: Any] {
        [
            "request_id": requestID,
            "task": task,
            "question_id": questionID,
            "answer": answer.jsonValue,
        ]
    }

    static func replyMultiAnswersPayload(
        requestID: String,
        task: String,
        questionID: String,
        answers: [String: AnswerValue]
    ) -> [String: Any] {
        [
            "request_id": requestID,
            "task": task,
            "question_id": questionID,
            "answers": answers.mapValues(\.jsonValue),
        ]
    }

    static func stopPayload(requestID: String, task: String) -> [String: Any] {
        [
            "request_id": requestID,
            "task": task,
        ]
    }

    // MARK: - Reply decoding

    private struct Envelope: Decodable {
        var ok: Bool
        var `protocol`: Int?
        var verb: String?
        var error: RawError?
    }

    private struct RawError: Decodable {
        var code: String?
        var message: String?
        var retryable: Bool?
        var detail: Detail?

        struct Detail: Decodable {
            var questionIds: [String]?
        }
    }

    /// Parses one JSON line from `kessik-phone` stdout. Decides strictly by `ok`.
    static func decode<T: Decodable>(_ type: T.Type, from output: String) throws -> T {
        guard let line = output.split(whereSeparator: \.isNewline)
            .map({ $0.trimmingCharacters(in: .whitespaces) })
            .last(where: { $0.hasPrefix("{") }),
            let data = line.data(using: .utf8)
        else {
            throw WireError.noJSONLine
        }
        let decoder = Assistant.decoder()
        let envelope: Envelope
        do {
            envelope = try decoder.decode(Envelope.self, from: data)
        } catch {
            throw WireError.malformedReply(error.localizedDescription)
        }
        guard envelope.ok else {
            let err = ProtocolError(
                code: envelope.error?.code ?? "refused",
                message: envelope.error?.message ?? "Kessik Desk refused the request.",
                retryable: envelope.error?.retryable ?? false,
                questionIDs: envelope.error?.detail?.questionIds ?? []
            )
            throw WireError.protocolError(err)
        }
        do {
            return try decoder.decode(type, from: data)
        } catch {
            throw WireError.malformedReply(error.localizedDescription)
        }
    }

    // MARK: - Clock and age formatting

    /// Parses ISO 8601 timestamps with or without fractional seconds.
    static func parseDate(_ text: String?) -> Date? {
        guard let text, !text.isEmpty else { return nil }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: text) { return date }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: text)
    }

    /// Computes how old a record is according to the protocol rule: `(now - read_at) + age_s`.
    static func effectiveAgeSeconds(readAt: Date?, ageS: Double?, now: Date) -> TimeInterval? {
        if let readAt {
            let sinceRead = max(0, now.timeIntervalSince(readAt))
            return sinceRead + max(0, ageS ?? 0)
        }
        if let ageS { return max(0, ageS) }
        return nil
    }

    /// Computes the effective last-change date on the phone's clock for sorting and display.
    static func effectiveChangeDate(readAt: Date?, ageS: Double?, updatedAt: String?) -> Date? {
        if let readAt, let ageS {
            return readAt.addingTimeInterval(-max(0, ageS))
        }
        return parseDate(updatedAt) ?? readAt
    }

    /// Short human-readable duration: `"just now"`, `"45s ago"`, `"3m ago"`, `"2h ago"`, `"4d ago"`.
    static func formatAge(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds.rounded(.down)))
        switch s {
        case ..<10: return "just now"
        case ..<60: return "\(s)s ago"
        case ..<3600: return "\(s / 60)m ago"
        case ..<86_400: return "\(s / 3600)h ago"
        default: return "\(s / 86_400)d ago"
        }
    }

    /// Compact age token for task list rows: `"now"`, `"45s"`, `"3m"`, `"2h"`, `"4d"`.
    static func shortAge(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds.rounded(.down)))
        switch s {
        case ..<60: return s < 10 ? "now" : "\(s)s"
        case ..<3600: return "\(s / 60)m"
        case ..<86_400: return "\(s / 3600)h"
        default: return "\(s / 86_400)d"
        }
    }

    // MARK: - Shared value types

    /// Decodes a model field whether it arrives as a string (`"claude-sonnet-4-6"`) or an object
    /// (`{"instance": "claudeAgent", "model": "claude-haiku-5-5"}`).
    struct ModelSpec: Decodable, Equatable, Hashable {
        var instance: String?
        var model: String

        init(instance: String? = nil, model: String) {
            self.instance = instance
            self.model = model
        }

        private enum CodingKeys: String, CodingKey { case instance, model }

        init(from decoder: Decoder) throws {
            if let single = try? decoder.singleValueContainer(), let text = try? single.decode(String.self) {
                self.instance = nil
                self.model = text
                return
            }
            let c = try decoder.container(keyedBy: CodingKeys.self)
            self.instance = try c.decodeIfPresent(String.self, forKey: .instance)
            self.model = try c.decode(String.self, forKey: .model)
        }

        var displayLabel: String {
            if let instance, !instance.isEmpty { return "\(instance) · \(model)" }
            return model
        }
    }

    /// A single or multi-select answer value for a question part.
    enum AnswerValue: Codable, Equatable, Hashable {
        case single(String)
        case multiple([String])

        init(from decoder: Decoder) throws {
            let box = try decoder.singleValueContainer()
            if let list = try? box.decode([String].self) {
                self = .multiple(list)
            } else {
                self = .single(try box.decode(String.self))
            }
        }

        func encode(to encoder: Encoder) throws {
            var box = encoder.singleValueContainer()
            switch self {
            case .single(let value): try box.encode(value)
            case .multiple(let list): try box.encode(list)
            }
        }

        var jsonValue: Any {
            switch self {
            case .single(let value): value
            case .multiple(let list): list
            }
        }

        var displayText: String {
            switch self {
            case .single(let value): value
            case .multiple(let list): list.joined(separator: ", ")
            }
        }
    }

    // MARK: - Read replies

    struct StatusReply: Decodable, Equatable {
        struct Counts: Decodable, Equatable {
            var projects: Int
            var tasks: Int
            var working: Int
            var waitingOnYou: Int
        }

        struct HostInfo: Decodable, Equatable {
            var origin: String?
        }

        var `protocol`: Int?
        var verb: String?
        var readAt: String?
        var cursor: Int
        var counts: Counts
        var host: HostInfo?
    }

    struct Project: Decodable, Identifiable, Equatable, Hashable {
        var id: String
        var title: String
        var path: String?
        var defaultModel: ModelSpec?
        var tasks: Int?
    }

    struct ProjectsReply: Decodable, Equatable {
        var readAt: String?
        var cursor: Int
        var projects: [Project]
    }

    struct WaitingOnYou: Decodable, Equatable, Hashable {
        var questionId: String
        var kind: String?
        var since: String?
    }

    struct TaskSummary: Decodable, Identifiable, Equatable, Hashable {
        var id: String
        var projectId: String
        var title: String
        var status: String
        var working: Bool?
        var activity: String?
        var model: ModelSpec?
        var runtimeMode: String?
        var waitingOnYou: WaitingOnYou?
        var latestMessage: String?
        var lastError: String?
        var updatedAt: String?
        var ageS: Double?

        var isWorking: Bool { working == true || status == "running" }
        var isWaitingOnYou: Bool { waitingOnYou != nil }
    }

    struct TasksReply: Decodable, Equatable {
        var readAt: String?
        var cursor: Int
        var tasks: [TaskSummary]
        var removed: [String]?
        var reset: Bool?
    }

    struct TaskDetail: Decodable, Identifiable, Equatable {
        var id: String
        var projectId: String
        var title: String
        var status: String
        var latestRunId: String?
        var model: ModelSpec?
        var runtimeMode: String?
        var updatedAt: String?
        var ageS: Double?
    }

    // MARK: - Observed facts (separate kinds, never conflated)

    struct RunStatusFact: Decodable, Equatable {
        var status: String?
        var runId: String?
        var startedAt: String?
        var finishedAt: String?
        var updatedAt: String?
        var ageS: Double?
        var summary: String?
    }

    struct ProcessExitFact: Decodable, Equatable, Identifiable {
        var id: String { "\(command ?? "")|\(exitCode.map(String.init) ?? "")|\(at ?? "")" }
        var command: String?
        var exitCode: Int?
        var at: String?
        var ageS: Double?
        var summary: String?
    }

    struct WorkerReplyFact: Decodable, Equatable {
        var text: String?
        var at: String?
        var ageS: Double?
        var messageId: String?
    }

    /// Observed ledger facts from `task`. Supports both keyed-dictionary and entry-list JSON shapes
    /// so each fact kind stays strictly separated.
    struct Facts: Decodable, Equatable {
        var runStatus: RunStatusFact?
        var processExits: [ProcessExitFact] = []
        var filesChangedInLatestRun: [String] = []
        var workerReply: WorkerReplyFact?

        var isEmpty: Bool {
            runStatus == nil && processExits.isEmpty && filesChangedInLatestRun.isEmpty && workerReply == nil
        }

        init(
            runStatus: RunStatusFact? = nil,
            processExits: [ProcessExitFact] = [],
            filesChangedInLatestRun: [String] = [],
            workerReply: WorkerReplyFact? = nil
        ) {
            self.runStatus = runStatus
            self.processExits = processExits
            self.filesChangedInLatestRun = filesChangedInLatestRun
            self.workerReply = workerReply
        }

        private enum DictKeys: String, CodingKey {
            case runStatus
            case processExit
            case filesChangedInLatestRun
            case workerReply
        }

        private struct FilesBox: Decodable {
            var files: [String]?
        }

        private struct ArrayEntry: Decodable {
            var kind: String?
            var type: String?
            var status: String?
            var runStatus: String?
            var runId: String?
            var startedAt: String?
            var finishedAt: String?
            var updatedAt: String?
            var at: String?
            var ageS: Double?
            var command: String?
            var exitCode: Int?
            var files: [String]?
            var text: String?
            var messageId: String?
            var summary: String?
        }

        init(from decoder: Decoder) throws {
            if let list = try? decoder.singleValueContainer().decode([ArrayEntry].self) {
                for entry in list {
                    switch entry.kind ?? entry.type ?? "" {
                    case "run_status":
                        runStatus = RunStatusFact(
                            status: entry.runStatus ?? entry.status,
                            runId: entry.runId,
                            startedAt: entry.startedAt,
                            finishedAt: entry.finishedAt,
                            updatedAt: entry.updatedAt ?? entry.at,
                            ageS: entry.ageS,
                            summary: entry.summary
                        )
                    case "process_exit":
                        processExits.append(ProcessExitFact(
                            command: entry.command,
                            exitCode: entry.exitCode,
                            at: entry.at,
                            ageS: entry.ageS,
                            summary: entry.summary
                        ))
                    case "files_changed_in_latest_run":
                        if let files = entry.files { filesChangedInLatestRun.append(contentsOf: files) }
                    case "worker_reply":
                        workerReply = WorkerReplyFact(
                            text: entry.text ?? entry.summary,
                            at: entry.at,
                            ageS: entry.ageS,
                            messageId: entry.messageId
                        )
                    default:
                        continue
                    }
                }
                return
            }

            let c = try decoder.container(keyedBy: DictKeys.self)
            runStatus = try? c.decodeIfPresent(RunStatusFact.self, forKey: .runStatus)
            if let exits = try? c.decodeIfPresent([ProcessExitFact].self, forKey: .processExit) {
                processExits = exits
            } else if let exit = try? c.decodeIfPresent(ProcessExitFact.self, forKey: .processExit) {
                processExits = [exit]
            }
            if let files = try? c.decodeIfPresent([String].self, forKey: .filesChangedInLatestRun) {
                filesChangedInLatestRun = files
            } else if let box = try? c.decodeIfPresent(FilesBox.self, forKey: .filesChangedInLatestRun), let files = box.files {
                filesChangedInLatestRun = files
            }
            if let reply = try? c.decodeIfPresent(WorkerReplyFact.self, forKey: .workerReply) {
                workerReply = reply
            } else if let text = try? c.decodeIfPresent(String.self, forKey: .workerReply), !text.isEmpty {
                workerReply = WorkerReplyFact(text: text)
            }
        }
    }

    /// Always states that `kessik-phone` does not verify the work.
    struct Verification: Decodable, Equatable {
        static let defaultNotice = "Not verified. Kessik Desk reports observed ledger facts and does not verify results."

        var verified: Bool
        var message: String

        init(verified: Bool = false, message: String = defaultNotice) {
            self.verified = verified
            self.message = message
        }

        private enum CodingKeys: String, CodingKey {
            case verified, message, note, summary, status
        }

        init(from decoder: Decoder) throws {
            if let single = try? decoder.singleValueContainer(), let text = try? single.decode(String.self) {
                self.verified = false
                self.message = text.isEmpty ? Self.defaultNotice : text
                return
            }
            let c = try decoder.container(keyedBy: CodingKeys.self)
            self.verified = (try? c.decodeIfPresent(Bool.self, forKey: .verified)) ?? false
            let text = (try? c.decodeIfPresent(String.self, forKey: .message))
                ?? (try? c.decodeIfPresent(String.self, forKey: .note))
                ?? (try? c.decodeIfPresent(String.self, forKey: .summary))
                ?? (try? c.decodeIfPresent(String.self, forKey: .status))
            self.message = (text?.isEmpty == false) ? text! : Self.defaultNotice
        }
    }

    struct QuestionOption: Decodable, Equatable, Hashable {
        var label: String
        var description: String?
        var value: String?

        var submissionValue: String {
            if let value, !value.isEmpty { return value }
            return label
        }
    }

    struct QuestionPart: Decodable, Identifiable, Equatable, Hashable {
        var id: String
        var header: String?
        var question: String
        var options: [QuestionOption]
        var multiSelect: Bool?
        var allowCustom: Bool?

        var isMultiSelect: Bool { multiSelect == true }
        var allowsCustom: Bool { allowCustom == true }
    }

    struct ApprovalDecision: Decodable, Identifiable, Equatable, Hashable {
        var id: String { decision }
        var decision: String
        var label: String

        var isDestructive: Bool {
            decision == "decline" || decision == "cancel"
        }
    }

    struct PendingItem: Decodable, Identifiable, Equatable, Hashable {
        var id: String { questionId }
        var taskId: String
        var taskTitle: String?
        var questionId: String
        var kind: String
        var requestKind: String?
        var createdAt: String?
        var ageS: Double?
        var answerable: Bool?
        // Question fields
        var questions: [QuestionPart]?
        // Approval fields
        var prompt: String?
        var reason: String?
        var decisions: [ApprovalDecision]?

        var isApproval: Bool { kind == "approval" }
        var isQuestion: Bool { kind == "question" }
        var canAnswer: Bool { answerable ?? true }
    }

    struct PendingReply: Decodable, Equatable {
        var readAt: String?
        var cursor: Int
        var pending: [PendingItem]
    }

    struct TaskEvent: Decodable, Identifiable, Equatable {
        var seq: Int?
        var eventId: String?
        var type: String?
        var at: String?
        var role: String?
        var text: String?
        var runStatus: String?
        var requestStatus: String?
        var command: String?
        var file: String?
        var exitCode: Int?

        var id: String {
            if let seq { return "seq:\(seq)" }
            if let eventId, !eventId.isEmpty { return "id:\(eventId)" }
            return "\(type ?? "")|\(role ?? "")|\(at ?? "")|\(text ?? "")|\(command ?? "")|\(file ?? "")"
        }

        private enum CodingKeys: String, CodingKey {
            case seq, id, type, at, role, text, runStatus, requestStatus, command, file, exitCode
        }

        init(
            seq: Int? = nil,
            eventId: String? = nil,
            type: String? = nil,
            at: String? = nil,
            role: String? = nil,
            text: String? = nil,
            runStatus: String? = nil,
            requestStatus: String? = nil,
            command: String? = nil,
            file: String? = nil,
            exitCode: Int? = nil
        ) {
            self.seq = seq
            self.eventId = eventId
            self.type = type
            self.at = at
            self.role = role
            self.text = text
            self.runStatus = runStatus
            self.requestStatus = requestStatus
            self.command = command
            self.file = file
            self.exitCode = exitCode
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            seq = try c.decodeIfPresent(Int.self, forKey: .seq)
            eventId = try c.decodeIfPresent(String.self, forKey: .id)
            type = try c.decodeIfPresent(String.self, forKey: .type)
            at = try c.decodeIfPresent(String.self, forKey: .at)
            role = try c.decodeIfPresent(String.self, forKey: .role)
            text = try c.decodeIfPresent(String.self, forKey: .text)
            runStatus = try c.decodeIfPresent(String.self, forKey: .runStatus)
            requestStatus = try c.decodeIfPresent(String.self, forKey: .requestStatus)
            command = try c.decodeIfPresent(String.self, forKey: .command)
            file = try c.decodeIfPresent(String.self, forKey: .file)
            exitCode = try c.decodeIfPresent(Int.self, forKey: .exitCode)
        }

        /// Human-readable summary line for timeline presentation.
        var summary: String {
            if let text, !text.isEmpty { return text }
            if let command, !command.isEmpty {
                if let exitCode { return "\(command) (exit \(exitCode))" }
                return command
            }
            if let file, !file.isEmpty { return "Changed \(file)" }
            if let runStatus, !runStatus.isEmpty { return "Run \(runStatus)" }
            if let requestStatus, !requestStatus.isEmpty { return "Request \(requestStatus)" }
            return type ?? "Update"
        }
    }

    struct TaskReply: Decodable, Equatable {
        var readAt: String?
        var cursor: Int
        var task: TaskDetail
        var facts: Facts?
        var verification: Verification?
        var pending: [PendingItem]?
        var recent: [TaskEvent]?
        var events: [TaskEvent]?
        var truncated: Bool?
        var reset: Bool?
    }

    // MARK: - Write replies

    struct SendReply: Decodable, Equatable {
        var requestId: String
        var taskId: String
        var kind: String?
        var messageId: String?
        var commandId: String?
        var acceptedSequence: Int?
        var recovered: Bool?
        var delivery: String?
        var projectId: String?
    }

    struct RecordedChoice: Codable, Equatable {
        var status: String?
        var resolvedAt: String?
        var decision: String?
        var answers: [String: AnswerValue]?

        var summary: String {
            if let decision, !decision.isEmpty {
                return Self.decisionLabel(decision)
            }
            if let answers, !answers.isEmpty {
                let pairs = answers.keys.sorted().compactMap { key -> String? in
                    guard let value = answers[key] else { return nil }
                    return answers.count == 1 ? value.displayText : "\(key): \(value.displayText)"
                }
                if !pairs.isEmpty { return pairs.joined(separator: "; ") }
            }
            if let status, !status.isEmpty { return status }
            return "Answered"
        }

        static func decisionLabel(_ raw: String) -> String {
            switch raw {
            case "accept": "Accepted"
            case "acceptForSession": "Accepted for session"
            case "acceptAlways": "Always accepted"
            case "decline": "Declined"
            case "cancel": "Cancelled"
            default: raw
            }
        }
    }

    struct ReplyResult: Decodable, Equatable {
        var requestId: String?
        var questionId: String
        var recovered: Bool?
        var alreadyAnswered: Bool?
        var recorded: RecordedChoice?
        var commandId: String?
        var acceptedSequence: Int?
    }

    struct StopReply: Decodable, Equatable {
        var requestId: String?
        var taskId: String
        var commandId: String?
        var acceptedSequence: Int?
        var recovered: Bool?
    }
}
