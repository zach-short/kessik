import Foundation
import NIOCore
import NIOPosix
import Observation

/// Specific reason Kessik Desk on the Mac could not be reached, avoiding generic connection errors.
enum DeskUnreachableReason: String, Codable, Equatable {
    case phoneOffline
    case macUnreachable
    case deskNotRunning
    case needsLogin

    var symbol: String {
        switch self {
        case .phoneOffline: "wifi.slash"
        case .macUnreachable: "desktopcomputer.trianglebadge.exclamationmark"
        case .deskNotRunning: "macwindow.badge.plus"
        case .needsLogin: "lock.fill"
        }
    }

    func headline(hostName: String) -> String {
        let name = hostName.trimmingCharacters(in: .whitespacesAndNewlines)
        let label = name.isEmpty ? "Your Mac" : name
        switch self {
        case .phoneOffline:
            return "This phone is offline"
        case .macUnreachable:
            return "\(label) is unreachable"
        case .deskNotRunning:
            return "Kessik Desk is not running on \(label)"
        case .needsLogin:
            return "\(label) needs a login"
        }
    }

    func message(hostName: String) -> String {
        let name = hostName.trimmingCharacters(in: .whitespacesAndNewlines)
        let label = name.isEmpty ? "your Mac" : name
        switch self {
        case .phoneOffline:
            return "Connect to Wi-Fi or cellular to reach \(label), or queue this for reconnect so it sends automatically once online."
        case .macUnreachable:
            return "Could not reach \(label). It may be asleep, offline, or off Tailscale. Queue this for reconnect to send automatically when \(label) answers."
        case .deskNotRunning:
            return "Open Kessik Desk on \(label), or queue this for reconnect to send once Kessik Desk is running."
        case .needsLogin:
            return "Log in to \(label) in Sessions, or queue this for reconnect to send after signing in."
        }
    }

    func readMessage(hostName: String) -> String {
        let name = hostName.trimmingCharacters(in: .whitespacesAndNewlines)
        let label = name.isEmpty ? "your Mac" : name
        switch self {
        case .phoneOffline:
            return "This phone is offline. Connect to Wi-Fi or cellular to reach \(label)."
        case .macUnreachable:
            return "\(label) is unreachable right now. It may be asleep, offline, or off Tailscale."
        case .deskNotRunning:
            return "Kessik Desk is not running on \(label). Open Kessik Desk on your Mac to resume updates."
        case .needsLogin:
            return "Log in to \(label) in Sessions to read tasks from Kessik Desk."
        }
    }

    static func classify(_ error: Error, isOnline: Bool) -> DeskUnreachableReason? {
        if !isOnline { return .phoneOffline }
        if case let DeskTransportError.unreachableBeforeSend(reason) = error {
            return reason
        }
        if case let DeskPhone.WireError.protocolError(proto) = error, proto.isNotRunning {
            return .deskNotRunning
        }
        if error is MacLink.NeedsLogin { return .needsLogin }
        if error is MacLink.NotConnected
            || error is TimedOut
            || error is ConnectionLost
            || error is NIOConnectionError
            || error is ChannelError
            || error is IOError {
            return .macUnreachable
        }
        let desc = String(describing: error)
        if desc.contains("connectionRefused")
            || desc.contains("Connection refused")
            || desc.contains("timedOut")
            || desc.contains("unreachable")
            || desc.contains("NXDOMAIN")
            || desc.contains("nodename nor servname")
            || desc.contains("unknownHost") {
            return .macUnreachable
        }
        return nil
    }
}

/// Transport-level failure raised before any command leaves the phone for `kessik-phone`.
enum DeskTransportError: Error, LocalizedError, Equatable {
    case unreachableBeforeSend(DeskUnreachableReason)

    var errorDescription: String? {
        switch self {
        case .unreachableBeforeSend(let reason):
            return reason.readMessage(hostName: "your Mac")
        }
    }
}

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
        guard isOnline else { throw DeskTransportError.unreachableBeforeSend(.phoneOffline) }
        if !link.host.sameLogin(as: host) || link.host.jump != host.jump {
            link.use(host)
        }
        do {
            _ = try await link.ensureConnected()
        } catch {
            let reason = DeskUnreachableReason.classify(error, isOnline: isOnline) ?? .macUnreachable
            throw DeskTransportError.unreachableBeforeSend(reason)
        }
        let cmd = try DeskPhone.command(line, program: host.customDeskProgram)
        return try await link.runStdout(cmd)
    }
}

/// Observable delivery state of a single Desk write (`send`, `reply`, `stop`, or new task),
/// matching the product experience states.
enum DeskWriteState: Codable, Equatable {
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

    /// True until the Mac confirms or permanently refuses the write.
    var isWaitingToSend: Bool {
        switch self {
        case .savedOnPhone, .checkingArrival: true
        case .accepted, .alreadyAnswered, .refused: false
        }
    }

    /// Shown on queued or unconfirmed writes until the Mac confirms them.
    var waitingLabel: String? {
        isWaitingToSend ? "Waiting to send" : nil
    }

    /// True once the Mac confirmed receipt (either accepted or already answered elsewhere).
    var isConfirmedByMac: Bool {
        switch self {
        case .accepted, .alreadyAnswered: true
        case .savedOnPhone, .checkingArrival, .refused: false
        }
    }

    var detail: String {
        switch self {
        case .savedOnPhone:
            return "Waiting to send when your Mac is reachable, or cancel."
        case .checkingArrival:
            return "Waiting to send — checking whether it arrived. Retry resends the same request ID so it cannot run twice."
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
struct DeskPendingWrite: Identifiable, Codable, Equatable {
    enum Action: Codable, Equatable {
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
    /// Whether this unsent write should be flushed automatically once the Mac is reachable again.
    var queuedForReconnect: Bool = true
    /// Specific reason the Mac could not be reached when this write was saved.
    var unreachableReason: DeskUnreachableReason? = nil

    /// True when the write could not reach the Mac before sending and awaits the person's choice
    /// to queue for reconnect, retry now, or cancel.
    var needsQueueChoice: Bool {
        state == .savedOnPhone && !queuedForReconnect
    }

    /// Waiting-to-send badge text: shown once queued or checking arrival until Mac confirms.
    var displayWaitingLabel: String? {
        guard state.isWaitingToSend else { return nil }
        return queuedForReconnect || state == .checkingArrival ? "Waiting to send" : nil
    }
}

/// Persists unsent Desk writes (steers, asks, replies, stops, and new tasks) per host in a
/// backup-excluded, file-protected JSON file under Application Support/DeskOutbox so writes
/// survive app termination and flush on reconnect using their original `request_id`.
struct DeskWriteOutboxStore: Sendable {
    let directory: URL
    var write: @Sendable (Data, URL, Data.WritingOptions) throws -> Void = { try $0.write(to: $1, options: $2) }

    static let writeOptions: Data.WritingOptions = [.atomic, .completeFileProtection]
    static let protection = FileProtectionType.complete
    static let onPhone = DeskWriteOutboxStore(
        directory: URL.applicationSupportDirectory.appending(path: "DeskOutbox", directoryHint: .isDirectory)
    )

    private struct File: Codable {
        var hostID: UUID
        var writes: [DeskPendingWrite]
    }

    func url(for hostID: UUID) -> URL {
        directory.appending(path: "\(hostID.uuidString).json")
    }

    func load(hostID: UUID) -> [DeskPendingWrite] {
        let fileURL = url(for: hostID)
        guard FileManager.default.fileExists(atPath: fileURL.path),
              let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode(File.self, from: data),
              decoded.hostID == hostID else {
            return []
        }
        return decoded.writes.filter { $0.state.isWaitingToSend }
    }

    func load(hostID: UUID, taskID: String?) -> [DeskPendingWrite] {
        load(hostID: hostID).filter { $0.taskID == taskID }
    }

    func save(_ writes: [DeskPendingWrite], for hostID: UUID) {
        let unsent = writes.filter { $0.state.isWaitingToSend }
        let fileURL = url(for: hostID)
        guard !unsent.isEmpty else {
            try? FileManager.default.removeItem(at: fileURL)
            return
        }
        do {
            try FileManager.default.createDirectory(
                at: directory,
                withIntermediateDirectories: true,
                attributes: [.protectionKey: Self.protection]
            )
            var folder = directory
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try folder.setResourceValues(values)
            let data = try JSONEncoder().encode(File(hostID: hostID, writes: unsent))
            try write(data, fileURL, Self.writeOptions)
            var savedFile = fileURL
            try savedFile.setResourceValues(values)
        } catch {
            // Keep in memory if the phone is locked or out of space.
        }
    }

    func upsert(_ entry: DeskPendingWrite, for hostID: UUID) {
        var existing = load(hostID: hostID)
        if entry.state.isWaitingToSend {
            if let idx = existing.firstIndex(where: { $0.id == entry.id }) {
                existing[idx] = entry
            } else {
                existing.insert(entry, at: 0)
            }
        } else {
            existing.removeAll { $0.id == entry.id }
        }
        save(existing, for: hostID)
    }

    func remove(id requestID: String, for hostID: UUID) {
        var existing = load(hostID: hostID)
        let before = existing.count
        existing.removeAll { $0.id == requestID }
        if existing.count != before {
            save(existing, for: hostID)
        }
    }

    func removeHosts(keeping hostIDs: Set<UUID>) {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        for name in names {
            guard name.hasSuffix(".json") else { continue }
            let stem = String(name.dropLast(5))
            guard let id = UUID(uuidString: stem), !hostIDs.contains(id) else { continue }
            try? FileManager.default.removeItem(at: directory.appending(path: name))
        }
    }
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
    private(set) var unreachableReason: DeskUnreachableReason?
    private(set) var consecutiveReadFailures = 0

    /// Resolved questions keyed by `question_id`. Any question here has its controls disabled.
    private(set) var resolutions: [String: DeskQuestionResolution] = [:]
    /// Questions currently submitting a reply (prevents double-tap sends).
    private(set) var replyingIDs: Set<String> = []
    /// Writes sent or saved from this task screen (newest first).
    private(set) var writes: [DeskPendingWrite] = []

    @ObservationIgnored private let transport: any DeskTransport
    @ObservationIgnored private let outbox: DeskWriteOutboxStore?
    @ObservationIgnored private let onOutboxChange: (() -> Void)?
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let makeRequestID: () -> String
    @ObservationIgnored private var inFlightWriteIDs: Set<String> = []

    init(
        host: Host,
        taskID: String,
        projectName: String? = nil,
        summary: DeskPhone.TaskSummary? = nil,
        initialReadAt: Date? = nil,
        transport: any DeskTransport,
        outbox: DeskWriteOutboxStore? = nil,
        onOutboxChange: (() -> Void)? = nil,
        now: @escaping () -> Date = { .now },
        makeRequestID: @escaping () -> String = { UUID().uuidString.lowercased() }
    ) {
        self.host = host
        self.taskID = taskID
        self.projectName = projectName
        self.transport = transport
        self.outbox = outbox
        self.onOutboxChange = onOutboxChange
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
        if let outbox {
            self.writes = outbox.load(hostID: host.id, taskID: taskID)
        }
    }

    var hostDisplayName: String {
        let trimmed = host.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "your Mac" : trimmed
    }

    /// Active unreachability reason, prioritizing phone offline status over cached errors.
    var activeUnreachableReason: DeskUnreachableReason? {
        if !transport.isOnline { return .phoneOffline }
        return unreachableReason
    }

    var isUnreachable: Bool { activeUnreachableReason != nil }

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

    /// Returns an unconfirmed queued reply write for `questionID`, if one exists.
    func pendingReplyWrite(for questionID: String) -> DeskPendingWrite? {
        writes.first { write in
            guard write.state.isWaitingToSend else { return false }
            if case .reply(let qid, _) = write.action { return qid == questionID }
            return false
        }
    }

    var hasQueuedWrites: Bool {
        writes.contains { $0.state.isWaitingToSend && $0.queuedForReconnect }
    }

    func canAnswer(_ item: DeskPhone.PendingItem) -> Bool {
        item.canAnswer
            && resolutions[item.questionId] == nil
            && !replyingIDs.contains(item.questionId)
            && pendingReplyWrite(for: item.questionId) == nil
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
            unreachableReason = nil
            consecutiveReadFailures = 0
        } catch let wire as DeskPhone.WireError {
            if let reason = DeskUnreachableReason.classify(wire, isOnline: transport.isOnline) {
                unreachableReason = reason
                loadError = reason.readMessage(hostName: hostDisplayName)
            } else {
                unreachableReason = nil
                loadError = wire.localizedDescription
            }
            consecutiveReadFailures += 1
        } catch {
            if let reason = DeskUnreachableReason.classify(error, isOnline: transport.isOnline) {
                unreachableReason = reason
                loadError = reason.readMessage(hostName: hostDisplayName)
            } else {
                unreachableReason = nil
                loadError = SSHSession.calm(SSHSession.message(for: error, host: host), host: host)
            }
            consecutiveReadFailures += 1
        }
    }

    /// Refreshes this task immediately on foreground entry and then on a sensible interval while
    /// in the foreground, always using the existing `after` cursor (`full: false`). Stops when
    /// leaving the foreground or cancelled — never refreshes in the background and never writes.
    func runForegroundRefreshLoop(
        isForeground: @escaping @MainActor () -> Bool,
        sleep: @escaping (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) async {
        guard !Task.isCancelled, isForeground() else { return }
        await refresh(full: false)
        while !Task.isCancelled, isForeground() {
            let interval = DeskRefreshPolicy.openTaskInterval(
                isWorking: isWorking,
                hasPending: !pending.isEmpty
            )
            do {
                try await sleep(interval)
            } catch {
                break
            }
            guard !Task.isCancelled, isForeground() else { break }
            await refresh(full: false)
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
        let offline = !transport.isOnline
        let write = DeskPendingWrite(
            id: requestID,
            taskID: taskID,
            workerName: displayTitle,
            action: action,
            verb: "send",
            wireLine: wireLine,
            createdAt: now(),
            state: .savedOnPhone,
            queuedForReconnect: true,
            unreachableReason: offline ? .phoneOffline : nil
        )
        writes.insert(write, at: 0)
        persistWrite(write)
        guard !offline else { return writes.first }
        return await dispatchWrite(id: requestID, wasQueuedForReconnect: false)
    }

    /// Explicitly queues a steer or ask to send automatically when the Mac is reachable again,
    /// without making a failing network call while the Mac is known to be unreachable.
    @discardableResult
    func queueSendForReconnect(kind: DeskPhone.SendKind, text rawText: String) -> DeskPendingWrite? {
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
            state: .savedOnPhone,
            queuedForReconnect: true,
            unreachableReason: activeUnreachableReason ?? .macUnreachable
        )
        writes.insert(write, at: 0)
        persistWrite(write)
        return writes.first
    }

    /// Confirms the "Queue for reconnect" choice on a saved write whose Mac was unreachable.
    func queueForReconnect(id requestID: String) {
        guard let index = writes.firstIndex(where: { $0.id == requestID }),
              writes[index].state == .savedOnPhone else { return }
        writes[index].queuedForReconnect = true
        persistWrite(writes[index])
    }

    /// Stops the running turn on this task. Keeps task and history intact.
    @discardableResult
    func stop() async -> DeskPendingWrite? {
        let requestID = makeRequestID()
        let payload = DeskPhone.stopPayload(requestID: requestID, task: taskID)
        guard let wireLine = try? DeskPhone.line("stop", payload: payload) else { return nil }

        let offline = !transport.isOnline
        let write = DeskPendingWrite(
            id: requestID,
            taskID: taskID,
            workerName: displayTitle,
            action: .stop,
            verb: "stop",
            wireLine: wireLine,
            createdAt: now(),
            state: .savedOnPhone,
            queuedForReconnect: true,
            unreachableReason: offline ? .phoneOffline : nil
        )
        writes.insert(write, at: 0)
        persistWrite(write)
        guard !offline else { return writes.first }
        return await dispatchWrite(id: requestID, wasQueuedForReconnect: false)
    }

    /// Answers an approval request once.
    @discardableResult
    func replyApproval(questionID: String, decision: String) async -> DeskPendingWrite? {
        guard resolutions[questionID] == nil,
              !replyingIDs.contains(questionID),
              pendingReplyWrite(for: questionID) == nil else { return nil }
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
        guard resolutions[questionID] == nil,
              !replyingIDs.contains(questionID),
              pendingReplyWrite(for: questionID) == nil else { return nil }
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
        guard resolutions[questionID] == nil,
              !replyingIDs.contains(questionID),
              pendingReplyWrite(for: questionID) == nil,
              !answers.isEmpty else { return nil }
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
        let offline = !transport.isOnline
        let write = DeskPendingWrite(
            id: requestID,
            taskID: taskID,
            workerName: displayTitle,
            action: .reply(questionID: questionID, summary: summary),
            verb: "reply",
            wireLine: wireLine,
            createdAt: now(),
            state: .savedOnPhone,
            queuedForReconnect: true,
            unreachableReason: offline ? .phoneOffline : nil
        )
        writes.insert(write, at: 0)
        persistWrite(write)
        guard !offline else { return writes.first }
        return await dispatchWrite(id: requestID, wasQueuedForReconnect: false)
    }

    /// Retries a saved or uncertain write using the exact original `request_id` and payload.
    @discardableResult
    func retryWrite(id requestID: String) async -> DeskPendingWrite? {
        guard let index = writes.firstIndex(where: { $0.id == requestID }) else { return nil }
        guard writes[index].state.canRetry else { return writes[index] }
        guard !inFlightWriteIDs.contains(requestID) else { return writes[index] }
        guard transport.isOnline else {
            // Stay in current state (.savedOnPhone stays saved; .checkingArrival stays checking).
            return writes[index]
        }
        return await dispatchWrite(id: requestID, wasQueuedForReconnect: writes[index].queuedForReconnect)
    }

    /// Flushes all persisted/queued writes for this task in chronological order once reachable.
    /// Keeps every original `request_id` and never sends an already-confirmed or in-flight write.
    @discardableResult
    func flushQueuedWrites() async -> [DeskPendingWrite] {
        guard transport.isOnline else { return [] }
        let candidates = writes.reversed().filter {
            $0.state.isWaitingToSend && $0.queuedForReconnect && !inFlightWriteIDs.contains($0.id)
        }
        var results: [DeskPendingWrite] = []
        for write in candidates {
            guard transport.isOnline else { break }
            if let updated = await retryWrite(id: write.id) {
                results.append(updated)
                if updated.state.isWaitingToSend {
                    // Connection is still unavailable; wait for next reconnect.
                    break
                }
            }
        }
        return results
    }

    /// Cancels a write that has never left the phone (`.savedOnPhone` only).
    func cancelSavedWrite(id requestID: String) {
        guard let index = writes.firstIndex(where: { $0.id == requestID }),
              writes[index].state == .savedOnPhone else { return }
        writes.remove(at: index)
        outbox?.remove(id: requestID, for: host.id)
        onOutboxChange?()
    }

    private func dispatchWrite(id requestID: String, wasQueuedForReconnect: Bool = true) async -> DeskPendingWrite? {
        guard let index = writes.firstIndex(where: { $0.id == requestID }) else { return nil }
        let write = writes[index]
        guard write.state.canRetry, !inFlightWriteIDs.contains(requestID) else { return write }
        inFlightWriteIDs.insert(requestID)
        defer { inFlightWriteIDs.remove(requestID) }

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
            unreachableReason = nil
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
        } catch let transportError as DeskTransportError {
            if case .unreachableBeforeSend(let reason) = transportError {
                unreachableReason = reason
                markUnreachableBeforeSend(id: requestID, reason: reason, keepQueued: wasQueuedForReconnect)
            }
        } catch let wire as DeskPhone.WireError {
            if wire.isUncertain {
                updateWriteState(id: requestID, to: .checkingArrival)
            } else if case .protocolError(let err) = wire, err.isNotRunning {
                unreachableReason = .deskNotRunning
                markUnreachableBeforeSend(id: requestID, reason: .deskNotRunning, keepQueued: wasQueuedForReconnect)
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

    private func markUnreachableBeforeSend(id requestID: String, reason: DeskUnreachableReason, keepQueued: Bool) {
        guard let index = writes.firstIndex(where: { $0.id == requestID }) else { return }
        writes[index].state = .savedOnPhone
        writes[index].unreachableReason = reason
        writes[index].queuedForReconnect = keepQueued
        persistWrite(writes[index])
    }

    private func updateWriteState(id requestID: String, to state: DeskWriteState) {
        guard let index = writes.firstIndex(where: { $0.id == requestID }) else { return }
        writes[index].state = state
        if state.isConfirmedByMac {
            writes[index].unreachableReason = nil
        }
        persistWrite(writes[index])
    }

    private func persistWrite(_ write: DeskPendingWrite) {
        outbox?.upsert(write, for: host.id)
        onOutboxChange?()
    }

    /// Applies an external flush result (e.g., from `DeskStore.flushQueuedWrites`) to this open session.
    func applyExternalWriteUpdate(_ updated: DeskPendingWrite, resolution: DeskQuestionResolution? = nil) {
        if let resolution {
            resolutions[resolution.questionID] = resolution
        }
        if let index = writes.firstIndex(where: { $0.id == updated.id }) {
            writes[index] = updated
        } else {
            writes.insert(updated, at: 0)
        }
    }
}

/// Account-scoped store for Kessik Desk projects, tasks (with `after` cursor resumption), and
/// new task creation. Strictly separates read-only refreshes from write operations.
@MainActor
@Observable
final class DeskStore {
    private final class WeakSession {
        weak var value: DeskTaskSession?
        init(_ value: DeskTaskSession) { self.value = value }
    }

    private(set) var hostID: UUID?
    private(set) var projects: [DeskPhone.Project] = []
    private(set) var tasks: [DeskPhone.TaskSummary] = []
    private(set) var tasksCursor: Int?
    private(set) var tasksReadAt: Date?
    private(set) var loaded = false
    private(set) var reading = false
    private(set) var failure: String?
    private(set) var unreachableReason: DeskUnreachableReason?
    private(set) var lastReset = false
    private(set) var pendingNewTasks: [DeskPendingWrite] = []
    /// Persisted unsent writes targeting existing tasks (steers, asks, replies, stops) for `hostID`.
    private(set) var queuedTaskWrites: [DeskPendingWrite] = []

    @ObservationIgnored private let makeTransport: (MacLink?) -> any DeskTransport
    @ObservationIgnored let outbox: DeskWriteOutboxStore?
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let makeRequestID: () -> String
    @ObservationIgnored private var inFlightWriteIDs: Set<String> = []
    @ObservationIgnored private var openSessions: [String: WeakSession] = [:]

    init(
        transport: (any DeskTransport)? = nil,
        outbox: DeskWriteOutboxStore? = nil,
        now: @escaping () -> Date = { .now },
        makeRequestID: @escaping () -> String = { UUID().uuidString.lowercased() }
    ) {
        if let transport {
            self.makeTransport = { _ in transport }
            self.outbox = outbox
        } else {
            self.makeTransport = { link in
                SSHDeskTransport(link: link ?? MacLink(host: .unset))
            }
            self.outbox = outbox ?? .onPhone
        }
        self.now = now
        self.makeRequestID = makeRequestID
    }

    func projectTitle(for projectID: String) -> String? {
        projects.first(where: { $0.id == projectID })?.title
    }

    /// Persisted unsent writes waiting to send for a specific task.
    func waitingWrites(for taskID: String) -> [DeskPendingWrite] {
        queuedTaskWrites.filter { $0.taskID == taskID && $0.state.isWaitingToSend }
    }

    /// Total count of persisted unsent writes across all tasks and new tasks for the active host.
    var totalWaitingWriteCount: Int {
        pendingNewTasks.filter { $0.state.isWaitingToSend }.count
            + queuedTaskWrites.filter { $0.state.isWaitingToSend }.count
    }

    /// True if any persisted write for the active host is queued to send on reconnect.
    var hasQueuedWrites: Bool {
        pendingNewTasks.contains { $0.state.isWaitingToSend && $0.queuedForReconnect }
            || queuedTaskWrites.contains { $0.state.isWaitingToSend && $0.queuedForReconnect }
    }

    /// Reloads persisted unsent writes for `host` from disk (e.g., on app launch or host switch).
    func reloadOutbox(for hostID: UUID?) {
        guard let hostID, let outbox else {
            queuedTaskWrites = []
            return
        }
        let persisted = outbox.load(hostID: hostID)
        queuedTaskWrites = persisted.filter { $0.taskID != nil }
        let persistedNew = persisted.filter { $0.taskID == nil }
        let persistedIDs = Set(persistedNew.map(\.id))
        let inMemorySettled = pendingNewTasks.filter { !$0.state.isWaitingToSend && !persistedIDs.contains($0.id) }
        pendingNewTasks = persistedNew + inMemorySettled
    }

    func removeOutbox(keepingMacs macs: Set<UUID>) {
        outbox?.removeHosts(keeping: macs)
        if let hostID, !macs.contains(hostID) {
            reset(for: nil)
        }
    }

    /// Active unreachability reason for the current Desk host, checking phone connectivity first.
    var activeUnreachableReason: DeskUnreachableReason? {
        if !makeTransport(nil).isOnline { return .phoneOffline }
        return unreachableReason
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
        unreachableReason = nil
        lastReset = false
        pendingNewTasks = []
        queuedTaskWrites = []
        openSessions = [:]
        reloadOutbox(for: host?.id)
    }

    func session(for task: DeskPhone.TaskSummary, on host: Host, link: MacLink? = nil) -> DeskTaskSession {
        if hostID != host.id {
            reloadOutbox(for: host.id)
        }
        let key = "\(host.id.uuidString)::\(task.id)"
        let session = DeskTaskSession(
            host: host,
            taskID: task.id,
            projectName: projectTitle(for: task.projectId),
            summary: task,
            initialReadAt: tasksReadAt,
            transport: makeTransport(link),
            outbox: outbox,
            onOutboxChange: { [weak self] in
                guard let self else { return }
                self.reloadOutbox(for: self.hostID ?? host.id)
            },
            now: now,
            makeRequestID: makeRequestID
        )
        openSessions[key] = WeakSession(session)
        return session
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
            unreachableReason = nil
        } catch let wire as DeskPhone.WireError {
            let name = host.name.isEmpty ? "your Mac" : host.name
            if let reason = DeskUnreachableReason.classify(wire, isOnline: transport.isOnline) {
                unreachableReason = reason
                failure = reason.readMessage(hostName: name)
            } else {
                unreachableReason = nil
                failure = wire.localizedDescription
            }
        } catch {
            let name = host.name.isEmpty ? "your Mac" : host.name
            if let reason = DeskUnreachableReason.classify(error, isOnline: transport.isOnline) {
                unreachableReason = reason
                failure = reason.readMessage(hostName: name)
            } else {
                unreachableReason = nil
                failure = SSHSession.calm(SSHSession.message(for: error, host: host), host: host)
            }
        }
    }

    /// Refreshes the Desk task list immediately on foreground entry and then on a sensible interval
    /// while in the foreground, using the existing `after` cursor (`full: false`). Stops immediately
    /// when leaving the foreground or cancelled — never refreshes in the background.
    func runForegroundRefreshLoop(
        host: Host,
        link: MacLink? = nil,
        isForeground: @escaping @MainActor () -> Bool,
        sleep: @escaping (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) async {
        guard host.isDesk, !Task.isCancelled, isForeground() else { return }
        await refresh(host: host, link: link, full: false)
        while !Task.isCancelled, isForeground() {
            let interval = DeskRefreshPolicy.taskListInterval(tasks: tasks)
            do {
                try await sleep(interval)
            } catch {
                break
            }
            guard !Task.isCancelled, isForeground() else { break }
            await refresh(host: host, link: link, full: false)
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
        let transport = makeTransport(link)
        let offline = !transport.isOnline
        let write = DeskPendingWrite(
            id: requestID,
            taskID: nil,
            workerName: projectLabel,
            action: .newTask(project: project, text: text),
            verb: "send",
            wireLine: wireLine,
            createdAt: now(),
            state: .savedOnPhone,
            queuedForReconnect: true,
            unreachableReason: offline ? .phoneOffline : nil
        )
        if hostID != host.id { reset(for: host) }
        pendingNewTasks.insert(write, at: 0)
        outbox?.upsert(write, for: host.id)
        guard !offline else { return pendingNewTasks.first }
        return await dispatchNewTask(id: requestID, on: host, transport: transport, wasQueuedForReconnect: false)
    }

    /// Explicitly queues a new Desk task to send automatically when `host` is reachable again.
    @discardableResult
    func queueNewTaskForReconnect(
        on host: Host,
        project: String,
        text rawText: String,
        title: String? = nil,
        model: DeskPhone.ModelSpec? = nil,
        runtimeMode: DeskPhone.RuntimeMode? = nil
    ) -> DeskPendingWrite? {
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
            state: .savedOnPhone,
            queuedForReconnect: true,
            unreachableReason: activeUnreachableReason ?? .macUnreachable
        )
        if hostID != host.id { reset(for: host) }
        pendingNewTasks.insert(write, at: 0)
        outbox?.upsert(write, for: host.id)
        return pendingNewTasks.first
    }

    /// Confirms the "Queue for reconnect" choice for an existing saved new-task write.
    func queuePendingNewTaskForReconnect(id requestID: String) {
        guard let index = pendingNewTasks.firstIndex(where: { $0.id == requestID }),
              pendingNewTasks[index].state == .savedOnPhone else { return }
        pendingNewTasks[index].queuedForReconnect = true
        if let hostID {
            outbox?.upsert(pendingNewTasks[index], for: hostID)
        }
    }

    @discardableResult
    func retryNewTask(id requestID: String, on host: Host, link: MacLink? = nil) async -> DeskPendingWrite? {
        guard let index = pendingNewTasks.firstIndex(where: { $0.id == requestID }),
              pendingNewTasks[index].state.canRetry,
              !inFlightWriteIDs.contains(requestID) else { return nil }
        let transport = makeTransport(link)
        guard transport.isOnline else { return pendingNewTasks[index] }
        return await dispatchNewTask(
            id: requestID,
            on: host,
            transport: transport,
            wasQueuedForReconnect: pendingNewTasks[index].queuedForReconnect
        )
    }

    func cancelSavedNewTask(id requestID: String) {
        guard let index = pendingNewTasks.firstIndex(where: { $0.id == requestID }),
              pendingNewTasks[index].state == .savedOnPhone else { return }
        pendingNewTasks.remove(at: index)
        if let hostID {
            outbox?.remove(id: requestID, for: hostID)
        }
    }

    /// Flushes all persisted unsent writes (steers, asks, replies, stops, and new tasks) for `host`
    /// in chronological order once reachable. Keeps every original `request_id` and never sends one twice.
    @discardableResult
    func flushQueuedWrites(on host: Host, link: MacLink? = nil) async -> [DeskPendingWrite] {
        guard host.isDesk else { return [] }
        if hostID != host.id {
            hostID = host.id
        }
        reloadOutbox(for: host.id)
        let transport = makeTransport(link)
        guard transport.isOnline else { return [] }

        let allWaiting: [DeskPendingWrite]
        if let outbox {
            allWaiting = outbox.load(hostID: host.id)
        } else {
            allWaiting = pendingNewTasks + queuedTaskWrites
        }
        let queued = allWaiting.reversed().filter {
            $0.state.isWaitingToSend && $0.queuedForReconnect && !inFlightWriteIDs.contains($0.id)
        }
        var results: [DeskPendingWrite] = []
        for write in queued {
            guard transport.isOnline else { break }
            if write.taskID == nil {
                if let updated = await dispatchNewTask(id: write.id, on: host, transport: transport) {
                    results.append(updated)
                    if updated.state.isWaitingToSend { break }
                }
            } else if let taskID = write.taskID,
                      let session = openSessions["\(host.id.uuidString)::\(taskID)"]?.value {
                if let updated = await session.retryWrite(id: write.id) {
                    results.append(updated)
                    if updated.state.isWaitingToSend { break }
                }
            } else {
                if let updated = await dispatchPersistedTaskWrite(write, on: host, transport: transport) {
                    results.append(updated)
                    if updated.state.isWaitingToSend { break }
                }
            }
        }
        reloadOutbox(for: host.id)
        return results
    }

    private func dispatchPersistedTaskWrite(
        _ original: DeskPendingWrite,
        on host: Host,
        transport: any DeskTransport
    ) async -> DeskPendingWrite? {
        guard original.state.canRetry, !inFlightWriteIDs.contains(original.id) else { return original }
        inFlightWriteIDs.insert(original.id)
        defer { inFlightWriteIDs.remove(original.id) }

        var write = original
        write.state = .checkingArrival
        outbox?.upsert(write, for: host.id)

        var resolution: DeskQuestionResolution?
        do {
            let output = try await transport.run(line: write.wireLine, on: host)
            switch write.verb {
            case "send":
                let reply = try DeskPhone.decode(DeskPhone.SendReply.self, from: output)
                write.state = .accepted(
                    workerName: write.workerName,
                    sequence: reply.acceptedSequence,
                    delivery: reply.delivery,
                    recovered: reply.recovered == true
                )
            case "stop":
                let reply = try DeskPhone.decode(DeskPhone.StopReply.self, from: output)
                write.state = .accepted(
                    workerName: write.workerName,
                    sequence: reply.acceptedSequence,
                    delivery: "stop",
                    recovered: reply.recovered == true
                )
            case "reply":
                let reply = try DeskPhone.decode(DeskPhone.ReplyResult.self, from: output)
                let qid = reply.questionId
                if reply.alreadyAnswered == true {
                    resolution = DeskQuestionResolution(
                        questionID: qid,
                        alreadyAnsweredOnOtherDevice: true,
                        recovered: reply.recovered == true,
                        recorded: reply.recorded
                    )
                    write.state = .alreadyAnswered(recorded: reply.recorded)
                } else {
                    resolution = DeskQuestionResolution(
                        questionID: qid,
                        alreadyAnsweredOnOtherDevice: false,
                        recovered: reply.recovered == true,
                        recorded: reply.recorded
                    )
                    write.state = .accepted(
                        workerName: write.workerName,
                        sequence: reply.acceptedSequence,
                        delivery: "reply",
                        recovered: reply.recovered == true
                    )
                }
            default:
                break
            }
        } catch let transportError as DeskTransportError {
            if case .unreachableBeforeSend(let reason) = transportError {
                unreachableReason = reason
                write.state = .savedOnPhone
                write.unreachableReason = reason
                write.queuedForReconnect = original.queuedForReconnect
            }
        } catch let wire as DeskPhone.WireError {
            if wire.isUncertain {
                write.state = .checkingArrival
            } else if case .protocolError(let err) = wire, err.isNotRunning {
                unreachableReason = .deskNotRunning
                write.state = .savedOnPhone
                write.unreachableReason = .deskNotRunning
                write.queuedForReconnect = original.queuedForReconnect
            } else if case .protocolError(let err) = wire {
                write.state = .refused(
                    code: err.code,
                    message: err.message,
                    retryable: err.retryable,
                    waitingQuestionIDs: err.questionIDs
                )
            } else {
                write.state = .refused(
                    code: "malformed",
                    message: wire.localizedDescription,
                    retryable: false,
                    waitingQuestionIDs: []
                )
            }
        } catch {
            write.state = .checkingArrival
        }

        outbox?.upsert(write, for: host.id)
        if let taskID = write.taskID,
           let session = openSessions["\(host.id.uuidString)::\(taskID)"]?.value {
            session.applyExternalWriteUpdate(write, resolution: resolution)
        }
        return write
    }

    private func dispatchNewTask(
        id requestID: String,
        on host: Host,
        transport: any DeskTransport,
        wasQueuedForReconnect: Bool = true
    ) async -> DeskPendingWrite? {
        guard let index = pendingNewTasks.firstIndex(where: { $0.id == requestID }) else { return nil }
        let write = pendingNewTasks[index]
        guard write.state.canRetry, !inFlightWriteIDs.contains(requestID) else { return write }
        inFlightWriteIDs.insert(requestID)
        defer { inFlightWriteIDs.remove(requestID) }

        pendingNewTasks[index].state = .checkingArrival
        outbox?.upsert(pendingNewTasks[index], for: host.id)

        do {
            let output = try await transport.run(line: write.wireLine, on: host)
            unreachableReason = nil
            let reply = try DeskPhone.decode(DeskPhone.SendReply.self, from: output)
            if let idx = pendingNewTasks.firstIndex(where: { $0.id == requestID }) {
                pendingNewTasks[idx].state = .accepted(
                    workerName: write.workerName,
                    sequence: reply.acceptedSequence,
                    delivery: reply.delivery,
                    recovered: reply.recovered == true
                )
                pendingNewTasks[idx].unreachableReason = nil
            }
        } catch let transportError as DeskTransportError {
            if case .unreachableBeforeSend(let reason) = transportError {
                unreachableReason = reason
                if let idx = pendingNewTasks.firstIndex(where: { $0.id == requestID }) {
                    pendingNewTasks[idx].state = .savedOnPhone
                    pendingNewTasks[idx].unreachableReason = reason
                    pendingNewTasks[idx].queuedForReconnect = wasQueuedForReconnect
                }
            }
        } catch let wire as DeskPhone.WireError {
            if let idx = pendingNewTasks.firstIndex(where: { $0.id == requestID }) {
                if wire.isUncertain {
                    pendingNewTasks[idx].state = .checkingArrival
                } else if case .protocolError(let err) = wire, err.isNotRunning {
                    unreachableReason = .deskNotRunning
                    pendingNewTasks[idx].state = .savedOnPhone
                    pendingNewTasks[idx].unreachableReason = .deskNotRunning
                    pendingNewTasks[idx].queuedForReconnect = wasQueuedForReconnect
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
        if let updated = pendingNewTasks.first(where: { $0.id == requestID }) {
            outbox?.upsert(updated, for: host.id)
            return updated
        }
        return nil
    }
}

/// Foreground-only automatic refresh cadence for Kessik Desk tasks and task lists.
enum DeskRefreshPolicy {
    static let openTaskActiveInterval: Duration = .seconds(5)
    static let openTaskIdleInterval: Duration = .seconds(15)
    static let taskListActiveInterval: Duration = .seconds(10)
    static let taskListIdleInterval: Duration = .seconds(30)

    static func openTaskInterval(isWorking: Bool, hasPending: Bool) -> Duration {
        (isWorking || hasPending) ? openTaskActiveInterval : openTaskIdleInterval
    }

    static func taskListInterval(tasks: [DeskPhone.TaskSummary]) -> Duration {
        let hasActive = tasks.contains { $0.isWorking || $0.isWaitingOnYou }
        return hasActive ? taskListActiveInterval : taskListIdleInterval
    }
}

/// Pure, testable selection of active Desk tasks and decisions that need the person for Home
/// (Cove) and compact task lines in Chat (Quiet).
enum DeskTaskSelection {
    /// Active Desk tasks and decisions needing the person for Chat's compact task line list:
    /// waiting decisions first, then running tasks, then failures/stops within the last day.
    static func chatItems(
        tasks: [DeskPhone.TaskSummary],
        projects: [DeskPhone.Project],
        readAt: Date?,
        now: Date = .now
    ) -> [TaskItem] {
        let projectTitles = Dictionary(uniqueKeysWithValues: projects.map { ($0.id, $0.title) })
        let candidates: [(priority: Int, item: TaskItem)] = tasks.compactMap { task in
            let item = TaskItem(desk: task, projectTitle: projectTitles[task.projectId], readAt: readAt)
            if task.isWaitingOnYou {
                return (0, item)
            }
            if task.isWorking {
                return (1, item)
            }
            if task.status == "failed" || task.status == "interrupted" {
                let recent = item.date.map { now.timeIntervalSince($0) < 86_400 } ?? true
                return recent ? (2, item) : nil
            }
            return nil
        }
        return candidates
            .sorted { a, b in
                if a.priority != b.priority { return a.priority < b.priority }
                let da = a.item.date ?? .distantPast
                let db = b.item.date ?? .distantPast
                if da != db { return da > db }
                return a.item.title < b.item.title
            }
            .map(\.item)
    }

    /// Count of Desk tasks currently waiting on a decision from the person.
    static func waitingCount(_ tasks: [DeskPhone.TaskSummary]) -> Int {
        tasks.filter(\.isWaitingOnYou).count
    }
}
