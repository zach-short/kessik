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
        /// `finished` with a readable check that passed, waiting for an explicit review.
        case ready
        /// `finished` with no readable check (item 192): the job ended, and there is nothing to
        /// review. The owner still opens it once, but it never says "Ready for review".
        case finished
        /// `failed`, with no acknowledgement from a previous version.
        case failed
        /// An acknowledged result, including acknowledgements from older versions.
        case done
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
        case "finished": state = .finished
        case "failed": state = .failed
        default: return nil
        }
    }

    init(noteDone done: Bool) { state = done ? .noteDone : .note }

    /// The look of a Kessik Desk task. Completed Desk tasks stay `.finished` (never `.ready`)
    /// because `kessik-phone` reports ledger facts and does not verify results.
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

    /// The one word for a job that finished (item 192), used by the task list, the Home digest and
    /// the task page. A word that says "Ready for review" needs a readable check: the phone's own
    /// verified check. A finished job with none says "Finished". The owner's review turns it into
    /// "Done", or "Test passed" when the check passed. Nil for a job that has not finished.
    static func finishedWord(status: String, verified: Bool, reviewed: Bool) -> String? {
        guard status == "finished" else { return nil }
        if reviewed { return verified ? "Test passed" : "Done" }
        return verified ? "Ready for review" : "Finished"
    }

    /// True when the owner can mark the result Done without more work: a result waiting for review
    /// or a finished job with no readable check (item 192). One rule for the swipe and the thread bar.
    var canMarkDone: Bool { state == .ready || state == .finished }

    /// The state word. A note that is open has none.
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
        case .finished: 6
        case .noteDone: 7
        case .done: 8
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
        case desk(String)
    }

    var kind: Kind
    var model: String?
    /// Override state word for Kessik Desk tasks (e.g., `"Stopped"`, `"Idle"`, `"Finished"`).
    var deskStateWord: String? = nil
    /// The Mac's `read_at` clock from the `kessik-phone` read that produced this Desk task.
    var deskReadAt: Date? = nil
    /// Seconds since this Desk task changed at `deskReadAt` (`age_s`).
    var deskAgeS: Double? = nil
    /// The word the list draws for the task. Item 192 makes it the one word of the page and the digest.
    var stateWord: String? {
        if let deskStateWord { return deskStateWord }
        if let word = TaskLook.finishedWord(status: status, verified: verified, reviewed: look.state == .done) {
            return word
        }
        return verified && look.state == .done ? "Test passed" : look.word
    }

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
    var workerUpdate: String?
    var verified = false
    var question: TaskQuestion?
    /// A note's due day, such as 2026-12-31.
    var due: String?
    /// The job's update time the owner saw at the last open or mark, from `TaskSeenStore`. Nil
    /// when the owner has not opened the job on this phone.
    var seenUpdate: String?

    var id: Kind { kind }

    /// True for a job that ended: it finished, or it failed.
    var ended: Bool { !isNote && !isDesk && (verified || status == "finished" || status == "failed") }

    /// A local acknowledgement covers only the version of the result that was reviewed.
    func seen(_ update: String?) -> TaskItem {
        var copy = self
        copy.seenUpdate = update
        if let update, ended, Self.covers(seen: update, updatedAt: updatedAt) {
            copy.look = TaskLook(state: .done)
        }
        return copy
    }

    /// The item with this phone's seen record for the Mac applied.
    func seen(mac: UUID?, defaults: UserDefaults = .standard) -> TaskItem {
        guard let job = jobID else { return self }
        return seen(TaskSeenStore.record(mac: mac, job: job, defaults: defaults)?.seen)
    }

    /// True when a seen update time is at or after the job's last change. A job with no update
    /// time is never counted as seen from the record alone.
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

    /// A job from the jobs list. Nil for a job that is not a task (proposed or rejected).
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

    /// A card in the chat. The job of the same id, when the jobs list has it, is newer than the
    /// card, so its status and time win. Nil for a card that is not a task.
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

    /// The line under the title, after the state word: the job's last event, or a note's due day.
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

    /// Today (item 137): every job that needs the owner, on any day (Working, Needs input, Your
    /// turn, Ready for review, and Could not finish until it is opened), open notes due today or
    /// earlier or with no due day, and notes finished today. A Done job is never in Today. All:
    /// everything (archived jobs are not in the jobs list), with Done jobs in their own group.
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

/// One group of the Tasks tab: a repo, the owner's own notes with no repo, or the Done jobs.
struct TaskGroup: Identifiable, Equatable {
    /// The repo, or nil for "Your tasks" and for the Done group.
    var repo: String?
    var items: [TaskItem]
    /// True for the one Done group, which comes last and starts closed (item 137).
    var done = false

    static let ownName = "Personal notes"
    static let doneName = "Done"
    /// The Done group's id. A repo name never holds a NUL, so no repo can take it.
    static let doneID = "\u{0}done"

    var id: String { done ? Self.doneID : repo ?? "" }
    var name: String { done ? Self.doneName : repo ?? Self.ownName }

    /// Groups the tasks by repo. Repo groups come by their newest change; "Your tasks" comes after
    /// them; the Done jobs come last, in one group, newest first. Inside a group, what needs the
    /// owner comes first, then the newest.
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

/// How the chat draws its messages: one message, or a run of cards past approval drawn as one
/// compact list of task lines.
enum TaskChatRow: Identifiable, Equatable {
    case message(Assistant.Message)
    case tasks([Assistant.Message])
    /// Item 128: a run of adjacent `started` notices, drawn as one compact list of task lines.
    case started([Assistant.Message])
    /// Item 128: one other task notice (needs input, ready, finished, failed).
    case notice(Assistant.Message)

    /// The id of the row's last message, so a scroll to the newest message finds its row.
    var id: Int {
        switch self {
        case .message(let m), .notice(let m): m.id
        case .tasks(let list), .started(let list): list.last?.id ?? 0
        }
    }

    /// True for a message whose card is past approval: it draws as a task line. A proposed card
    /// (with its approve buttons) and a rejected card keep the full card.
    static func isTaskLine(_ message: Assistant.Message) -> Bool {
        guard let card = message.card else { return false }
        return TaskLook(jobStatus: card.status) != nil
    }

    static func isArchived(_ card: Assistant.Card, job: Assistant.Job?) -> Bool {
        guard let job, job.id == card.id else { return card.archivedAt != nil }
        return job.archivedAt != nil
    }

    /// Keep unmatched questions reachable at the end of the primary chat.
    /// Approval and rejection cards do not contain a live task link.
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
                // A notice of an unknown kind or with no task draws nothing.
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
    static func open(mac: UUID?, job: Int, updatedAt: String?, now: Date = .now,
                     defaults: UserDefaults = .standard) -> Int {
        let count = record(mac: mac, job: job, defaults: defaults)
            .map { updatedAt.map($0.observed) ?? $0 }?.newCount ?? 0
        markSeen(mac: mac, job: job, updatedAt: updatedAt, now: now, defaults: defaults)
        return count
    }

    /// The job counts as seen at `updatedAt`, now, with no thread opened: the swipe on a Ready for
    /// review line (item 137). A job with no update time is not marked.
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

    /// When the owner last saw each job (opened or marked), on the phone's clock.
    static let seenAtKey = "taskSeenAt"
    /// A Done job is archived on the mini this long after the owner saw it.
    static let archiveAfter: TimeInterval = 7 * 86_400

    static func seenAt(mac: UUID?, job: Int, defaults: UserDefaults = .standard) -> Date? {
        seenTimes(defaults)[recordKey(mac: mac, job: job)].flatMap(TaskItem.parse)
    }

    /// The Done jobs to archive now: seen 7 days ago or more. A Done job with no seen time (seen
    /// before this phone kept one) starts its 7 days now.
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

    /// Drops the records of jobs the mini archived, so the phone keeps no record of them.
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

/// What the thread cover opens: the task and the count of updates since the last open.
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

/// A single, read-only link to the actual worker. The title and status wrap
/// independently. A question keeps its checked reply path in the task thread.
struct TaskLine: View {
    var item: TaskItem
    var onOpen: () -> Void
    /// Item 128: set for a task whose question the chat can answer and that the pill does not
    /// name yet. The tap moves the pill to this task; it sends nothing.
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

/// Keep each task attached to its original turn. The shell provides the Tasks shortcut.
struct TaskLineList: View {
    var items: [TaskItem]
    var onOpen: (TaskItem) -> Void
    /// Item 128: the jobs that offer Answer (answerable, and not the pill's job now).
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

/// Item 128: the small control that moves the answer target to one task. It sends nothing.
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

/// Item 128: one code-built task notice other than `started`: the task as an inline link, the
/// fixed phrase for its kind, and the job's question as a quote when the phone read a plain one.
/// No model wrote any of it.
struct TaskNoticeRow: View {
    var kind: TaskNoticeKind
    var ref: TaskNoticeRef
    /// The job now, when the phone's list has it. Without it the line is display only.
    var item: TaskItem?
    var onOpen: ((TaskItem) -> Void)?
    var onAnswer: (() -> Void)?
    @Environment(\.channelAccent) private var accent

    /// True while the task still needs the owner, from the live job (else the ref's state).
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

/// Item 128: the target pill over the chat box. It shows the task the next send answers, and an
/// x that clears it. When the task stopped waiting the pill says so, and a send is refused.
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
/// The data a UI test fixture puts in place of the samples below.
struct TaskSampleData {
    var jobs: [Assistant.Job] = []
    var notes: [Assistant.Task] = []
    var seenJobs: Set<Int> = []
    var chat: [Assistant.Message] = []
    /// One older page, which loads when the top of the chat comes into view.
    var older: [Assistant.Message] = []
    /// A message that arrives 3 seconds after the chat loads.
    var late: Assistant.Message?
    var thinking = false
    /// The jobs list opens in select mode.
    var selectsJobs = false
    /// The worker's screen of each job, by job id, as one pane read returns it (row 185). The task
    /// page reads it in place of the live pane read. A job with none has no screen.
    var screens: [Int: String] = [:]
    /// The reads a chat suggestion is checked against (row 185): the jobs above count as read, with
    /// these projects and drafts. Nil leaves the chat's suggestions as they were.
    var suggestionReads: SuggestionReads?

    struct SuggestionReads {
        var repos: [String]
        var drafts: [Assistant.Draft]
    }
}

/// Synthetic tasks for simulator screenshots, where no Mac answers. Debug builds only:
/// `-KessikSampleTasks` fills the Tasks tab and the chat, `-KessikSampleTasksEmpty` shows an
/// empty Tasks tab, and `-KessikSampleProposed` shows a chat with a proposed card.
enum TaskSamples {
    static var on: Bool { SampleFlag.on("-KessikSampleTasks") }
    static var empty: Bool { SampleFlag.on("-KessikSampleTasksEmpty") }
    static var proposed: Bool { SampleFlag.on("-KessikSampleProposed") }
    static var any: Bool { on || empty || proposed }
    /// `-KessikSampleOpenTasks` switches to the Tasks tab at launch; `-KessikSampleThread` also
    /// opens the thread of the task that needs input.
    static var openTasks: Bool { SampleFlag.on("-KessikSampleOpenTasks") || openThread }
    static var openThread: Bool { SampleFlag.on("-KessikSampleThread") }
    /// `-KessikSampleAll` shows the All list, so every state is on screen.
    static var allScope: Bool { SampleFlag.on("-KessikSampleAll") }
    /// `-KessikSampleDone` closes the repo groups and opens the Done group, so the whole group
    /// order, with Done last, is on one screen (item 137).
    static var doneShown: Bool { SampleFlag.on("-KessikSampleDone") }

    private static func ago(_ minutes: Int) -> String {
        let f = ISO8601DateFormatter()
        return f.string(from: Date.now.addingTimeInterval(TimeInterval(-60 * minutes)))
    }

    static var fixture: TaskSampleData?

    /// The worker's screen of a job that a fixture set, or nil. Nil outside the sample mode.
    static func screen(job: Int) -> String? { any ? fixture?.screens[job] : nil }

    /// False in the UI test mode, which must not write the saved settings: it sets the seen
    /// records for the launch itself.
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

    /// The sample jobs the owner has seen since they ended: they draw as Done (item 137).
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


/// Read a bounded set of recent waiting panes on entry or refresh. Keep no transcript.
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


/// A number names a job on this login. Never substitute a recent task.
struct NamedWorkerRequest: Equatable {
    let id: Int
    let closing: Bool
    private(set) var question: String?

    /// Match a complete question with one explicit task number. Never select a
    /// worker from an example, a conditional or instructions in the same message.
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
        // Keep tasks from the latest request together. Never substitute an older
        // task when the last one has already closed.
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


/// Resolve a read against the task cards the owner can see. Never look up an
/// unrelated job by position in the Mac's list, even if the original job ended.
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

/// Item 161: a question about a task in the owner's own words, such as "did the auth fix pass?".
/// Read only. Text that carries an instruction, a condition or a second request is never a lookup,
/// so a lookup cannot send anything to a worker. Only current, unarchived jobs can match. When
/// the evidence does not single out one task, the owner chooses between the tasks that fit.
struct LooseTaskQuestion: Equatable {
    enum Match: Equatable {
        case one(Assistant.Job)
        case choice([Assistant.Job])
        case none
    }

    /// Words that name the task. Each one must appear in the task's evidence.
    let terms: [String]
    /// Words such as "fix" or "change" that fit many tasks. They only break ties.
    let generic: [String]
    /// An explicit task number, as in "did task 57 pass".
    let number: Int?
    /// Words one letter away from a progress word, such as "stack" (stuck) or "finsh" (finish).
    let near: [String]
    /// The plain progress words in the question.
    let cueWords: [String]
    /// The question says "it", "this" or "that", so it may mean the task discussed last.
    let pointsBack: Bool

    static let maxChoices = 3

    private static let questionWords: Set<String> = [
        "did", "does", "do", "is", "was", "has", "have", "had", "how", "hows", "what", "whats", "any",
        "are", "were", "why", "where", "wheres", "didnt", "isnt", "hasnt", "doesnt",
    ]
    /// The question must ask about progress or a result.
    private static let cues: Set<String> = [
        "pass", "passed", "passing", "fail", "failed", "failing", "done", "finish", "finished", "land",
        "landed", "work", "worked", "working", "going", "go", "gone", "went", "status", "ready", "need",
        "needs", "blocked", "blocking", "stuck", "merged", "shipped", "running", "happen", "happened",
        "changed", "updated", "verify", "verified", "wrong", "broke", "broken", "through", "waiting",
        "left", "progress", "news", "complete", "completed", "succeed", "succeeded", "ok", "okay",
    ]
    /// Words that ask for an action, a condition or a second request. The text stays in Chat.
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
    /// Each group names the same subject in different words.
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
        // One question only. A second sentence can carry an instruction.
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
        // A word one letter away from a progress word ("stack" and "stuck") may name the work.
        // It is never dropped here; `match` decides with the jobs in view.
        near = rest.filter(Self.nearCue)
        terms = rest.filter { !Self.genericWords.contains($0) && !Self.nearCue($0) }
        generic = rest.filter { Self.genericWords.contains($0) }
        cueWords = words.filter(Self.cues.contains)
        pointsBack = words.contains(where: Self.pointers.contains)
    }

    /// One letter away from a progress word, as in "finsh". "Change" names a task, not "changed".
    private static func nearCue(_ word: String) -> Bool {
        guard word.count >= 5, !cues.contains(word), !genericWords.contains(word) else { return false }
        return cues.contains { $0.count >= 5 && distance($0, word) <= 1 }
    }

    /// True when the owner's word names the evidence word: the same word, a stem, a synonym,
    /// a clear abbreviation or a one-letter typing error.
    static func same(_ said: String, _ known: String) -> Bool {
        if plain(said, known) { return true }
        guard said.count >= 4, known.count >= 4, said.first == known.first else { return false }
        return distance(said, known) <= (said.count >= 8 ? 2 : 1)
    }

    /// The same word, a stem, a synonym or a clear abbreviation: no typing error.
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

    /// Optimal string alignment distance: insertions, deletions, changes and swaps of neighbors.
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

    /// A job the owner can ask about: current, unarchived and a task.
    private static func askable(_ job: Assistant.Job) -> Bool {
        job.archivedAt == nil && TaskItem(job: job) != nil
    }

    /// The owner's words for a job: its task, its project and each request that produced a card
    /// for exactly this job. A card for another number, path or task adds nothing.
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

    /// `active` is the project of the task this chat discussed last, `last` its number.
    func match(jobs: [Assistant.Job], messages: [Assistant.Message], active: String?, last: Int?) -> Match {
        let open = jobs.filter(Self.askable)
        let known = open.map { (job: $0, words: Self.evidence($0, messages: messages)) }
        // A near word names the work when a plain progress word stands beside it ("did the stack
        // fix land?") or when a current task uses it. Only otherwise is it a mistyped progress word.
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
            // A progress word that is also in a task's name ("the stuck fix") may name that task.
            let naming = Set(cueWords.filter { word in
                known.contains { $0.words.contains { Self.stem($0) == Self.stem(word) } }
            })
            let another = cueWords.filter { !naming.contains($0) }.count + misspelled > 0
            guard pointsBack else {
                // "Did the stack fix land?" names a task. It never means the task discussed last.
                guard another, !naming.isEmpty else { return .none }
                return Self.best(terms: cueWords.filter(naming.contains), generic: generic, known: known, active: active)
            }
            // "Did it pass?" names the task this chat discussed last, and nothing else. A word left
            // unexplained, or a progress word that names another task, makes that uncertain.
            guard misspelled == 0, let last else { return .none }
            if another, known.contains(where: { item in
                item.job.id != last && naming.contains { word in item.words.contains { Self.stem($0) == Self.stem(word) } }
            }) { return .none }
            let found = open.filter { $0.id == last }
            return found.count == 1 ? .one(found[0]) : .none
        }
        return Self.best(terms: terms, generic: generic, known: known, active: active)
    }

    /// Item 187: the number names one task and the title words may name another. The number opens
    /// its task when no word fits any task, or when its task fits the words as well as any other.
    /// Otherwise the owner chooses between the numbered task and the tasks the words fit best; with
    /// more than `maxChoices` in all, the text stays in Chat. The words count first in a task's
    /// evidence, then in its title alone, so a word from a shared request does not settle it.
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
            // A word as written beats a word one letter away: "stack" is #90's word, not "stuck".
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

/// Item 161: where Chat sends a question in loose words. ChatView performs exactly this result,
/// so the tests check the real destination. No case reaches the worker.
enum LooseTaskRoute: Equatable {
    /// The read-only discussion (`task-ask`) for this job. Never the worker's own thread.
    case taskAsk(Assistant.Job)
    /// Two or three tasks fit. The owner chooses; each line shows its project and number.
    case choose([Assistant.Job])
    /// Not a question about a task, or no current task fits. The text goes to Chat.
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

    /// The project that breaks a tie: the task this chat discussed last, else the board read last.
    static func activeProject(lastAsked: Int?, jobs: [Assistant.Job], boardRead: String?) -> String? {
        lastAsked.flatMap { id in jobs.first { $0.id == id }?.repo } ?? boardRead
    }

    /// The owner tapped one of the offered tasks. It opens only if a fresh read still shows that
    /// same task, current and unarchived.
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

/// One task a code-built notice names (home-server item 219): `{"kind": "job", "job", "thread",
/// "title", "state"}`. A ref of another kind or shape reads as nothing.
struct TaskNoticeRef: Equatable {
    var job: Int
    var thread: Int?
    var title: String
    var state: String?
}

/// The kind of a notice, read leniently: a value that is not a string reads as no kind, so the
/// message draws nothing and the rest of the page still decodes (review N4).
struct TaskNoticeName: Decodable, Equatable {
    var name: String?

    init(_ name: String?) { self.name = name }

    init(from decoder: Decoder) throws {
        name = try? decoder.singleValueContainer().decode(String.self)
    }
}

/// The refs of a notice, read leniently: a malformed list or entry is dropped, never an error that
/// loses the whole page.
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

/// The notice kinds of home-server item 219. The phone writes each line from the kind and the
/// ref's title, so no model prose is shown as a task's state.
enum TaskNoticeKind: String, Equatable {
    case started
    case needsInput = "needs_input"
    case ready
    case finished
    case failed

    /// The line after the task link.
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
    /// A code-built task notice (item 219): role `notice`, a known kind and at least one job ref.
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

    /// The same job, in the same wait, as `job`.
    func names(_ job: Assistant.Job) -> Bool {
        job.id == self.job && job.repo == repo && job.task == task && job.path == path
            && job.session == session && job.updatedAt == updatedAt
    }
}

/// The pill. ChatView keeps one per Mac and login, saves it, and changes it only through these
/// functions.
struct AnswerPillState: Codable, Equatable {
    var pill: AnswerPill?

    /// The jobs whose question the chat may answer now, newest first: current, waiting after a
    /// finished turn (the only state item 113's checked send runs in), on the job's own session,
    /// with a plain question read from its pane. A permission prompt, a setup screen or no read
    /// question offers no Answer: those are answered in the task's thread.
    static func answerable(_ jobs: [Assistant.Job], question: (Assistant.Job) -> TaskQuestion?) -> [Assistant.Job] {
        jobs.filter { job in
            guard job.archivedAt == nil, job.status == "waiting", job.session == "job-\(job.id)",
                  JobReply.mayRun(lastEvent: job.lastEvent), let q = question(job) else { return false }
            return !q.permission && !q.setup
        }
        .sorted { ($0.updatedAt, $0.id) > ($1.updatedAt, $1.id) }
    }

    /// True while the pill's job is still answerable in the same wait.
    func live(_ answerable: [Assistant.Job]) -> Bool {
        guard let pill else { return false }
        return answerable.contains(where: pill.names)
    }

    /// New data, or the box emptied. Code never sets a pill. While the owner composes (text in the
    /// box or a send on its way) nothing changes: the pill never goes away under the owner's
    /// typing; if its task stopped waiting it stays, marked stale, so the send is refused and not
    /// sent to the chat or to another task. With an empty box a pill that is no longer live goes.
    mutating func refresh(answerable: [Assistant.Job], composing: Bool) {
        guard !composing, !live(answerable) else { return }
        pill = nil
    }

    /// The owner taps Answer on a task. Only a job answerable now can take the pill.
    mutating func choose(_ id: Int, answerable: [Assistant.Job]) {
        guard let job = answerable.first(where: { $0.id == id }) else { return }
        pill = AnswerPill(job)
    }

    /// The answer went, or the owner tapped the x: the next send goes to the chat. Nothing moves
    /// the pill to another open question.
    mutating func clear() { pill = nil }

    // Saved per Mac and login, so a relaunch keeps the owner's pick. A saved pill is shown and
    // routes only after `live` finds its job in the same wait; otherwise `refresh` drops it.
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

/// Item 128, review B1: whether the pill was on screen for the whole of the owner's typing. The
/// pill draws only while the primary chat is on top and visible; a send typed anywhere else (a
/// pushed page, a sheet, another tab) never answers a task, even when it lands in the primary chat.
struct AnswerVisibility: Equatable {
    /// True when, since the box last emptied, the owner composed while the pill could not be seen.
    private(set) var hiddenWhileComposing = false

    mutating func observe(composing: Bool, onTop: Bool) {
        if !composing { hiddenWhileComposing = false }
        else if !onTop { hiddenWhileComposing = true }
    }

    /// The primary chat left the screen (a page was pushed over it, or the tab changed). What is
    /// typed from now on was typed without the pill in view.
    mutating func disappeared() { hiddenWhileComposing = true }

    /// The owner tapped Answer in the primary chat: the pill is in view from now on, so what is
    /// in the box is sent with the pill on screen (review N1: a trip to the app switcher or Face ID
    /// mid-draft no longer leaves the tap without effect).
    mutating func tapped() { hiddenWhileComposing = false }

    /// The primary chat is back. Only an empty box starts clean.
    mutating func appeared(composing: Bool) {
        if !composing { hiddenWhileComposing = false }
    }
}

/// Item 128: what `ChatView.sendPending` does with one send, decided at the press from what was on
/// screen. Nil: the usual path to the chat.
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

/// Item 128: the task name in the shell's composer prompt while a pill is set. ChatView writes it;
/// the shell reads it.
@MainActor
@Observable
final class AnswerPrompt {
    static let shared = AnswerPrompt()
    var title: String?

    static func prompt(_ title: String?) -> String {
        title.map { "Answer \($0)" } ?? "Message"
    }
}

/// Item 128: where one send from the primary chat goes. ChatView performs exactly this result.
enum AnswerRoute: Equatable {
    /// The usual send to the primary chat (the home agent).
    case chat
    /// Item 113's checked send to this job's pane, with this text.
    case answer(Assistant.Job, String)
    /// Not sent anywhere. The text goes back into the box with this line.
    case refuse(String)

    /// True when the send needs a fresh job list before `decide`: only a composer send with a pill.
    /// A suggestion chip or a board choice always goes to the chat.
    static func targets(_ pill: AnswerPill?, fromComposer: Bool) -> Bool {
        pill != nil && fromComposer
    }

    /// `pill` is the pill on screen when the owner pressed send, `shownLive` whether it showed as
    /// live, and `fresh` the job list read after the press (nil when the read failed). The answer
    /// goes only to the pill's own job, and only while that job is in the same wait it was in
    /// when the pill was set. Anything else refuses; it never falls back to the chat or to
    /// another waiting task.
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

    /// Text the chat already reads as a request to the home agent: a numbered task question or
    /// close, a lookup of waiting work, or a close. With a pill set it goes nowhere: the owner
    /// clears the target to send it to the chat.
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

/// Item 128: what the chat shows after an answer went through the pill: the owner's words, the
/// task they went to, and the checked send's own outcome line.
struct AnswerReceipt: Equatable {
    var title: String
    var job: Int
    var text: String
    var line: String
    var sent: Bool
}
