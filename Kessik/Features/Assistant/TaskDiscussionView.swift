import SwiftUI

/// The assistant can answer while the worker is busy. Only the activity page can reply to the worker.
struct TaskDiscussionView: View {
    @Bindable var discussion: TaskDiscussion
    let target: JobActivityTarget
    let workerQuestion: TaskQuestion?
    let workerUpdate: String?

    @Environment(\.dismiss) private var dismiss
    @Environment(AppStore.self) private var store
    @Environment(AssistantLink.self) private var assistant
    @Environment(MacLink.self) private var link
    @Environment(\.channelAccent) private var accent
    @AppStorage(SettingsKey.assistantUser) private var user = "agent"
    @State private var focused = false
    @State private var atEnd = true
    @State private var activity: TaskThreadTarget?
    @State private var openingTask = false
    @State private var activityError: String?
    @State private var localQuestion: TaskQuestion?
    /// The worker question first seen here. Answers are about it until the worker asks something else.
    @State private var firstQuestion: TaskQuestion?
    private var fromChat: Bool { discussion.sourceJob != nil }

    private var current: Bool {
        discussion.matches(target, account: AssistantListAccount(store.activeMac, user))
    }

    var body: some View {
        Group {
            if current {
                conversation
            } else {
                Text("Reopen this task from its project.").font(.appBody)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) { header }
        .background(Theme.background.ignoresSafeArea())
        .modifier(SwipeRightToClose { dismiss() })
        .onChange(of: current) {
            if !current {
                activity = nil
                dismiss()
            }
        }
        .fullScreenCover(item: $activity) { opened in
            if current { TaskThreadView(target: opened, fromDiscussion: true) }
        }
        .task(id: openingTask) { if openingTask { await openTask() } }
        .task { await read(discussion.takeOpening()) }
        .onAppear { if firstQuestion == nil { firstQuestion = workerQuestion } }
        .onChange(of: localQuestion) { if firstQuestion == nil { firstQuestion = localQuestion } }
        .task {
            // The main list only checks its six most recent waiting tasks.
            guard let job = discussion.sourceJob, job.status == "waiting",
                  workerQuestion == nil, let item = TaskItem(job: job) else { return }
            localQuestion = await questionForWorker(job, item: item)
        }
    }

    private var header: some View {
        HStack(spacing: Theme.Space.m) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left")
                    .font(.appBody.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .frame(width: 44, height: 44)
                    .floatingSurface(in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(fromChat ? "Back to chat" : "Back to task")
            .accessibilityIdentifier("task.ask.back")
            if current {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Ask the assistant").font(.appHeadline).foregroundStyle(Theme.textPrimary)
                    Text(verbatim: "\(discussion.repo) · Task \(discussion.job)")
                        .font(.appFootnote).foregroundStyle(Theme.textSecondary)
                        .lineLimit(1).truncationMode(.middle)
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 0)
            if current && fromChat {
                Button {
                    focused = false
                    activityError = nil
                    openingTask = true
                } label: {
                    HStack(spacing: Theme.Space.xs) {
                        if openingTask { ProgressView().controlSize(.small) }
                        Text("Open task").font(.appSubheadline.weight(.medium))
                    }
                    .foregroundStyle(QuietStyle.accent(accent))
                    .padding(.horizontal, Theme.Space.m)
                    .frame(minHeight: 44)
                    .floatingSurface(in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(openingTask || discussion.busy)
                .accessibilityIdentifier("task.ask.activity")
                .accessibilityHint("Check this task and open its activity. No reply is sent.")
            }
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, Theme.Space.s)
        .background(Theme.background)
    }

    private var conversation: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: QuietStyle.turnGap) {
                    context
                    ForEach(discussion.turns ?? []) { turn in
                        VStack(alignment: .leading, spacing: QuietStyle.replyGap) {
                            Bubble(text: turn.question, mine: true)
                            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                                if turn.id == discussion.arrived {
                                    Label(Self.arrivedLine, systemImage: "checkmark.circle")
                                        .font(.appFootnote).foregroundStyle(Theme.textSecondary)
                                        .accessibilityIdentifier("task.ask.arrived")
                                }
                                if turn.historical == true {
                                    Label("Task updated since this answer", systemImage: "clock")
                                        .font(.appFootnote).foregroundStyle(Theme.textSecondary)
                                }
                                Text(verbatim: turn.answer)
                                    .font(.appBody).foregroundStyle(Theme.textPrimary)
                                    .lineSpacing(2).textSelection(.enabled)
                                if let stamp = turn.observedAt, let date = Assistant.date(stamp) {
                                    Text(date.formatted(date: .abbreviated, time: .shortened))
                                        .font(.appCaption).foregroundStyle(Theme.textSecondary)
                                }
                            }
                        }
                    }
                    phoneEvidence
                    if let question = discussion.pending {
                        Bubble(text: question.text, mine: true)
                        if question.id == discussion.resumed {
                            Label(Self.uncertainLine, systemImage: "questionmark.circle")
                                .font(.appFootnote).foregroundStyle(Theme.textSecondary)
                                .accessibilityIdentifier("task.ask.uncertain")
                        }
                    } else if discussion.turns?.isEmpty == true, discussion.draft.isEmpty,
                              !discussion.busy, discussion.error == nil {
                        suggestions
                    }
                    if discussion.busy {
                        ProgressView(discussion.pending == nil ? "Loading questions"
                                     : discussion.pending?.id == discussion.resumed ? "Checking whether it arrived"
                                     : "Checking task")
                            .font(.appFootnote)
                    }
                    if let error = discussion.error {
                        failure(error)
                    }
                    if let activityError {
                        Text(verbatim: activityError).font(.appSubheadline).foregroundStyle(Theme.textSecondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, QuietStyle.inset)
                .padding(.vertical, Theme.Space.m)
                Color.clear.frame(height: 1).id("end")
            }
            .scrollDismissesKeyboard(.interactively)
            .modifier(ChatEndTracker(atEnd: $atEnd))
            .refreshable { await read(nil) }
            .onChange(of: discussion.pending?.id) {
                if discussion.pending != nil {
                    atEnd = true
                    proxy.scrollTo("end", anchor: .bottom)
                }
            }
            .onChange(of: discussion.turns?.last?.id) {
                if atEnd, discussion.turns?.isEmpty == false { proxy.scrollTo("end", anchor: .bottom) }
            }
            .onChange(of: activityError) {
                if activityError != nil { proxy.scrollTo("end", anchor: .bottom) }
            }
            .onChange(of: discussion.error) {
                if discussion.error != nil { proxy.scrollTo("end", anchor: .bottom) }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { _ in
                if focused && atEnd { proxy.scrollTo("end", anchor: .bottom) }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if discussion.turns != nil && discussion.pending == nil {
                    composer {
                        atEnd = true
                        proxy.scrollTo("end", anchor: .bottom)
                    }
                }
            }
        }
    }

    private var context: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            Text(verbatim: discussion.task).font(.appHeadline).foregroundStyle(Theme.textPrimary)
                .lineLimit(3).textSelection(.enabled)
            Text(verbatim: Self.adviceLine(job: discussion.job))
                .font(.appFootnote).foregroundStyle(Theme.textSecondary)
        }
    }

    /// This is the phone's snapshot when the owner opened the conversation.
    /// It cannot authorize an answer or contribute text to the assistant request.
    @ViewBuilder private var phoneEvidence: some View {
        if let note = Self.changeNote(first: firstQuestion, now: workerQuestion ?? localQuestion) {
            Label(note, systemImage: "arrow.triangle.2.circlepath")
                .font(.appSubheadline).foregroundStyle(Theme.textPrimary)
                .accessibilityIdentifier("task.ask.changed")
        }
        if let workerQuestion = workerQuestion ?? localQuestion {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                Label(firstQuestion == nil || firstQuestion == workerQuestion ? "Worker question" : "Worker question now",
                      systemImage: "text.bubble")
                    .font(.appFootnote.weight(.medium)).foregroundStyle(Theme.textSecondary)
                Text(verbatim: workerQuestion.title).font(.appBody).textSelection(.enabled)
                ForEach(workerQuestion.options.indices, id: \.self) { index in
                    Text(verbatim: "\(index + 1). " + workerQuestion.options[index])
                        .font(.appSubheadline).textSelection(.enabled)
                }
            }
        } else if target.verified {
            Label("This phone verified one new line in README.md", systemImage: "checkmark.circle")
                .font(.appSubheadline).foregroundStyle(Theme.online)
        } else if let workerUpdate {
            DisclosureGroup("Worker update on this phone") {
                Text(verbatim: workerUpdate).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.appSubheadline).frame(minHeight: 44)
        }
    }

    /// Advice and reply stay apart (item 167): the assistant reads the task, the task page sends.
    static func adviceLine(job: Int) -> String {
        "The assistant's answers are advice and never reach the worker. Reply to task \(job) from the task page."
    }

    /// Item 172: after a lost connection the page says which question came back and whether it arrived.
    static let uncertainLine = "Sent before the connection dropped. Not confirmed yet."
    static let arrivedLine = "Answered while you were away"

    /// Nil while the worker asks what it asked when this opened.
    static func changeNote(first: TaskQuestion?, now: TaskQuestion?) -> String? {
        guard let first, first != now else { return nil }
        return "The worker's question changed after you opened this. Answers above are about: \u{201C}\(first.title)\u{201D}"
    }

    private func questionForWorker(_ job: Assistant.Job, item: TaskItem) async -> TaskQuestion? {
        let account = discussion.account
        func connected() -> Bool {
            #if DEBUG && targetEnvironment(simulator) && KESSIK_HOME
            if TaskAskFixture.active != nil { return true }
            #endif
            guard let mac = store.activeMac else { return false }
            return mac.id == link.host.id && mac.sameLogin(as: link.host) && mac.jump == link.host.jump
        }
        guard current, connected() else { return nil }
        let questions = await WaitingQuestions.read(.init([job], account, 0), link: link)
        guard current, connected(), !Task.isCancelled, discussion.sourceJob == job else { return nil }
        return questions.applying(item, account: account).question
    }

    private func openTask() async {
        defer { openingTask = false }
        guard current, fromChat, activity == nil else { return }
        do {
            let jobs: [Assistant.Job]
            #if DEBUG && targetEnvironment(simulator) && KESSIK_HOME
            if TaskAskFixture.active != nil {
                jobs = TaskSamples.jobs
            } else {
                jobs = try await readJobs()
            }
            #else
            jobs = try await readJobs()
            #endif
            guard current, !Task.isCancelled else { return }
            let account = AssistantListAccount(store.activeMac, user)
            let rules = store.activeMac.map { TaskRules(mac: $0, user: user) }
            guard let item = discussion.activity(in: jobs, account: account, rules: rules) else {
                activityError = "Could not verify this task. Check the current list in Tasks."
                return
            }
            // Item 193: the git check is read at the tap, from this fresh job list, so a discussion opened before the
            // job ended is held too. A held job opens nothing and shows the chat's words.
            GitHoldJobs.note(jobs, mac: store.activeMac?.id)
            let job = jobs.first { $0.id == item.jobID && $0.updatedAt == item.updatedAt } ?? jobs.first { $0.id == item.jobID }
            if let mac = store.activeMac, let held = GitHold.of(job, checks: rules?.gitChecks, reach: JobGitCheck.reach(
                mac: mac, chatMac: nil, linkHost: link.host, connected: link.state == .connected)),
               !GitHold.opens(item, hold: held) {
                activityError = GitHold.refused(held.job) + "\n\n" + held.words
                return
            }
            #if DEBUG && targetEnvironment(simulator) && KESSIK_HOME
            if TaskAskFixture.active != nil {
                // Simulator snapshots have fresh timestamps on every jobs read.
                // Re-read the selected question without touching saved settings.
                var sample = item
                if let fresh = discussion.sourceJob, fresh.status == "waiting" {
                    sample.question = await questionForWorker(fresh, item: item)
                }
                guard current, !Task.isCancelled else { return }
                activity = TaskThreadTarget(item: sample, newCount: 0)
                return
            }
            #endif
            activity = TaskThreadTarget.open(item, mac: account.id)
        } catch {
            guard current, !Task.isCancelled else { return }
            activityError = "Could not reach the Mac. Tap Open task to try again."
        }
    }

    private func readJobs() async throws -> [Assistant.Job] {
        guard let mac = store.activeMac, current else { throw AssistantRequest.BadArgument() }
        return try await assistant.call(AssistantReply.Jobs.self, to: mac, user: user, "jobs").jobs
    }

    private var suggestions: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(["What changed?", "Do you need me?"], id: \.self) { question in
                Button {
                    discussion.draft = question
                    focused = true
                } label: {
                    HStack {
                        Text(verbatim: question)
                        Image(systemName: "arrow.down.left")
                    }
                    .font(.appSubheadline.weight(.medium))
                    .frame(minHeight: 44)
                    .foregroundStyle(QuietStyle.accent(accent))
                }
                .buttonStyle(.plain)
                .accessibilityHint("Fills the question. You decide when to send.")
            }
        }
    }

    private func failure(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            Text(verbatim: message).font(.appSubheadline).foregroundStyle(Theme.textSecondary)
            HStack(spacing: Theme.Space.l) {
                Button("Retry") { Task { await read(discussion.pending) } }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("task.ask.retry")
                if discussion.pending != nil, discussion.turns != nil {
                    Button("Edit question") { discussion.edit(); focused = true }
                        .frame(minHeight: 44)
                }
            }
            .font(.appSubheadline.weight(.medium))
        }
    }

    private func composer(jump: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            if PillComposer.sendable(discussion.draft).unicodeScalars.count > 1000 {
                Text("Shorten the question to 1,000 characters.").font(.appFootnote).foregroundStyle(Theme.warning)
            }
            PillComposer(text: $discussion.draft, prompt: "Ask about this task", isFocused: $focused,
                         quiet: true, onJump: atEnd ? nil : jump) { value in
                guard let question = TaskDiscussion.Question(value) else {
                    discussion.draft = value
                    return
                }
                Task { await read(question) }
            }
            .disabled(discussion.busy)
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, Theme.Space.s)
        .background(Theme.background)
    }

    private func read(_ question: TaskDiscussion.Question?) async {
        await discussion.run(question, isCurrent: { current }) { payload in
            #if DEBUG && targetEnvironment(simulator) && KESSIK_HOME
            if let fixture = TaskAskFixture.active {
                let line = try AssistantRequest.line("task-ask", payload: payload)
                return try await AssistantLink.decode(TaskDiscussion.Reply.self, from: fixture.output(for: line))
            }
            #endif
            guard let mac = store.activeMac else { throw AssistantRequest.BadArgument() }
            return try await assistant.call(TaskDiscussion.Reply.self, to: mac, user: user, "task-ask", payload: payload)
        }
    }
}
