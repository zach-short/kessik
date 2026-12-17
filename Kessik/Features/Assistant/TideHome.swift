import SwiftUI

/// Home uses current records only. A chat transcript is never evidence of open work.
struct HomeSuggestion: Identifiable, Equatable {
    enum Destination: Equatable { case tasks, question, board }
    var repo: String
    var title: String
    var reason: String
    var destination: Destination
    /// Lower comes first: 0 a waiting question, 2 a due note, 4 live work, 6 an open item.
    var priority = 0
    /// Set for a Kessik Desk task so tapping opens its `DeskTaskView` directly.
    var deskTaskID: String? = nil
    var id: String { deskTaskID.map { "desk:\($0)" } ?? repo }
    /// A waiting question or a note that is due today or overdue.
    var urgent: Bool { priority <= 2 }

    static func ranked(jobs: [Assistant.Job], notes: [Assistant.Task], projects: [String],
                       pinned: Set<String>, boards: [ProjectInspection.OpenItem], excluding: String?,
                       mac: UUID? = nil, now: Date = .now, defaults: UserDefaults = .standard) -> [Self] {
        struct Candidate {
            let row: HomeSuggestion
            let priority: Int
            let date: Date
        }
        let jobs = newest(jobs)
        var options = [Candidate]()
        func offer(_ repo: String, _ title: String, _ reason: String, _ priority: Int, _ date: Date,
                   _ destination: Destination = .tasks) {
            // A due note outranks live work, so it stays even in the project of the live task.
            // Nothing else from that project: the live task itself must not appear twice.
            guard !repo.isEmpty, repo != excluding || priority == 2 else { return }
            let star = pinned.contains(repo)
            let rank = priority - (star ? 1 : 0)
            let row = Self(repo: repo, title: title, reason: star ? "Pinned · " + reason : reason,
                           destination: destination, priority: rank)
            options.append(Candidate(row: row, priority: rank, date: date))
        }
        for job in jobs where job.archivedAt == nil {
            // With the Mac known, a result the owner already opened is not suggested again.
            guard let found = TaskItem(job: job) else { continue }
            let item = mac.map { found.seen(mac: $0, defaults: defaults) } ?? found
            let date = item.date ?? .distantPast
            switch item.look.state {
            case .needsInput: offer(job.repo, item.title, "Waiting for an answer", 0, date)
            case .working: offer(job.repo, item.title, "In progress", 4, date)
            case .failed where now.timeIntervalSince(date) < 86400:
                offer(job.repo, item.title, "Stopped in the last day", 4, date)
            default: break
            }
        }
        for note in notes where !note.done {
            guard let repo = note.repo else { continue }
            let due = note.due.flatMap(TaskItem.day)
            let today = Calendar.current.startOfDay(for: now)
            let dated = due.map { $0 <= today } == true
            let reason = dated ? (due == today ? "Due today" : "Overdue") : "Open project note"
            offer(repo, note.title, reason, dated ? 2 : 6, TaskItem.parse(note.createdAt) ?? .distantPast)
        }
        for board in boards where projects.contains(board.repo) {
            offer(board.repo, board.title, board.source, 6, Date(timeIntervalSince1970: board.modified), .board)
        }
        for repo in projects where pinned.contains(repo) {
            offer(repo, "Find the next task", "Nothing open found", 7, .distantPast, .question)
        }
        var seen = Set<String>()
        let sorted = options.sorted { a, b in
            if a.priority != b.priority { return a.priority < b.priority }
            if a.date != b.date { return a.date > b.date }
            return a.row.repo < b.row.repo
        }
        return Array(sorted.compactMap { seen.insert($0.row.repo).inserted ? $0.row : nil }.prefix(3))
    }

    /// Ranks remaining active Desk tasks and decisions that need the person for Cove Home,
    /// excluding the lead task already shown in focus.
    static func rankedDesk(
        tasks: [DeskPhone.TaskSummary],
        projects: [DeskPhone.Project],
        readAt: Date?,
        excludingTaskID: String?,
        now: Date = .now
    ) -> [Self] {
        struct Candidate {
            let row: HomeSuggestion
            let priority: Int
            let date: Date
        }
        let projectTitles = Dictionary(uniqueKeysWithValues: projects.map { ($0.id, $0.title) })
        var options: [Candidate] = []
        for task in tasks where task.id != excludingTaskID {
            let item = TaskItem(desk: task, projectTitle: projectTitles[task.projectId], readAt: readAt)
            let repo = item.repo ?? task.projectId
            let date = item.date ?? .distantPast
            if task.isWaitingOnYou {
                let reason = task.waitingOnYou?.kind == "approval" ? "Approval needed" : "Waiting for an answer"
                let row = Self(repo: repo, title: item.title, reason: reason, destination: .tasks, priority: 0, deskTaskID: task.id)
                options.append(Candidate(row: row, priority: 0, date: date))
            } else if task.isWorking {
                let row = Self(repo: repo, title: item.title, reason: "In progress", destination: .tasks, priority: 4, deskTaskID: task.id)
                options.append(Candidate(row: row, priority: 4, date: date))
            } else if (task.status == "failed" || task.status == "interrupted"),
                      item.date.map({ now.timeIntervalSince($0) < 86_400 }) ?? true {
                let reason = task.status == "interrupted" ? "Stopped recently" : "Stopped in the last day"
                let row = Self(repo: repo, title: item.title, reason: reason, destination: .tasks, priority: 4, deskTaskID: task.id)
                options.append(Candidate(row: row, priority: 4, date: date))
            }
        }
        let sorted = options.sorted { a, b in
            if a.priority != b.priority { return a.priority < b.priority }
            if a.date != b.date { return a.date > b.date }
            return a.row.title < b.row.title
        }
        return Array(sorted.prefix(3).map(\.row))
    }

    /// Item 168: one version per job. A repeated or late copy, such as a question already
    /// answered, gives way to the newest update and cannot hide another project's problem.
    static func newest(_ jobs: [Assistant.Job]) -> [Assistant.Job] {
        var best = [Int: Assistant.Job]()
        var order = [Int]()
        for job in jobs {
            guard let known = best[job.id] else { best[job.id] = job; order.append(job.id); continue }
            if let a = TaskItem.parse(job.updatedAt), let b = TaskItem.parse(known.updatedAt), a < b { continue }
            best[job.id] = job
        }
        return order.compactMap { best[$0] }
    }
}

/// What Home puts first, as a value a test can score.
enum HomeLead: Equatable {
    case task(TaskItem)
    case suggestion(HomeSuggestion)
    case none

    /// The settled order runs across both lists: a waiting question, then a due note, then live work.
    static func choose(item: TaskItem?, suggestions: [HomeSuggestion]) -> Self {
        if let first = suggestions.first, first.urgent, item?.look.state != .needsInput { return .suggestion(first) }
        if let item { return .task(item) }
        return suggestions.first.map { .suggestion($0) } ?? .none
    }

    /// What Home says when it has nothing to recommend, naming what is missing.
    static func missing(connected: Bool, macError: Bool, taskReadFailed: Bool) -> (title: String, body: String) {
        if !connected { return ("Connect your Mac", "Choose a Mac in Settings to start a conversation and see your tasks.") }
        if macError { return ("Your Mac did not answer", "Check the connection in Settings. Your chat and tasks stay on your Mac.") }
        if taskReadFailed {
            return ("Your tasks did not load", "Without your tasks, Home cannot recommend anything yet. Open Tasks to try again.")
        }
        return ("What is on your mind?", "Start a conversation or pin a project from the menu.")
    }
}

/// Item 178: the last live task Home showed, for one account, kept so a failed read can show it as old.
struct HomeKept: Equatable {
    var item: TaskItem
    var account: AssistantListAccount
    var at: Date

    /// Keeps the newest live task with the time it was read. A successful read that leads with
    /// no task (suggestions only) drops it, since the kept task is no longer the latest.
    /// Item 189: with `readAt`, the time is the last successful read, not the first time Home saw
    /// the task, and a read that found nothing drops the kept task.
    static func update(_ kept: Self?, given: TaskItem?, live: Bool, suggestions: Int,
                       account: AssistantListAccount, now: Date, readAt: Date? = nil) -> Self? {
        guard live else { return kept }
        if let given {
            guard let kept, kept.item == given, kept.account == account else {
                return Self(item: given, account: account, at: readAt ?? now)
            }
            return readAt.map { Self(item: given, account: account, at: max(kept.at, $0)) } ?? kept
        }
        return suggestions > 0 || readAt != nil ? nil : kept
    }
}

/// Item 178: what Home may conclude about the owner's tasks, which task stays in view and the one
/// safe next step. Shell owns the reads; Home judges what it receives and the assistant link's state.
struct HomeRead: Equatable {
    var state: ListReadState
    var recovery: ListReadRecovery
    /// The task Home shows: the live one, or the kept one labelled old.
    var shown: TaskItem?
    /// When the shown task was last read live. Only for an old task.
    var since: Date?

    /// Item 189: a task read longer ago than this is labelled with its age while a new read runs.
    static let fresh: TimeInterval = 60

    /// `reading` (item 189): a read runs, or none has finished for this account, so Home may not
    /// say that nothing waits. `readAt`: when the last read succeeded; every age counts from it.
    static func judge(item: TaskItem?, suggestions: Int, connected: Bool, link: AssistantLink.State,
                      taskReadFailed: Bool, macError: Bool, kept: HomeKept?,
                      account: AssistantListAccount, reading: Bool = false, readAt: Date? = nil,
                      now: Date = .now) -> Self {
        guard connected else { return Self(state: .failed, recovery: .chooseMac) }
        let linkUp = link == .connected
        let linkFailed: Bool = if case .failed = link { true } else { false }
        let recovery: ListReadRecovery = link == .connecting ? .wait : .readAgain
        // Another account's task is never shown, not even as old, and neither is one that a later
        // successful read no longer found.
        let kept = kept.flatMap { kept in
            kept.account == account && readAt.map { kept.at >= $0 } != false ? kept : nil
        }
        if let item {
            if linkUp && !taskReadFailed {
                // A new read runs: the task stays in view, labelled with the time it was read.
                if reading, let readAt, now.timeIntervalSince(readAt) >= fresh {
                    return Self(state: .checking, recovery: .wait, shown: item, since: readAt)
                }
                return Self(state: .live, recovery: .none, shown: item)
            }
            // The read failed or the link dropped after this task was read: it is the last known
            // state, not live work.
            return Self(state: .old, recovery: recovery, shown: item, since: readAt ?? kept?.at)
        }
        let failed = taskReadFailed || linkFailed
        if let kept, failed || !linkUp {
            return Self(state: .old, recovery: recovery, shown: kept.item, since: kept.at)
        }
        if macError && !failed { return Self(state: .failed, recovery: .chooseMac) }
        if failed { return Self(state: .failed, recovery: recovery) }
        // Connecting: a read is under way. Idle: nothing is reading, so the owner can start one.
        if !linkUp { return Self(state: .checking, recovery: recovery) }
        // Item 189: nothing is empty until a read has finished and found nothing.
        if reading, suggestions == 0 { return Self(state: .checking, recovery: .wait) }
        return Self(state: suggestions > 0 ? .live : .empty, recovery: .none)
    }

    /// What Home says with no task to show, by state. Live and empty keep the item 163 words.
    func missing(connected: Bool, macError: Bool, taskReadFailed: Bool) -> (title: String, body: String) {
        switch state {
        case .checking where recovery == .wait:
            return ("Checking your tasks", "Home shows what needs you once your Mac answers. Nothing is missing yet.")
        case .checking:
            return ("Your tasks are not read yet",
                    "Your Mac is not connected right now, so Home cannot say what is waiting. Open Tasks to read them.")
        case .failed where recovery != .chooseMac:
            return ("Your tasks did not load",
                    "Home cannot see your tasks right now, so it cannot say nothing is waiting. Nothing was changed. Open Tasks to read them again.")
        default:
            return HomeLead.missing(connected: connected, macError: macError, taskReadFailed: taskReadFailed)
        }
    }
}

/// Item 189: what Shell has read for Home. A read keeps the last known state, so Home never looks
/// emptier while a read runs; only another account (or the assistant turned off) starts again.
struct HomeFeed: Equatable {
    var account: AssistantListAccount?
    /// The task of the last successful read. Kept through a failed read, labelled old by Home.
    var item: TaskItem?
    var suggestions: [HomeSuggestion] = []
    var failed = false
    var reading = false
    /// When the newest jobs read succeeded. Every age on Home counts from here.
    var readAt: Date?
    /// Item 168's digest for this visit of the app, and whether the owner opened it from Home.
    var digest: TaskDigest?
    var digestOpened = false

    /// A read runs or none has finished for this account: Home may not say that nothing waits.
    var pending: Bool { reading || readAt == nil }

    /// A read starts. The last known state stays in view.
    mutating func begin(_ account: AssistantListAccount, enabled: Bool) {
        if account != self.account || !enabled { self = Self(account: account) }
        reading = enabled
    }

    /// The jobs read succeeded. `settled`: no suggestions follow (Home is not open).
    mutating func found(_ item: TaskItem?, at: Date, settled: Bool) {
        // Suggestions from before must not repeat a new lead task's project until they are ranked again.
        if let repo = item?.repo, item?.kind != self.item?.kind { suggestions.removeAll { $0.repo == repo } }
        self.item = item
        failed = false
        readAt = at
        if settled { reading = false }
    }

    mutating func ranked(_ list: [HomeSuggestion]) {
        suggestions = list
        reading = false
    }

    mutating func fail() {
        failed = true
        reading = false
    }

    /// No read can run now: the scene is not active or the link is not connected.
    mutating func stop() { reading = false }

    /// The app left the foreground: the next visit has its own digest.
    mutating func leave() {
        digest = nil
        digestOpened = false
    }

    /// Item 168's digest from the same jobs read, with the last visit fixed for this visit.
    mutating func observe(_ jobs: [Assistant.Job], rules: TaskRules?, mac: UUID, defaults: UserDefaults = .standard) {
        guard let account else { return }
        let items = jobs.compactMap { job -> TaskItem? in
            guard let item = TaskItem(job: job) else { return nil }
            // Item 193: a job held by its git check is not counted as ready or done in the digest.
            return GitHold.line((rules?.reporting(item, job: job) ?? item).seen(mac: mac, defaults: defaults),
                                hold: GitHold.of(job, checks: rules?.gitChecks))
        }
        digest = TaskDigest.make(items, account: account, since: TaskDigest.since(items, mac: mac, defaults: defaults),
                                 previous: digest)
    }

    /// The short line Home shows: only with a recorded last visit and something new besides the
    /// task already on screen.
    var missed: HomeMissed? {
        guard !digestOpened, let digest, digest.account == account, let since = digest.since else { return nil }
        let new = (digest.needs + digest.progress).filter { $0.new && $0.item.kind != item?.kind }
        return new.isEmpty ? nil : HomeMissed(since: since, summary: digest.summary)
    }

    /// The ranked suggestions for one Mac, so a result the owner already opened there is not suggested.
    static func suggest(jobs: [Assistant.Job], notes: [Assistant.Task], projects: [String], pinned: Set<String>,
                        boards: [ProjectInspection.OpenItem], excluding: String?, mac: UUID, now: Date = .now,
                        defaults: UserDefaults = .standard) -> [HomeSuggestion] {
        HomeSuggestion.ranked(jobs: jobs, notes: notes, projects: projects, pinned: pinned, boards: boards,
                              excluding: excluding, mac: mac, now: now, defaults: defaults)
    }
}

/// Item 189: the digest line on Home.
struct HomeMissed: Equatable {
    var since: Date
    var summary: String
}

/// The phone already reads these tasks for the tab badge. No second login or home feed.
enum TideFocus {
    static func pick(_ jobs: [Assistant.Job], mac: UUID?, rules: TaskRules? = nil, now: Date = .now) -> TaskItem? {
        // Item 193: Home and the task page read the git check's hold from this list.
        GitHoldJobs.note(jobs, rules: rules)
        return HomeSuggestion.newest(jobs).filter { $0.archivedAt == nil }
            .compactMap { job -> TaskItem? in
                guard let item = TaskItem(job: job) else { return nil }
                return (rules?.reporting(item, job: job) ?? item).seen(mac: mac)
            }
            .filter { item in
                switch item.look.state {
                case .done: return item.verified && item.seenUpdate == nil && now.timeIntervalSince(item.date ?? .distantPast) < 86400
                case .yourTurn, .failed: return now.timeIntervalSince(item.date ?? .distantPast) < 86400
                default: return true
                }
            }
            .min { a, b in
                if a.look.rank != b.look.rank { return a.look.rank < b.look.rank }
                if let rules {
                    let pinned = rules.pins
                    let first = pinned.contains(a.repo ?? "")
                    if first != pinned.contains(b.repo ?? "") { return first }
                }
                return (a.date ?? .distantPast) > (b.date ?? .distantPast)
            }
    }

    /// Picks the single highest-priority active Desk task or decision needing the person for Home.
    static func pickDesk(
        _ tasks: [DeskPhone.TaskSummary],
        projects: [DeskPhone.Project],
        readAt: Date?,
        now: Date = .now
    ) -> TaskItem? {
        let projectTitles = Dictionary(uniqueKeysWithValues: projects.map { ($0.id, $0.title) })
        let candidates: [(rank: Int, item: TaskItem)] = tasks.compactMap { task in
            let item = TaskItem(desk: task, projectTitle: projectTitles[task.projectId], readAt: readAt)
            if task.isWaitingOnYou { return (0, item) }
            if task.isWorking { return (1, item) }
            if task.status == "failed" || task.status == "interrupted" || task.status == "waiting" {
                let recent = item.date.map { now.timeIntervalSince($0) < 86_400 } ?? true
                return recent ? (2, item) : nil
            }
            return nil
        }
        return candidates.min { a, b in
            if a.rank != b.rank { return a.rank < b.rank }
            let da = a.item.date ?? .distantPast
            let db = b.item.date ?? .distantPast
            if da != db { return da > db }
            return a.item.title < b.item.title
        }?.item
    }

    static var startsAtHome: Bool {
        #if DEBUG && targetEnvironment(simulator)
        if UITestMode.isOn { return SampleFlag.on("-KessikPreviewHome") }
        #endif
        return UserDefaults.standard.string(forKey: "home.startPage") != "Chat"
    }
}

struct TideHome<Header: View, Footer: View>: View {
    private var scene: TideScene { profiles.displayScene }
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.channelAccent) private var accent
    @Environment(ChatProfiles.self) private var profiles
    @Environment(ChatList.self) private var chats
    @Environment(ChatOutbox.self) private var outbox
    @Environment(AppStore.self) private var store
    @Environment(AssistantLink.self) private var link
    @Environment(MacLink.self) private var macLink
    @Environment(DeskStore.self) private var desk: DeskStore?
    @AppStorage(SettingsKey.assistantUser) private var user = "agent"
    /// Bumped by "I have looked" (item 193).
    @State private var gitTick = 0
    /// Item 178: the last live task, kept for this account so a failed read shows it as old.
    @State private var kept: HomeKept?
    @AppStorage(SceneWeather.key) private var weather = SceneWeather.clear
    @AppStorage("home.animateScene") private var animateScene = true
    @State private var expanded = false
    @State private var controlsHidden = false
    @State private var choosingScene = false
    @State private var activity: TaskThreadTarget?
    @State private var openedDesk: DeskTaskSession?
    /// What Shell read (item 189). The body draws `item`: the live task, or the last one read, labelled.
    private let feed: HomeFeed
    private var given: TaskItem? { feed.item }
    private var taskReadFailed: Bool { feed.failed }
    private var suggestions: [HomeSuggestion] { feed.suggestions }
    @ViewBuilder let header: () -> Header
    @ViewBuilder let footer: () -> Footer
    let openChat: (Bool) -> Void
    let tasks: (String?) -> Void
    let settings: () -> Void
    /// Opens the full digest in Tasks.
    let openDigest: () -> Void

    init(feed: HomeFeed,
         @ViewBuilder header: @escaping () -> Header, @ViewBuilder footer: @escaping () -> Footer,
         openChat: @escaping (Bool) -> Void, tasks: @escaping (String?) -> Void, settings: @escaping () -> Void,
         openDigest: @escaping () -> Void) {
        self.feed = feed
        self.openDigest = openDigest
        self.header = header
        self.footer = footer
        self.openChat = openChat
        self.tasks = tasks
        self.settings = settings
    }

    private var paper: Color { Theme.background }

    private var account: AssistantListAccount { AssistantListAccount(store.activeMac, user) }

    private var isDeskHost: Bool { store.activeMac?.isDesk == true }

    private var linkState: AssistantLink.State {
        #if DEBUG
        if TaskSamples.any { return .connected }
        #endif
        if isDeskHost {
            if let failure = desk?.failure { return .failed(failure) }
            if desk?.loaded == true { return .connected }
            if desk?.reading == true { return .connecting }
            switch macLink.state {
            case .connected: return .connected
            case .connecting: return .connecting
            case .failed(let msg): return .failed(msg)
            case .needsPassword: return .idle
            }
        }
        return link.state
    }

    private var read: HomeRead {
        HomeRead.judge(item: given, suggestions: suggestions.count, connected: connectedAccount, link: linkState,
                       taskReadFailed: taskReadFailed, macError: isDeskHost ? false : chats.error != nil, kept: kept,
                       account: account, reading: feed.pending, readAt: feed.readAt, now: .now)
    }

    /// The task on Home. Item 193: a job held by its git check is never drawn ready or done here.
    private var item: TaskItem? { read.shown.map { GitHold.line($0, hold: hold) } }

    /// Item 193: the git check's hold on the task Home shows, read now from the newest job list for this Mac.
    private var hold: GitHold? {
        _ = gitTick
        _ = chats.reviewRevision
        guard let mac = store.activeMac, let shown = read.shown else { return nil }
        let reach = JobGitCheck.reach(mac: mac, chatMac: nil, linkHost: macLink.host,
                                      connected: macLink.state == .connected)
        return GitHold.of(GitHoldJobs.job(shown.jobID, rules: TaskRules(mac: mac, user: user)), checks: TaskRules(mac: mac, user: user).gitChecks,
                          reach: reach)
    }

    private func lookedAtGit() {
        guard let mac = store.activeMac, let job = GitHoldJobs.job(read.shown?.jobID, rules: TaskRules(mac: mac, user: user)) else { return }
        TaskRules(mac: mac, user: user).gitChecks.look(job)
        gitTick += 1
    }
    private var old: Bool { read.state == .old }

    private var connectedAccount: Bool {
        #if DEBUG
        if TaskSamples.any { return true }
        #endif
        return store.activeMac != nil
    }

    private var headline: String {
        if let item {
            if item.verified, hold == nil { return "README test passed" }
            return item.title
        }
        if !connectedAccount || suggestions.isEmpty || read.state != .live { return missing.title }
        return "Up next"
    }

    private var missing: (title: String, body: String) {
        if isDeskHost, read.state == .failed, let reason = desk?.activeUnreachableReason {
            let name = store.activeMac?.name ?? "your Mac"
            return (reason.headline(hostName: name), reason.readMessage(hostName: name))
        }
        return read.missing(connected: connectedAccount, macError: isDeskHost ? false : chats.error != nil,
                            taskReadFailed: taskReadFailed)
    }

    private var summary: String {
        if old {
            return read.recovery == .wait
                ? "Your Mac is not answering yet, so this may have changed. Nothing was sent. Checking again now."
                : "Your Mac is not answering, so this may have changed. Nothing was sent. Open Tasks to read it again."
        }
        if let item {
            if let hold { return hold.words }
            if item.verified {
                return item.look.state == .done ? "Verified one new line in README.md. No review needed." :
                    "Verified one new line in README.md. Your settings require review."
            }
            if let question = item.question { return question.title }
            if let report = item.workerUpdate { return report }
            switch item.look.state {
            case .needsInput: return "\(profiles.name(nil)) needs your answer before work can continue."
            case .working: return "Work is in progress. You can keep chatting while this task runs."
            case .ready: return "The result is ready for you to review."
            case .failed: return "This task stopped. Open the activity to see what happened."
            case .yourTurn: return "The worker is idle. No result has been verified."
            default: return item.detail ?? ""
            }
        }
        return missing.body
    }

    var body: some View {
        GeometryReader { proxy in
            let compact = scene == .plain || proxy.size.height < 460 || typeSize.isAccessibilitySize
            let hero = compact ? CGFloat(0) : min(312, max(190, proxy.size.height * 0.36))
            let top = proxy.safeAreaInsets.top
            VStack(spacing: 0) {
                header()
                    .offset(y: expanded && !reduceMotion ? -top - FloatingButtonMetrics.maxDiameter - Theme.Space.s : 0)
                    .opacity(expanded ? 0 : 1)
                if !compact {
                    greeting
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.52), radius: 7)
                        .padding(.top, 14)
                        .frame(maxWidth: .infinity)
                        .frame(height: hero - FloatingButtonMetrics.diameter - Theme.Space.s, alignment: .top)
                        .overlay {
                            Button(action: toggleLandscape) {
                                Color.clear.contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Show landscape full screen")
                            .accessibilityHint("View or edit the landscape")
                            .accessibilityValue(scene.rawValue)
                        }
                        .opacity(expanded ? 0 : 1)
                }
                VStack(spacing: 0) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            if compact {
                                greeting
                                Button { choosingScene = true } label: {
                                    Label(scene == .plain ? "Add landscape" : "Edit landscape",
                                          systemImage: "photo").frame(minHeight: 44)
                                }
                                .accessibilityValue(scene.rawValue)
                            }
                            if case .suggestion(let lead) = HomeLead.choose(item: item, suggestions: suggestions), item != nil {
                                Text("Up next").font(.appTitle).accessibilityAddTraits(.isHeader)
                                idea(lead)
                                Text("Live task").font(.appFootnote.weight(.medium)).foregroundStyle(.secondary)
                                    .padding(.top, 8)
                                focus
                                missedLine
                                let rest = suggestions.filter { $0 != lead }
                                if !rest.isEmpty { projectIdeas(rest) }
                            } else {
                                focus
                                missedLine
                                if !suggestions.isEmpty { projectIdeas(suggestions) }
                            }
                        }
                        .padding(.horizontal, 24)
                        .padding(.vertical, 22)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .safeAreaInset(edge: .bottom, spacing: 0) { dock }
                    footer()
                }
                .background(paper, in: UnevenRoundedRectangle(topLeadingRadius: 32, topTrailingRadius: 32))
                .offset(y: expanded && !reduceMotion ? proxy.size.height + proxy.safeAreaInsets.bottom - hero : 0)
                .opacity(expanded && reduceMotion ? 0 : 1)
            }
            .allowsHitTesting(!expanded)
            .accessibilityHidden(expanded)
            .background {
                if !compact || expanded {
                    landscape(headerHeight: top + hero + 32, inset: top)
                        .ignoresSafeArea()
                }
            }
            .overlay {
                if expanded {
                    ZStack(alignment: .bottom) {
                        Color.clear.contentShape(Rectangle())
                            .ignoresSafeArea()
                            .onTapGesture {
                                if controlsHidden { controlsHidden = false }
                                else { toggleLandscape() }
                            }
                            .accessibilityElement()
                            .accessibilityLabel("Show landscape controls")
                            .accessibilityAddTraits(.isButton)
                            .accessibilityAction { controlsHidden = false }
                            .accessibilityHidden(!controlsHidden)
                        if !controlsHidden { landscapeControls }
                    }
                    .accessibilityAction(.escape, toggleLandscape)
                }
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.28), value: scene)
        }
        .background(paper.ignoresSafeArea())
        .sheet(isPresented: $choosingScene) {
            NavigationStack { SceneChooser(showDone: true) }
                .presentationDetents([.large])
        }
        .onChange(of: scene) { _, choice in
            if choice == .plain && expanded { toggleLandscape() }
        }
        .fullScreenCover(item: $activity) { target in TaskThreadView(target: target) }
        .fullScreenCover(item: $openedDesk, onDismiss: {
            guard let mac = store.activeMac, mac.isDesk else { return }
            Task { await desk?.refresh(host: mac, link: macLink, full: false) }
        }) { session in
            DeskTaskView(session: session)
        }
        .onChange(of: HomeKeep(item: given, live: [.live, .empty].contains(read.state), suggestions: suggestions.count,
                               readAt: feed.readAt), initial: true) { _, now in
            kept = HomeKept.update(kept, given: now.item, live: now.live, suggestions: now.suggestions,
                                   account: account, now: .now, readAt: now.readAt)
        }
        .statusBarHidden(expanded)
        .persistentSystemOverlays(expanded ? .hidden : .automatic)
    }

    private func toggleLandscape() {
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .timingCurve(0.32, 0, 0.16, 1, duration: 0.62)) {
            controlsHidden = false
            expanded.toggle()
        }
    }

    private func landscape(headerHeight: CGFloat, inset: CGFloat) -> some View {
        GeometryReader { proxy in
            TideArtwork(scene: scene, animate: animateScene, weather: weather,
                        headerHeight: headerHeight)
                .frame(height: expanded ? proxy.size.height : headerHeight)
                .overlay {
                    if animateScene && !reduceMotion && weather == .clear && scene != .plain {
                        SeasonalDetails(date: profiles.today)
                    }
                }
                .id(reduceMotion && expanded)
                .transition(.opacity)
                .overlay(alignment: .topLeading) {
                    if scheme == .light {
                        LinearGradient(stops: [.init(color: .white.opacity(0.74), location: 0),
                                               .init(color: .white.opacity(0.56), location: 0.42),
                                               .init(color: .clear, location: 1)],
                                       startPoint: .top, endPoint: .bottom)
                            .frame(width: proxy.size.width, height: inset + 26)
                            .opacity(expanded ? 0 : 1)
                    }
                }
        }
        .clipped()
    }

    private var greeting: some View {
        TimelineView(.periodic(from: .now, by: 60)) { tick in
            let hour = Calendar.current.component(.hour, from: tick.date)
            Text(hour < 5 || hour >= 17 ? "Good evening." : hour < 12 ? "Good morning." : "Good afternoon.")
                .font(.system(.largeTitle, design: .serif))
                .tracking(-0.8)
                .minimumScaleFactor(0.75)
                .accessibilityAddTraits(.isHeader)
        }
    }

    private var landscapeControls: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Theme.Space.m))
            : AnyLayout(HStackLayout(spacing: Theme.Space.m))
        return layout {
            FloatingButton(systemImage: "xmark", accessibilityLabel: "Close full-screen landscape",
                           action: toggleLandscape)
                .accessibilityValue(scene.rawValue)
            Button { controlsHidden = true } label: {
                Text("Clear display").padding(.horizontal, Theme.Space.l).frame(minHeight: FloatingButtonMetrics.diameter)
                    .contentShape(Capsule())
            }
            .accessibilityHint("Tap the landscape to show the controls again")
            .floatingSurface(in: Capsule())
            Button { choosingScene = true } label: {
                Label("Edit", systemImage: "pencil").padding(.horizontal, Theme.Space.l).frame(minHeight: FloatingButtonMetrics.diameter)
                    .contentShape(Capsule())
            }
            .accessibilityLabel("Edit landscape")
            .floatingSurface(in: Capsule())
        }
        .font(.appSubheadline.weight(.semibold))
        .foregroundStyle(Theme.textPrimary)
        .buttonStyle(.plain)
        .padding(.bottom, Theme.Space.xl)
        .padding(.horizontal, Theme.Space.m)
    }

    @ViewBuilder private var focus: some View {
        if let repo = item?.repo {
            Button { tasks(repo) } label: {
                HStack(spacing: 7) {
                    Image(systemName: "folder")
                    Text(verbatim: profiles.name(repo)).lineLimit(1).truncationMode(.middle)
                    Image(systemName: "chevron.down").font(.caption2.bold())
                }
                .font(.appSubheadline.weight(.medium))
                .frame(minHeight: 44)
            }
            .tint(QuietStyle.accent(profiles.profile(repo).accent))
            .accessibilityHint("Show tasks for this project")
            .modifier(ChannelMenu(repo: repo) { tasks(repo) })
        }
        if let item, let reason = focusReason(item) {
            Text(verbatim: reason)
                .font(.appFootnote.weight(.medium))
                .foregroundStyle(Theme.textSecondary)
        }
        Text(verbatim: headline)
            .font(.appTitle)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
        if item?.workerUpdate != nil, !old {
            Label("Latest from the worker", systemImage: "text.bubble")
                .font(.appFootnote.weight(.medium))
                .foregroundStyle(Theme.textSecondary)
        }
        if item != nil || suggestions.isEmpty {
            Text(verbatim: summary)
                .font(.appBody)
                .foregroundStyle(Theme.textSecondary)
                .lineSpacing(3)
                .lineLimit(hold == nil ? 4 : nil)
        }
        if let deskID = item?.deskID, let count = desk?.waitingWrites(for: deskID).count, count > 0 {
            Label(count == 1 ? "1 action waiting to send" : "\(count) actions waiting to send",
                  systemImage: "clock.arrow.circlepath")
                .font(.appFootnote.weight(.medium))
                .foregroundStyle(Theme.warning)
        }
        if item != nil || suggestions.isEmpty {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 22) { actions }
                VStack(alignment: .leading, spacing: 6) { actions }
            }
            .padding(.top, 10)
        }
    }

    private func focusReason(_ item: TaskItem) -> String? {
        if read.state == .checking, let since = read.since {
            return "Last read " + ListReadHistory.ago(since, now: .now) + " · checking now"
        }
        if old {
            return read.since.map { "Last read " + ListReadHistory.ago($0, now: .now) + " · may have changed" }
                ?? "From an earlier read · may have changed"
        }
        let label: String
        switch item.look.state {
        case .needsInput: label = "Waiting for an answer"
        case .working: label = "In progress"
        case .failed: label = "Stopped recently"
        case .yourTurn: label = "Recent worker reply"
        case .ready: label = "Review requested"
        default: return nil
        }
        return item.date.map { label + " · " + TaskLook.age($0, now: .now) } ?? label
    }

    /// Item 189: what the owner missed since the last visit, one line under the task. It opens the
    /// full digest in Tasks and stays away for the rest of this visit.
    @ViewBuilder private var missedLine: some View {
        if let missed = feed.missed {
            Button(action: openDigest) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(verbatim: "Since your last visit, " + ListReadHistory.ago(missed.since, now: .now))
                            .font(.appFootnote.weight(.semibold))
                            .foregroundStyle(Theme.textPrimary)
                        Text(verbatim: missed.summary)
                            .font(.appFootnote)
                            .foregroundStyle(Theme.textSecondary)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.appSubheadline).foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.leading)
                .padding(.vertical, 10)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Shows what changed in Tasks")
        }
    }

    private func projectIdeas(_ list: [HomeSuggestion]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if item != nil {
                // A due note can come from the live task's own project.
                let title: String = {
                    if isDeskHost {
                        return list.contains(where: \.urgent) ? "Also needs you" : "Other active tasks"
                    }
                    return list.contains { $0.repo == item?.repo } ? "Also on your list" : "Other projects"
                }()
                Text(title)
                    .font(.appFootnote.weight(.medium)).foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            }
            ForEach(list) { suggestion in
                Divider()
                idea(suggestion)
            }
            if item == nil { allTasks }
        }
    }

    private func idea(_ suggestion: HomeSuggestion) -> some View {
        Button {
            if let deskTaskID = suggestion.deskTaskID {
                openDeskTask(id: deskTaskID)
            } else if suggestion.destination == .tasks {
                tasks(suggestion.repo)
            } else {
                outbox.prepareProjectQuestion(suggestion.repo,
                    topic: suggestion.destination == .board ? suggestion.title : nil)
                openChat(false)
            }
        } label: {
            HStack(spacing: 12) {
                let profile = profiles.profile(suggestion.repo)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 5) {
                        AgentMark(style: profile.style, state: .idle, size: 14,
                                  colorOverride: profile.accent, isActive: false)
                            .accessibilityHidden(true)
                        Text(verbatim: profiles.name(suggestion.repo)).font(.appFootnote.weight(.semibold))
                            .foregroundStyle(profile.accent)
                    }
                    Text(verbatim: suggestion.title).font(.appTaskTitle).lineLimit(2)
                    Text(verbatim: suggestion.reason).font(.appFootnote).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if suggestion.destination == .tasks {
                    Image(systemName: "chevron.right").font(.appSubheadline).foregroundStyle(.secondary)
                } else {
                    DestinationIcon(destination: .chat).foregroundStyle(.secondary)
                }
            }
            .multilineTextAlignment(.leading)
            .padding(.vertical, 13).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(suggestion.destination == .tasks ? "Show project tasks" : "Draft a question in Chat")
        .modifier(ChannelMenu(repo: suggestion.repo) { tasks(suggestion.repo) })
    }

    private var needsSettings: Bool {
        item == nil && suggestions.isEmpty && (!connectedAccount || chats.error != nil) && read.recovery != .readAgain
    }

    @ViewBuilder private var actions: some View {
        if read.recovery == .readAgain {
            // Item 178: the safe recovery reads the tasks again. It sends nothing to a worker.
            Button { tasks(nil) } label: {
                HStack(spacing: 9) {
                    Text("Open Tasks")
                    Image(systemName: "arrow.right")
                }
                .font(.appSubheadline.weight(.medium))
                .padding(.horizontal, 20)
                .frame(minHeight: 48)
                .foregroundStyle(paper)
                .background(Color.primary, in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Reads your tasks again. Nothing is sent.")
        } else if read.recovery == .wait, item == nil || old {
            Label("Checking your Mac", systemImage: "arrow.clockwise")
                .font(.appSubheadline.weight(.medium))
                .foregroundStyle(Theme.textSecondary)
                .frame(minHeight: 48)
            allTasks
        } else {
            primary
            allTasks
        }
    }

    private func openDeskTask(id taskID: String) {
        guard let mac = store.activeMac, mac.isDesk, let desk,
              let task = desk.tasks.first(where: { $0.id == taskID }) else {
            tasks(nil)
            return
        }
        openedDesk = desk.session(for: task, on: mac, link: macLink)
    }

    private var primary: some View {
        Button {
            if hold != nil {
                lookedAtGit()
            } else if let deskID = item?.deskID {
                openDeskTask(id: deskID)
            } else if let item {
                guard GitHold.opens(item, hold: hold) else { return }
                activity = TaskThreadTarget.open(item, mac: store.activeMac?.id)
            } else if needsSettings {
                settings()
            } else { openChat(false) }
        } label: {
            HStack(spacing: 9) {
                Text(hold != nil ? "I have looked"
                     : item?.isDesk == true && item?.look.state == .needsInput ? "Review decision"
                     : item?.look.state == .yourTurn && item?.question == nil ? "Ask worker"
                     : item != nil ? "Open task" : needsSettings ? "Settings" : "Open chat")
                Image(systemName: "arrow.right")
            }
            .font(.appSubheadline.weight(.medium))
            .padding(.horizontal, 20)
            .frame(minHeight: 48)
            .foregroundStyle(paper)
            .background(Color.primary, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private var allTasks: some View {
        Button { tasks(nil) } label: {
            Label { Text("All tasks") } icon: { DestinationIcon(destination: .tasks) }
                .font(.appSubheadline.weight(.medium))
                .frame(minHeight: 44)
        }
        .tint(QuietStyle.accent(accent))
    }

    private var dock: some View {
        HStack(spacing: 6) {
            Button {
                // Reserved for file and photo attachments.
            } label: {
                Image(systemName: "plus")
                    .frame(width: 44, height: 44)
                    .background(.secondary.opacity(0.1), in: Circle())
            }
            .disabled(true)
            .accessibilityLabel("Add attachment")
            Button { openChat(true) } label: {
                Text(outbox.draft.isEmpty ? "Message \(profiles.name(nil))" : outbox.draft)
                    .font(.appBody)
                    .foregroundStyle(outbox.draft.isEmpty ? Theme.textSecondary : Theme.textPrimary)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                    .padding(.leading, 4)
            }
            .accessibilityLabel("Message \(profiles.name(nil))")
            Button { openChat(false) } label: {
                DestinationIcon(destination: .chat)
                    .foregroundStyle(accent)
                    .frame(width: 44, height: 44)
                    .background(accent.opacity(0.12), in: Circle())
            }
            .accessibilityLabel("Continue chat")
        }
        .buttonStyle(.plain)
        .padding(BottomBarMetrics.inset)
        .frame(minHeight: BottomBarMetrics.height)
        .floatingSurface(in: Capsule())
        .padding(.horizontal, BottomBarMetrics.side)
        .padding(.top, 10)
        .padding(.bottom, Theme.Space.xs)
    }
}

struct SceneChooser: View {
    var showDone = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.channelAccent) private var accent
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(ChatProfiles.self) private var profiles
    private var scene: TideScene { profiles.displayScene }
    @AppStorage(SceneWeather.key) private var weather = SceneWeather.clear
    @AppStorage("home.animateScene") private var animate = true
    @AppStorage("home.startPage") private var startPage = "Home"

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("Weather").font(.appHeadline)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8),
                                         count: typeSize.isAccessibilitySize ? 2 : 4), spacing: 8) {
                    ForEach(SceneWeather.allCases, id: \.self) { choice in
                        Button {
                            weather = choice
                        } label: {
                            VStack(spacing: 6) {
                                Image(systemName: choice.symbol).font(.body)
                                Text(choice.rawValue).font(.appFootnote.weight(.medium))
                            }
                            .frame(maxWidth: .infinity, minHeight: 62)
                            .background(weather == choice ? accent.opacity(0.18) : Color.secondary.opacity(0.08),
                                        in: RoundedRectangle(cornerRadius: 15))
                            .overlay(RoundedRectangle(cornerRadius: 15)
                                .strokeBorder(weather == choice ? accent : Color.clear, lineWidth: 1.5))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(choice.rawValue)
                        .accessibilityAddTraits(weather == choice ? .isSelected : [])
                    }
                }
            }
            .padding(.horizontal, 20).padding(.top, 12)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16),
                                     count: typeSize.isAccessibilitySize ? 1 : 2), spacing: 20) {
                ForEach([TideScene.harbor, .plain] + TideScene.allCases.filter { $0 != .plain && $0 != .harbor }, id: \.self) { choice in
                    Button {
                        profiles.rotateDaily = false
                        profiles.scene = choice
                        dismiss()
                    } label: {
                        ZStack(alignment: .topTrailing) {
                            Color.secondary.opacity(0.08)
                            if choice == .plain {
                                Image(systemName: "circle.slash").font(.title2).foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                            } else {
                                TideArtwork(scene: choice, animate: choice == scene && animate, weather: weather)
                            }
                            if choice == scene {
                                Image(systemName: "checkmark.circle.fill").font(.title3)
                                    .symbolRenderingMode(.palette).foregroundStyle(.white, accent)
                                    .shadow(radius: 3).padding(9)
                            }
                        }
                        .aspectRatio(1.55, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(
                            scene == choice ? accent : Color.clear, lineWidth: 3))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(choice.rawValue)
                    .accessibilityAddTraits(choice == scene ? .isSelected : [])
                }
            }
            .padding(20)
            VStack(spacing: 14) {
                Toggle("Change scene daily", isOn: Bindable(profiles).rotateDaily)
                Toggle("Animate landscapes", isOn: $animate)
                HStack {
                    Text("Open to")
                    Spacer()
                    Picker("Open to", selection: $startPage) {
                        Text("Home").tag("Home")
                        Text("Chat").tag("Chat")
                    }
                    .pickerStyle(.segmented).frame(maxWidth: 195)
                }
            }
            .padding(.horizontal, 20).padding(.bottom, 18)
        }
        .navigationTitle("Home appearance")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if showDone {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

/// Item 178: what the kept task follows.
private struct HomeKeep: Equatable {
    var item: TaskItem?
    var live: Bool
    var suggestions: Int
    var readAt: Date?
}
