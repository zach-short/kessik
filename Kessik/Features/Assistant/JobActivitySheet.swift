import SwiftUI

struct JobActivityTarget: Identifiable, Equatable {
    var id: Int
    var title: String
    var task: String
    var activity: AgentActivity
    var reviewed = false
    var verified = false
    var preview: TaskQuestion?
    var workerUpdate: String?

    init?(item: TaskItem) {
        guard let job = item.jobID else { return nil }
        id = job
        title = item.repo ?? "Task"
        task = item.request
        activity = item.activity
        reviewed = item.look.state == .done
        verified = item.verified
        preview = item.question
        workerUpdate = item.workerUpdate
    }

    init(job: Assistant.Job) {
        id = job.id
        title = job.repo
        task = job.task
        var activity = AgentActivity(job: job)
        if !Self.canHaveSession(status: job.status) { activity.session = nil }
        self.activity = activity
    }

    init(card: Assistant.Card) {
        id = card.id
        title = card.repo
        task = card.task
        var activity = AgentActivity(card: card)
        if Self.canHaveSession(status: card.status) { activity.session = "job-\(card.id)" }
        self.activity = activity
    }

    var stateWord: String? {
        TaskLook.finishedWord(status: activity.status, verified: verified, reviewed: reviewed)
            ?? (verified && reviewed ? "Test passed" : nil)
    }

    var shownWord: String { stateWord ?? activity.look.word }

    static func canHaveSession(status: String) -> Bool {
        let stage = JobLook(status: status).stage
        return stage == .working || stage == .waiting || stage == .yourTurn
    }

    var terminal: SessionLaunch? {
        guard activity.hasSession, let name = activity.session else { return nil }
        return SessionLaunch(command: Tmux.attachCommand(name), title: name, tmuxName: name)
    }

    static func opensSheet(forCardStatus status: String) -> Bool {
        let stage = JobLook(status: status).stage
        return stage != .needsOK && stage != .declined
    }
}

struct TaskBrief: Equatable {
    enum Next: Equatable { case owner, worker, nobody, unknown }
    enum Tone: Equatable { case question, failure, review, working, done, quiet }

    var next: Next
    var tone: Tone
    var headline: String
    var task: String
    var change: String?
    var unverified: String?
    var evidence: [String] = []

    struct Input: Equatable {
        var status: String
        var lastEvent: String?
        var verified = false
        var reviewed = false
        var question: TaskQuestion?
        var ask: String?
        var report: String?
        var task: String
        var progressAt: Date?
        var checkedAt: Date?
        var watchingSince: Date?
        var readStopped = false
        var evidence: WorkEvidence?
    }

    static let staleAfter: TimeInterval = JobFollow.Schedule.maxQuiet
    static let checkAfter: TimeInterval = 5 * 60

    var lines: [String] { [task.isEmpty ? nil : task, headline].compactMap { $0 } + evidence + [change, unverified].compactMap { $0 } }

    var symbol: String {
        switch tone {
        case .question: "exclamationmark.circle.fill"
        case .failure: "xmark.circle.fill"
        case .review: "eye.circle.fill"
        case .working: "circle.dotted"
        case .done: "checkmark.circle.fill"
        case .quiet: "clock"
        }
    }

    static func reportsFailure(_ text: String) -> Bool {
        text.range(of: #"(?i)\b(fail(s|ed|ing|ure|ures)?|errors?|could ?n[o']t|cannot|can't|did not pass|blocked)\b"#,
                   options: .regularExpression) != nil
    }

    static let notVerified = "Not verified. The worker's report is its own claim."
    static let screenOnly = "Seen on the worker's screen. This phone ran none of these checks."

    init(_ input: Input, now: Date) {
        task = TaskLook.title(input.task)
        let said = input.report.map { "Worker: " + $0 }
        let stage = JobLook(status: input.status, lastEvent: input.ask == nil && input.question?.permission != true
                            ? input.lastEvent : nil).stage
        unverified = Self.notVerified
        change = said
        if input.question?.setup == true {
            (next, tone, headline) = (.owner, .question, "Needs you: Claude Code setup")
            change = "Skip setup in Reader before replying."
            return
        }
        if let ask = input.ask {
            (next, tone, headline) = (.owner, .question, "Needs you: the worker asks permission")
            change = JobFollow.capped(ask, max: 160)
            unverified = nil
            return
        }
        if input.verified {
            unverified = nil
            change = "Verified one new line in README.md."
            if input.reviewed {
                (next, tone, headline) = (.nobody, .done, "Nothing needs you. Verified.")
            } else {
                (next, tone, headline) = (.owner, .review, "Ready for review. The README check passed.")
            }
            return
        }
        switch stage {
        case .waiting:
            (next, tone) = (.owner, .question)
            if let question = input.question, !question.permission {
                headline = "Needs you: the worker asked a question"
                change = question.title
            } else {
                headline = "Needs you: the worker waits for an answer"
                change = said ?? "Open the terminal to see what it asks."
            }
            unverified = nil
        case .yourTurn:
            if let question = input.question, !question.permission {
                (next, tone, headline) = (.owner, .question, "Needs you: the worker asked a question")
                change = question.title
                unverified = nil
            } else if let evidence = input.evidence {
                (next, tone, headline) = Self.ended(evidence, report: input.report)
                self.evidence = evidence.lines
                if said == nil { change = "The worker left no report." }
                if evidence.gap == nil { unverified = Self.screenOnly }
            } else if let report = input.report, Self.reportsFailure(report) {
                (next, tone, headline) = (.owner, .failure, "Your turn: the worker reports a problem")
            } else {
                (next, tone, headline) = (.owner, .review, "Your turn: the worker stopped. Not verified yet.")
                change = said ?? "The worker left no report. Open Reader for details."
            }
        case .done:
            if let evidence = input.evidence {
                (next, tone, headline) = Self.ended(evidence, report: input.report)
                self.evidence = evidence.lines
                if evidence.gap == nil { unverified = Self.screenOnly }
            } else {
                (next, tone, headline) = (.owner, .review, "Your turn: the task finished. No check could be read.")
                if let report = input.report, Self.reportsFailure(report) { tone = .failure }
            }
            change = said
            if input.evidence?.gap != nil || input.evidence == nil { unverified = nil }
        case .failed:
            (next, tone, headline) = (.owner, .failure, "Needs you: the task failed")
            change = said ?? TaskLook.eventLine(input.lastEvent)
            unverified = nil
        case .starting:
            (next, tone, headline) = (.worker, .working, "Starting. Nothing needs you yet.")
            change = nil
            unverified = nil
        case .working:
            let since = input.progressAt ?? input.watchingSince
            let quietFor = since.map { (input.checkedAt ?? now).timeIntervalSince($0) }
            let checkedFor = input.checkedAt.map { now.timeIntervalSince($0) }
            if let since, let quietFor, quietFor >= Self.staleAfter {
                let what = input.progressAt == nil ? "Needs you: no change seen " : "Needs you: no progress "
                (next, tone, headline) = (.owner, .failure, what + Self.span(since, now: now))
                change = said.map { "Last update: " + $0 } ?? "Check that the worker still runs."
            } else if input.readStopped, checkedFor.map({ $0 >= Self.checkAfter }) ?? true {
                (next, tone, headline) = (.unknown, .quiet, "Cannot confirm that the worker runs")
                change = input.checkedAt.map { "Last checked " + AgentActivity.ago($0, now: now) + "." }
                    ?? "The job could not be read."
                if let said { change = (change ?? "") + " " + said }
            } else if input.progressAt == nil, input.checkedAt == nil {
                (next, tone, headline) = (.unknown, .quiet, "Checking the worker")
            } else if input.progressAt == nil {
                (next, tone, headline) = (.unknown, .quiet, "Last change unknown. Watching the worker")
                change = (input.watchingSince.map { "No change seen since you opened this " + AgentActivity.ago($0, now: now) + "." }
                    ?? "No change seen yet.") + (said.map { " " + $0 } ?? "")
            } else {
                (next, tone, headline) = (.worker, .working, "Working. Nothing needs you yet.")
                unverified = "Nothing is verified until it finishes."
            }
        case .needsOK, .declined:
            (next, tone, headline) = (.unknown, .quiet, JobLook(status: input.status).word)
            change = nil
            unverified = nil
        }
    }

    static func ended(_ evidence: WorkEvidence, report: String?) -> (Next, Tone, String) {
        let headline: String
        switch evidence.gap {
        case .failed:
            headline = evidence.failedAfterPass ? "Your turn: not ready. A later check failed."
                : "Your turn: not ready. A check failed."
        case .notApplied: headline = "Your turn: not ready. Part of the change did not apply."
        case .skipped: headline = "Your turn: not ready. A check was skipped."
        case .stale: headline = "Your turn: not ready. Checks ran before the last change."
        case .unknown: headline = "Your turn: not ready. A check result is not shown."
        case .noCheck:
            headline = evidence.changed.isEmpty ? "Your turn: the worker stopped. No check or change seen."
                : "Your turn: not ready. No check ran after the change."
            return (.owner, .review, headline)
        case nil:
            if let report, reportsFailure(report) {
                return (.owner, .failure, "Your turn: the worker reports a problem")
            }
            return (.owner, .review, "Ready for review. Checks on screen ran clean.")
        }
        return (.owner, .failure, headline)
    }

    static func span(_ since: Date, now: Date) -> String {
        let ago = AgentActivity.ago(since, now: now)
        return ago == "just now" ? "just now" : "for " + ago.replacingOccurrences(of: " ago", with: "")
    }
}

/// The owner's reply to one worker as composed (item 167). It remembers the task it goes to and the
/// worker question on screen when the owner started it, and can be sent only to that task while that
/// question still shows. Advice from the assistant never enters it: only the owner's own tap or typing
/// does. A choice is "Option 2: <option text>" (owner, 2026-12-15), so the worker can check the pick
/// against its own list; never a bare digit, which the reply check refuses because a dialog
/// opening between the read and the typing would take it as a menu pick.
struct ReplyDraft: Equatable {
    struct Recipient: Equatable {
        var job: Int
        var repo: String
        var task: String

        init(_ target: JobActivityTarget) {
            job = target.id
            repo = target.title
            task = target.task
        }

        var line: String {
            let title = TaskLook.title(task)
            return "To task \(job)" + (title.isEmpty ? "" : ": " + title) + " · " + repo
        }
    }

    struct Dropped: Equatable {
        var text: String
        var question: TaskQuestion?

        var line: String {
            "Not sent: \u{201C}\(text)\u{201D} answered an earlier question. The worker now asks something else. Choose again."
        }
    }

    private(set) var text = ""
    private(set) var recipient: Recipient?
    private(set) var question: TaskQuestion?
    private(set) var dropped: Dropped?

    static func label(_ index: Int) -> String { "Option \(index + 1)" }

    /// check (a line break, an @, too long), the reply is the bare "Option 2".
    static func choice(_ index: Int, of question: TaskQuestion) -> String {
        let full = label(index) + ": " + question.options[index]
        if case .success(let line) = JobReply.check(full), line == full { return full }
        return label(index)
    }

    mutating func choose(_ index: Int, of question: TaskQuestion, for recipient: Recipient) {
        guard question.options.indices.contains(index), !question.permission, !question.setup else { return }
        text = Self.choice(index, of: question)
        self.question = question
        self.recipient = recipient
        dropped = nil
    }

    mutating func edit(_ new: String, question current: TaskQuestion?, for recipient: Recipient) {
        if new.isEmpty {
            text = ""
            question = nil
            self.recipient = nil
            return
        }
        if text.isEmpty {
            question = current
            self.recipient = recipient
        }
        dropped = nil
        text = new
    }

    mutating func questionChanged(to current: TaskQuestion?) {
        guard !text.isEmpty, current != question else { return }
        guard question != nil else {
            question = current
            return
        }
        dropped = Dropped(text: text, question: question)
        text = ""
        question = nil
        recipient = nil
    }

    func sendable(to recipient: Recipient, question current: TaskQuestion?) -> String? {
        guard self.recipient == recipient, question == current,
              case .success(let line) = JobReply.check(text) else { return nil }
        return line
    }

    var chosen: Int? {
        guard let question else { return nil }
        return question.options.indices.first { Self.choice($0, of: question) == text }
    }

    var meaning: String? {
        guard let chosen, let question else { return nil }
        return "\(Self.label(chosen)) is: " + question.options[chosen]
    }

    mutating func sent() { self = Self() }
}

struct JobActivitySheet: View {
    var target: JobActivityTarget
    var embedded = false
    var fromDiscussion = false
    var onRead: (() -> Void)? = nil
    var onOpenTerminal: () -> Void

    @Environment(AppStore.self) private var store
    @Environment(AssistantLink.self) private var assistant
    @Environment(MacLink.self) private var link
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(SettingsKey.assistantUser) private var user = "agent"
    @State private var read: Assistant.Card?
    @State private var ask: JobAsk?
    @State private var pane: JobReply.Screen?
    @State private var paneVersion: String?
    @State private var reports: [String] = []
    @State private var openedFor: AssistantListAccount?
    @State private var discussion: TaskDiscussion?
    @State private var asking: TaskDiscussion?
    @State private var currentQuestion: TaskQuestion?
    @State private var checked = false
    private var question: TaskQuestion? { checked ? currentQuestion : target.preview }
    @State private var reply = ReplyDraft()
    private var recipient: ReplyDraft.Recipient { .init(target) }
    private var draft: String { reply.text }
    private var draftBinding: Binding<String> {
        Binding(get: { reply.text }, set: { reply.edit($0, question: question, for: recipient) })
    }
    @State private var sending = false
    @State private var outcome: JobReply.Outcome?
    @FocusState private var fieldFocused: Bool
    @State private var checkedAt: Date?
    @State private var watchingSince: Date?
    @State private var progressAt: Date?
    @State private var changedAt: Date?
    @State private var timeTried = false
    @State private var printed: [String]?
    @State private var evidence: WorkEvidence?
    @State private var readStopped = false
    @State private var resume = 0

    private func brief(now: Date) -> TaskBrief {
        TaskBrief(.init(status: activity.status, lastEvent: read?.lastEvent ?? target.activity.lastEvent ?? target.activity.currentStep,
                        verified: target.verified, reviewed: target.reviewed, question: question,
                        ask: ask?.text, report: reports.last ?? (checked ? nil : target.workerUpdate),
                        task: target.task,
                        progressAt: [progressAt, changedAt, target.activity.date].compactMap { $0 }.max(),
                        checkedAt: checkedAt, watchingSince: watchingSince, readStopped: readStopped,
                        evidence: evidence), now: now)
    }

    private func color(_ tone: TaskBrief.Tone) -> Color {
        switch tone {
        case .question, .review: Theme.warning
        case .failure: Theme.danger
        case .working: JobLook.working
        case .done: Theme.online
        case .quiet: Theme.textSecondary
        }
    }

    private var briefSection: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let brief = brief(now: context.date)
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                    if !brief.task.isEmpty {
                        Text(verbatim: brief.task)
                            .font(.appSubheadline)
                            .foregroundStyle(Theme.textSecondary)
                            .lineLimit(2)
                    }
                    Label {
                        Text(verbatim: brief.headline)
                    } icon: {
                        Image(systemName: brief.symbol).foregroundStyle(color(brief.tone))
                    }
                    .font(.appHeadline)
                    .foregroundStyle(Theme.textPrimary)
                    ForEach(brief.evidence, id: \.self) { line in
                        Text(verbatim: line)
                            .font(.appSubheadline)
                            .foregroundStyle(Theme.textPrimary)
                            .textSelection(.enabled)
                    }
                    if let change = brief.change {
                        Text(verbatim: change)
                            .font(.appSubheadline)
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(4)
                            .textSelection(.enabled)
                    }
                    if let unverified = brief.unverified {
                        Text(verbatim: unverified)
                            .font(.appFootnote)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(([brief.headline, brief.task] + brief.evidence + [brief.change, brief.unverified].compactMap { $0 })
                    .filter { !$0.isEmpty }.joined(separator: ". "))
                if readStopped {
                    Button("Check again", systemImage: "arrow.clockwise") {
                        readStopped = false
                        resume += 1
                    }
                    .font(.appSubheadline.weight(.medium))
                    .frame(minHeight: 44)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Theme.Space.m)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.control))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("task.brief")
        }
    }

    private var activity: AgentActivity {
        Self.activity(target.activity, read: read, ask: ask)
    }

    static func activity(_ base: AgentActivity, read: Assistant.Card?, ask: JobAsk?) -> AgentActivity {
        var activity = base
        if let read {
            activity.status = read.status
            activity.currentStep = read.lastEvent
            if activity.lastEvent != nil { activity.lastEvent = read.lastEvent }
        }
        activity.status = JobFollow.status(activity.status, asks: ask != nil)
        if !JobActivityTarget.canHaveSession(status: activity.status) { activity.session = nil }
        activity.question = ask?.text
        return activity
    }

    static func replyOpen(status: String, lastEvent: String?, ask: JobAsk?, pane: JobReply.Screen?,
                          version: String?) -> Bool {
        screenAllowsReply(status: status, lastEvent: lastEvent, ask: ask, pane: pane)
            && JobReply.versionChecked(version)
    }

    /// checked list. The sheet then says that replies wait for a check of this version.
    static func versionWaits(status: String, lastEvent: String?, ask: JobAsk?, pane: JobReply.Screen?,
                             version: String?) -> Bool {
        screenAllowsReply(status: status, lastEvent: lastEvent, ask: ask, pane: pane)
            && !JobReply.versionChecked(version)
    }

    private static func screenAllowsReply(status: String, lastEvent: String?, ask: JobAsk?,
                                          pane: JobReply.Screen?) -> Bool {
        JobLook(status: status).stage == .waiting && ask == nil && pane?.state == .idleEmpty
            && JobReply.mayRun(lastEvent: lastEvent)
    }

    static func versionLine(_ version: String?) -> String {
        // Display only. Keep the original identity for the reply check.
        let number = version.flatMap { raw in
            raw.range(of: #"^(?:bundles/)?[0-9]+\.[0-9]+\.[0-9]+(?=@|$)"#, options: .regularExpression)
                .map { String(raw[$0]).replacingOccurrences(of: "bundles/", with: "") }
        }
        let named = number.map { "Claude Code \($0)" } ?? "this Claude Code version"
        return "Replies wait for a check of \(named). Open the terminal to answer."
    }

    static func answerState(status: String, ask: JobAsk?) -> Bool {
        JobLook(status: status).stage == .waiting && ask == nil
    }

    private var replyOpen: Bool {
        question?.setup != true && Self.replyOpen(status: activity.status, lastEvent: read?.lastEvent, ask: ask, pane: pane, version: paneVersion)
    }

    private var versionWaits: Bool {
        Self.versionWaits(status: activity.status, lastEvent: read?.lastEvent, ask: ask, pane: pane, version: paneVersion)
    }

    @ViewBuilder
    private func decision(_ question: TaskQuestion) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            if question.setup {
                Label("Claude Code setup", systemImage: "lock.shield")
                    .font(.appSubheadline.weight(.semibold)).foregroundStyle(Theme.warning)
                Text("A separate prompt asks to scan shell history and other projects. Skip setup in Reader before replying.")
                    .font(.appSubheadline).foregroundStyle(Theme.textSecondary)
                Button("Review setup", action: onRead ?? onOpenTerminal).buttonStyle(.bordered)
            }
            if !question.options.isEmpty || !question.setup {
                Text(verbatim: question.title).font(.appHeadline)
            }
            ForEach(question.options.indices, id: \.self) { index in
                let number = String(index + 1)
                let line = HStack(alignment: .firstTextBaseline, spacing: Theme.Space.m) {
                    Text(number).font(.appSubheadline.bold()).foregroundStyle(Theme.textSecondary)
                    Text(verbatim: question.options[index]).multilineTextAlignment(.leading)
                        .font(.appBody).frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(Theme.Space.m)
                .background(Theme.surfaceRaised, in: RoundedRectangle(cornerRadius: 14))
                if replyOpen && !sending && (draft.isEmpty || reply.chosen != nil) {
                    let picked = reply.chosen == index
                    Button {
                        reply.choose(index, of: question, for: recipient)
                        fieldFocused = true
                    } label: {
                        line.overlay {
                            RoundedRectangle(cornerRadius: 14)
                                .strokeBorder(picked ? Theme.textPrimary : .clear, lineWidth: 2)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(picked ? .isSelected : [])
                    .accessibilityHint("Fills the reply with \(ReplyDraft.label(index)). You send it separately.")
                } else {
                    line.textSelection(.enabled)
                }
            }
        }
        .foregroundStyle(Theme.textPrimary)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var answerSection: some View {
        if Self.answerState(status: activity.status, ask: ask) {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                if let question, !question.permission {
                    decision(question)
                } else if let pane, let message = JobReply.lastMessage(pane), !reports.contains(message) {
                    Text(message)
                        .font(.appSubheadline)
                        .foregroundStyle(Theme.textPrimary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if let onRead, question?.setup != true, !replyOpen, !sending, pane != nil {
                    Button("Open Reader", action: onRead).buttonStyle(.bordered)
                }
                if replyOpen || sending {
                    if draft.isEmpty, question == nil, !sending {
                        Button("Ask the worker for an update", systemImage: "text.bubble") {
                            reply.edit("What did you finish, what did you verify, and what is left on this task?",
                                       question: question, for: recipient)
                            fieldFocused = true
                        }
                        .font(.appSubheadline.weight(.medium))
                        .frame(minHeight: 44)
                        .accessibilityHint("Fills the message. You decide when to send.")
                    }
                    replyField
                } else if versionWaits {
                    Text(Self.versionLine(paneVersion))
                        .font(.appCaption)
                        .foregroundStyle(Theme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else if onRead == nil, pane != nil, outcome == nil, question?.setup != true {
                    Text("Open the terminal to answer this question.")
                        .font(.appCaption)
                        .foregroundStyle(Theme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if let outcome {
                    Text(outcome.line)
                        .font(.appCaption)
                        .foregroundStyle(outcome == .sent ? Theme.textSecondary : Theme.warning)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.top, Theme.Space.s)
        }
    }

    private func droppedNotice(_ dropped: ReplyDraft.Dropped) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            Label {
                Text(verbatim: dropped.line)
            } icon: {
                Image(systemName: "arrow.uturn.backward.circle").foregroundStyle(Theme.warning)
            }
            .font(.appSubheadline)
            .foregroundStyle(Theme.textPrimary)
            if let earlier = dropped.question {
                Text(verbatim: "Earlier question: " + earlier.title)
                    .font(.appFootnote)
                    .foregroundStyle(Theme.textSecondary)
                    .textSelection(.enabled)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.Space.m)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.control))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("task.reply.dropped")
    }

    private var problem: JobReply.TextProblem? {
        draft.isEmpty ? nil : JobReply.problem(draft)
    }

    private var replyField: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            Label {
                Text(verbatim: recipient.line)
            } icon: {
                Image(systemName: "arrowshape.turn.up.right")
            }
            .font(.appFootnote)
            .foregroundStyle(Theme.textSecondary)
            .accessibilityIdentifier("task.reply.recipient")
            if let meaning = reply.meaning {
                Text(verbatim: meaning)
                    .font(.appSubheadline)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(3)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("task.reply.meaning")
            }
            HStack(alignment: .bottom, spacing: Theme.Space.s) {
                TextField("Reply to task \(target.id)", text: draftBinding)
                    .font(.appBody)
                    .focused($fieldFocused)
                    .submitLabel(.send)
                    .onSubmit { Task { await send() } }
                    .disabled(sending)
                    .padding(.horizontal, Theme.Space.m)
                    .padding(.vertical, Theme.Space.s)
                    .frame(minHeight: 44)
                    .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.control))
                Button {
                    Task { await send() }
                } label: {
                    if sending {
                        ProgressView().frame(width: 44, height: 44)
                    } else {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.appTitle3)
                            .frame(width: 44, height: 44)
                    }
                }
                .disabled(sending || reply.sendable(to: recipient, question: question) == nil)
                .accessibilityLabel("Send the reply to task \(target.id)")
            }
            if let problem {
                Text(problem.message)
                    .font(.appCaption)
                    .foregroundStyle(Theme.warning)
            }
        }
    }

    private func send() async {
        guard replyOpen, !sending, let text = reply.sendable(to: recipient, question: question) else { return }
        sending = true
        outcome = nil
        defer { sending = false }
        guard let mac = store.activeMac, link.host.id == mac.id, link.host.sameLogin(as: mac),
              link.host.jump == mac.jump, openedFor == AssistantListAccount(mac, user) else {
            outcome = .notSent
            return
        }
        let initial = question
        let source = AssistantListAccount(mac, user)
        do {
            let jobs = try await assistant.call(AssistantReply.Jobs.self, to: mac, user: user, "jobs").jobs
            guard let job = jobs.first(where: { $0.id == target.id }),
                  job.repo == target.title, job.task == target.task, job.archivedAt == nil,
                  job.session == "job-\(target.id)", target.activity.session == job.session,
                  JobLook(status: job.status).stage == .waiting, JobReply.mayRun(lastEvent: job.lastEvent) else {
                outcome = .notSent
                return
            }
        } catch {
            outcome = .notSent
            return
        }
        do {
            guard source == AssistantListAccount(store.activeMac, user), link.host.id == mac.id,
                  link.host.sameLogin(as: mac), link.host.jump == mac.jump,
                  replyOpen, initial == question,
                  reply.sendable(to: recipient, question: question) == text else { outcome = .notSent; return }
            outcome = JobReply.outcome(of: try await link.run(JobReply.command(session: "job-\(target.id)", text: text)))
        } catch {
            outcome = JobReply.outcome(of: error)
        }
        if outcome == .sent {
            reply.sent()
            fieldFocused = false
            pane = nil
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                if !embedded {
                    Text(target.title)
                        .font(.appTitle3)
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                briefSection
                if let dropped = reply.dropped {
                    droppedNotice(dropped)
                }
                if !fromDiscussion, let openedFor, openedFor == AssistantListAccount(store.activeMac, user) {
                    Button {
                        if discussion?.matches(target, account: openedFor) != true {
                            discussion = TaskDiscussion(account: openedFor, target: target)
                        }
                        asking = discussion
                    } label: {
                        HStack(spacing: Theme.Space.s) {
                            Image(systemName: "bubble.left.and.text.bubble.right")
                            Text("Ask about this task")
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right").font(.appCaption)
                        }
                        .font(.appSubheadline.weight(.medium))
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("task.ask.open")
                    .accessibilityHint("Ask the assistant without sending a reply to the worker.")
                }
                if question != nil { answerSection }
                if !target.verified, !reports.isEmpty, question == nil {
                    Text("Worker updates").font(.appHeadline)
                    ForEach(reports.indices, id: \.self) { index in
                        Text(verbatim: reports[index]).font(.appBody).textSelection(.enabled)
                    }
                }
                if !target.task.isEmpty && target.task != TaskLook.title(target.task) {
                    Text(verbatim: target.task)
                        .font(.appSubheadline)
                        .foregroundStyle(Theme.textSecondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if question?.setup != true {
                    AgentActivityView(activity: activity, form: .full,
                                  stateWord: target.stateWord, onOpenTerminal: onOpenTerminal)
                }
                if question == nil { answerSection }
                if activity.status == "started", embedded {
                    Text("The worker is busy. You can send this draft when the worker pauses.")
                        .font(.appFootnote).foregroundStyle(Theme.textSecondary)
                    TextField("Draft a message to the worker", text: draftBinding, axis: .vertical)
                        .textFieldStyle(.roundedBorder)
                        .lineLimit(1...4)
                        .accessibilityIdentifier("task.worker.draft")
                }
            }
            .padding(.horizontal, Theme.Space.l)
            .padding(.top, Theme.Space.xl)
            .padding(.bottom, Theme.Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.background)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.background)
        .presentationCornerRadius(Theme.Radius.sheet)
        .onAppear {
            if openedFor == nil { openedFor = AssistantListAccount(store.activeMac, user) }
            JobFollowers.shared.sheetOpened(target.id)
            #if DEBUG
            takeSampleScreen()
            #endif
        }
        .fullScreenCover(item: $asking) { conversation in
            TaskDiscussionView(discussion: conversation, target: target, workerQuestion: question,
                               workerUpdate: reports.last ?? target.workerUpdate)
        }
        .onChange(of: AssistantListAccount(store.activeMac, user)) {
            asking = nil
            discussion = nil
            reports = []
            pane = nil
            currentQuestion = nil
            ask = nil
            reply = ReplyDraft()
            checkedAt = nil
            watchingSince = nil
            progressAt = nil
            changedAt = nil
            timeTried = false
            printed = nil
            evidence = nil
        }
        .onChange(of: question) { reply.questionChanged(to: question) }
        .onChange(of: recipient) { reply = ReplyDraft() }
        .onDisappear { JobFollowers.shared.sheetClosed(target.id) }
        .task(id: followKey) {
            guard followKey.runs else { return }
            await JobFollow.loop {
                let outcome = await follow()
                if case .read = outcome {
                    checkedAt = .now
                    if watchingSince == nil { watchingSince = checkedAt }
                    readStopped = false
                } else {
                    readStopped = true
                }
                return outcome
            }
            if !Task.isCancelled { readStopped = true }
        }
    }

    private var followKey: JobFollow.Key {
        JobFollow.Key(runs: JobFollow.follows(status: activity.status) && scenePhase == .active, resume: resume)
    }

    private func follow() async -> JobFollow.Outcome {
        guard let mac = store.activeMac, openedFor == AssistantListAccount(mac, user) else { return .failed }
        let before = activity.status
        do {
            let fresh = try await assistant.call(JobFollow.CardReply.self, to: mac, user: user, "card", [target.id]).card
            guard let fresh, fresh.id == target.id, fresh.repo == target.title, fresh.task == target.task,
                  openedFor == AssistantListAccount(store.activeMac, user) else { return .failed }
            if let read, read.status != fresh.status || read.lastEvent != fresh.lastEvent { progressAt = .now }
            read = fresh
            if target.activity.date == nil, !timeTried {
                timeTried = true
                if let jobs = try? await assistant.call(AssistantReply.Jobs.self, to: mac, user: user, "jobs").jobs,
                   let job = jobs.first(where: { $0.id == target.id && $0.repo == target.title && $0.task == target.task }),
                   openedFor == AssistantListAccount(store.activeMac, user) {
                    changedAt = AgentActivity(job: job).date
                }
            }
        } catch {
            return JobFollow.outcome(of: error)
        }
        guard !Task.isCancelled else { return .failed }
        checked = true
        let status = read?.status ?? target.activity.status
        guard JobActivityTarget.canHaveSession(status: status), let session = target.activity.session,
              !session.isEmpty else {
            ask = nil
            currentQuestion = nil
            pane = nil
            paneVersion = nil
            evidence = nil
            return .read(changed: activity.status != before)
        }
        do {
            guard session == "job-\(target.id)", link.host.id == mac.id, link.host.sameLogin(as: mac),
                  link.host.jump == mac.jump, store.activeMac?.id == mac.id else { return .failed }
            let paneRead = JobReply.paneRead(try await link.run(Tmux.styledPaneCommand(session: session)))
            guard !Task.isCancelled, openedFor == AssistantListAccount(store.activeMac, user) else { return .failed }
            take(paneRead, status: status, lastEvent: read?.lastEvent)
        } catch {
            if error is TimedOut { return .timedOut }
            currentQuestion = nil
            if status != "waiting" { ask = nil }
            pane = nil
            paneVersion = nil
            evidence = nil
        }
        return .read(changed: activity.status != before)
    }

    /// checks and edits, and the printed output.
    private func take(_ paneRead: (version: String?, capture: String), status: String, lastEvent: String?) {
        if status == "waiting", lastEvent == "stop" {
            reports = ChatTaskWatch.finalReport(paneRead.capture).map { [$0] } ?? []
        } else {
            reports = WorkerUpdate.reports(paneRead.capture)
        }
        currentQuestion = status == "waiting" ? TaskQuestion.read(paneRead.capture) : nil
        ask = JobAsk(screen: JobReply.lines(of: paneRead.capture).plain.joined(separator: "\n"))
        pane = JobReply.classify(paneRead.capture)
        paneVersion = paneRead.version
        evidence = WorkEvidence.read(paneRead.capture)
        let output = JobFollow.printed(paneRead.capture)
        if let printed, printed != output { progressAt = .now }
        printed = output
    }

    #if DEBUG
    private func takeSampleScreen() {
        guard let screen = TaskSamples.screen(job: target.id) else { return }
        // Keep this line long, so scripts/check-public.sh finds this path if it reaches a Release build.
        NSLog("KessikFixture: the task page shows worker screen text from a fixture, not from a Mac")
        checked = true
        take((version: nil, capture: screen), status: target.activity.status,
             lastEvent: target.activity.lastEvent ?? target.activity.currentStep)
    }
    #endif
}
