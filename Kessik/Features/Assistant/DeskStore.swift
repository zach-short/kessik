import Foundation
import Observation

/// Transport boundary for `kessik-phone`. Production runs over SSH via `MacLink`; tests supply a
/// fake transport that replays recorded JSON lines and toggles connectivity.
@MainActor
protocol DeskTransport {
    var isOnline: Bool { get }
    func run(line: String, on host: Host) async throws -> String
}

/// Runs `kessik-phone` over the active SSH `MacLink` connection.
@MainActor
struct SSHDeskTransport: DeskTransport {
    let link: MacLink
    var onlineCheck: () -> Bool = { NetworkMonitor.shared.isOnline }

    var isOnline: Bool { onlineCheck() }

    func run(line: String, on host: Host) async throws -> String {
        guard isOnline else { throw MacLink.NotConnected() }
        if !link.host.sameLogin(as: host) || link.host.jump != host.jump {
            link.use(host)
        }
        _ = try await link.ensureConnected()
        let cmd = try DeskPhone.command(line, program: host.customDeskProgram)
        return try await link.runStdout(cmd)
    }
}

/// Observable delivery state of a single Desk write (`send`, `reply`, `stop`, or new task),
/// matching the product experience states.
enum DeskWriteState: Equatable {
    /// Offline before anything left the phone.
    case savedOnPhone
    /// Sent, then the connection dropped or the Mac gave no final JSON line (`no_reply`).
    /// Keeps the original `request_id` so retry checks/recovers without a second effect.
    case checkingArrival
    /// Ledger accepted the command. Resumption/completion remains pending until observed in `task`.
    case accepted(
        workerName: String,
        sequence: Int?,
        delivery: String?,
        recovered: Bool
    )
    /// Another device answered this question first; controls stay closed and show the recorded choice.
    case alreadyAnswered(recorded: DeskPhone.RecordedChoice?)
    /// Kessik Desk refused the command with a structured error.
    case refused(
        code: String,
        message: String,
        retryable: Bool,
        waitingQuestionIDs: [String]
    )

    var headline: String {
        switch self {
        case .savedOnPhone:
            return "Saved on this phone"
        case .checkingArrival:
            return "Checking whether it arrived"
        case .accepted(let workerName, _, _, let recovered):
            return recovered ? "Accepted by \(workerName) (recovered)" : "Accepted by \(workerName)"
        case .alreadyAnswered:
            return "Answered on another device"
        case .refused(let code, _, _, _):
            if code == "waiting_on_question" { return "Waiting on a question" }
            if code == "request_id_reused" { return "First action stands" }
            if code == "not_running" { return "Kessik Desk is not running" }
            return "Not accepted"
        }
    }

    var detail: String {
        switch self {
        case .savedOnPhone:
            return "Not sent yet. Send when back online, or cancel."
        case .checkingArrival:
            return "Connection dropped before confirmation. Retry resends the same request ID so it cannot run twice."
        case .accepted(_, let sequence, let delivery, _):
            var parts: [String] = []
            if delivery == "queued_after_active_turn" {
                parts.append("Queued after current turn — will not change the assignment.")
            } else if delivery == "steer" {
                parts.append("Steer recorded by ledger.")
            } else {
                parts.append("Recorded by ledger.")
            }
            if let sequence { parts.append("Seq #\(sequence).") }
            parts.append("Refresh to observe the worker.")
            return parts.joined(separator: " ")
        case .alreadyAnswered(let recorded):
            if let recorded { return "Recorded choice: \(recorded.summary)." }
            return "Another device already answered this question."
        case .refused(_, let message, _, _):
            return message
        }
    }

    var canRetry: Bool {
        switch self {
        case .savedOnPhone, .checkingArrival: true
        case .refused(_, _, let retryable, _): retryable
        case .accepted, .alreadyAnswered: false
        }
    }

    var canCancel: Bool {
        self == .savedOnPhone
    }
}

/// One write action initiated from the phone, keeping its stable `request_id` and exact wire line.
struct DeskPendingWrite: Identifiable, Equatable {
    enum Action: Equatable {
        case steer(String)
        case ask(String)
        case reply(questionID: String, summary: String)
        case stop
        case newTask(project: String, text: String)

        var label: String {
            switch self {
            case .steer: "Steer"
            case .ask: "Ask"
            case .reply: "Reply"
            case .stop: "Stop"
            case .newTask: "New task"
            }
        }

        var preview: String {
            switch self {
            case .steer(let text), .ask(let text), .newTask(_, let text): text
            case .reply(_, let summary): summary
            case .stop: "Stop active turn"
            }
        }
    }

    let id: String // request_id UUID
    let taskID: String?
    let workerName: String
    let action: Action
    let verb: String
    let wireLine: String
    let createdAt: Date
    var state: DeskWriteState
}

/// Final resolution of a Desk question/approval on this screen so stale controls stay disabled.
struct DeskQuestionResolution: Equatable {
    let questionID: String
    let alreadyAnsweredOnOtherDevice: Bool
    let recovered: Bool
    let recorded: DeskPhone.RecordedChoice?

    var headline: String {
        if alreadyAnsweredOnOtherDevice { return "Answered on another device" }
        return recovered ? "Answer recorded (recovered)" : "Answer recorded"
    }

    var summary: String {
        recorded?.summary ?? "Answered"
    }
}

/// Follows a single Kessik Desk task: cursor-based `task` reads, once-only `reply`, `send`
/// (`steer` vs `ask`), and `stop`, each with stable `request_id` receipts.
@MainActor
@Observable
final class DeskTaskSession: Identifiable {
    let host: Host
    let taskID: String
    let projectName: String?

    var id: String { taskID }

    private(set) var detail: DeskPhone.TaskDetail?
    private(set) var facts = DeskPhone.Facts()
    private(set) var verification: DeskPhone.Verification?
    private(set) var pending: [DeskPhone.PendingItem] = []
    private(set) var timeline: [DeskPhone.TaskEvent] = []
    private(set) var cursor: Int?
    private(set) var readAt: Date?
    private(set) var truncated = false
    private(set) var didReset = false
    private(set) var loading = false
    private(set) var loadError: String?
    private(set) var consecutiveReadFailures = 0

    /// Resolved questions keyed by `question_id`. Any question here has its controls disabled.
    private(set) var resolutions: [String: DeskQuestionResolution] = [:]
    /// Questions currently submitting a reply (prevents double-tap sends).
    private(set) var replyingIDs: Set<String> = []
    /// Writes sent or saved from this task screen (newest first).
    private(set) var writes: [DeskPendingWrite] = []

    @ObservationIgnored private let transport: any DeskTransport
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let makeRequestID: () -> String

    init(
        host: Host,
        taskID: String,
        projectName: String? = nil,
        summary: DeskPhone.TaskSummary? = nil,
        initialReadAt: Date? = nil,
        transport: any DeskTransport,
        now: @escaping () -> Date = { .now },
        makeRequestID: @escaping () -> String = { UUID().uuidString.lowercased() }
    ) {
        self.host = host
        self.taskID = taskID
        self.projectName = projectName
        self.transport = transport
        self.now = now
        self.makeRequestID = makeRequestID
        if let summary {
            self.detail = DeskPhone.TaskDetail(
                id: summary.id,
                projectId: summary.projectId,
                title: summary.title,
                status: summary.status,
                latestRunId: nil,
                model: summary.model,
                runtimeMode: summary.runtimeMode,
                updatedAt: summary.updatedAt,
                ageS: summary.ageS
            )
            self.readAt = initialReadAt
        }
    }

    var displayTitle: String {
        let raw = detail?.title.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return raw.isEmpty ? taskID : raw
    }

    var verificationNotice: String {
        verification?.message ?? DeskPhone.Verification.defaultNotice
    }

    var isWorking: Bool {
        detail?.status == "running"
    }

    var isStoppedWithoutProof: Bool {
        guard let status = detail?.status else { return false }
        let stopped = ["completed", "interrupted", "failed", "idle"].contains(status)
        return stopped && verification?.verified != true
    }

    /// True if cached task data is shown after one or more failed reads.
    var isStale: Bool {
        detail != nil && loadError != nil
    }

    /// Effective age of the task record in seconds at `reference`: `(reference - readAt) + age_s`.
    func taskAgeSeconds(at reference: Date? = nil) -> TimeInterval? {
        DeskPhone.effectiveAgeSeconds(readAt: readAt, ageS: detail?.ageS, now: reference ?? now())
    }

    /// Age of the last successful read itself.
    func readAgeSeconds(at reference: Date? = nil) -> TimeInterval? {
        guard let readAt else { return nil }
        return max(0, (reference ?? now()).timeIntervalSince(readAt))
    }

    func canAnswer(_ item: DeskPhone.PendingItem) -> Bool {
        item.canAnswer && resolutions[item.questionId] == nil && !replyingIDs.contains(item.questionId)
    }

    // MARK: - Read-only refresh (never triggers any write)

    func refresh(full: Bool = false) async {
        guard !loading else { return }
        loading = true
        defer { loading = false }

        let afterCursor = full ? nil : cursor
        do {
            let line = try DeskPhone.line("task", payload: DeskPhone.taskPayload(task: taskID, after: afterCursor))
            let output = try await transport.run(line: line, on: host)
            let reply = try DeskPhone.decode(DeskPhone.TaskReply.self, from: output)
            apply(reply, usedCursor: afterCursor)
            loadError = nil
            consecutiveReadFailures = 0
        } catch let wire as DeskPhone.WireError {
            loadError = wire.localizedDescription
            consecutiveReadFailures += 1
        } catch {
            loadError = SSHSession.calm(SSHSession.message(for: error, host: host), host: host)
            consecutiveReadFailures += 1
        }
    }

    private func apply(_ reply: DeskPhone.TaskReply, usedCursor: Int?) {
        detail = reply.task
        if let facts = reply.facts { self.facts = facts }
        if let verification = reply.verification { self.verification = verification }
        pending = reply.pending ?? []
        cursor = reply.cursor
        readAt = DeskPhone.parseDate(reply.readAt) ?? now()
        truncated = reply.truncated == true
        didReset = reply.reset == true

        if usedCursor == nil || reply.reset == true {
            timeline = reply.recent ?? reply.events ?? []
        } else if let incoming = reply.events, !incoming.isEmpty {
            mergeEvents(incoming)
        }
    }

    private func mergeEvents(_ incoming: [DeskPhone.TaskEvent]) {
        for event in incoming {
            if let seq = event.seq, let existing = timeline.firstIndex(where: { $0.seq == seq }) {
                timeline[existing] = event
            } else if let eid = event.eventId, !eid.isEmpty,
                      let existing = timeline.firstIndex(where: { $0.eventId == eid }) {
                timeline[existing] = event
            } else {
                timeline.append(event)
            }
        }
    }

    // MARK: - Writes (every write has a stable request_id)

    /// Sends a `steer` (changes assignment) or `ask` (question only, queued after active turn).
    @discardableResult
    func send(kind: DeskPhone.SendKind, text rawText: String) async -> DeskPendingWrite? {
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }

        let requestID = makeRequestID()
        let payload = DeskPhone.sendPayload(requestID: requestID, task: taskID, kind: kind, text: text)
        guard let wireLine = try? DeskPhone.line("send", payload: payload) else { return nil }

        let action: DeskPendingWrite.Action = kind == .steer ? .steer(text) : .ask(text)
        let write = DeskPendingWrite(
            id: requestID,
            taskID: taskID,
            workerName: displayTitle,
            action: action,
            verb: "send",
            wireLine: wireLine,
            createdAt: now(),
            state: .savedOnPhone
        )
        writes.insert(write, at: 0)
        guard transport.isOnline else { return writes.first }
        return await dispatchWrite(id: requestID)
    }

    /// Stops the running turn on this task. Keeps task and history intact.
    @discardableResult
    func stop() async -> DeskPendingWrite? {
        let requestID = makeRequestID()
        let payload = DeskPhone.stopPayload(requestID: requestID, task: taskID)
        guard let wireLine = try? DeskPhone.line("stop", payload: payload) else { return nil }

        let write = DeskPendingWrite(
            id: requestID,
            taskID: taskID,
            workerName: displayTitle,
            action: .stop,
            verb: "stop",
            wireLine: wireLine,
            createdAt: now(),
            state: .savedOnPhone
        )
        writes.insert(write, at: 0)
        guard transport.isOnline else { return writes.first }
        return await dispatchWrite(id: requestID)
    }

    /// Answers an approval request once.
    @discardableResult
    func replyApproval(questionID: String, decision: String) async -> DeskPendingWrite? {
        guard resolutions[questionID] == nil, !replyingIDs.contains(questionID) else { return nil }
        let requestID = makeRequestID()
        let payload = DeskPhone.replyApprovalPayload(
            requestID: requestID,
            task: taskID,
            questionID: questionID,
            decision: decision
        )
        let summary = DeskPhone.RecordedChoice.decisionLabel(decision)
        return await enqueueReply(questionID: questionID, requestID: requestID, payload: payload, summary: summary)
    }

    /// Answers a single-part question once.
    @discardableResult
    func replySingleQuestion(questionID: String, answer: DeskPhone.AnswerValue) async -> DeskPendingWrite? {
        guard resolutions[questionID] == nil, !replyingIDs.contains(questionID) else { return nil }
        let requestID = makeRequestID()
        let payload = DeskPhone.replySingleAnswerPayload(
            requestID: requestID,
            task: taskID,
            questionID: questionID,
            answer: answer
        )
        return await enqueueReply(questionID: questionID, requestID: requestID, payload: payload, summary: answer.displayText)
    }

    /// Answers a multi-part question once.
    @discardableResult
    func replyMultiQuestion(questionID: String, answers: [String: DeskPhone.AnswerValue]) async -> DeskPendingWrite? {
        guard resolutions[questionID] == nil, !replyingIDs.contains(questionID), !answers.isEmpty else { return nil }
        let requestID = makeRequestID()
        let payload = DeskPhone.replyMultiAnswersPayload(
            requestID: requestID,
            task: taskID,
            questionID: questionID,
            answers: answers
        )
        let summary = answers.keys.sorted().compactMap { answers[$0]?.displayText }.joined(separator: "; ")
        return await enqueueReply(questionID: questionID, requestID: requestID, payload: payload, summary: summary)
    }

    private func enqueueReply(
        questionID: String,
        requestID: String,
        payload: [String: Any],
        summary: String
    ) async -> DeskPendingWrite? {
        guard let wireLine = try? DeskPhone.line("reply", payload: payload) else { return nil }
        let write = DeskPendingWrite(
            id: requestID,
            taskID: taskID,
            workerName: displayTitle,
            action: .reply(questionID: questionID, summary: summary),
            verb: "reply",
            wireLine: wireLine,
            createdAt: now(),
            state: .savedOnPhone
        )
        writes.insert(write, at: 0)
        guard transport.isOnline else { return writes.first }
        return await dispatchWrite(id: requestID)
    }

    /// Retries a saved or uncertain write using the exact original `request_id` and payload.
    @discardableResult
    func retryWrite(id requestID: String) async -> DeskPendingWrite? {
        guard let index = writes.firstIndex(where: { $0.id == requestID }) else { return nil }
        guard writes[index].state.canRetry else { return writes[index] }
        guard transport.isOnline else {
            // Stay in current state (.savedOnPhone stays saved; .checkingArrival stays checking).
            return writes[index]
        }
        return await dispatchWrite(id: requestID)
    }

    /// Cancels a write that has never left the phone (`.savedOnPhone` only).
    func cancelSavedWrite(id requestID: String) {
        guard let index = writes.firstIndex(where: { $0.id == requestID }),
              writes[index].state == .savedOnPhone else { return }
        writes.remove(at: index)
    }

    private func dispatchWrite(id requestID: String) async -> DeskPendingWrite? {
        guard let index = writes.firstIndex(where: { $0.id == requestID }) else { return nil }
        let write = writes[index]

        var replyQuestionID: String?
        if case .reply(let qid, _) = write.action {
            guard resolutions[qid] == nil else { return write }
            replyQuestionID = qid
            replyingIDs.insert(qid)
        }
        defer {
            if let qid = replyQuestionID { replyingIDs.remove(qid) }
        }

        // Mark checking before awaiting transport so a drop leaves the write in .checkingArrival.
        updateWriteState(id: requestID, to: .checkingArrival)

        do {
            let output = try await transport.run(line: write.wireLine, on: host)
            switch write.verb {
            case "send":
                let reply = try DeskPhone.decode(DeskPhone.SendReply.self, from: output)
                updateWriteState(
                    id: requestID,
                    to: .accepted(
                        workerName: write.workerName,
                        sequence: reply.acceptedSequence,
                        delivery: reply.delivery,
                        recovered: reply.recovered == true
                    )
                )
            case "stop":
                let reply = try DeskPhone.decode(DeskPhone.StopReply.self, from: output)
                updateWriteState(
                    id: requestID,
                    to: .accepted(
                        workerName: write.workerName,
                        sequence: reply.acceptedSequence,
                        delivery: "stop",
                        recovered: reply.recovered == true
                    )
                )
            case "reply":
                let reply = try DeskPhone.decode(DeskPhone.ReplyResult.self, from: output)
                let qid = reply.questionId
                if reply.alreadyAnswered == true {
                    resolutions[qid] = DeskQuestionResolution(
                        questionID: qid,
                        alreadyAnsweredOnOtherDevice: true,
                        recovered: reply.recovered == true,
                        recorded: reply.recorded
                    )
                    updateWriteState(id: requestID, to: .alreadyAnswered(recorded: reply.recorded))
                } else {
                    resolutions[qid] = DeskQuestionResolution(
                        questionID: qid,
                        alreadyAnsweredOnOtherDevice: false,
                        recovered: reply.recovered == true,
                        recorded: reply.recorded
                    )
                    updateWriteState(
                        id: requestID,
                        to: .accepted(
                            workerName: write.workerName,
                            sequence: reply.acceptedSequence,
                            delivery: "reply",
                            recovered: reply.recovered == true
                        )
                    )
                }
            default:
                break
            }
        } catch let wire as DeskPhone.WireError {
            if wire.isUncertain {
                updateWriteState(id: requestID, to: .checkingArrival)
            } else if case .protocolError(let err) = wire {
                updateWriteState(
                    id: requestID,
                    to: .refused(
                        code: err.code,
                        message: err.message,
                        retryable: err.retryable,
                        waitingQuestionIDs: err.questionIDs
                    )
                )
            } else {
                updateWriteState(
                    id: requestID,
                    to: .refused(code: "malformed", message: wire.localizedDescription, retryable: false, waitingQuestionIDs: [])
                )
            }
        } catch {
            // Non-zero exit, dropped SSH, or timeout after sending -> uncertain arrival.
            updateWriteState(id: requestID, to: .checkingArrival)
        }

        return writes.first(where: { $0.id == requestID })
    }

    private func updateWriteState(id requestID: String, to state: DeskWriteState) {
        guard let index = writes.firstIndex(where: { $0.id == requestID }) else { return }
        writes[index].state = state
    }
}

/// Account-scoped store for Kessik Desk projects, tasks (with `after` cursor resumption), and
/// new task creation. Strictly separates read-only refreshes from write operations.
@MainActor
@Observable
final class DeskStore {
    private(set) var hostID: UUID?
    private(set) var projects: [DeskPhone.Project] = []
    private(set) var tasks: [DeskPhone.TaskSummary] = []
    private(set) var tasksCursor: Int?
    private(set) var tasksReadAt: Date?
    private(set) var loaded = false
    private(set) var reading = false
    private(set) var failure: String?
    private(set) var lastReset = false
    private(set) var pendingNewTasks: [DeskPendingWrite] = []

    @ObservationIgnored private let makeTransport: (MacLink?) -> any DeskTransport
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let makeRequestID: () -> String

    init(
        transport: (any DeskTransport)? = nil,
        now: @escaping () -> Date = { .now },
        makeRequestID: @escaping () -> String = { UUID().uuidString.lowercased() }
    ) {
        if let transport {
            self.makeTransport = { _ in transport }
        } else {
            self.makeTransport = { link in
                SSHDeskTransport(link: link ?? MacLink(host: .unset))
            }
        }
        self.now = now
        self.makeRequestID = makeRequestID
    }

    func projectTitle(for projectID: String) -> String? {
        projects.first(where: { $0.id == projectID })?.title
    }

    func reset(for host: Host?) {
        hostID = host?.id
        projects = []
        tasks = []
        tasksCursor = nil
        tasksReadAt = nil
        loaded = false
        reading = false
        failure = nil
        lastReset = false
        pendingNewTasks = []
    }

    func session(for task: DeskPhone.TaskSummary, on host: Host, link: MacLink? = nil) -> DeskTaskSession {
        DeskTaskSession(
            host: host,
            taskID: task.id,
            projectName: projectTitle(for: task.projectId),
            summary: task,
            initialReadAt: tasksReadAt,
            transport: makeTransport(link),
            now: now,
            makeRequestID: makeRequestID
        )
    }

    /// Read-only refresh of Desk projects and tasks. Uses the stored `after` cursor for incremental
    /// updates unless `full` is true or no cursor exists yet. Never invokes a write verb.
    func refresh(host: Host?, link: MacLink? = nil, full: Bool = false) async {
        guard let host else {
            reset(for: nil)
            failure = "Select a Mac in Settings to connect."
            return
        }
        if hostID != host.id { reset(for: host) }
        guard !reading else { return }
        reading = true
        defer { reading = false }

        let transport = makeTransport(link)
        let useCursor = full ? nil : tasksCursor

        do {
            if projects.isEmpty || full {
                let projLine = try DeskPhone.line("projects")
                let projOut = try await transport.run(line: projLine, on: host)
                let projReply = try DeskPhone.decode(DeskPhone.ProjectsReply.self, from: projOut)
                projects = projReply.projects
            }
            let tasksLine = try DeskPhone.line("tasks", payload: DeskPhone.tasksPayload(after: useCursor))
            let tasksOut = try await transport.run(line: tasksLine, on: host)
            let reply = try DeskPhone.decode(DeskPhone.TasksReply.self, from: tasksOut)
            applyTasks(reply, usedCursor: useCursor)
            loaded = true
            failure = nil
        } catch let wire as DeskPhone.WireError {
            failure = wire.localizedDescription
        } catch {
            failure = SSHSession.calm(SSHSession.message(for: error, host: host), host: host)
        }
    }

    private func applyTasks(_ reply: DeskPhone.TasksReply, usedCursor: Int?) {
        let replace = usedCursor == nil || reply.reset == true
        lastReset = reply.reset == true
        if replace {
            tasks = reply.tasks
        } else {
            var byID = Dictionary(uniqueKeysWithValues: tasks.map { ($0.id, $0) })
            var order = tasks.map(\.id)
            for removedID in reply.removed ?? [] {
                byID.removeValue(forKey: removedID)
                order.removeAll { $0 == removedID }
            }
            for updated in reply.tasks {
                if byID[updated.id] == nil { order.append(updated.id) }
                byID[updated.id] = updated
            }
            tasks = order.compactMap { byID[$0] }
        }
        tasksCursor = reply.cursor
        tasksReadAt = DeskPhone.parseDate(reply.readAt) ?? now()
    }

    /// Starts a new Desk task in `project` via `send` with a stable `request_id`.
    @discardableResult
    func createTask(
        on host: Host,
        link: MacLink? = nil,
        project: String,
        text rawText: String,
        title: String? = nil,
        model: DeskPhone.ModelSpec? = nil,
        runtimeMode: DeskPhone.RuntimeMode? = nil
    ) async -> DeskPendingWrite? {
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !project.isEmpty else { return nil }
        let requestID = makeRequestID()
        let payload = DeskPhone.createTaskPayload(
            requestID: requestID,
            project: project,
            text: text,
            title: title,
            model: model,
            runtimeMode: runtimeMode
        )
        guard let wireLine = try? DeskPhone.line("send", payload: payload) else { return nil }
        let projectLabel = projectTitle(for: project) ?? project
        let write = DeskPendingWrite(
            id: requestID,
            taskID: nil,
            workerName: projectLabel,
            action: .newTask(project: project, text: text),
            verb: "send",
            wireLine: wireLine,
            createdAt: now(),
            state: .savedOnPhone
        )
        pendingNewTasks.insert(write, at: 0)
        let transport = makeTransport(link)
        guard transport.isOnline else { return pendingNewTasks.first }
        return await dispatchNewTask(id: requestID, on: host, transport: transport)
    }

    @discardableResult
    func retryNewTask(id requestID: String, on host: Host, link: MacLink? = nil) async -> DeskPendingWrite? {
        guard let index = pendingNewTasks.firstIndex(where: { $0.id == requestID }),
              pendingNewTasks[index].state.canRetry else { return nil }
        let transport = makeTransport(link)
        guard transport.isOnline else { return pendingNewTasks[index] }
        return await dispatchNewTask(id: requestID, on: host, transport: transport)
    }

    func cancelSavedNewTask(id requestID: String) {
        guard let index = pendingNewTasks.firstIndex(where: { $0.id == requestID }),
              pendingNewTasks[index].state == .savedOnPhone else { return }
        pendingNewTasks.remove(at: index)
    }

    private func dispatchNewTask(
        id requestID: String,
        on host: Host,
        transport: any DeskTransport
    ) async -> DeskPendingWrite? {
        guard let index = pendingNewTasks.firstIndex(where: { $0.id == requestID }) else { return nil }
        let write = pendingNewTasks[index]
        pendingNewTasks[index].state = .checkingArrival

        do {
            let output = try await transport.run(line: write.wireLine, on: host)
            let reply = try DeskPhone.decode(DeskPhone.SendReply.self, from: output)
            if let idx = pendingNewTasks.firstIndex(where: { $0.id == requestID }) {
                pendingNewTasks[idx].state = .accepted(
                    workerName: write.workerName,
                    sequence: reply.acceptedSequence,
                    delivery: reply.delivery,
                    recovered: reply.recovered == true
                )
            }
        } catch let wire as DeskPhone.WireError {
            if let idx = pendingNewTasks.firstIndex(where: { $0.id == requestID }) {
                if wire.isUncertain {
                    pendingNewTasks[idx].state = .checkingArrival
                } else if case .protocolError(let err) = wire {
                    pendingNewTasks[idx].state = .refused(
                        code: err.code,
                        message: err.message,
                        retryable: err.retryable,
                        waitingQuestionIDs: err.questionIDs
                    )
                } else {
                    pendingNewTasks[idx].state = .refused(
                        code: "malformed",
                        message: wire.localizedDescription,
                        retryable: false,
                        waitingQuestionIDs: []
                    )
                }
            }
        } catch {
            if let idx = pendingNewTasks.firstIndex(where: { $0.id == requestID }) {
                pendingNewTasks[idx].state = .checkingArrival
            }
        }
        return pendingNewTasks.first(where: { $0.id == requestID })
    }
}
