import SwiftUI

/// Screens the Assistant tab pushes.
enum AssistantRoute: Hashable {
    case chat(Int?)
    case jobs
    case drafts
    case facts
}

/// The Assistant tab: a status line, one card of actions and recent chats. The pen button at the
/// top starts a chat.
struct AssistantView: View {
    @Environment(AppStore.self) private var store
    @Environment(MacLink.self) private var link
    @Environment(AssistantLink.self) private var assistant
    @Environment(\.showTab) private var showTab
    @AppStorage(SettingsKey.assistantUser) private var user = "agent"
    @State private var path = NavigationPath()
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

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.xl) {
                    header
                    actions
                    recent
                }
                .padding(.horizontal, Theme.Space.l)
                .padding(.bottom, Theme.Space.xl)
            }
            .background(Theme.background)
            .refreshable { await refresh() }
            .navigationTitle("Assistant")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { path.append(AssistantRoute.chat(nil)) } label: {
                        Image(systemName: "square.and.pencil")
                    }
                    .accessibilityLabel("New chat")
                }
            }
            .navigationDestination(for: AssistantRoute.self) { route in
                switch route {
                case .chat(let id): ChatView(convID: id)
                case .jobs: JobsView()
                case .drafts: DraftsView()
                case .facts: FactsView()
                }
            }
            .task { await refresh() }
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
                    Text(toast)
                        .font(.appSubheadline.weight(.medium))
                        .foregroundStyle(Theme.textPrimary)
                        .padding(.horizontal, Theme.Space.l)
                        .padding(.vertical, Theme.Space.m)
                        .background(.ultraThinMaterial, in: Capsule())
                        .padding(.bottom, Theme.Space.l)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
    }

    // MARK: Sections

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
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            SectionLabel("Recent chats")
            if convs.isEmpty {
                Text(loading ? "Loading…" : "No chats yet. Tap the pen at the top to start one.")
                    .font(.appSubheadline)
                    .foregroundStyle(Theme.textTertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(Theme.Space.l)
                    .card()
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(convs.prefix(12).enumerated()), id: \.element.id) { index, conv in
                        if index > 0 { Divider().overlay(Theme.stroke).padding(.leading, Theme.Space.l) }
                        Button { path.append(AssistantRoute.chat(conv.id)) } label: {
                            ConversationRow(conv: conv)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .card()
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

    private func show(_ text: String) {
        withAnimation { toast = text }
        Task {
            try? await Task.sleep(for: .seconds(2.5))
            withAnimation { toast = nil }
        }
    }
}

struct ConversationRow: View {
    var conv: Assistant.Conversation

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
            Text(Assistant.shortTime(conv.updatedAt))
                .font(.appCaption)
                .foregroundStyle(Theme.textTertiary)
            Image(systemName: "chevron.right")
                .font(.appCaption.weight(.semibold))
                .foregroundStyle(Theme.textTertiary)
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, Theme.Space.m)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}
