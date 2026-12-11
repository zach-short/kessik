import SwiftUI

/// One chat with the assistant. The reply is made on the Mac by the local model; the app sends the
/// message, then asks for new messages until the turn ends. Dictation works from the keyboard's mic.
struct ChatView: View {
    @Environment(AppStore.self) private var store
    @Environment(MacLink.self) private var link
    @Environment(AssistantLink.self) private var assistant
    @Environment(ChatOutbox.self) private var outbox
    @Environment(ChatList.self) private var chats
    @Environment(\.showTab) private var showTab
    @Environment(\.openAgentTarget) private var openTarget
    @AppStorage(SettingsKey.assistantUser) private var user = "agent"
    @AppStorage(SettingsKey.remoteEnabled) private var remoteEnabled = false
    let target: ChatTarget
    /// True for the chat at the root of the Chat tab (item 110): no way back, the pen at the top,
    /// and the tab bar stays.
    let root: Bool
    /// True while a delete of this chat runs; sends to it bounce.
    @State private var closing = false
    @State var convID: Int?
    @State private var messages: [Assistant.Message] = []
    @State private var thinking = false
    @State private var error: String?
    @State private var editing: Assistant.Card?
    @State private var busyCard: Int?
    @State private var launch: SessionLaunch?
    /// The job whose activity sheet is open. A tap on a job card opens this, never the terminal.
    @State private var activity: JobActivityTarget?
    /// The terminal the sheet's link asked for; it opens once the sheet is gone.
    @State private var pendingLaunch: SessionLaunch?
    /// The data of the cards that replies name. Fetched with read verbs, never through the model.
    @State private var cards = ChatCardFeed()
    @State private var showHealth = false
    /// The jobs list, read beside the chat: it gives the task lines their newest state and makes
    /// the needs-input lines at the end of the chat (item 126). Shown on the phone only.
    @State private var jobs: [Assistant.Job] = []
    /// The task whose thread is open over the chat.
    @State private var thread: TaskThreadTarget?
    /// True once this chat's messages came back (a new chat has none to wait for).
    @State private var loaded: Bool
    /// A poll that pull to refresh started, so the refresh can end while a reply still comes.
    @State private var pollTask: Task<Void, Never>?
    @Environment(\.dismiss) private var dismiss

    init(target: ChatTarget, root: Bool = false) {
        self.target = target
        self.root = root
        _convID = State(initialValue: target.convID)
        _loaded = State(initialValue: target.convID == nil)
    }

    /// The starter shows only in an empty chat. An old chat shows nothing until its messages
    /// came, so a chip never sends into it by mistake.
    static func showsStarter(isEmpty: Bool, thinking: Bool, convID: Int?, loaded: Bool) -> Bool {
        isEmpty && !thinking && (convID == nil || loaded)
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Theme.Space.m) {
                    if root, store.activeMac == nil, !Self.sampleMode {
                        Notice(Self.noMacLine, icon: "desktopcomputer", tone: .info,
                               actionTitle: "Open Settings") { showTab(.settings) }
                    }
                    if Self.showsStarter(isEmpty: messages.isEmpty, thinking: thinking, convID: convID, loaded: loaded) { starter }
                    ForEach(TaskChatRow.rows(messages)) { item in
                        chatRow(item).id(item.id)
                    }
                    // A job that waits for the owner gets one line at the end of the chat. It is
                    // drawn from the jobs list, not stored.
                    if root {
                        ForEach(needsInput) { item in
                            NeedsInputLine(item: item) { openThread(item) }
                        }
                    }
                    if thinking { TypingBubble().id("typing") }
                    if let error { Notice.failure(error) }
                }
                .padding(.horizontal, Theme.Space.l)
                .padding(.vertical, Theme.Space.m)
            }
            .scrollDismissesKeyboard(.interactively)
            .refreshable { await refresh() }
            .onChange(of: messages.count) { scrollDown(proxy) }
            .onChange(of: thinking) { scrollDown(proxy) }
            // A task line opens its thread over the chat. The thread starts, approves and answers nothing.
            .fullScreenCover(item: $thread) { target in
                TaskThreadView(target: target)
            }
        }
        .background(Theme.background)
        // The shell's floating buttons sit over the top of the page, so the system navigation bar
        // (title and back chevron) would draw under them. It is hidden; the title is drawn in the
        // page below the buttons, and the edge swipe on a pushed page goes back (item 84).
        .safeAreaInset(edge: .top, spacing: 0) { header }
        .toolbar(root ? .automatic : .hidden, for: .tabBar)
        .toolbar(.hidden, for: .navigationBar)
        .navigationTitle(title)
        .task {
            await sendPending()
            await load()
        }
        .onDisappear {
            pollTask?.cancel()
            if let convID {
                chats.setWriting(convID, false)
                chats.noteSeen(conv: convID, mac: target.mac)
            }
        }
        // The drawer marks a chat whose reply is being written.
        .onChange(of: thinking) { _, now in
            guard let convID else { return }
            chats.setWriting(convID, now)
            // A reply that ends on screen is read.
            if !now { chats.noteSeen(conv: convID, mac: target.mac) }
        }
        .onChange(of: outbox.pending) { _, _ in
            Task { await sendPending() }
        }
        .sheet(item: $editing) { card in
            CardEditSheet(card: card) { task, tier in
                editing = nil
                Task { await approve(card, edits: ["task": task, "tier": tier]) }
            }
        }
        .sheet(isPresented: $showHealth) { HealthSheet() }
        .sheet(item: $activity, onDismiss: {
            if let pendingLaunch { launch = pendingLaunch; self.pendingLaunch = nil }
        }) { target in
            JobActivitySheet(target: target) {
                pendingLaunch = target.terminal
                activity = nil
            }
        }
        .fullScreenCover(item: $launch) { launch in
            TerminalScreen(link: link, command: launch.command, title: launch.title, tmuxName: launch.tmuxName)
        }
    }

    /// The line at the top of the Chat tab while no Mac is chosen.
    static let noMacLine = "Add your Mac in Settings to chat with the assistant."

    /// The chat's title, one line, with the More menu, in the page under the shell's buttons. At
    /// the root of the Chat tab the pen starts a new chat; on a pushed chat a button goes back.
    private var header: some View {
        HStack(spacing: Theme.Space.xs) {
            if !root {
                // A hidden system bar can lose the edge swipe, so the way back is also a button.
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                        .font(.appBody.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Back")
            }
            Text(title)
                .font(.appHeadline)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            if convID != nil {
                Menu {
                    Button("Delete chat", systemImage: "trash", role: .destructive) { Task { await deleteChat() } }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.appBody)
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("More")
            }
            if root {
                Button { chats.state.newChat(mac: store.activeMac?.id) } label: {
                    Image(systemName: "square.and.pencil")
                        .font(.appBody.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("New chat")
            }
        }
        .padding(.leading, root ? Theme.Space.l : Theme.Space.xs)
        .padding(.trailing, Theme.Space.s)
        .frame(minHeight: 44)
        .background(Theme.background)
    }

    private var title: String {
        guard let first = messages.first(where: \.isUser)?.text else { return "New chat" }
        return String(first.prefix(40))
    }

    // MARK: Rows

    /// True while a Debug launch argument fills the chat with synthetic tasks for screenshots.
    private static var sampleMode: Bool {
        #if DEBUG
        TaskSamples.any
        #else
        false
        #endif
    }

    /// The jobs that wait for the owner, newest first, as tasks.
    private var needsInput: [TaskItem] {
        jobs.filter { $0.status == "waiting" }.compactMap(TaskItem.init(job:))
    }

    /// One row of the chat: a message, or a run of cards past approval drawn as task lines. A
    /// proposed card and a rejected card keep the full card (`row`).
    @ViewBuilder
    private func chatRow(_ item: TaskChatRow) -> some View {
        switch item {
        case .message(let message):
            row(message)
        case .tasks(let list):
            TaskLineList(items: list.compactMap { message in
                message.card.flatMap { card in TaskItem(card: card, job: jobs.first { $0.id == card.id }) }
            }, onOpen: openThread, onShowTasks: { openTarget(.tab(.tasks)) })
        }
    }

    private func openThread(_ item: TaskItem) {
        thread = TaskThreadTarget.open(item, mac: store.activeMac?.id)
    }

    @ViewBuilder
    private func row(_ message: Assistant.Message) -> some View {
        if let card = message.card {
            HandoffCardView(card: card, busy: busyCard == card.id,
                            onApprove: { Task { await approve(card, edits: nil) } },
                            onEdit: { editing = card },
                            onReject: { Task { await reject(card) } },
                            onOpen: { openActivity(card) })
            // A tap on the card opens the job's activity. The buttons inside keep their own taps.
            .contentShape(Rectangle())
            .onTapGesture { openActivity(card) }
        } else if message.role == "user" || message.role == "assistant" {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                Bubble(text: message.text, mine: message.isUser)
                if let kind = message.cardKind {
                    ChatCardView(kind: kind, feed: cards, fetch: fetchCard, openHealth: { showHealth = true })
                    // A list card from a proposed place keeps the model's reason line.
                    if message.view?.kind == nil, let reason = message.proposal?.reason {
                        Text(verbatim: reason)
                            .font(.appFootnote)
                            .foregroundStyle(Theme.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, Theme.Space.l)
                    }
                } else if let proposal = message.proposal, let card = AppCard.make(proposal, remote: remoteEnabled) {
                    // A place the reply proposes (item 105). Only the owner's tap opens it.
                    AppCardView(card: card, openJob: openJob)
                }
            }
        }
    }

    private static let samples = ["When was my last oil change?", "What is on my calendar tomorrow?",
                                  "Remember that my gym closes at 10 pm", "Update the settings screen in kessik"]

    /// The empty chat shows only prompts that put chat text in the box. The place tiles of the
    /// old starter are gone: those places are in the drawer (item 110).
    private var starter: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            SectionLabel("Try asking")
            VStack(spacing: 0) {
                ForEach(Array(Self.samples.enumerated()), id: \.element) { index, sample in
                    if index > 0 { Divider().overlay(Theme.stroke).padding(.leading, Theme.Space.l) }
                    Button {
                        outbox.draft = sample
                        outbox.wantsFocus = true
                    } label: {
                        Text(sample)
                            .font(.appSubheadline)
                            .foregroundStyle(Theme.textPrimary)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .padding(.horizontal, Theme.Space.l)
                            .padding(.vertical, Theme.Space.s)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .card()
        }
        .padding(.top, Theme.Space.s)
    }

    /// Sends what the shell's chat box aimed at this screen. While a reply is coming, the text
    /// goes back into the box with a short line, so nothing is lost.
    private func sendPending() async {
        guard let body = outbox.take(for: target.instance) else { return }
        if closing {
            outbox.bounce(body, notice: ChatOutbox.deletingNotice)
            return
        }
        if thinking {
            outbox.bounce(body)
            return
        }
        await send(body)
    }

    private func scrollDown(_ proxy: ScrollViewProxy) {
        withAnimation(.easeOut(duration: 0.2)) {
            if thinking { proxy.scrollTo("typing", anchor: .bottom) } else if let last = messages.last { proxy.scrollTo(last.id, anchor: .bottom) }
        }
    }

    // MARK: Requests

    /// Pull to refresh: new messages (unless a reply is coming, which polls already) and every
    /// card on screen.
    private func refresh() async {
        let kinds = ChatCardKind.allCases.filter { kind in messages.contains { $0.cardKind == kind } }
        await cards.reload(kinds, using: fetchCard)
        if !thinking { await load(pollInline: false) }
        await loadJobs()
    }

    /// The data of one card, from its read verb. Nil when no Mac is chosen.
    private func fetchCard(_ kind: ChatCardKind) async throws -> ChatCardData? {
        guard let mac = store.activeMac else { return nil }
        switch kind {
        case .jobs:
            return .jobs(try await assistant.call(AssistantReply.Jobs.self, to: mac, user: user, kind.verb, kind.numbers).jobs)
        case .drafts:
            return .drafts(try await assistant.call(AssistantReply.Drafts.self, to: mac, user: user, kind.verb, kind.numbers).drafts)
        case .facts:
            return .facts(try await assistant.call(AssistantReply.Facts.self, to: mac, user: user, kind.verb, kind.numbers).facts)
        case .health:
            return .health(try await assistant.call(AssistantReply.HealthReply.self, to: mac, user: user, kind.verb, kind.numbers).health)
        }
    }

    /// A job's place card: reads the jobs and opens that job's activity sheet, which holds the link
    /// to its terminal. Nothing is typed.
    private func openJob(_ id: Int) async throws {
        guard let mac = store.activeMac else { throw AssistantRequest.BadArgument() }
        let jobs = try await assistant.call(AssistantReply.Jobs.self, to: mac, user: user, "jobs").jobs
        guard let job = jobs.first(where: { $0.id == id }) else { throw AssistantRequest.BadArgument() }
        activity = JobActivityTarget(job: job)
    }

    /// Reads the chat. A running reply is polled inline on open; pull to refresh starts the poll in
    /// its own task, so the refresh ends at once.
    private func load(pollInline: Bool = true) async {
        #if DEBUG
        if Self.sampleMode {
            messages = TaskSamples.proposed ? TaskSamples.proposedChat : TaskSamples.chat
            jobs = TaskSamples.proposed ? [] : TaskSamples.jobs
            loaded = true
            if root, TaskSamples.openTasks { openTarget(.tab(.tasks)) }
            return
        }
        #endif
        guard let mac = store.activeMac else { return }
        // A new chat has no messages to read; the needs-input lines still come from the jobs.
        guard let convID else {
            if pollInline { await loadJobs() }
            return
        }
        do {
            let r = try await assistant.call(AssistantReply.Conv.self, to: mac, user: user, "conv", [convID])
            messages = r.messages
            loaded = true
            error = nil
            chats.noteSeen(conv: convID, mac: target.mac)
            if pollInline { await loadJobs() }
            if r.turn?.isRunning == true {
                thinking = true
                if pollInline {
                    await poll(mac: mac, conv: convID)
                } else {
                    pollTask?.cancel()
                    pollTask = Task { await poll(mac: mac, conv: convID) }
                }
            }
        } catch {
            self.error = describe(error, mac)
        }
    }

    private func send(_ body: String) async {
        guard let mac = store.activeMac else {
            outbox.restore(body, notice: ChatOutbox.noMacNotice)
            return
        }
        thinking = true
        error = nil
        do {
            var payload: [String: Any] = ["text": body]
            if let convID { payload["conv"] = convID }
            let sent = try await assistant.call(AssistantReply.SentSurface.self, to: mac, user: user, "send", payload: payload)
            // The mini says which app list it holds; another one (a reset mini) gets the list again.
            let held = sent.surface
            Task { await chats.noteSurface(held, mac: mac, assistant: assistant, user: user, remote: remoteEnabled) }
            convID = sent.conv
            chats.state.adopt(conv: sent.conv, for: target.instance)
            chats.setWriting(sent.conv, true)
            chats.noteSeen(conv: sent.conv, mac: target.mac)
            await poll(mac: mac, conv: sent.conv)
        } catch {
            outbox.restore(body)
            thinking = false
            self.error = describe(error, mac)
        }
    }

    /// Asks for new messages every 1.5 seconds until the turn ends, for up to 10 minutes.
    private func poll(mac: Host, conv: Int) async {
        defer { thinking = false }
        let start = Date.now
        var misses = 0
        while !Task.isCancelled, Date.now.timeIntervalSince(start) < 600 {
            do {
                let r = try await assistant.call(AssistantReply.Conv.self, to: mac, user: user, "conv", [conv, messages.last?.id ?? 0])
                messages.append(contentsOf: r.messages.filter { m in !messages.contains { $0.id == m.id } })
                misses = 0
                if r.turn?.isRunning != true { return }
            } catch {
                misses += 1
                if misses >= 3 { self.error = describe(error, mac); return }
            }
            try? await Task.sleep(for: .seconds(1.5))
        }
    }

    /// Reads the jobs list for the task lines. A failure keeps the lines on the card data.
    private func loadJobs() async {
        guard let mac = store.activeMac,
              let list = try? await assistant.call(AssistantReply.Jobs.self, to: mac, user: user, "jobs").jobs else { return }
        jobs = list
        TaskSeenStore.observe(list, mac: mac.id)
    }

    private func reload(card id: Int) async {
        guard let mac = store.activeMac, let convID,
              let r = try? await assistant.call(AssistantReply.Conv.self, to: mac, user: user, "conv", [convID]) else { return }
        messages = r.messages
    }

    /// Approve, then start the job in tmux over the admin login. The assistant's user sends only fields;
    /// `JobStart` checks them and builds the command here.
    private func approve(_ card: Assistant.Card, edits: [String: Any]?) async {
        guard let mac = store.activeMac else { return }
        busyCard = card.id
        defer { busyCard = nil }
        do {
            let job = try await assistant.call(AssistantReply.Approved.self, to: mac, user: user, "card-approve", [card.id], payload: edits).job
            let ok: Bool
            var note = ""
            do {
                try await start(job)
                ok = true
            } catch {
                ok = false
                note = describe(error, mac)
                self.error = note
            }
            _ = try? await assistant.call(AssistantReply.Empty.self, to: mac, user: user, "card-started", [card.id],
                                          payload: ["ok": ok, "note": note])
            await reload(card: card.id)
            await loadJobs()
        } catch {
            self.error = describe(error, mac)
        }
    }

    private func start(_ job: Assistant.JobSpec) async throws {
        _ = try await link.ensureConnected()
        if assistant.macHome == nil, let output = try? await link.run(JobStart.reposCommand) {
            assistant.macHome = JobStart.parseRepos(output)?.home
        }
        let arguments = try JobStart.claudeArguments(for: job, home: assistant.macHome ?? "")
        let output = try await link.run(Tmux.startDetachedCommand(name: job.session, path: job.path, claudeArguments: arguments))
        switch Tmux.parseStart(output) {
        case .started, .alreadyRunning: break
        case .needsTrust: open(job: job.id)   // Claude Code asks to trust a new folder; only a person can answer
        case .exitedAtOnce: throw JobStart.Rejected(reason: "Claude Code ended as soon as it started")
        case .noTmux: throw JobStart.Rejected(reason: "tmux is not installed on the Mac")
        case nil: throw JobStart.Rejected(reason: "the Mac did not say whether it started")
        }
    }

    private func reject(_ card: Assistant.Card) async {
        guard let mac = store.activeMac else { return }
        busyCard = card.id
        defer { busyCard = nil }
        do {
            _ = try await assistant.call(AssistantReply.Empty.self, to: mac, user: user, "card-reject", [card.id])
            await reload(card: card.id)
        } catch {
            self.error = describe(error, mac)
        }
    }

    /// A job card tap opens the activity sheet; the terminal opens only from the link inside it.
    private func openActivity(_ card: Assistant.Card) {
        guard JobActivityTarget.opensSheet(forCardStatus: card.status) else { return }
        activity = JobActivityTarget(card: card)
    }

    /// The terminal for a job. Reached only when Claude Code asks to trust a new folder (only a
    /// person can answer that); the sheet's link opens its terminal through `pendingLaunch`.
    private func open(job id: Int) {
        let name = "job-\(id)"
        launch = SessionLaunch(command: Tmux.attachCommand(name), title: name, tmuxName: name)
    }

    private func deleteChat() async {
        guard let mac = store.activeMac, let convID else { return }
        closing = true
        do {
            _ = try await assistant.call(AssistantReply.Empty.self, to: mac, user: user, "delete-conv", [convID])
            // The chat on screen gives way to a new empty chat; a pushed chat goes back.
            chats.deletedOnScreen(convID, mac: mac.id)
            if !root { dismiss() }
        } catch {
            closing = false
            self.error = describe(error, mac)
        }
    }

    private func describe(_ error: Error, _ mac: Host) -> String {
        SSHSession.message(for: error, host: AssistantLink.host(for: mac, user: user))
    }
}

/// One message in chat layout 3: your words sit in a grey bubble on the right; the assistant's reply
/// is plain text across the full width, with no bubble.
struct Bubble: View {
    var text: String
    var mine: Bool

    var body: some View {
        if mine {
            HStack {
                Spacer(minLength: 56)
                Text(LocalizedStringKey(text))
                    .font(.appBody)
                    .foregroundStyle(Theme.textPrimary)
                    .textSelection(.enabled)
                    .padding(.horizontal, Theme.Space.m)
                    .padding(.vertical, Theme.Space.s)
                    .background(Theme.surfaceRaised, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        } else {
            Text(LocalizedStringKey(text))
                .font(.appBody)
                .foregroundStyle(Theme.textPrimary)
                .lineSpacing(2)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Three dots while the local model works.
struct TypingBubble: View {
    @State private var phase = 0

    var body: some View {
        HStack(spacing: Theme.Space.xs) {
            ForEach(0..<3) { i in
                Circle()
                    .fill(Theme.textTertiary)
                    .frame(width: 7, height: 7)
                    .opacity(phase == i ? 1 : 0.35)
            }
        }
        .padding(.vertical, Theme.Space.s)
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(350))
                withAnimation(.easeInOut(duration: 0.2)) { phase = (phase + 1) % 3 }
            }
        }
        .accessibilityLabel("The assistant is answering")
    }
}
