import SwiftUI

/// Screens the Assistant tab pushes.
enum AssistantRoute: Hashable {
    case chat(ChatTarget)
    case jobs
    case drafts
    case facts
    case deleted

    /// A page with its own text field: the shell's chat box steps aside while it is on top.
    var hidesSharedBox: Bool {
        switch self {
        case .drafts, .facts: true
        case .chat, .jobs, .deleted: false
        }
    }
}

/// The Assistant tab: a status line, one card of actions and recent chats. The pen button at the
/// top starts a chat.
struct AssistantView: View {
    @Environment(AppStore.self) private var store
    @Environment(MacLink.self) private var link
    @Environment(AssistantLink.self) private var assistant
    @Environment(\.showTab) private var showTab
    @Environment(ChatOutbox.self) private var outbox
    @AppStorage(SettingsKey.assistantUser) private var user = "agent"
    @State private var path: [AssistantRoute] = []
    @State private var convs: [Assistant.Conversation] = []
    @State private var health: Assistant.Health?
    @State private var waitingJobs = 0
    @State private var error: String?
    @State private var loading = false
    /// nil until a sync was tried. false when the Sessions login was not open, so the repo list
    /// did not go to the assistant.
    @State private var reposSent: Bool?
    @State private var showHealth = false
    @State private var confirmDigest = false
    @State private var toast: String?
    /// Chats deleted by the last swipe or batch, kept so the toast can undo it.
    @State private var undoIDs: [Int] = []
    @State private var editMode: EditMode = .inactive
    @State private var selection = Set<Int>()

    private func newChat(_ id: Int?) -> AssistantRoute {
        .chat(ChatTarget(convID: id, mac: store.activeMac?.id))
    }

    /// Chooses the screen for the pending message. A message that no screen takes goes back into
    /// the box a moment later.
    private func handOff(_ id: UUID) {
        var top: ChatTarget?
        if case .chat(let target)? = path.last { top = target }
        switch ChatOutbox.decide(top: top, activeMac: store.activeMac?.id) {
        case .deliver(let instance):
            outbox.route(to: instance)
        case .startNew:
            let route = newChat(nil)
            if case .chat(let target) = route { outbox.route(to: target.instance) }
            path.append(route)
        }
        Task {
            try? await Task.sleep(for: .seconds(1))
            outbox.expire(id)
        }
    }

    private var selecting: Bool { editMode.isEditing }

    var body: some View {
        NavigationStack(path: $path) {
            // A List, not a ScrollView, so a chat row can swipe and the chats can be selected.
            // The header and the actions card keep their own look as one clear row each.
            List(selection: $selection) {
                Section { titleRow.plainRow() }
                if !selecting {
                    Section { header.plainRow() }
                    Section { actions.plainRow() }
                }
                recent
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .environment(\.editMode, $editMode)
            .refreshable { await refresh() }
            .shellPagePushed(!path.isEmpty)
            // The shell's floating buttons sit over this page, so the page draws no system
            // navigation bar of its own: the title, the pen and Select live in the list.
            .toolbar(.hidden, for: .navigationBar)
            // With the bar gone the list no longer starts below the shell's floating buttons, so
            // the list holds that room itself: one 44 pt button and its padding.
            .contentMargins(.top, 44 + 2 * Theme.Space.xs, for: .scrollContent)
            .toolbar {
                ToolbarItemGroup(placement: .bottomBar) {
                    if selecting {
                        Button(selection.count == convs.count ? "Select none" : "Select all") {
                            selection = selection.count == convs.count ? [] : Set(convs.map(\.id))
                        }
                        Spacer()
                        Button("Delete", role: .destructive) {
                            let ids = Array(selection)
                            withAnimation { editMode = .inactive; selection = [] }
                            Task { await delete(ids) }
                        }
                        .disabled(selection.isEmpty)
                    }
                }
            }
            .toolbar(selecting ? .hidden : .automatic, for: .tabBar)
            .navigationDestination(for: AssistantRoute.self) { route in
                switch route {
                case .chat(let target): ChatView(target: target)
                case .jobs: JobsView()
                case .drafts: DraftsView()
                case .facts: FactsView()
                case .deleted: DeletedChatsView()
                }
            }
            .task { await refresh() }
            // A message from the shell's chat box goes to the chat on top of this path, or to a new
            // chat pushed for it. Nothing else takes it.
            .onChange(of: outbox.pending) { _, now in
                if let now, now.target == nil { handOff(now.id) }
            }
            .onChange(of: path) { _, now in outbox.boxHidden = now.last?.hidesSharedBox ?? false }
            .onChange(of: link.state) {
                guard link.state == .connected, reposSent == false, let mac = store.activeMac else { return }
                Task { await syncRepos(mac: mac) }
            }
            .sheet(isPresented: $showHealth) { HealthSheet() }
            .confirmationDialog("Send the digest now?", isPresented: $confirmDigest, titleVisibility: .visible) {
                Button("Send digest") { Task { await sendDigest() } }
            } message: {
                Text("It goes to Telegram with counts only.")
            }
            .overlay(alignment: .bottom) {
                if let toast {
                    HStack(spacing: Theme.Space.m) {
                        Text(toast)
                            .font(.appSubheadline.weight(.medium))
                            .foregroundStyle(Theme.textPrimary)
                        if !undoIDs.isEmpty {
                            Button("Undo") { Task { await restore(undoIDs) } }
                                .font(.appSubheadline.weight(.semibold))
                                .foregroundStyle(Theme.accent)
                                .frame(minHeight: 44)
                        }
                    }
                    .padding(.horizontal, Theme.Space.l)
                    .padding(.vertical, undoIDs.isEmpty ? Theme.Space.m : 0)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(.bottom, Theme.Space.l)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
    }

    // MARK: Sections

    /// The page title with the new chat pen. While selecting it counts the chosen chats and holds
    /// Done, which ends the selection.
    private var titleRow: some View {
        HStack(alignment: .center, spacing: Theme.Space.m) {
            Text(selecting ? (selection.isEmpty ? "Select chats" : "\(selection.count) selected") : "Assistant")
                .font(selecting ? .appTitle3 : .appLargeTitle.weight(.bold))
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            if selecting {
                selectButton
            } else {
                Button { path.append(newChat(nil)) } label: {
                    Image(systemName: "square.and.pencil")
                        .font(.appTitle3)
                        .foregroundStyle(Theme.accent)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("New chat")
            }
        }
    }

    /// Select starts a selection of chats; Done ends it.
    private var selectButton: some View {
        Button(selecting ? "Done" : "Select") {
            withAnimation {
                editMode = selecting ? .inactive : .active
                selection = []
            }
        }
        .font(.appSubheadline.weight(.semibold))
        .foregroundStyle(Theme.accent)
        .frame(minHeight: 44)
        .buttonStyle(.plain)
    }

    /// The status line, or the error in its place, so a failure shows once.
    @ViewBuilder
    private var header: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            if let error {
                Notice.failure(error)
            } else {
                HStack(spacing: Theme.Space.s) {
                    Circle()
                        .fill(statusColor)
                        .frame(width: 8, height: 8)
                    Text(statusText)
                        .font(.appSubheadline)
                        .foregroundStyle(Theme.textSecondary)
                    if loading { ProgressView().controlSize(.mini).tint(Theme.textSecondary) }
                }
            }
            if reposSent == false, error == nil {
                Notice("Repo list not sent. Log in on the Sessions tab.", icon: "folder.badge.questionmark",
                       tone: .info, actionTitle: "Open Sessions") { showTab(.sessions) }
            }
        }
    }

    private var actions: some View {
        VStack(spacing: 0) {
            actionRow("Jobs", subtitle: "Claude work", icon: "hammer",
                      trailing: waitingJobs > 0 ? "\(waitingJobs) waiting" : nil) { path.append(AssistantRoute.jobs) }
            rowDivider
            actionRow("Shadow drafts", subtitle: "Review mail drafts", icon: "envelope.open") { path.append(AssistantRoute.drafts) }
            rowDivider
            actionRow("About me", subtitle: "What it knows", icon: "person.text.rectangle") { path.append(AssistantRoute.facts) }
            rowDivider
            actionRow("Server health", subtitle: healthDetail, icon: "waveform.path.ecg") { showHealth = true }
            rowDivider
            actionRow("Send digest", subtitle: "To Telegram now", icon: "paperplane", chevron: false) { confirmDigest = true }
        }
        .card()
    }

    private var rowDivider: some View {
        Divider().overlay(Theme.stroke).padding(.leading, Theme.Space.l + 40 + Theme.Space.m)
    }

    private func actionRow(_ title: String, subtitle: String, icon: String, trailing: String? = nil,
                           chevron: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ListRow(title, subtitle: subtitle, icon: icon) {
                HStack(spacing: Theme.Space.s) {
                    if let trailing {
                        Text(trailing)
                            .font(.appSubheadline.weight(.semibold))
                            .foregroundStyle(Theme.warning)
                            .lineLimit(1)
                    }
                    if chevron {
                        Image(systemName: "chevron.right")
                            .font(.appCaption.weight(.semibold))
                            .foregroundStyle(Theme.textTertiary)
                    }
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var recent: some View {
        Section {
            if convs.isEmpty {
                Text(loading ? "Loading…" : "No chats yet. Tap the pen at the top to start one.")
                    .font(.appSubheadline)
                    .foregroundStyle(Theme.textTertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(Theme.Space.l)
                    .card()
                    .plainRow()
            } else {
                ForEach(convs) { conv in
                    Button { path.append(newChat(conv.id)) } label: {
                        ConversationRow(conv: conv, chevron: !selecting)
                    }
                    .buttonStyle(.plain)
                    .tag(conv.id)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Theme.surface)
                    .listRowSeparatorTint(Theme.stroke)
                    // A full swipe deletes at once. The chat goes to Recently deleted, and the
                    // toast can undo it, so there is no question first.
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) { Task { await delete([conv.id]) } } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                }
            }
            if !selecting {
                Button { path.append(AssistantRoute.deleted) } label: {
                    HStack {
                        Label("Recently deleted", systemImage: "trash")
                            .font(.appSubheadline)
                            .foregroundStyle(Theme.textSecondary)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.appCaption.weight(.semibold))
                            .foregroundStyle(Theme.textTertiary)
                    }
                    .padding(.horizontal, Theme.Space.l)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .plainRow()
            }
        } header: {
            if !selecting {
                HStack {
                    SectionLabel("Recent chats")
                    Spacer()
                    if !convs.isEmpty { selectButton }
                }
            }
        }
    }

    // MARK: Status

    private var statusColor: Color {
        switch assistant.state {
        case .connected: health.map { $0.primaryModel ? Theme.online : Theme.warning } ?? Theme.online
        case .failed: Theme.warning
        default: Theme.offline
        }
    }

    private var statusText: String {
        if store.activeMac == nil { return "Add your Mac in Settings" }
        switch assistant.state {
        case .failed: return "Cannot reach the assistant"
        case .connecting: return "Connecting…"
        default:
            guard let health else { return "Your assistant" }
            return health.primaryModel ? "Mini online · local model ready" : "Mini online · model is loading"
        }
    }

    private var healthDetail: String {
        guard let health else { return "Models and runs" }
        return health.loopMode == "live" ? "Mail loop live" : "Mail loop in shadow"
    }

    // MARK: Requests

    private func refresh() async {
        guard let mac = store.activeMac else { return }
        loading = true
        defer { loading = false }
        await syncRepos(mac: mac)
        do {
            convs = try await assistant.call(AssistantReply.Convs.self, to: mac, user: user, "convs").convs
            let jobs = try await assistant.call(AssistantReply.Jobs.self, to: mac, user: user, "jobs").jobs
            waitingJobs = jobs.filter { $0.status == "waiting" }.count
            health = try? await assistant.call(AssistantReply.HealthReply.self, to: mac, user: user, "health").health
            error = nil
        } catch {
            self.error = SSHSession.message(for: error, host: AssistantLink.host(for: mac, user: user))
        }
    }

    /// Sends the repo list from the admin login, so the assistant knows names and folders but never
    /// reads the admin home itself. Logs in with the key or saved password when it can; when the Mac
    /// needs a typed password, `reposSent` becomes false and the header says so.
    private func syncRepos(mac: Host) async {
        guard (try? await link.ensureConnected()) != nil else {
            reposSent = false
            return
        }
        guard let output = try? await link.run(JobStart.reposCommand),
              let parsed = JobStart.parseRepos(output) else { return }
        assistant.macHome = parsed.home
        if (try? await assistant.call(AssistantReply.Repos.self, to: mac, user: user, "repos-set",
                                      payload: ["repos": parsed.repos])) != nil {
            reposSent = true
        }
    }

    private func sendDigest() async {
        guard let mac = store.activeMac else { return }
        do {
            let r = try await assistant.call(AssistantReply.Digest.self, to: mac, user: user, "digest")
            show(r.sent ? "Digest sent" : "The digest did not send")
        } catch {
            show(SSHSession.message(for: error, host: mac))
        }
    }

    /// Removes the chats from the list at once, then tells the Mac. A failure puts them back.
    private func delete(_ ids: [Int]) async {
        guard let mac = store.activeMac, !ids.isEmpty else { return }
        let before = convs
        withAnimation { convs.removeAll { ids.contains($0.id) } }
        do {
            _ = try await assistant.call(AssistantReply.Empty.self, to: mac, user: user, "delete-conv", ids)
            undoIDs = ids
            show(ids.count == 1 ? "Chat deleted" : "\(ids.count) chats deleted", seconds: 4)
        } catch {
            withAnimation { convs = before }
            show(SSHSession.message(for: error, host: AssistantLink.host(for: mac, user: user)))
        }
    }

    private func restore(_ ids: [Int]) async {
        guard let mac = store.activeMac else { return }
        undoIDs = []
        withAnimation { toast = nil }
        do {
            _ = try await assistant.call(AssistantReply.Empty.self, to: mac, user: user, "restore-conv", ids)
            convs = try await assistant.call(AssistantReply.Convs.self, to: mac, user: user, "convs").convs
        } catch {
            show(SSHSession.message(for: error, host: AssistantLink.host(for: mac, user: user)))
        }
    }

    private func show(_ text: String, seconds: Double = 2.5) {
        withAnimation { toast = text }
        Task {
            try? await Task.sleep(for: .seconds(seconds))
            if toast == text {
                withAnimation { toast = nil }
                undoIDs = []
            }
        }
    }
}

struct ConversationRow: View {
    var conv: Assistant.Conversation
    var chevron = true
    /// The time shown on the right: when the chat changed, or when it was deleted.
    var time: String?

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            VStack(alignment: .leading, spacing: 2) {
                Text(conv.title.isEmpty ? "Chat" : conv.title)
                    .font(.appSubheadline.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                if let last = conv.last, !last.isEmpty {
                    Text(last)
                        .font(.appFootnote)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: Theme.Space.s)
            Text(time ?? Assistant.shortTime(conv.updatedAt))
                .font(.appCaption)
                .foregroundStyle(Theme.textTertiary)
            if chevron {
                Image(systemName: "chevron.right")
                    .font(.appCaption.weight(.semibold))
                    .foregroundStyle(Theme.textTertiary)
            }
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, Theme.Space.m)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}

extension View {
    /// A List row that keeps the view's own look: no inset, no background, no separator.
    func plainRow() -> some View {
        listRowInsets(EdgeInsets(top: Theme.Space.s, leading: Theme.Space.l, bottom: Theme.Space.s, trailing: Theme.Space.l))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }
}
