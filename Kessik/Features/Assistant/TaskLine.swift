import SwiftUI

struct TaskLook: Equatable {
    enum State: Equatable {
        case working
        case needsInput
        case yourTurn
        case ready
        case finished
        case failed
        case done
        case note
        case noteDone
    }

    var state: State

    init(state: State) { self.state = state }

    init?(jobStatus: String, lastEvent: String? = nil) {
        switch jobStatus {
        case "approved", "started": state = .working
        case "waiting": state = JobLook.finishedTurn(lastEvent) ? .yourTurn : .needsInput
        case "finished": state = .finished
        case "failed": state = .failed
        default: return nil
        }
    }

    init(noteDone done: Bool) { state = done ? .noteDone : .note }

    init(deskStatus: String, waitingOnYou: Bool, working: Bool) {
        if waitingOnYou {
            state = .needsInput
        } else if working || deskStatus == "running" {
            state = .working
        } else {
            switch deskStatus {
            case "failed": state = .failed
            case "completed": state = .finished
            default: state = .yourTurn
            }
        }
    }

    static func finishedWord(status: String, verified: Bool, reviewed: Bool) -> String? {
        guard status == "finished" else { return nil }
        if reviewed { return verified ? "Test passed" : "Done" }
        return verified ? "Ready for review" : "Finished"
    }

    var canMarkDone: Bool { state == .ready || state == .finished }

    var word: String? {
        switch state {
        case .working: "Working"
        case .needsInput: "Needs input"
        case .yourTurn: "Your turn"
        case .ready: "Ready for review"
        case .finished: "Finished"
        case .failed: "Could not finish"
        case .done: "Done"
        case .note: nil
        case .noteDone: "Done"
        }
    }

    var color: Color {
        switch state {
        case .working, .yourTurn, .finished: Theme.textSecondary
        case .needsInput: Theme.warning
        case .ready: Theme.online
        case .failed: Theme.danger
        case .done, .note, .noteDone: Theme.textTertiary
        }
    }

    var showsInChat: Bool { state == .needsInput || state == .failed }

    var rank: Int {
        switch state {
        case .needsInput: 0
        case .failed: 1
        case .working: 2
        case .yourTurn: 3
        case .note: 4
        case .ready: 5
        case .finished: 6
        case .noteDone: 7
        case .done: 8
        }
    }

    static let titleLimit = 80

    static func title(_ text: String) -> String {
        let line = text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty } ?? ""
        guard line.count > titleLimit else { return line }
        return String(line.prefix(titleLimit)).trimmingCharacters(in: .whitespaces)
    }

    static func age(_ date: Date, now: Date) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(date)))
        switch seconds {
        case ..<60: return "now"
        case ..<3600: return "\(seconds / 60)m"
        case ..<86_400: return "\(seconds / 3600)h"
        default: return "\(seconds / 86_400)d"
        }
    }

    static func eventLine(_ event: String?) -> String? {
        let text = event?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        switch text {
        case "": return nil
        case "started": return "Started"
        case "stop": return "Finished its turn"
        case "needs": return "Waits for your answer"
        case "end": return "The session ended"
        default:
            if text.hasPrefix("start failed") { return "Could not start" }
            return text
        }
    }
}

struct TaskItem: Identifiable, Equatable {
    enum Kind: Hashable {
        case job(Int)
        case note(Int)
        case desk(String)
    }

    var kind: Kind
    var model: String?
    var deskStateWord: String? = nil
    var deskReadAt: Date? = nil
    var deskAgeS: Double? = nil
    var stateWord: String? {
        if let deskStateWord { return deskStateWord }
        if let word = TaskLook.finishedWord(status: status, verified: verified, reviewed: look.state == .done) {
            return word
        }
        return verified && look.state == .done ? "Test passed" : look.word
    }

    var title: String
    var request: String
    var repo: String?
    var status: String
    var look: TaskLook
    var lastEvent: String?
    var updatedAt: String?
    var session: String?
    var workerUpdate: String?
    var verified = false
    var question: TaskQuestion?
    var due: String?
    var seenUpdate: String?

    var id: Kind { kind }

    var ended: Bool { !isNote && !isDesk && (verified || status == "finished" || status == "failed") }

    func seen(_ update: String?) -> TaskItem {
        var copy = self
        copy.seenUpdate = update
        if let update, ended, Self.covers(seen: update, updatedAt: updatedAt) {
            copy.look = TaskLook(state: .done)
        }
        return copy
    }

    func seen(mac: UUID?, defaults: UserDefaults = .standard) -> TaskItem {
        guard let job = jobID else { return self }
        return seen(TaskSeenStore.record(mac: mac, job: job, defaults: defaults)?.seen)
    }

    static func covers(seen: String, updatedAt: String?) -> Bool {
        guard let updatedAt else { return false }
        if seen == updatedAt { return true }
        guard let a = parse(seen), let b = parse(updatedAt) else { return false }
        return a >= b
    }

    var isNote: Bool {
        if case .note = kind { return true }
        return false
    }

    var jobID: Int? {
        if case .job(let id) = kind { return id }
        return nil
    }

    var noteID: Int? {
        if case .note(let id) = kind { return id }
        return nil
    }

    var deskID: String? {
        if case .desk(let id) = kind { return id }
        return nil
    }

    var isDesk: Bool { deskID != nil }

    init?(job: Assistant.Job) {
        guard let look = TaskLook(jobStatus: job.status, lastEvent: job.lastEvent) else { return nil }
        kind = .job(job.id)
        model = [job.tier, job.model].filter { !$0.isEmpty }.joined(separator: " · ")
        title = TaskLook.title(job.task)
        request = job.task
        repo = job.repo
        status = job.status
        self.look = look
        lastEvent = job.lastEvent
        updatedAt = job.updatedAt
        session = JobActivityTarget.canHaveSession(status: job.status) && !job.session.isEmpty ? job.session : nil
    }

    init?(card: Assistant.Card, job: Assistant.Job? = nil) {
        if let job, job.id == card.id, let item = TaskItem(job: job) {
            self = item
            return
        }
        guard card.archivedAt == nil, let look = TaskLook(jobStatus: card.status, lastEvent: card.lastEvent) else { return nil }
        kind = .job(card.id)
        title = TaskLook.title(card.task)
        request = card.task
        repo = card.repo
        status = card.status
        self.look = look
        lastEvent = card.lastEvent
        session = JobActivityTarget.canHaveSession(status: card.status) ? "job-\(card.id)" : nil
    }

    init(note: Assistant.Task) {
        kind = .note(note.id)
        title = TaskLook.title(note.title)
        request = note.title
        repo = note.repo
        status = ""
        look = TaskLook(noteDone: note.done)
        updatedAt = note.finishedAt ?? note.createdAt
        due = note.due
    }

    init(desk task: DeskPhone.TaskSummary, projectTitle: String? = nil, readAt: Date? = nil) {
        kind = .desk(task.id)
        let rawTitle = task.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let shownTitle = rawTitle.isEmpty ? task.id : rawTitle
        title = TaskLook.title(shownTitle)
        request = shownTitle
        repo = projectTitle ?? task.projectId
        status = task.status
        look = TaskLook(deskStatus: task.status, waitingOnYou: task.isWaitingOnYou, working: task.isWorking)
        model = task.model?.displayLabel
        updatedAt = task.updatedAt
        deskReadAt = readAt
        deskAgeS = task.ageS
        if task.isWaitingOnYou {
            deskStateWord = "Needs input"
        } else if task.isWorking {
            deskStateWord = "Working"
        } else {
            switch task.status {
            case "interrupted": deskStateWord = "Stopped"
            case "failed": deskStateWord = "Could not finish"
            case "completed": deskStateWord = "Finished"
            case "idle": deskStateWord = "Idle"
            case "waiting": deskStateWord = "Your turn"
            default: deskStateWord = task.status.isEmpty ? "Task" : task.status
            }
        }
        let fallbackDetail: String? = {
            guard task.isWaitingOnYou else { return nil }
            return task.waitingOnYou?.kind == "approval" ? "Approval needed" : "Waiting for your answer"
        }()
        lastEvent = task.lastError ?? task.activity ?? task.latestMessage ?? fallbackDetail
        workerUpdate = task.latestMessage ?? task.activity ?? fallbackDetail
    }

    var date: Date? {
        if isDesk {
            return DeskPhone.effectiveChangeDate(readAt: deskReadAt, ageS: deskAgeS, updatedAt: updatedAt)
        }
        return updatedAt.flatMap(Self.parse)
    }

    var detail: String? {
        if isNote {
            guard look.state == .note, let due, let day = Self.day(due) else { return nil }
            return "Due " + day.formatted(.dateTime.month(.abbreviated).day())
        }
        if isDesk {
            return lastEvent ?? workerUpdate
        }
        if verified { return "Verified one new line in README.md." }
        return question?.title ?? TaskLook.eventLine(lastEvent)
    }

    var activity: AgentActivity {
        AgentActivity(status: status, currentStep: TaskLook.eventLine(lastEvent), updatedAt: updatedAt,
                      place: repo, session: session, lastEvent: lastEvent)
    }

    static func parse(_ text: String) -> Date? {
        let plain = ISO8601DateFormatter()
        if let date = plain.date(from: text) { return date }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fractional.date(from: text)
    }

    static func day(_ text: String) -> Date? {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }
}

enum TaskScope: String, CaseIterable, Identifiable {
    case today, all

    var id: String { rawValue }
    var title: String { self == .today ? "Today" : "All" }

    func includes(_ item: TaskItem, now: Date, calendar: Calendar = .current) -> Bool {
        guard self == .today else { return true }
        let today = calendar.isDate(item.date ?? .distantPast, inSameDayAs: now)
        switch item.look.state {
        case .working, .needsInput, .yourTurn, .ready, .finished, .failed: return true
        case .done: return false
        case .noteDone: return today
        case .note:
            guard let due = item.due, let day = TaskItem.day(due) else { return true }
            return calendar.startOfDay(for: day) <= calendar.startOfDay(for: now)
        }
    }
}

struct TaskGroup: Identifiable, Equatable {
    var repo: String?
    var items: [TaskItem]
    var done = false

    static let ownName = "Personal notes"
    static let doneName = "Done"
    /// The Done group's id. A repo name never holds a NUL, so no repo can take it.
    static let doneID = "\u{0}done"

    var id: String { done ? Self.doneID : repo ?? "" }
    var name: String { done ? Self.doneName : repo ?? Self.ownName }

    static func make(_ items: [TaskItem]) -> [TaskGroup] {
        let finished = items.filter { $0.look.state == .done }
        let byRepo = Dictionary(grouping: items.filter { $0.look.state != .done }, by: \.repo)
        let groups = byRepo.map { repo, list in
            TaskGroup(repo: repo, items: list.sorted { a, b in
                if a.look.rank != b.look.rank { return a.look.rank < b.look.rank }
                return (a.date ?? .distantPast) > (b.date ?? .distantPast)
            })
        }
        let sorted = groups.sorted { a, b in
            if (a.repo == nil) != (b.repo == nil) { return b.repo == nil }
            let newestA = a.items.compactMap(\.date).max() ?? .distantPast
            let newestB = b.items.compactMap(\.date).max() ?? .distantPast
            if newestA != newestB { return newestA > newestB }
            return a.name < b.name
        }
        guard !finished.isEmpty else { return sorted }
        let doneGroup = TaskGroup(repo: nil, items: finished.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) },
                                  done: true)
        return sorted + [doneGroup]
    }
}

enum TaskChatRow: Identifiable, Equatable {
    case message(Assistant.Message)
    case tasks([Assistant.Message])
    case started([Assistant.Message])
    case notice(Assistant.Message)

    var id: Int {
        switch self {
        case .message(let m), .notice(let m): m.id
        case .tasks(let list), .started(let list): list.last?.id ?? 0
        }
    }

    static func isTaskLine(_ message: Assistant.Message) -> Bool {
        guard let card = message.card else { return false }
        return TaskLook(jobStatus: card.status) != nil
    }

    static func isArchived(_ card: Assistant.Card, job: Assistant.Job?) -> Bool {
        guard let job, job.id == card.id else { return card.archivedAt != nil }
        return job.archivedAt != nil
    }

    static func unrepresented(_ waiting: [TaskItem], in messages: [Assistant.Message]) -> [TaskItem] {
        guard !waiting.isEmpty else { return [] }
        let linked = Set(messages.flatMap { message -> [Int] in
            if let notice = message.taskNotice { return notice.refs.map(\.job) }
            return isTaskLine(message) ? message.card.map { [$0.id] } ?? [] : []
        })
        return waiting.filter { item in
            guard let id = item.jobID else { return true }
            return !linked.contains(id)
        }
    }

    static func rows(_ messages: [Assistant.Message]) -> [TaskChatRow] {
        var rows: [TaskChatRow] = []
        for message in messages {
            if let notice = message.taskNotice {
                if notice.kind != .started {
                    rows.append(.notice(message))
                } else if case .started(let run) = rows.last {
                    rows[rows.count - 1] = .started(run + [message])
                } else {
                    rows.append(.started([message]))
                }
            } else if message.role == "notice" {
                continue
            } else if isTaskLine(message) {
                if case .tasks(let run) = rows.last {
                    rows[rows.count - 1] = .tasks(run + [message])
                } else {
                    rows.append(.tasks([message]))
                }
            } else {
                rows.append(.message(message))
            }
        }
        return rows
    }
}

struct TaskSeen: Equatable {
    var seen: String
    var later: [String] = []

    var newCount: Int { later.count }

    func observed(_ updatedAt: String) -> TaskSeen {
        guard updatedAt != seen, !later.contains(updatedAt) else { return self }
        return TaskSeen(seen: seen, later: later + [updatedAt])
    }
}

enum TaskSeenStore {
    static let key = "taskSeen"

    static func recordKey(mac: UUID?, job: Int) -> String { "\(mac?.uuidString ?? "none")/\(job)" }

    static func record(mac: UUID?, job: Int, defaults: UserDefaults = .standard) -> TaskSeen? {
        guard let list = all(defaults)[recordKey(mac: mac, job: job)], let first = list.first else { return nil }
        return TaskSeen(seen: first, later: Array(list.dropFirst()))
    }

    static func observe(_ jobs: [Assistant.Job], mac: UUID?, defaults: UserDefaults = .standard) {
        var store = all(defaults)
        var changed = false
        for job in jobs {
            let key = recordKey(mac: mac, job: job.id)
            guard let list = store[key], let first = list.first else { continue }
            let now = TaskSeen(seen: first, later: Array(list.dropFirst())).observed(job.updatedAt)
            let next = [now.seen] + now.later
            if next != list { store[key] = next; changed = true }
        }
        if changed { defaults.set(store, forKey: key) }
    }

    static func open(mac: UUID?, job: Int, updatedAt: String?, now: Date = .now,
                     defaults: UserDefaults = .standard) -> Int {
        let count = record(mac: mac, job: job, defaults: defaults)
            .map { updatedAt.map($0.observed) ?? $0 }?.newCount ?? 0
        markSeen(mac: mac, job: job, updatedAt: updatedAt, now: now, defaults: defaults)
        return count
    }

    static func markSeen(mac: UUID?, job: Int, updatedAt: String?, now: Date = .now,
                         defaults: UserDefaults = .standard) {
        guard let updatedAt else { return }
        var store = all(defaults)
        store[recordKey(mac: mac, job: job)] = [updatedAt]
        defaults.set(store, forKey: key)
        var times = seenTimes(defaults)
        times[recordKey(mac: mac, job: job)] = ISO8601DateFormatter().string(from: now)
        defaults.set(times, forKey: seenAtKey)
    }

    // MARK: The 7-day archive (item 137)

    static let seenAtKey = "taskSeenAt"
    static let archiveAfter: TimeInterval = 7 * 86_400

    static func seenAt(mac: UUID?, job: Int, defaults: UserDefaults = .standard) -> Date? {
        seenTimes(defaults)[recordKey(mac: mac, job: job)].flatMap(TaskItem.parse)
    }

    static func archiveDue(_ items: [TaskItem], mac: UUID?, now: Date = .now,
                           defaults: UserDefaults = .standard) -> [Int] {
        var times = seenTimes(defaults)
        var started = false
        var due: [Int] = []
        for item in items where item.look.state == .done && item.status != "waiting" {
            guard let job = item.jobID else { continue }
            let key = recordKey(mac: mac, job: job)
            guard let seen = times[key].flatMap(TaskItem.parse) else {
                times[key] = ISO8601DateFormatter().string(from: now)
                started = true
                continue
            }
            if now.timeIntervalSince(seen) >= archiveAfter { due.append(job) }
        }
        if started { defaults.set(times, forKey: seenAtKey) }
        return due.sorted()
    }

    static func forget(mac: UUID?, jobs: [Int], defaults: UserDefaults = .standard) {
        var store = all(defaults)
        var times = seenTimes(defaults)
        for job in jobs {
            store[recordKey(mac: mac, job: job)] = nil
            times[recordKey(mac: mac, job: job)] = nil
        }
        defaults.set(store, forKey: key)
        defaults.set(times, forKey: seenAtKey)
    }

    private static func all(_ defaults: UserDefaults) -> [String: [String]] {
        (defaults.dictionary(forKey: key) as? [String: [String]]) ?? [:]
    }

    private static func seenTimes(_ defaults: UserDefaults) -> [String: String] {
        (defaults.dictionary(forKey: seenAtKey) as? [String: String]) ?? [:]
    }
}

struct TaskThreadTarget: Identifiable, Equatable {
    var item: TaskItem
    var newCount: Int

    var id: TaskItem.Kind { item.kind }

    /// Opening a result does not accept it. Only an explicit Done starts the archive clock.
    static func open(_ item: TaskItem, mac: UUID?, defaults: UserDefaults = .standard) -> TaskThreadTarget {
        guard let job = item.jobID else { return TaskThreadTarget(item: item, newCount: 0) }
        let count: Int
        if item.ended {
            let record = TaskSeenStore.record(mac: mac, job: job, defaults: defaults)
            count = record.map { item.updatedAt.map($0.observed) ?? $0 }?.newCount ?? 0
        } else {
            count = TaskSeenStore.open(mac: mac, job: job, updatedAt: item.updatedAt, defaults: defaults)
        }
        return TaskThreadTarget(item: item.seen(mac: mac, defaults: defaults), newCount: count)
    }
}

// MARK: - Views

struct TaskRing: View {
    var look: TaskLook

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 20
    @State private var turning = false

    static let maxSize: CGFloat = 28

    private var side: CGFloat { min(size, Self.maxSize) }

    var body: some View {
        ring
            .frame(width: side, height: side)
            .accessibilityHidden(true)
    }

    private var lineWidth: CGFloat { max(2, side / 10) }

    @ViewBuilder
    private var ring: some View {
        switch look.state {
        case .working:
            ZStack {
                Circle().stroke(Theme.textQuaternary.opacity(0.35), lineWidth: lineWidth)
                Circle()
                    .trim(from: 0, to: 0.3)
                    .stroke(look.color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(turning ? 360 : 0))
            }
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.linear(duration: 1.2).repeatForever(autoreverses: false)) { turning = true }
            }
        case .needsInput:
            ZStack {
                Circle().stroke(look.color.opacity(0.25), lineWidth: lineWidth)
                Circle()
                    .trim(from: 0, to: 0.5)
                    .stroke(look.color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
        case .ready, .yourTurn, .finished:
            Circle().stroke(look.color, lineWidth: lineWidth)
        case .failed:
            Image(systemName: "exclamationmark.circle")
                .resizable()
                .scaledToFit()
                .foregroundStyle(look.color)
        case .note:
            Image(systemName: "circle")
                .resizable()
                .scaledToFit()
                .foregroundStyle(Theme.textQuaternary)
        case .done:
            Image(systemName: "checkmark.circle")
                .resizable()
                .scaledToFit()
                .foregroundStyle(Theme.textTertiary)
        case .noteDone:
            Image(systemName: "checkmark.circle.fill")
                .resizable()
                .scaledToFit()
                .foregroundStyle(Theme.textTertiary)
        }
    }
}

struct TaskLine: View {
    var item: TaskItem
    var onOpen: () -> Void
    var onAnswer: (() -> Void)? = nil

    @Environment(ChatProfiles.self) private var profiles
    @Environment(\.channelAccent) private var accent

    private var look: TaskLook { item.look }

    private var symbol: String {
        if item.question?.setup == true { return "lock.shield" }
        switch look.state {
        case .working: return "clock"
        case .needsInput: return "bubble.left"
        case .yourTurn: return "bubble.left.and.bubble.right"
        case .failed: return "exclamationmark.circle"
        case .ready: return "eye"
        case .finished: return "checkmark.circle"
        case .done, .noteDone: return "checkmark.circle"
        case .note: return "circle"
        }
    }

    private var tone: Color {
        switch look.state {
        case .failed: QuietStyle.accent(Theme.danger)
        case .ready: QuietStyle.accent(Theme.warning)
        case .needsInput: QuietStyle.accent(accent)
        case .done where item.verified: QuietStyle.accent(Theme.online)
        default: Theme.textSecondary
        }
    }

    private var status: String {
        if item.isDesk { return item.stateWord ?? "Task" }
        if item.question?.setup == true { return "Setup pending" }
        if item.verified && look.state == .done { return "Verified" }
        if look.state == .yourTurn {
            if item.workerUpdate?.hasPrefix("Blocked:") == true { return "Blocked" }
            return item.workerUpdate == nil ? "Turn ended. Open Reader for details." : "Worker replied"
        }
        return item.stateWord ?? "Task"
    }

    private var heading: String {
        let worker = item.jobID.map { "Worker #\($0) · " } ?? ""
        return (item.repo.map { profiles.name($0) + " · " } ?? "") + worker + status
    }

    private var accessibilityText: String {
        let title = item.title
        if let question = item.question { return "\(heading). \(title). \(question.title)" }
        if let update = item.workerUpdate { return "\(heading). \(title). \(update)" }
        return "\(heading). \(title)"
    }

    var body: some View {
        HStack(spacing: Theme.Space.xs) {
            line
            if let onAnswer {
                AnswerHereButton(title: item.title, action: onAnswer)
            }
        }
    }

    private var line: some View {
        Button(action: onOpen) {
            HStack(spacing: Theme.Space.s) {
                Image(systemName: symbol)
                    .font(.appBody)
                    .foregroundStyle(tone)
                    .frame(minWidth: 20)
                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                    Text(verbatim: heading)
                        .font(.appFootnote)
                        .foregroundStyle(Theme.textSecondary)
                    Text(verbatim: item.question?.title ?? item.title)
                        .font(.appTaskTitle)
                        .foregroundStyle(look.state == .needsInput ? tone : Theme.textPrimary)
                    if item.question == nil, let update = item.workerUpdate {
                        Text(verbatim: update)
                            .font(.appFootnote)
                            .foregroundStyle(Theme.textSecondary)
                            .lineLimit(look.state == .yourTurn ? nil : 3)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.appFootnote.weight(.medium))
                    .foregroundStyle(Theme.textSecondary)
            }
            .padding(.vertical, Theme.Space.s)
            .frame(minHeight: QuietStyle.target)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityText)
        .accessibilityHint("Opens the task")
    }
}

struct TaskLineList: View {
    var items: [TaskItem]
    var onOpen: (TaskItem) -> Void
    var answerable: Set<Int> = []
    var onAnswer: ((Int) -> Void)? = nil
    @Environment(AppStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Divider()
            ForEach(items) { item in
                let live = item.question == nil ? item.seen(mac: store.activeMac?.id) : item
                let answer: (() -> Void)? = item.jobID.flatMap { id in
                    guard answerable.contains(id), let onAnswer else { return nil }
                    return { onAnswer(id) }
                }
                TaskLine(item: live, onOpen: { onOpen(live) }, onAnswer: answer)
                Divider()
            }
        }
    }
}

struct AnswerHereButton: View {
    var title: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text("Answer")
                .font(.appFootnote.weight(.semibold))
                .padding(.horizontal, Theme.Space.s)
                .frame(minHeight: 32)
                .overlay(Capsule().stroke(Theme.stroke))
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.tint)
        .accessibilityLabel("Answer \(title) from the chat")
        .accessibilityIdentifier("task.answerHere")
    }
}

struct TaskNoticeRow: View {
    var kind: TaskNoticeKind
    var ref: TaskNoticeRef
    var item: TaskItem?
    var onOpen: ((TaskItem) -> Void)?
    var onAnswer: (() -> Void)?
    @Environment(\.channelAccent) private var accent

    private var needsOwner: Bool {
        if let item { return item.look.state == .needsInput }
        return ref.state == "needs_input"
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.xs) {
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                Button {
                    if let item { onOpen?(item) }
                } label: {
                    (Text(Image(systemName: "bubble.left")).foregroundStyle(Theme.textSecondary)
                     + Text(verbatim: " ")
                     + Text(verbatim: TaskLook.title(ref.title)).underline().foregroundStyle(Theme.textPrimary)
                     + Text(verbatim: needsOwner ? " \u{2022}" : "").foregroundStyle(accent)
                     + Text(verbatim: " " + kind.phrase).foregroundStyle(Theme.textSecondary))
                        .font(.appSubheadline)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: QuietStyle.target, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(item == nil || onOpen == nil)
                .accessibilityLabel("\(TaskLook.title(ref.title)) \(kind.phrase)")
                .accessibilityHint(item == nil ? "" : "Opens the task")
                if kind == .needsInput, needsOwner, let question = item?.question, !question.permission, !question.setup {
                    Text(verbatim: question.title)
                        .font(.appFootnote)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.leading, Theme.Space.s)
                        .overlay(alignment: .leading) {
                            Rectangle().fill(Theme.stroke).frame(width: 2)
                        }
                        .accessibilityLabel("The task asks: \(question.title)")
                }
            }
            if let onAnswer {
                AnswerHereButton(title: TaskLook.title(ref.title), action: onAnswer)
            }
        }
        .accessibilityIdentifier("task.notice")
    }
}

struct AnswerTargetPill: View {
    var pill: AnswerPill
    var live: Bool
    var onClear: () -> Void
    @Environment(\.channelAccent) private var accent

    var body: some View {
        HStack(spacing: Theme.Space.xs) {
            Image(systemName: live ? "arrowshape.turn.up.left" : "exclamationmark.circle")
                .foregroundStyle(live ? accent : Theme.warning)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: live ? "Answering \(pill.title)" : "\(pill.title) stopped waiting")
                    .font(.appFootnote.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text(verbatim: "\(pill.repo) #\(pill.job)")
                    .font(.appCaption)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }
            Button(action: onClear) {
                Image(systemName: "xmark")
                    .font(.appFootnote.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Clear the answer target")
            .accessibilityIdentifier("answer.pill.clear")
        }
        .padding(.leading, Theme.Space.m)
        .background(Theme.surface, in: Capsule())
        .overlay(Capsule().stroke(live ? Theme.stroke : Theme.warning))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("answer.pill")
        .accessibilityLabel(live ? "Your next message answers \(pill.title), \(pill.repo) task \(pill.job)"
                                 : "\(pill.title) stopped waiting. A send is not delivered.")
    }
}

// MARK: - Samples

#if DEBUG
struct TaskSampleData {
    var jobs: [Assistant.Job] = []
    var notes: [Assistant.Task] = []
    var seenJobs: Set<Int> = []
    var chat: [Assistant.Message] = []
    var older: [Assistant.Message] = []
    var late: Assistant.Message?
    var thinking = false
    var selectsJobs = false
    var screens: [Int: String] = [:]
    var suggestionReads: SuggestionReads?

    struct SuggestionReads {
        var repos: [String]
        var drafts: [Assistant.Draft]
    }
}

enum TaskSamples {
    static var on: Bool { SampleFlag.on("-KessikSampleTasks") }
    static var empty: Bool { SampleFlag.on("-KessikSampleTasksEmpty") }
    static var proposed: Bool { SampleFlag.on("-KessikSampleProposed") }
    static var any: Bool { on || empty || proposed }
    static var openTasks: Bool { SampleFlag.on("-KessikSampleOpenTasks") || openThread }
    static var openThread: Bool { SampleFlag.on("-KessikSampleThread") }
    static var allScope: Bool { SampleFlag.on("-KessikSampleAll") }
    static var doneShown: Bool { SampleFlag.on("-KessikSampleDone") }

    private static func ago(_ minutes: Int) -> String {
        let f = ISO8601DateFormatter()
        return f.string(from: Date.now.addingTimeInterval(TimeInterval(-60 * minutes)))
    }

    static var fixture: TaskSampleData?

    static func screen(job: Int) -> String? { any ? fixture?.screens[job] : nil }

    static var keepsSeen: Bool {
        #if targetEnvironment(simulator)
        !UITestMode.isOn
        #else
        true
        #endif
    }

    static var jobs: [Assistant.Job] {
        fixture?.jobs ?? [
            job(41, "kessik", "Add a calm empty state to the sessions list", "waiting", "needs", 3),
            job(42, "kessik", "Fix the spacing of the chat composer at large text sizes", "started", "started", 1),
            job(43, "home-server", "Add a health check for the mail loop and report it in the digest", "finished", "stop", 300),
            job(44, "home-server", "Move the backup job to run after midnight", "failed", "start failed: tmux", 2900),
            job(45, "sandbox", "Try the new list style in a small test app", "started", "started", 12),
            job(46, "kessik", "Update the changelog with the newest changes", "waiting", "stop", 20),
            job(47, "kessik", "Write the release notes for the next build", "finished", "stop", 200),
            job(48, "home-server", "Rotate the mail loop log every week", "failed", "end", 4400),
        ]
    }

    static var seenJobs: Set<Int> { fixture?.seenJobs ?? [47, 48] }

    static var notes: [Assistant.Task] {
        fixture?.notes ?? [
            Assistant.Task(id: 7, title: "Renew the car registration", repo: nil, due: nil, done: false,
                           createdAt: ago(90), finishedAt: nil),
            Assistant.Task(id: 8, title: "Check the release notes before the next build", repo: "kessik", due: nil,
                           done: false, createdAt: ago(600), finishedAt: nil),
            Assistant.Task(id: 9, title: "Book the dentist", repo: nil, due: nil, done: true,
                           createdAt: ago(1500), finishedAt: ago(30)),
        ]
    }

    private static func job(_ id: Int, _ repo: String, _ task: String, _ status: String, _ event: String,
                            _ minutes: Int) -> Assistant.Job {
        Assistant.Job(id: id, session: "job-\(id)", repo: repo, path: "/tmp/\(repo)", tier: "Default", model: "opus",
                      task: task, status: status, lastEvent: event, updatedAt: ago(minutes), archivedAt: nil)
    }

    private static func card(_ job: Assistant.Job) -> Assistant.Card {
        Assistant.Card(id: job.id, repo: job.repo, path: job.path, tier: job.tier, task: job.task, warnings: [],
                       status: job.status, lastEvent: job.lastEvent)
    }

    private static func message(_ id: Int, _ role: String, _ text: String, card: Assistant.Card? = nil) -> Assistant.Message {
        Assistant.Message(id: id, role: role, text: text, cardId: card?.id, createdAt: ago(20), card: card)
    }

    static var chat: [Assistant.Message] {
        let list = jobs
        return [
            message(1, "user", "Clean up the sessions list and the composer, and try the new list style."),
            message(2, "assistant", "Three jobs, one for each part. They run on their own."),
            message(3, "assistant", "", card: card(list[0])),
            message(4, "assistant", "", card: card(list[1])),
            message(5, "assistant", "", card: card(list[4])),
            message(6, "user", "Thanks. What is on my calendar tomorrow?"),
            message(7, "assistant", "Nothing before noon. A call at 2 pm."),
        ]
    }

    static var proposedChat: [Assistant.Message] {
        let proposed = Assistant.Card(id: 50, repo: "kessik", path: "/tmp/kessik", tier: "Default",
                                      task: "Add a short hint under the add field on the Tasks tab", warnings: [],
                                      status: "proposed", lastEvent: nil)
        return [
            message(1, "user", "Add a short hint under the add field on the Tasks tab."),
            message(2, "assistant", "Here is the job. Nothing starts until you approve it."),
            message(3, "assistant", "", card: proposed),
        ]
    }
}
#endif


struct WaitingQuestions {
    struct Key: Equatable {
        let account: AssistantListAccount
        let items: [TaskItem]
        var revision: Int

        init(_ jobs: [Assistant.Job], _ account: AssistantListAccount, _ revision: Int) {
            self.account = account
            self.revision = revision
            items = Array(jobs.filter { $0.archivedAt == nil && $0.status == "waiting" && $0.session == "job-\($0.id)" }
                .compactMap(TaskItem.init(job:)).sorted { ($0.updatedAt ?? "") > ($1.updatedAt ?? "") }.prefix(6))
        }
    }
    var key: Key?
    var questions: [Int: TaskQuestion] = [:]

    func applying(_ item: TaskItem, account: AssistantListAccount) -> TaskItem {
        guard key?.account == account, let id = item.jobID, let question = questions[id],
              key?.items.contains(where: { $0.jobID == id && $0.updatedAt == item.updatedAt && $0.session == item.session }) == true,
              item.status == "waiting" else { return item }
        var result = item
        result.question = question
        result.look = TaskLook(state: .needsInput)
        return result
    }

    @MainActor
    static func read(_ key: Key, link: MacLink) async -> Self {
        var result = Self(key: key)
        for item in key.items {
            guard !Task.isCancelled, let id = item.jobID, let session = item.session else { break }
            #if DEBUG
            if TaskSamples.any {
                #if targetEnvironment(simulator)
                result.questions[id] = TaskQuestion.sample(id)
                #endif
                continue
            }
            #endif
            guard key.account.id == link.host.id, link.state == .connected else { break }
            do {
                let pane = try await link.run(JobFollow.paneCommand(session: session))
                result.questions[id] = TaskQuestion.read(pane)
            } catch { break }
        }
        return result
    }
}


struct NamedWorkerRequest: Equatable {
    let id: Int
    let closing: Bool
    private(set) var question: String?

    private static func questionID(_ line: String) -> Int? {
        let words = line.replacingOccurrences(of: #" +"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"[?.!]$"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: "\u{2019}", with: "'")
        let pattern = #"\b(?:worker|task|job) (?:number |# ?)?([1-9][0-9]{0,8})\b"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: words, range: NSRange(words.startIndex..., in: words)),
              let reference = Range(match.range, in: words),
              let digits = Range(match.range(at: 1), in: words) else { return nil }
        switch words.replacingCharacters(in: reference, with: "#") {
        case "does # need me", "does # need my input", "does # need anything from me",
             "is # waiting for me", "what does # need from me", "what is blocking #",
             "what's blocking #", "is # blocked", "what changed on #", "what changed in #",
             "what has changed on #", "what did # change", "what happened to #",
             "is # done", "is # finished", "did # finish", "has # finished", "did # fail",
             "is # still running", "how is # going", "how's # going", "how is # doing",
             "what is the status of #", "what's the status of #", "what did # verify",
             "what is left on #", "what's left on #", "what is # working on":
            return Int(words[digits])
        default:
            return nil
        }
    }

    @MainActor
    func openingQuestion(_ pending: PendingSend, root: Bool) -> TaskDiscussion.Question? {
        guard root, pending.fromComposer, let question, question == pending.text else { return nil }
        return TaskDiscussion.Question(question, id: pending.id)
    }

    init?(_ text: String) {
        let line = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let number = Self.questionID(line) {
            id = number
            closing = false
            question = text
            return
        }
        let pattern = #"^(?:(?:can|could|would) you +)?(?:please +)?(close|stop|cancel|archive|open|show(?: me)?|check)(?: +the)?(?: +(?:status|progress) of)? +(?:worker|task|job) +(?:number +|# *)?([1-9][0-9]{0,8})(?:,? +please)?[.!?]?$"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
              let verb = Range(match.range(at: 1), in: line),
              let digits = Range(match.range(at: 2), in: line),
              let number = Int(line[digits]) else { return nil }
        closing = ["close", "stop", "cancel", "archive"].contains(String(line[verb]))
        if closing && line.contains(" of ") { return nil }
        id = number
    }

    func resolve(_ jobs: [Assistant.Job], messages: [Assistant.Message], root: Bool) -> Assistant.Job? {
        let matches = jobs.filter { $0.id == id }
        guard matches.count == 1, let job = matches.first, job.archivedAt == nil,
              TaskItem(job: job) != nil else { return nil }
        let cards = messages.compactMap(\.card).filter { $0.id == id }
        guard root || !cards.isEmpty, cards.allSatisfy({
            $0.repo == job.repo && $0.task == job.task && $0.path == job.path && $0.archivedAt == nil
        }) else { return nil }
        return job
    }
}

/// Local intent only. No text, including a model suggestion, can perform a close.
/// The owner picks one identified task and the phone checks it again before acting.
struct ChatTaskClose: Identifiable, Equatable {
    let id: Int
    let repo: String
    let task: String
    let path: String
    let status: String
    let updated: String?

    var proposed: Bool { status == "proposed" }
    var live: Bool { JobActivityTarget.canHaveSession(status: status) }
    var action: String { proposed ? "Decline task" : (live ? "Stop and archive" : "Archive task") }

    static func requested(_ text: String) -> Bool {
        if let request = NamedWorkerRequest(text) { return request.closing }
        let words = text.lowercased().split { !$0.isLetter && !$0.isNumber }.joined(separator: " ")
        let pattern = #"^(?:(?:can|could|would) you )?(?:please )?(?:close|cancel|stop|archive) (?:this|that|the last|the latest)(?: task| job| worker)(?: please| (?:it s|its|it is|this is) no longer (?:relevant|needed))?$"#
        return words.range(of: pattern, options: .regularExpression) != nil
    }

    static func choices(messages: [Assistant.Message], jobs: [Assistant.Job]) -> [Self] {
        var seen = Set<Int>()
        var result = [Self]()
        var foundCard = false
        for message in messages.reversed() {
            if message.isUser && foundCard { break }
            guard let card = message.card, seen.insert(card.id).inserted else { continue }
            foundCard = true
            if let job = jobs.first(where: { $0.id == card.id }) {
                guard job.repo == card.repo, job.path == card.path, job.task == card.task,
                      let choice = Self(job) else { continue }
                result.append(choice)
            } else if card.status == "proposed" {
                result.append(Self(card))
            }
        }
        return result
    }

    private init(_ card: Assistant.Card) {
        id = card.id
        repo = card.repo
        task = card.task
        path = card.path
        status = card.status
        updated = nil
    }

    init?(_ job: Assistant.Job) {
        guard job.archivedAt == nil, TaskItem(job: job) != nil,
              !JobActivityTarget.canHaveSession(status: job.status) || job.session == "job-\(job.id)" else { return nil }
        id = job.id
        repo = job.repo
        task = job.task
        path = job.path
        status = job.status
        updated = job.updatedAt
    }

    func matches(_ card: Assistant.Card?) -> Bool {
        guard let card, proposed, card.status == "proposed" else { return false }
        return self == Self(card)
    }
}


enum ChatTaskLookup: Equatable {
    case current, waiting

    init?(_ text: String) {
        let words = text.lowercased().split { !$0.isLetter && !$0.isNumber }.joined(separator: " ")
        let request = words.replacingOccurrences(of: #"^(?:(?:can|could|would) you )?(?:please )?"#,
                                                with: "", options: .regularExpression)
        switch request {
        case "what is waiting for me", "what s waiting for me", "what needs my input",
             "which tasks need my input", "show waiting tasks", "what needs my attention":
            self = .waiting
        default:
            let pattern = #"^(?:(?:open|show|show me) (?:this|that|the last|the latest) (?:task|job)|(?:show|show me|check) (?:its|this task s|that task s) (?:status|progress)|(?:what is|what s) (?:it|this task|that task) waiting for|why (?:did it stop|is it stuck|is this task stuck))$"#
            guard request.range(of: pattern, options: .regularExpression) != nil else { return nil }
            self = .current
        }
    }

    func items(messages: [Assistant.Message], jobs: [Assistant.Job], waiting: [TaskItem]) -> [TaskItem] {
        if self == .waiting {
            return waiting.filter { item in
                jobs.contains { $0.id == item.jobID && $0.archivedAt == nil }
            }
        }
        let turn = messages.reversed().prefix { !$0.isUser && $0.topicId == messages.last?.topicId }
        var seen = Set<Int>()
        return turn.compactMap(\.card).compactMap { card in
            guard seen.insert(card.id).inserted,
                  let job = jobs.first(where: { $0.id == card.id }),
                  job.archivedAt == nil, job.repo == card.repo, job.path == card.path,
                  job.task == card.task, let item = TaskItem(job: job) else { return nil }
            return waiting.first(where: { $0.jobID == job.id }) ?? item
        }.reversed()
    }
}

struct LooseTaskQuestion: Equatable {
    enum Match: Equatable {
        case one(Assistant.Job)
        case choice([Assistant.Job])
        case none
    }

    let terms: [String]
    let generic: [String]
    let number: Int?
    let near: [String]
    let cueWords: [String]
    let pointsBack: Bool

    static let maxChoices = 3

    private static let questionWords: Set<String> = [
        "did", "does", "do", "is", "was", "has", "have", "had", "how", "hows", "what", "whats", "any",
        "are", "were", "why", "where", "wheres", "didnt", "isnt", "hasnt", "doesnt",
    ]
    private static let cues: Set<String> = [
        "pass", "passed", "passing", "fail", "failed", "failing", "done", "finish", "finished", "land",
        "landed", "work", "worked", "working", "going", "go", "gone", "went", "status", "ready", "need",
        "needs", "blocked", "blocking", "stuck", "merged", "shipped", "running", "happen", "happened",
        "changed", "updated", "verify", "verified", "wrong", "broke", "broken", "through", "waiting",
        "left", "progress", "news", "complete", "completed", "succeed", "succeeded", "ok", "okay",
    ]
    private static let actions: Set<String> = [
        "rerun", "retry", "restart", "stop", "cancel", "close", "archive", "delete", "start", "push",
        "merge", "deploy", "revert", "kill", "approve", "reply", "answer", "send", "run", "redo",
        "if", "then", "unless", "otherwise", "instead", "make", "tell", "ask", "remind", "schedule",
        "should", "must", "let", "lets", "please",
    ]
    private static let stop: Set<String> = [
        "the", "a", "an", "my", "our", "your", "that", "this", "it", "its", "one", "ones", "on", "in",
        "of", "for", "to", "with", "me", "i", "we", "you", "yet", "still", "already", "now", "today",
        "tonight", "yesterday", "last", "night", "and", "so", "or", "hey", "about", "just", "also",
        "all", "from", "by", "at", "be", "been", "being", "get", "got", "teh", "hte", "there", "here",
        "up", "out", "anything", "something", "checks", "check", "tests", "test", "ci", "same", "again",
        "earlier", "before", "with", "did", "same", "well", "really", "actually", "ever", "other",
        "them", "they", "those", "these", "which", "who", "when", "can", "could", "would", "will",
        "not", "no", "yes",
    ]
    private static let pointers: Set<String> = ["it", "its", "this", "that", "thats"]
    private static let genericWords: Set<String> = [
        "fix", "fixes", "change", "changes", "update", "updates", "bug", "issue", "patch", "pr",
        "request", "task", "job", "worker", "thing", "things", "stuff", "work", "number",
    ]
    private static let synonyms: [Set<String>] = [
        ["auth", "authentication", "authenticate", "login", "signin", "sign", "signing", "logon"],
        ["color", "colors", "colour", "colours", "theme"],
        ["copy", "text", "wording"],
        ["price", "prices", "pricing"],
        ["image", "images", "photo", "photos", "picture", "pictures"],
        ["settings", "preferences", "prefs"],
        ["speed", "speedup", "faster", "performance"],
    ]

    static func words(_ text: String) -> [String] {
        text.lowercased()
            .replacingOccurrences(of: "\u{2019}", with: "")
            .replacingOccurrences(of: "'", with: "")
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
    }

    init?(_ text: String) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, clean.count <= 200 else { return nil }
        let sentences = clean.split { ".!?;\n".contains($0) }
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        guard sentences.count == 1 else { return nil }
        let words = Self.words(clean)
        guard !words.isEmpty, words.allSatisfy({ !Self.actions.contains($0) }),
              clean.hasSuffix("?") || words.contains(where: Self.questionWords.contains),
              words.contains(where: { Self.cues.contains($0) || Self.nearCue($0) }) else { return nil }
        var number: Int?
        for (index, word) in words.enumerated() where word.allSatisfy(\.isNumber) {
            let before = index > 0 ? words[index - 1] : ""
            guard number == nil, ["task", "job", "worker", "number"].contains(before) || clean.contains("#\(word)"),
                  let value = Int(word), value > 0, word.count <= 9 else { return nil }
            number = value
        }
        self.number = number
        let rest = words.filter {
            !Self.stop.contains($0) && !Self.questionWords.contains($0) && !Self.cues.contains($0)
                && !$0.allSatisfy(\.isNumber)
        }
        near = rest.filter(Self.nearCue)
        terms = rest.filter { !Self.genericWords.contains($0) && !Self.nearCue($0) }
        generic = rest.filter { Self.genericWords.contains($0) }
        cueWords = words.filter(Self.cues.contains)
        pointsBack = words.contains(where: Self.pointers.contains)
    }

    private static func nearCue(_ word: String) -> Bool {
        guard word.count >= 5, !cues.contains(word), !genericWords.contains(word) else { return false }
        return cues.contains { $0.count >= 5 && distance($0, word) <= 1 }
    }

    static func same(_ said: String, _ known: String) -> Bool {
        if plain(said, known) { return true }
        guard said.count >= 4, known.count >= 4, said.first == known.first else { return false }
        return distance(said, known) <= (said.count >= 8 ? 2 : 1)
    }

    static func plain(_ said: String, _ known: String) -> Bool {
        if said == known || stem(said) == stem(known) { return true }
        if synonyms.contains(where: { $0.contains(said) && $0.contains(known) }) { return true }
        return said.count >= 4 && known.count > said.count && known.hasPrefix(said)
    }

    private static func stem(_ word: String) -> String {
        for suffix in ["ing", "ed", "es", "s"] where word.count > suffix.count + 3 && word.hasSuffix(suffix) {
            return String(word.dropLast(suffix.count))
        }
        return word
    }

    static func distance(_ a: String, _ b: String) -> Int {
        let a = Array(a), b = Array(b)
        guard !a.isEmpty, !b.isEmpty else { return max(a.count, b.count) }
        var d = Array(repeating: Array(repeating: 0, count: b.count + 1), count: a.count + 1)
        for i in 0...a.count { d[i][0] = i }
        for j in 0...b.count { d[0][j] = j }
        for i in 1...a.count {
            for j in 1...b.count {
                let cost = a[i - 1] == b[j - 1] ? 0 : 1
                d[i][j] = min(d[i - 1][j] + 1, d[i][j - 1] + 1, d[i - 1][j - 1] + cost)
                if i > 1, j > 1, a[i - 1] == b[j - 2], a[i - 2] == b[j - 1] {
                    d[i][j] = min(d[i][j], d[i - 2][j - 2] + 1)
                }
            }
        }
        return d[a.count][b.count]
    }

    private static func askable(_ job: Assistant.Job) -> Bool {
        job.archivedAt == nil && TaskItem(job: job) != nil
    }

    static func evidence(_ job: Assistant.Job, messages: [Assistant.Message]) -> Set<String> {
        var result = Set(words(job.task) + words(job.repo) + [job.repo.lowercased()])
        for (index, message) in messages.enumerated() {
            guard let card = message.card, card.id == job.id, card.repo == job.repo, card.path == job.path,
                  card.task == job.task else { continue }
            if let request = messages[..<index].last(where: \.isUser) {
                result.formUnion(words(request.text))
            }
        }
        return result
    }

    func match(jobs: [Assistant.Job], messages: [Assistant.Message], active: String?, last: Int?) -> Match {
        let open = jobs.filter(Self.askable)
        let known = open.map { (job: $0, words: Self.evidence($0, messages: messages)) }
        let named = near.filter { word in
            !cueWords.isEmpty || known.contains { $0.words.contains { Self.same(word, $0) } }
        }
        let misspelled = near.count - named.count
        let terms = self.terms + named
        if let number {
            let found = open.filter { $0.id == number }
            guard found.count == 1 else { return .none }
            return Self.numbered(found[0], terms: terms, known: known)
        }
        if terms.isEmpty {
            let naming = Set(cueWords.filter { word in
                known.contains { $0.words.contains { Self.stem($0) == Self.stem(word) } }
            })
            let another = cueWords.filter { !naming.contains($0) }.count + misspelled > 0
            guard pointsBack else {
                guard another, !naming.isEmpty else { return .none }
                return Self.best(terms: cueWords.filter(naming.contains), generic: generic, known: known, active: active)
            }
            guard misspelled == 0, let last else { return .none }
            if another, known.contains(where: { item in
                item.job.id != last && naming.contains { word in item.words.contains { Self.stem($0) == Self.stem(word) } }
            }) { return .none }
            let found = open.filter { $0.id == last }
            return found.count == 1 ? .one(found[0]) : .none
        }
        return Self.best(terms: terms, generic: generic, known: known, active: active)
    }

    private static func numbered(_ job: Assistant.Job, terms: [String],
                                 known: [(job: Assistant.Job, words: Set<String>)]) -> Match {
        guard !terms.isEmpty else { return .one(job) }
        func fit(_ words: Set<String>) -> Int { terms.filter { term in words.contains { same(term, $0) } }.count }
        let scored = known.map { item in (job: item.job, key: [fit(item.words), fit(Set(Self.words(item.job.task)))]) }
        guard let mine = scored.first(where: { $0.job.id == job.id })?.key,
              let top = scored.map(\.key).max(by: { $0.lexicographicallyPrecedes($1) }),
              top[0] > 0, mine.lexicographicallyPrecedes(top) else { return .one(job) }
        let others = scored.filter { $0.key == top }.map(\.job)
        guard others.count < maxChoices else { return .none }
        return .choice((others + [job]).sorted { $0.id < $1.id })
    }

    private static func best(terms: [String], generic: [String], known: [(job: Assistant.Job, words: Set<String>)],
                             active: String?) -> Match {
        let scored: [(job: Assistant.Job, hits: Int, plain: Int, extra: Int)] = known.compactMap { job, words in
            let hits = terms.filter { term in words.contains { Self.same(term, $0) } }.count
            let fits = hits == terms.count || (terms.count >= 3 && hits >= terms.count - 1)
            guard fits else { return nil }
            let plain = terms.filter { term in words.contains { Self.plain(term, $0) } }.count
            let extra = generic.filter { word in words.contains { Self.same(word, $0) } }.count
            return (job, hits, plain, extra)
        }
        guard let best = scored.map(\.hits).max() else { return .none }
        var fitting = scored.filter { $0.hits == best }
        if let top = fitting.map(\.plain).max() { fitting = fitting.filter { $0.plain == top } }
        if let top = fitting.map(\.extra).max() { fitting = fitting.filter { $0.extra == top } }
        if fitting.count > 1, let active {
            let here = fitting.filter { $0.job.repo == active }
            if here.count == 1 { fitting = here }
        }
        switch fitting.count {
        case 1: return .one(fitting[0].job)
        case 2...maxChoices: return .choice(fitting.map(\.job).sorted { $0.id < $1.id })
        default: return .none
        }
    }
}

enum LooseTaskRoute: Equatable {
    case taskAsk(Assistant.Job)
    case choose([Assistant.Job])
    case chat

    static func of(_ text: String, root: Bool, fromComposer: Bool, jobs: [Assistant.Job],
                   messages: [Assistant.Message], lastAsked: Int?, boardRead: String?) -> Self {
        guard root, fromComposer, let loose = LooseTaskQuestion(text) else { return .chat }
        let active = activeProject(lastAsked: lastAsked, jobs: jobs, boardRead: boardRead)
        switch loose.match(jobs: jobs, messages: messages, active: active, last: lastAsked) {
        case .one(let job): return .taskAsk(job)
        case .choice(let fitting): return .choose(fitting)
        case .none: return .chat
        }
    }

    static func activeProject(lastAsked: Int?, jobs: [Assistant.Job], boardRead: String?) -> String? {
        lastAsked.flatMap { id in jobs.first { $0.id == id }?.repo } ?? boardRead
    }

    static func confirm(_ id: Int, offered: [Assistant.Job], fresh: [Assistant.Job]) -> Assistant.Job? {
        guard let before = offered.first(where: { $0.id == id }) else { return nil }
        let now = fresh.filter { $0.id == id }
        guard now.count == 1, let job = now.first, job.archivedAt == nil, TaskItem(job: job) != nil,
              job.repo == before.repo, job.path == before.path, job.task == before.task,
              job.session == before.session else { return nil }
        return job
    }
}

// MARK: - Item 128: task notices and the answer target

struct TaskNoticeRef: Equatable {
    var job: Int
    var thread: Int?
    var title: String
    var state: String?
}

struct TaskNoticeName: Decodable, Equatable {
    var name: String?

    init(_ name: String?) { self.name = name }

    init(from decoder: Decoder) throws {
        name = try? decoder.singleValueContainer().decode(String.self)
    }
}

struct TaskNoticeRefs: Decodable, Equatable {
    var list: [TaskNoticeRef]

    init(_ list: [TaskNoticeRef]) { self.list = list }

    private struct Entry: Decodable {
        var kind: String?
        var job: Int?
        var thread: Int?
        var title: String?
        var state: String?
    }

    private struct Lenient: Decodable {
        var entry: Entry?
        init(from decoder: Decoder) throws { entry = try? Entry(from: decoder) }
    }

    init(from decoder: Decoder) throws {
        let entries = (try? [Lenient](from: decoder)) ?? []
        list = entries.compactMap { lenient in
            guard let e = lenient.entry, e.kind == "job", let job = e.job, job > 0,
                  let title = e.title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty else { return nil }
            return TaskNoticeRef(job: job, thread: e.thread, title: title, state: e.state)
        }
    }
}

enum TaskNoticeKind: String, Equatable {
    case started
    case needsInput = "needs_input"
    case ready
    case finished
    case failed

    var phrase: String {
        switch self {
        case .started: "started."
        case .needsInput: "needs your input."
        case .ready: "finished its turn and waits for you."
        case .finished: "finished."
        case .failed: "could not start."
        }
    }
}

extension Assistant.Message {
    var taskNotice: (kind: TaskNoticeKind, refs: [TaskNoticeRef])? {
        guard role == "notice", let kind = notice?.name.flatMap(TaskNoticeKind.init(rawValue:)),
              let list = refs?.list, !list.isEmpty else { return nil }
        return (kind, list)
    }
}

/// The task the composer's next send answers. Only the owner's tap on Answer sets it (owner,
/// 2026-12-16: no automatic pill, because a misroute is silent and cannot be recalled). The owner
/// sees it above the box and in the box's prompt before the send, and can clear it. It names one
/// job as it was when it was set: the send goes only while a fresh read shows that same job still
/// waiting on that same question.
struct AnswerPill: Codable, Equatable {
    var job: Int
    var repo: String
    var task: String
    var path: String
    var session: String
    var updatedAt: String

    init(_ job: Assistant.Job) {
        self.job = job.id
        repo = job.repo
        task = job.task
        path = job.path
        session = job.session
        updatedAt = job.updatedAt
    }

    var title: String { TaskLook.title(task) }

    func names(_ job: Assistant.Job) -> Bool {
        job.id == self.job && job.repo == repo && job.task == task && job.path == path
            && job.session == session && job.updatedAt == updatedAt
    }
}

struct AnswerPillState: Codable, Equatable {
    var pill: AnswerPill?

    static func answerable(_ jobs: [Assistant.Job], question: (Assistant.Job) -> TaskQuestion?) -> [Assistant.Job] {
        jobs.filter { job in
            guard job.archivedAt == nil, job.status == "waiting", job.session == "job-\(job.id)",
                  JobReply.mayRun(lastEvent: job.lastEvent), let q = question(job) else { return false }
            return !q.permission && !q.setup
        }
        .sorted { ($0.updatedAt, $0.id) > ($1.updatedAt, $1.id) }
    }

    func live(_ answerable: [Assistant.Job]) -> Bool {
        guard let pill else { return false }
        return answerable.contains(where: pill.names)
    }

    mutating func refresh(answerable: [Assistant.Job], composing: Bool) {
        guard !composing, !live(answerable) else { return }
        pill = nil
    }

    mutating func choose(_ id: Int, answerable: [Assistant.Job]) {
        guard let job = answerable.first(where: { $0.id == id }) else { return }
        pill = AnswerPill(job)
    }

    mutating func clear() { pill = nil }

    static func key(_ account: AssistantListAccount) -> String {
        "answerPill/\(account.id?.uuidString ?? "none")/\(account.user)"
    }

    static func load(_ account: AssistantListAccount, defaults: UserDefaults = .standard) -> Self {
        guard let data = defaults.data(forKey: key(account)),
              let state = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
        return state
    }

    func save(_ account: AssistantListAccount, defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(self) else { return }
        defaults.set(data, forKey: Self.key(account))
    }
}

struct AnswerVisibility: Equatable {
    private(set) var hiddenWhileComposing = false

    mutating func observe(composing: Bool, onTop: Bool) {
        if !composing { hiddenWhileComposing = false }
        else if !onTop { hiddenWhileComposing = true }
    }

    mutating func disappeared() { hiddenWhileComposing = true }

    mutating func tapped() { hiddenWhileComposing = false }

    mutating func appeared(composing: Bool) {
        if !composing { hiddenWhileComposing = false }
    }
}

struct AnswerPress: Equatable {
    var pill: AnswerPill
    var shownLive: Bool

    static func at(pill: AnswerPill?, shownLive: Bool, fromComposer: Bool, root: Bool, onTop: Bool,
                   visibility: AnswerVisibility) -> AnswerPress? {
        guard root, onTop, !visibility.hiddenWhileComposing, let pill,
              AnswerRoute.targets(pill, fromComposer: fromComposer) else { return nil }
        return AnswerPress(pill: pill, shownLive: shownLive)
    }
}

@MainActor
@Observable
final class AnswerPrompt {
    static let shared = AnswerPrompt()
    var title: String?

    static func prompt(_ title: String?) -> String {
        title.map { "Answer \($0)" } ?? "Message"
    }
}

enum AnswerRoute: Equatable {
    case chat
    case answer(Assistant.Job, String)
    case refuse(String)

    static func targets(_ pill: AnswerPill?, fromComposer: Bool) -> Bool {
        pill != nil && fromComposer
    }

    static func decide(pill: AnswerPill?, shownLive: Bool, fromComposer: Bool, text: String,
                       fresh: [Assistant.Job]?) -> AnswerRoute {
        guard let pill, fromComposer else { return .chat }
        if readsAsChat(text) { return .refuse(chatLine(pill)) }
        guard shownLive else { return .refuse(staleLine(pill)) }
        guard let fresh else { return .refuse("I could not check \(pill.title). Nothing was sent.") }
        let found = fresh.filter { $0.id == pill.job }
        guard found.count == 1, let job = found.first, pill.names(job), job.archivedAt == nil,
              job.status == "waiting", job.session == "job-\(job.id)",
              JobReply.mayRun(lastEvent: job.lastEvent) else { return .refuse(staleLine(pill)) }
        switch JobReply.check(text) {
        case .failure(let problem): return .refuse(problem.message)
        case .success(let checked): return .answer(job, checked)
        }
    }

    static func readsAsChat(_ text: String) -> Bool {
        NamedWorkerRequest(text) != nil || ChatTaskLookup(text) != nil || ChatTaskClose.requested(text)
    }

    static func chatLine(_ pill: AnswerPill) -> String {
        "This reads like a request for the home agent. Nothing was sent. Clear the target to send it there, or reword it as an answer to \(pill.title)."
    }

    static func staleLine(_ pill: AnswerPill) -> String {
        "\(pill.title) no longer waits for this answer. Nothing was sent. Clear the target to send it to the chat."
    }
}

struct AnswerReceipt: Equatable {
    var title: String
    var job: Int
    var text: String
    var line: String
    var sent: Bool
}
