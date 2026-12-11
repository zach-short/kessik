import SwiftUI

// The new task UI, phase 1 (item 126): one state mapping, one row model, the compact task lines of
// the chat, and the phone's own record of when the owner last opened a task. Everything here reads
// data the phone already has (jobs, cards and the owner's own tasks). Nothing here starts, approves,
// pushes or answers a job, and no job text leaves the phone.

/// The state of a task as the task UI draws it: the state word, its color and its ring.
struct TaskLook: Equatable {
    enum State: Equatable {
        /// `approved` or `started`: the job runs.
        case working
        /// `waiting` with any last event but `stop`: the job asks the owner something.
        case needsInput
        /// `waiting` with the last event `stop`: the job finished its turn and waits for the owner's
        /// next message, with nothing to answer.
        case yourTurn
        /// `finished`: the job ended its turn; the work is ready to look at.
        case ready
        /// `failed`: the job could not start or could not go on.
        case failed
        /// An own task note that is open.
        case note
        /// An own task note that is finished.
        case noteDone
    }

    var state: State

    init(state: State) { self.state = state }

    /// The look of a job. Nil for `proposed` and `rejected` (and any other word): those are not
    /// tasks, so they never get a line or a row.
    init?(jobStatus: String, lastEvent: String? = nil) {
        switch jobStatus {
        case "approved", "started": state = .working
        case "waiting": state = JobLook.finishedTurn(lastEvent) ? .yourTurn : .needsInput
        case "finished": state = .ready
        case "failed": state = .failed
        default: return nil
        }
    }

    init(noteDone done: Bool) { state = done ? .noteDone : .note }

    /// The state word. A note that is open has none.
    var word: String? {
        switch state {
        case .working: "Working"
        case .needsInput: "Needs input"
        case .yourTurn: "Your turn"
        case .ready: "Ready for review"
        case .failed: "Could not finish"
        case .note: nil
        case .noteDone: "Done"
        }
    }

    var color: Color {
        switch state {
        case .working, .yourTurn: Theme.textSecondary
        case .needsInput: Theme.warning
        case .ready: Theme.online
        case .failed: Theme.danger
        case .note, .noteDone: Theme.textTertiary
        }
    }

    /// True when a compact chat line names the state: only a task that needs the owner or that
    /// could not finish. The other states stay quiet in the chat.
    var showsInChat: Bool { state == .needsInput || state == .failed }

    /// The order inside a group: what needs the owner first, then what runs, then the rest.
    var rank: Int {
        switch state {
        case .needsInput: 0
        case .failed: 1
        case .working: 2
        case .yourTurn: 3
        case .note: 4
        case .ready: 5
        case .noteDone: 6
        }
    }

    /// The most characters of a task title.
    static let titleLimit = 80

    /// A task's title: the first line of its text that is not blank, cut at 80 characters.
    static func title(_ text: String) -> String {
        let line = text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty } ?? ""
        guard line.count > titleLimit else { return line }
        return String(line.prefix(titleLimit)).trimmingCharacters(in: .whitespaces)
    }

    /// The time since the last change, short: "now", "1m", "5h", "3d". Pure, so a test sets `now`.
    static func age(_ date: Date, now: Date) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(date)))
        switch seconds {
        case ..<60: return "now"
        case ..<3600: return "\(seconds / 60)m"
        case ..<86_400: return "\(seconds / 3600)h"
        default: return "\(seconds / 86_400)d"
        }
    }

    /// The job's last event as a line for people. The mini sends a hook kind (`stop`, `needs`,
    /// `end`), `started`, or `start failed: <reason>`; a word it does not know is shown as sent.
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

/// One task as the Tasks tab, the thread and the chat draw it: a job past approval, or one of the
/// owner's own task notes. Job text is kept for the screen only.
struct TaskItem: Identifiable, Equatable {
    enum Kind: Hashable {
        case job(Int)
        case note(Int)
    }

    var kind: Kind
    /// The first line of the task text, cut.
    var title: String
    /// The whole task text: the owner's request for a job, the title for a note.
    var request: String
    /// The repo, which is the group. Nil for a note with no repo.
    var repo: String?
    /// The job's status word, or "" for a note.
    var status: String
    var look: TaskLook
    var lastEvent: String?
    /// When the task last changed, as the mini sends it (ISO 8601).
    var updatedAt: String?
    /// The job's tmux session, only while the job can have one.
    var session: String?
    /// A note's due day, such as 2026-12-31.
    var due: String?

    var id: Kind { kind }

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

    /// A job from the jobs list. Nil for a job that is not a task (proposed or rejected).
    init?(job: Assistant.Job) {
        guard let look = TaskLook(jobStatus: job.status, lastEvent: job.lastEvent) else { return nil }
        kind = .job(job.id)
        title = TaskLook.title(job.task)
        request = job.task
        repo = job.repo
        status = job.status
        self.look = look
        lastEvent = job.lastEvent
        updatedAt = job.updatedAt
        session = JobActivityTarget.canHaveSession(status: job.status) && !job.session.isEmpty ? job.session : nil
    }

    /// A card in the chat. The job of the same id, when the jobs list has it, is newer than the
    /// card, so its status and time win. Nil for a card that is not a task.
    init?(card: Assistant.Card, job: Assistant.Job? = nil) {
        if let job, job.id == card.id, let item = TaskItem(job: job) {
            self = item
            return
        }
        guard let look = TaskLook(jobStatus: card.status, lastEvent: card.lastEvent) else { return nil }
        kind = .job(card.id)
        title = TaskLook.title(card.task)
        request = card.task
        repo = card.repo
        status = card.status
        self.look = look
        lastEvent = card.lastEvent
        // The card carries no session name; the job's session is `job-<id>`.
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

    var date: Date? { updatedAt.flatMap(Self.parse) }

    /// The line under the title, after the state word: the job's last event, or a note's due day.
    var detail: String? {
        if isNote {
            guard look.state == .note, let due, let day = Self.day(due) else { return nil }
            return "Due " + day.formatted(.dateTime.month(.abbreviated).day())
        }
        return TaskLook.eventLine(lastEvent)
    }

    /// The agent activity view's input for the thread.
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

    /// A due day such as 2026-12-31, in the phone's calendar.
    static func day(_ text: String) -> Date? {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }
}

/// The two lists of the Tasks tab.
enum TaskScope: String, CaseIterable, Identifiable {
    case today, all

    var id: String { rawValue }
    var title: String { self == .today ? "Today" : "All" }

    /// Today: jobs that work or need input, jobs that changed today, open notes due today or
    /// earlier or with no due day, and notes finished today. All: everything (archived jobs are
    /// not in the jobs list).
    func includes(_ item: TaskItem, now: Date, calendar: Calendar = .current) -> Bool {
        guard self == .today else { return true }
        let today = calendar.isDate(item.date ?? .distantPast, inSameDayAs: now)
        switch item.look.state {
        case .working, .needsInput, .yourTurn: return true
        case .ready, .failed, .noteDone: return today
        case .note:
            guard let due = item.due, let day = TaskItem.day(due) else { return true }
            return calendar.startOfDay(for: day) <= calendar.startOfDay(for: now)
        }
    }
}

/// One group of the Tasks tab: a repo, or the owner's own notes with no repo.
struct TaskGroup: Identifiable, Equatable {
    /// The repo, or nil for "Your tasks".
    var repo: String?
    var items: [TaskItem]

    static let ownName = "Your tasks"

    var id: String { repo ?? "" }
    var name: String { repo ?? Self.ownName }

    /// Groups the tasks by repo. Repo groups come by their newest change; "Your tasks" comes last.
    /// Inside a group, what needs the owner comes first, then the newest.
    static func make(_ items: [TaskItem]) -> [TaskGroup] {
        let byRepo = Dictionary(grouping: items, by: \.repo)
        let groups = byRepo.map { repo, list in
            TaskGroup(repo: repo, items: list.sorted { a, b in
                if a.look.rank != b.look.rank { return a.look.rank < b.look.rank }
                return (a.date ?? .distantPast) > (b.date ?? .distantPast)
            })
        }
        return groups.sorted { a, b in
            if (a.repo == nil) != (b.repo == nil) { return b.repo == nil }
            let newestA = a.items.compactMap(\.date).max() ?? .distantPast
            let newestB = b.items.compactMap(\.date).max() ?? .distantPast
            if newestA != newestB { return newestA > newestB }
            return a.name < b.name
        }
    }
}

/// How the chat draws its messages: one message, or a run of cards past approval drawn as one
/// compact list of task lines.
enum TaskChatRow: Identifiable, Equatable {
    case message(Assistant.Message)
    case tasks([Assistant.Message])

    /// The id of the row's last message, so a scroll to the newest message finds its row.
    var id: Int {
        switch self {
        case .message(let m): m.id
        case .tasks(let list): list.last?.id ?? 0
        }
    }

    /// True for a message whose card is past approval: it draws as a task line. A proposed card
    /// (with its approve buttons) and a rejected card keep the full card.
    static func isTaskLine(_ message: Assistant.Message) -> Bool {
        guard let card = message.card else { return false }
        return TaskLook(jobStatus: card.status) != nil
    }

    static func rows(_ messages: [Assistant.Message]) -> [TaskChatRow] {
        var rows: [TaskChatRow] = []
        for message in messages {
            if isTaskLine(message) {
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

/// The phone's own record of a job's changes since the owner last opened its thread: the update
/// time seen at the last open, then each other update time the phone saw since. A job with no
/// record (never opened on this phone) shows no count.
struct TaskSeen: Equatable {
    var seen: String
    var later: [String] = []

    var newCount: Int { later.count }

    /// The record after a jobs list showed `updatedAt`.
    func observed(_ updatedAt: String) -> TaskSeen {
        guard updatedAt != seen, !later.contains(updatedAt) else { return self }
        return TaskSeen(seen: seen, later: later + [updatedAt])
    }
}

/// Where the seen records live: one list of update times per Mac and job, in the phone's
/// defaults. The first time is the one seen at the last open.
enum TaskSeenStore {
    static let key = "taskSeen"

    static func recordKey(mac: UUID?, job: Int) -> String { "\(mac?.uuidString ?? "none")/\(job)" }

    static func record(mac: UUID?, job: Int, defaults: UserDefaults = .standard) -> TaskSeen? {
        guard let list = all(defaults)[recordKey(mac: mac, job: job)], let first = list.first else { return nil }
        return TaskSeen(seen: first, later: Array(list.dropFirst()))
    }

    /// Notes each job's update time. Only a job with a record is noted.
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

    /// The thread opens: returns the count to show, then the job counts as seen at `updatedAt`.
    static func open(mac: UUID?, job: Int, updatedAt: String?, defaults: UserDefaults = .standard) -> Int {
        let count = record(mac: mac, job: job, defaults: defaults)
            .map { updatedAt.map($0.observed) ?? $0 }?.newCount ?? 0
        guard let updatedAt else { return count }
        var store = all(defaults)
        store[recordKey(mac: mac, job: job)] = [updatedAt]
        defaults.set(store, forKey: key)
        return count
    }

    private static func all(_ defaults: UserDefaults) -> [String: [String]] {
        (defaults.dictionary(forKey: key) as? [String: [String]]) ?? [:]
    }
}

/// What the thread cover opens: the task and the count of updates since the last open.
struct TaskThreadTarget: Identifiable, Equatable {
    var item: TaskItem
    var newCount: Int

    var id: TaskItem.Kind { item.kind }

    /// Opens a task's thread: a job reads and resets its seen record; a note has none.
    static func open(_ item: TaskItem, mac: UUID?) -> TaskThreadTarget {
        guard let job = item.jobID else { return TaskThreadTarget(item: item, newCount: 0) }
        return TaskThreadTarget(item: item, newCount: TaskSeenStore.open(mac: mac, job: job, updatedAt: item.updatedAt))
    }
}

// MARK: - Views

/// The state ring of a task: a spinner ring while it works, an amber half ring while it needs the
/// owner, a green ring when it is ready, a mark when it could not finish, and the plain check circle
/// for a note.
struct TaskRing: View {
    var look: TaskLook

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 20
    @State private var turning = false

    /// The ring grows with the text, up to a size that still fits its 44 pt column.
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
        case .ready, .yourTurn:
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
        case .noteDone:
            Image(systemName: "checkmark.circle.fill")
                .resizable()
                .scaledToFit()
                .foregroundStyle(Theme.textTertiary)
        }
    }
}

/// The small connector at the leading side of a task line: a line down from the run above and a
/// short arm to the line's icon. The last line of a run ends at the arm.
private struct ThreadGlyph: Shape {
    var last: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let x = rect.minX + rect.width * 0.3
        path.move(to: CGPoint(x: x, y: rect.minY))
        path.addLine(to: CGPoint(x: x, y: last ? rect.midY : rect.maxY))
        path.move(to: CGPoint(x: x, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return path
    }
}

/// One compact task line in the chat: the thread glyph, a bubble icon and the title on one line,
/// with a middle dot and the state word only when the task needs the owner or could not finish.
/// A tap opens the task's thread. It starts, approves and answers nothing.
struct TaskLine: View {
    var item: TaskItem
    var last: Bool
    var onOpen: () -> Void

    @ScaledMetric(relativeTo: .subheadline) private var glyphWidth: CGFloat = 18

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: Theme.Space.s) {
                ThreadGlyph(last: last)
                    .stroke(Theme.textQuaternary, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                    .frame(width: glyphWidth)
                    .accessibilityHidden(true)
                Image(systemName: "bubble.left")
                    .font(.appFootnote)
                    .foregroundStyle(Theme.textSecondary)
                    .accessibilityHidden(true)
                // The title gives way first, so the state word always shows in full.
                Text(verbatim: item.title)
                    .font(.appSubheadline)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                if let state {
                    state
                        .font(.appSubheadline)
                        .lineLimit(1)
                        .fixedSize()
                }
                Spacer(minLength: 0)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityText)
        .accessibilityHint("Opens the task")
    }

    /// A middle dot and the state word, only for a task that needs the owner or could not finish.
    private var state: Text? {
        guard item.look.showsInChat, let word = item.look.word else { return nil }
        return Text(verbatim: "\u{00B7} ").foregroundStyle(Theme.textTertiary)
            + Text(verbatim: word).fontWeight(.medium).foregroundStyle(item.look.color)
    }

    private var accessibilityText: String {
        guard item.look.showsInChat, let word = item.look.word else { return "Task: \(item.title)" }
        return "Task: \(item.title). \(word)"
    }
}

/// A run of task lines in the chat, with a quiet "Show tasks" link under it.
struct TaskLineList: View {
    var items: [TaskItem]
    var onOpen: (TaskItem) -> Void
    var onShowTasks: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                TaskLine(item: item, last: index == items.count - 1) { onOpen(item) }
            }
            Button(action: onShowTasks) {
                Text("Show tasks")
                    .font(.appFootnote.weight(.medium))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.leading, Theme.Space.xs)
        }
    }
}

/// The line at the end of the chat for a job that waits for the owner. It is drawn from the jobs
/// list, not stored. The question text is not on the phone yet, so it names the state only.
struct NeedsInputLine: View {
    var item: TaskItem
    var onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
                Image(systemName: "bubble.left")
                    .font(.appFootnote)
                    .foregroundStyle(Theme.textSecondary)
                    .accessibilityHidden(true)
                (Text(verbatim: item.title)
                    .font(.appBody)
                    .foregroundStyle(Theme.textPrimary)
                    .underline(true, color: Theme.textQuaternary)
                 + Text(verbatim: " ")
                 + Text(verbatim: "\u{2022}")
                    .font(.appBody)
                    .foregroundStyle(Theme.accent)
                 + Text(" needs your input.")
                    .font(.appBody)
                    .foregroundStyle(Theme.textSecondary))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(item.title) needs your input")
        .accessibilityHint("Opens the task")
    }
}

// MARK: - Samples

#if DEBUG
/// Synthetic tasks for simulator screenshots, where no Mac answers. Debug builds only:
/// `-KessikSampleTasks` fills the Tasks tab and the chat, `-KessikSampleTasksEmpty` shows an
/// empty Tasks tab, and `-KessikSampleProposed` shows a chat with a proposed card.
enum TaskSamples {
    static var on: Bool { ProcessInfo.processInfo.arguments.contains("-KessikSampleTasks") }
    static var empty: Bool { ProcessInfo.processInfo.arguments.contains("-KessikSampleTasksEmpty") }
    static var proposed: Bool { ProcessInfo.processInfo.arguments.contains("-KessikSampleProposed") }
    static var any: Bool { on || empty || proposed }
    /// `-KessikSampleOpenTasks` switches to the Tasks tab at launch; `-KessikSampleThread` also
    /// opens the thread of the task that needs input.
    static var openTasks: Bool { ProcessInfo.processInfo.arguments.contains("-KessikSampleOpenTasks") || openThread }
    static var openThread: Bool { ProcessInfo.processInfo.arguments.contains("-KessikSampleThread") }
    /// `-KessikSampleAll` shows the All list, so every state is on screen.
    static var allScope: Bool { ProcessInfo.processInfo.arguments.contains("-KessikSampleAll") }

    private static func ago(_ minutes: Int) -> String {
        let f = ISO8601DateFormatter()
        return f.string(from: Date.now.addingTimeInterval(TimeInterval(-60 * minutes)))
    }

    static var jobs: [Assistant.Job] {
        [
            job(41, "kessik", "Add a calm empty state to the sessions list", "waiting", "needs", 3),
            job(42, "kessik", "Fix the spacing of the chat composer at large text sizes", "started", "started", 1),
            job(43, "home-server", "Add a health check for the mail loop and report it in the digest", "finished", "stop", 300),
            job(44, "home-server", "Move the backup job to run after midnight", "failed", "start failed: tmux", 2900),
            job(45, "sandbox", "Try the new list style in a small test app", "started", "started", 12),
            job(46, "kessik", "Update the changelog with the newest changes", "waiting", "stop", 20),
        ]
    }

    static var notes: [Assistant.Task] {
        [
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

    /// A chat with a compact list of three task lines.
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

    /// A chat with a proposed card, which keeps its approve buttons.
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
