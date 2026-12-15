import SwiftUI

/// What a tap on a job opens (item 104): a sheet with the job's activity, never the terminal. The
/// terminal opens only from the quiet link inside the sheet, and only for a job that is running or
/// waiting and has a session. A finished or failed job has no tmux session to attach to, so it
/// shows no link.
///
/// This is a bridge. The task sheet (item 72) and the thread (item 93) replace the content of this
/// sheet, not the routing: a job tap opens a sheet, and the terminal is one link inside it.
struct JobActivityTarget: Identifiable, Equatable {
    var id: Int
    /// The repo name, drawn as the sheet's title.
    var title: String
    /// What the job was asked to do. Empty draws nothing.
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

    /// A job from the Tasks tab. The session shows only while the job can have one.
    init(job: Assistant.Job) {
        id = job.id
        title = job.repo
        task = job.task
        var activity = AgentActivity(job: job)
        if !Self.canHaveSession(status: job.status) { activity.session = nil }
        self.activity = activity
    }

    /// A job card in the chat. The card carries no session name; the job's session is `job-<id>`.
    init(card: Assistant.Card) {
        id = card.id
        title = card.repo
        task = card.task
        var activity = AgentActivity(card: card)
        if Self.canHaveSession(status: card.status) { activity.session = "job-\(card.id)" }
        self.activity = activity
    }

    /// True while the job runs or waits: only then does its tmux session exist.
    static func canHaveSession(status: String) -> Bool {
        let stage = JobLook(status: status).stage
        return stage == .working || stage == .waiting || stage == .yourTurn
    }

    /// The terminal launch for the sheet's link. Nil when the job has no session to attach to.
    var terminal: SessionLaunch? {
        guard activity.hasSession, let name = activity.session else { return nil }
        return SessionLaunch(command: Tmux.attachCommand(name), title: name, tmuxName: name)
    }

    /// A proposed or declined card is not a job yet, so a tap on it opens nothing.
    static func opensSheet(forCardStatus status: String) -> Bool {
        let stage = JobLook(status: status).stage
        return stage != .needsOK && stage != .declined
    }
}

/// The sheet around the full activity form. A swipe down closes it; it has no Done button. While
/// the job starts, works or waits, the sheet reads the card and the job's pane again every few
/// seconds (`JobFollow`, item 122), so it shows the state now and, for a waiting job, what the job
/// asks.
///
/// The answer state (item 113): a job that waits on a plain question shows its last message from
/// the pane and, only while the pane is the empty idle input box and the Mac's last event is
/// `stop`, a reply field, and only when the pane runs a Claude Code version that proof P11 checked. The owner's typed line goes to the job through `JobReply`'s one checked
/// send, as typed. A permission prompt or a choice dialog gets no field and no buttons: the
/// terminal link is the way to answer it.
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
    @State private var draft = ""
    @State private var sending = false
    @State private var outcome: JobReply.Outcome?
    @FocusState private var fieldFocused: Bool

    /// The target's activity with the newest status, step and question.
    private var activity: AgentActivity {
        Self.activity(target.activity, read: read, ask: ask)
    }

    /// Pure, so a test can check it: the read card's status and step replace the target's, a pane
    /// question makes a working job waiting, and the session stays only while the job can have one.
    static func activity(_ base: AgentActivity, read: Assistant.Card?, ask: JobAsk?) -> AgentActivity {
        var activity = base
        if let read {
            activity.status = read.status
            activity.currentStep = read.lastEvent
        }
        activity.status = JobFollow.status(activity.status, asks: ask != nil)
        if !JobActivityTarget.canHaveSession(status: activity.status) { activity.session = nil }
        activity.question = ask?.text
        return activity
    }

    /// Pure, so a test can check it: the reply field shows only for a waiting job with no
    /// permission or choice menu in its pane, whose pane is the empty idle input box, whose last
    /// event on the Mac is `stop`, and whose pane runs a Claude Code version that P11 checked.
    static func replyOpen(status: String, lastEvent: String?, ask: JobAsk?, pane: JobReply.Screen?,
                          version: String?) -> Bool {
        screenAllowsReply(status: status, lastEvent: lastEvent, ask: ask, pane: pane)
            && JobReply.versionChecked(version)
    }

    /// Pure: everything but the version allows a reply, and the version is unknown or not on the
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

    /// The line for a version that P11 has not checked. Claude Code updates about once a day.
    static func versionLine(_ version: String?) -> String {
        // Display only. Keep the original identity for the reply check.
        let number = version.flatMap { raw in
            raw.range(of: #"^(?:bundles/)?[0-9]+\.[0-9]+\.[0-9]+(?=@|$)"#, options: .regularExpression)
                .map { String(raw[$0]).replacingOccurrences(of: "bundles/", with: "") }
        }
        let named = number.map { "Claude Code \($0)" } ?? "this Claude Code version"
        return "Replies wait for a check of \(named). Open the terminal to answer."
    }

    /// Pure: the answer state shows for a waiting job whose pane shows no menu.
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
                if replyOpen && !sending && draft.isEmpty {
                    Button {
                        draft = number
                        fieldFocused = true
                    } label: { line }
                    .buttonStyle(.plain)
                    .accessibilityHint("Fills the reply. You send it separately.")
                } else {
                    line.textSelection(.enabled)
                }
            }
        }
        .foregroundStyle(Theme.textPrimary)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The answer state: the job's last message, the reply field while the pane allows one, and
    /// the line of the last send. The terminal link is in the activity view above.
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
                            draft = "What did you finish, what did you verify, and what is left on this task?"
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

    private var problem: JobReply.TextProblem? {
        draft.isEmpty ? nil : JobReply.problem(draft)
    }

    private var replyField: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            HStack(alignment: .bottom, spacing: Theme.Space.s) {
                TextField("Reply to the worker", text: $draft)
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
                .disabled(sending || problem != nil || draft.trimmingCharacters(in: .whitespaces).isEmpty)
                .accessibilityLabel("Send the reply to the task")
            }
            if let problem {
                Text(problem.message)
                    .font(.appCaption)
                    .foregroundStyle(Theme.warning)
            }
        }
    }

    /// One checked send. Step 1: the job list is read again, and the script runs only while the
    /// job's last event is `stop`. The script does steps 2 to 7 on the Mac.
    private func send() async {
        guard replyOpen, !sending, case .success(let text) = JobReply.check(draft) else { return }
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
                  replyOpen, initial == question else { outcome = .notSent; return }
            outcome = JobReply.outcome(of: try await link.run(JobReply.command(session: "job-\(target.id)", text: text)))
        } catch {
            outcome = JobReply.outcome(of: error)
        }
        if outcome == .sent {
            draft = ""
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
                if target.verified {
                    Label("Verified one new line in README.md", systemImage: "checkmark.circle.fill")
                        .font(.appHeadline).foregroundStyle(Theme.online)
                } else if !reports.isEmpty && question == nil {
                    Text("Worker updates").font(.appHeadline)
                    ForEach(reports.indices, id: \.self) { index in
                        Text(verbatim: reports[index]).font(.appBody).textSelection(.enabled)
                    }
                }
                if !target.task.isEmpty && !target.verified {
                    Text(verbatim: target.task)
                        .font(embedded && question == nil ? .appTitle3 : .appSubheadline)
                        .foregroundStyle(embedded && question == nil ? Theme.textPrimary : Theme.textSecondary)
                        .textSelection(.enabled)
                        .padding(.bottom, embedded ? Theme.Space.l : 0)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if question?.setup != true {
                    AgentActivityView(activity: activity, form: .full,
                                  stateWord: target.verified && target.reviewed ? "Test passed" :
                                      embedded && activity.status == "finished" && !target.reviewed
                                      ? "Ready for review" : nil, onOpenTerminal: onOpenTerminal)
                }
                if question == nil { answerSection }
                if activity.status == "started", embedded {
                    Text("The worker is busy. You can send this draft when the worker pauses.")
                        .font(.appFootnote).foregroundStyle(Theme.textSecondary)
                    TextField("Draft a message to the worker", text: $draft, axis: .vertical)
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
        // The sheet owns the loop of its job while it is up; the card of the job pauses its own.
        .onAppear {
            if openedFor == nil { openedFor = AssistantListAccount(store.activeMac, user) }
            JobFollowers.shared.sheetOpened(target.id)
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
            draft = ""
        }
        .onDisappear { JobFollowers.shared.sheetClosed(target.id) }
        .task(id: followKey) {
            guard followKey.runs else { return }
            await JobFollow.loop { await follow() }
        }
    }

    /// The sheet's loop runs while the job can change and the app is active. Opening the sheet
    /// again, or the app becoming active, starts a loop that stopped.
    private var followKey: JobFollow.Key {
        JobFollow.Key(runs: JobFollow.follows(status: activity.status) && scenePhase == .active, resume: 0)
    }

    /// One read of the card, and of the pane while the job has a session. Reads only.
    private func follow() async -> JobFollow.Outcome {
        guard let mac = store.activeMac, openedFor == AssistantListAccount(mac, user) else { return .failed }
        let before = activity.status
        do {
            let fresh = try await assistant.call(JobFollow.CardReply.self, to: mac, user: user, "card", [target.id]).card
            guard let fresh, fresh.id == target.id, fresh.repo == target.title, fresh.task == target.task,
                  openedFor == AssistantListAccount(store.activeMac, user) else { return .failed }
            read = fresh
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
            return .read(changed: activity.status != before)
        }
        do {
            // One read with the colours: the plain lines feed the menu reader, the styled ones
            // the reply classifier. The first line is the version of Claude Code in the pane.
            guard session == "job-\(target.id)", link.host.id == mac.id, link.host.sameLogin(as: mac),
                  link.host.jump == mac.jump, store.activeMac?.id == mac.id else { return .failed }
            let paneRead = JobReply.paneRead(try await link.run(Tmux.styledPaneCommand(session: session)))
            guard !Task.isCancelled, openedFor == AssistantListAccount(store.activeMac, user) else { return .failed }
            if status == "waiting", read?.lastEvent == "stop" {
                reports = ChatTaskWatch.finalReport(paneRead.capture).map { [$0] } ?? []
            } else {
                reports = WorkerUpdate.reports(paneRead.capture)
            }
            currentQuestion = status == "waiting" ? TaskQuestion.read(paneRead.capture) : nil
            ask = JobAsk(screen: JobReply.lines(of: paneRead.capture).plain.joined(separator: "\n"))
            pane = JobReply.classify(paneRead.capture)
            paneVersion = paneRead.version
        } catch {
            if error is TimedOut { return .timedOut }
            // A failed pane read keeps no old question once the Mac says the job no longer waits.
            currentQuestion = nil
            if status != "waiting" { ask = nil }
            pane = nil
            paneVersion = nil
        }
        return .read(changed: activity.status != before)
    }
}
