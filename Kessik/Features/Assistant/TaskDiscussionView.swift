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
    @Environment(\.channelAccent) private var accent
    @AppStorage(SettingsKey.assistantUser) private var user = "agent"
    @State private var focused = false
    @State private var atEnd = true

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
        .onChange(of: current) { if !current { dismiss() } }
        .task { await read(discussion.takeOpening()) }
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
            .accessibilityLabel("Back to task")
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
                    if let question = discussion.pending {
                        Bubble(text: question.text, mine: true)
                    } else if discussion.turns?.isEmpty == true, discussion.draft.isEmpty,
                              !discussion.busy, discussion.error == nil {
                        suggestions
                    }
                    if discussion.busy {
                        ProgressView(discussion.pending == nil ? "Loading questions" : "Checking task")
                            .font(.appFootnote)
                    }
                    if let error = discussion.error {
                        failure(error)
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
            Text("The assistant checks the task record. Only a reply from the task page goes to the worker.")
                .font(.appFootnote).foregroundStyle(Theme.textSecondary)
            if let workerQuestion {
                DisclosureGroup("Worker question on this phone") {
                    Text(verbatim: ([workerQuestion.title] + workerQuestion.options).joined(separator: "\n"))
                        .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                }
                .font(.appSubheadline).frame(minHeight: 44)
            } else if let workerUpdate {
                DisclosureGroup("Worker update on this phone") {
                    Text(verbatim: workerUpdate).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .font(.appSubheadline).frame(minHeight: 44)
            }
        }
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
