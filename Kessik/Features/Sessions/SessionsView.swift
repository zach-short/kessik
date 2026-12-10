import SwiftUI

/// A terminal to open from this tab: the command it types, the status line title, and the tmux
/// session a reconnect attaches to. A snippet command has no tmux session.
struct SessionLaunch: Identifiable {
    let id = UUID()
    var command: String
    var title: String
    var tmuxName: String?
}

/// A Claude session that is running on the Mac, waiting for the user to pick the Claude app or the terminal.
struct ReadySession: Identifiable {
    let id = UUID()
    var name: String
    /// True when the session was already there, so nothing new started.
    var alreadyRunning: Bool
}

struct SessionsView: View {
    @Environment(AppStore.self) private var store
    @Environment(MacLink.self) private var link
    @Environment(ConnectionState.self) private var connection
    @State private var home: String?
    @State private var tmuxMissing = false
    @State private var showTmuxHelp = false
    @State private var loadError: String?
    @State private var loading = false
    @State private var showPicker = false
    @State private var launch: SessionLaunch?
    /// The folder name of a session that is starting in the background.
    @State private var starting: String?
    @State private var ready: ReadySession?
    /// A session that opened in the terminal to answer Claude Code's trust question. The card for it
    /// shows when the terminal closes, if the session is still running.
    @State private var readyAfterTerminal: ReadySession?
    @State private var startError: String?
    @State private var archived: [ArchivedSession] = []
    @State private var showArchived = false
    /// The text of the toast at the bottom, and the session its Undo brings back.
    @State private var toast: String?
    @State private var undoName: String?
    @State private var pendingSnippet: Snippet?
    /// A plain shell without tmux, on the active Mac or on a host typed in Connect to another host.
    @State private var shellHost: Host?
    @State private var quickConnect = false
    /// The host typed in Connect to another host. Its shell opens after the sheet closes.
    @State private var quickHost: Host?
    /// The connect step flow, opened by Add Mac on the empty page (design 6.2).
    @State private var addingMac = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.m) {
                    PageHeader(title: "Sessions", state: headerState) {
                        MacMenu {
                            shellHost = link.host
                        } onConnectOther: {
                            quickConnect = true
                        } onRefresh: {
                            Task { await refresh() }
                        }
                    }
                    .padding(.horizontal, -Theme.Space.l)
                    if link.host.isSet, link.state == .connected {
                        connectedContent
                    } else {
                        ConnectCard(link: link) { addingMac = true }
                    }
                }
                .padding(.horizontal, Theme.Space.l)
                .padding(.bottom, Theme.Space.xl)
            }
            .refreshable { await refresh() }
            .background(Theme.background)
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showTmuxHelp) {
                SheetScaffold(title: "Mac needs one more tool",
                              context: "Sessions run in tmux. Open Terminal on the Mac, run brew install tmux, then pull down here to refresh.",
                              primary: CalmAction("Done") { showTmuxHelp = false }) {
                    InsetQuote(text: "brew install tmux", mono: true)
                }
                .presentationDetents([.medium, .large])
            }
            .task(id: link.state) {
                if link.state == .connected { await refresh() }
            }
            .sheet(isPresented: $showPicker) {
                FolderPicker(link: link, sessions: store.sessions) { path in
                    showPicker = false
                    let name = Tmux.sessionName(for: path)
                    if let startCommand = link.host.customStartCommand {
                        // A Mac's own start command may not have Remote Control, so there is nothing to open in
                        // the Claude app. It goes straight to the terminal.
                        launch = SessionLaunch(command: Tmux.newClaudeCommand(name: name, path: path, startCommand: startCommand),
                                               title: name, tmuxName: name)
                    } else {
                        Task { await start(name: name, path: path) }
                    }
                }
            }
            .fullScreenCover(item: $launch, onDismiss: { Task { await terminalClosed() } }) { launch in
                TerminalScreen(link: link, command: launch.command, title: launch.title, tmuxName: launch.tmuxName)
            }
            .fullScreenCover(isPresented: $addingMac) {
                ConnectFlow { addingMac = false }
            }
            .fullScreenCover(item: $shellHost) { host in
                TerminalScreen(host: host)
            }
            .sheet(isPresented: $quickConnect, onDismiss: {
                if let quickHost {
                    shellHost = quickHost
                    self.quickHost = nil
                }
            }) {
                QuickConnectSheet { host in
                    quickHost = host
                    quickConnect = false
                }
            }
            .sheet(item: $ready) { session in
                RemoteControlCard(name: session.name, macName: link.host.name, alreadyRunning: session.alreadyRunning) {
                    ready = nil
                    RemoteControlCard.openClaude()
                } onOpenTerminal: {
                    ready = nil
                    launch = SessionLaunch(command: Tmux.attachCommand(session.name), title: session.name, tmuxName: session.name)
                }
            }
            .overlay {
                if let starting { StartingCard(name: starting) }
            }
            .alert("Mac could not do that", isPresented: Binding(get: { startError != nil }, set: { if !$0 { startError = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(startError ?? "")
            }
            .sheet(isPresented: $showArchived) {
                ArchivedSessionsView(link: link, archived: $archived) { session in
                    Task { await restore(session) }
                }
            }
            .overlay(alignment: .bottom) {
                if let toast {
                    HStack(spacing: Theme.Space.m) {
                        Text(toast)
                            .font(.appSubheadline.weight(.medium))
                            .foregroundStyle(Theme.textPrimary)
                        if let name = undoName, let session = archived.first(where: { $0.name == name }) {
                            Button("Undo") { Task { await restore(session) } }
                                .font(.appSubheadline.weight(.semibold))
                                .foregroundStyle(Theme.accent)
                                .frame(minHeight: 44)
                        }
                    }
                    .padding(.horizontal, Theme.Space.l)
                    .padding(.vertical, undoName == nil ? Theme.Space.m : 0)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(.bottom, Theme.Space.l)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .confirmationDialog(
                "Run \(pendingSnippet?.label ?? "")?",
                isPresented: Binding(get: { pendingSnippet != nil }, set: { if !$0 { pendingSnippet = nil } }),
                titleVisibility: .visible,
                presenting: pendingSnippet
            ) { snippet in
                Button("Run on Mac") {
                    launch = SessionLaunch(command: snippet.text, title: snippet.label)
                }
            } message: { snippet in
                Text(snippet.text)
            }
        }
    }

    /// The header sentence. With no Mac saved there is no connection to report, so the page says
    /// that it has no Mac (design 6.2) in place of the connection sentence.
    private var headerState: PageState {
        link.host.isSet ? connection.pageState(ready: pageState) : pageState
    }

    /// The one sentence under the title while the Mac answers. It is one state at a time, picked
    /// in the order loading, tmux missing, error, empty, ready.
    private var pageState: PageState {
        if !link.host.isSet {
            return .empty("No Mac yet. Add one to start a session.", CalmAction("Add Mac") { addingMac = true })
        }
        let count = store.sessions.count
        return PageState.pick(
            loading: loading && count == 0, loadingText: "Loading sessions...",
            failed: tmuxMissing || loadError != nil,
            errorText: tmuxMissing ? "Mac needs one more tool." : "Could not list sessions. Pull to try again.",
            errorAction: tmuxMissing ? CalmAction("Show how", role: .plain) { showTmuxHelp = true } : nil,
            isEmpty: count == 0, emptyText: "No sessions on Mac. Start one to run Claude.",
            readyText: "\(count) session\(count == 1 ? "" : "s") on Mac.")
    }

    @ViewBuilder
    private var connectedContent: some View {
        if tmuxMissing {
            CalmActionButton(CalmAction("Show how", role: .plain) { showTmuxHelp = true })
                .frame(maxWidth: .infinity, alignment: .leading)
        }

        CalmCard(header: CardHeaderRow(icon: "terminal", title: "Sessions",
                                       subtitle: store.sessions.isEmpty ? nil : "Tap one to open it")) {
            ForEach(store.sessions) { session in
                let attach = { launch = SessionLaunch(command: Tmux.attachCommand(session.name), title: session.name, tmuxName: session.name) }
                SwipeToDelete {
                    Task { await archive(session) }
                } onTap: {
                    attach()
                } content: {
                    SessionRow(session: session, onAttach: attach) {
                        Task { await archive(session) }
                    }
                }
            }
            NewClaudeSessionButton { showPicker = true }
        }

        if !archived.isEmpty {
            Button { showArchived = true } label: {
                HStack {
                    Label("Archived sessions", systemImage: "archivebox")
                        .font(.appSubheadline)
                        .foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Text("\(archived.count)")
                        .font(.appCaption)
                        .foregroundStyle(Theme.textTertiary)
                    Image(systemName: "chevron.right")
                        .font(.appCaption.weight(.semibold))
                        .foregroundStyle(Theme.textTertiary)
                }
                .padding(.horizontal, Theme.Space.l)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }

        let commands = store.snippets(.command)
        if !commands.isEmpty {
            CalmCard(header: CardHeaderRow(icon: "bolt", title: "Snippets", subtitle: "Saved commands")) {
                ForEach(commands) { snippet in
                    SnippetRow(snippet: snippet) { pendingSnippet = snippet }
                }
            }
        }

        TailscaleOffer()
    }

    private func refresh() async {
        guard link.state == .connected else { return }
        loading = true
        defer { loading = false }
        do {
            let (home, result) = Tmux.parseList(try await link.run(Tmux.listCommand))
            self.home = home
            loadError = nil
            switch result {
            case .noTmux:
                tmuxMissing = true
                store.sessions = []
            case .sessions(let sessions):
                tmuxMissing = false
                store.sessions = sessions
            }
            archived = Tmux.parseArchived((try? await link.run(Tmux.listArchivedCommand)) ?? "")
        } catch {
            loadError = SSHSession.calm(SSHSession.message(for: error, host: link.host), host: link.host)
        }
    }

    /// Starts Claude in a tmux session on the Mac without attaching to it, then offers the Claude app or
    /// the terminal. A folder that already has a session starts nothing and offers the same two.
    private func start(name: String, path: String) async {
        starting = name
        do {
            let output = try await link.run(Tmux.startDetachedCommand(name: name, path: path))
            switch Tmux.parseStart(output) {
            case .started:
                ready = ReadySession(name: name, alreadyRunning: false)
            case .alreadyRunning:
                ready = ReadySession(name: name, alreadyRunning: true)
            case .needsTrust:
                // Claude Code is waiting for a person to trust the folder, so the Claude app has nothing to
                // show yet. Open the terminal to answer it, then offer the card when the terminal closes.
                readyAfterTerminal = ReadySession(name: name, alreadyRunning: false)
                launch = SessionLaunch(command: Tmux.attachCommand(name), title: name, tmuxName: name)
            case .exitedAtOnce:
                startError = "Claude Code ended as soon as it started on the Mac. Check that `claude` runs in Terminal on the Mac, then try again."
            case .noTmux:
                startError = "tmux is not installed on the Mac. Run `brew install tmux` there, then try again."
            case nil:
                startError = "The Mac did not say whether the session started. Refresh the list to check."
            }
        } catch {
            startError = "Could not start the session: \(SSHSession.calm(SSHSession.message(for: error, host: link.host), host: link.host))"
        }
        starting = nil
        await refresh()
    }

    /// Refreshes the list when a terminal closes. A session that opened to answer the trust question then
    /// gets its card, unless the answer was No and Claude Code ended the session.
    private func terminalClosed() async {
        await refresh()
        guard let pending = readyAfterTerminal else { return }
        readyAfterTerminal = nil
        if store.sessions.contains(where: { $0.name == pending.name }) { ready = pending }
    }

    /// Archives at once, with no question: the Mac saves the folder and Claude's session id, then
    /// ends the session. The toast can undo it, and Archived sessions can bring it back later.
    private func archive(_ session: TmuxSession) async {
        withAnimation { store.sessions.removeAll { $0.id == session.id } }
        do {
            let output = try await link.run(Tmux.archiveCommand(session.name))
            guard output.contains(Tmux.archivedMarker) else { throw ArchiveFailure() }
            await refresh()
            show("Archived \(session.name)", undo: session.name)
        } catch {
            startError = "Could not archive \(session.name). \(SSHSession.calm(SSHSession.message(for: error, host: link.host), host: link.host))"
            await refresh()
        }
    }

    /// Starts the session again in its folder under its name, resuming the same Claude conversation,
    /// then takes it out of the archive. A name that is running already is left as it is.
    private func restore(_ session: ArchivedSession) async {
        undoName = nil
        withAnimation { toast = nil }
        let resume = session.sessionId.isEmpty ? [] : ["--resume", session.sessionId]
        do {
            let output = try await link.run(Tmux.startDetachedCommand(name: session.name, path: session.path, claudeArguments: resume))
            switch Tmux.parseStart(output) {
            case .started, .alreadyRunning, .needsTrust:
                _ = try await link.run(Tmux.forgetArchivedCommand(session))
                show("Restored \(session.name)")
            case .exitedAtOnce:
                startError = "Claude Code ended as soon as \(session.name) started. The folder may be gone."
            case .noTmux, nil:
                startError = "The Mac did not say whether \(session.name) started. Refresh the list to check."
            }
        } catch {
            startError = "Could not restore \(session.name). \(SSHSession.calm(SSHSession.message(for: error, host: link.host), host: link.host))"
        }
        await refresh()
    }

    private func show(_ text: String, undo name: String? = nil) {
        undoName = name
        withAnimation { toast = text }
        Task {
            try? await Task.sleep(for: .seconds(name == nil ? 2.5 : 5))
            if toast == text {
                withAnimation { toast = nil }
                undoName = nil
            }
        }
    }
}

/// Password prompt for the Sessions tab's connection. The Mac itself is set in Settings, and so is
/// the switch that saves passwords in the Keychain. The sentence about the connection lives in the
/// page header, so this card holds only the password, one filled button and a plain help button.
/// With no Mac saved, the page header says so and the card has one button, Add Mac, which opens
/// the connect step flow.
struct ConnectCard: View {
    var link: MacLink
    var onAddMac: () -> Void = {}
    @AppStorage(SettingsKey.rememberPasswords) private var remember = true
    @State private var password = ""
    @State private var guide: Guide?

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            if link.host.isSet {
                loginForm
            } else {
                setupPrompt
            }
        }
        .onAppear {
            if link.host.isSet { link.connectSavedOnce() }
        }
        .sheet(item: $guide) { GuideSheet(guide: $0, from: .sessions) }
    }

    private var setupPrompt: some View {
        CalmActionButton(CalmAction("Add Mac", run: onAddMac))
            .padding(Theme.Space.l)
            .card()
    }

    /// One card: the password, the one filled button and a plain help button. No address.
    private var loginForm: some View {
        VStack(alignment: .leading, spacing: 0) {
            SecureField("Password", text: $password)
                .textContentType(.password)
                .submitLabel(.go)
                .onSubmit(connect)
                .padding(.horizontal, Theme.Space.l)
                .padding(.vertical, Theme.Space.s)
                .frame(minHeight: 44)
            Hairline()
            VStack(spacing: Theme.Space.xs) {
                Button(action: connect) {
                    if link.state == .connecting {
                        ProgressView().tint(.white)
                    } else {
                        Text(isFailed ? "Try again" : "Connect")
                    }
                }
                .buttonStyle(.calmPrimary)
                .disabled(!canConnect)
                CalmActionButton(CalmAction("Connection help", role: .plain) { guide = .connectMac })
            }
            .padding(Theme.Space.l)
        }
        .card()
    }

    private var isFailed: Bool {
        if case .failed = link.state { return true }
        return false
    }

    /// An empty password still connects when the key or a saved password can log in.
    private var canConnect: Bool {
        guard link.host.isSet, link.state != .connecting else { return false }
        return !password.isEmpty || Credentials.available(for: link.host)
    }

    private func connect() {
        guard canConnect else { return }
        link.connect(password: password.isEmpty ? nil : password, remember: remember)
        password = ""
    }
}

/// The one filled button of the sessions card: the way into a new Claude session.
struct NewClaudeSessionButton: View {
    var action: () -> Void

    var body: some View {
        Button(action: action) { Text("New Claude session") }
            .buttonStyle(.calmPrimary)
            .padding(Theme.Space.l)
    }
}

/// A saved command. A command is code, so its subtitle keeps the mono font (design 6.3). Tapping it asks first, then runs it in a new terminal on the Mac.
struct SnippetRow: View {
    var snippet: Snippet
    var onRun: () -> Void

    var body: some View {
        Button(action: onRun) {
            ListRow(snippet.label, subtitle: snippet.text, icon: "bolt", monoSubtitle: true) {
                Image(systemName: "play.fill")
                    .font(.appFootnote)
                    .foregroundStyle(Theme.textTertiary)
            }
        }
        .buttonStyle(.plain)
    }
}

/// One tmux session on the Mac, a row of the sessions card. Its path is a path, so the subtitle
/// keeps the mono font (design 6.3). It slides to show the kill button.
struct SessionRow: View {
    var session: TmuxSession
    var onAttach: () -> Void = {}
    var onKill: () -> Void = {}

    var body: some View {
        ListRow(session.name,
                subtitle: "\(session.path) · \(session.windows) window\(session.windows == 1 ? "" : "s")",
                icon: Tmux.origin(of: session.name) == "assistant" ? "sparkles" : "terminal",
                monoSubtitle: true, monoTitle: true) {
            VStack(alignment: .trailing, spacing: Theme.Space.xs) {
                Text(session.created, format: .relative(presentation: .numeric, unitsStyle: .abbreviated))
                    .font(.appCaption)
                    .foregroundStyle(Theme.textTertiary)
                    .lineLimit(1)
                if session.attached {
                    Text("attached")
                        .font(.appCaption)
                        .foregroundStyle(Theme.textTertiary)
                        .lineLimit(1)
                }
            }
        }
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
        // A tap gesture, not a Button: a Button still fires when a swipe ends, which opened the session.
        .contextMenu {
            Button("Attach", systemImage: "arrow.right.circle", action: onAttach)
            Button("Archive", systemImage: "archivebox", role: .destructive, action: onKill)
        }
    }
}

/// A left swipe opens a red delete button that grows in from the right edge. The row stays where it
/// is and gives up width to the button, so nothing slides off the screen. Tapping the button calls
/// `onDelete`. A tap on the row calls `onTap`, or closes the row when it is open. Vertical drags are
/// ignored, so the list still scrolls.
struct SwipeToDelete<Content: View>: View {
    var onDelete: () -> Void
    var onTap: () -> Void = {}
    @ViewBuilder var content: () -> Content

    private let buttonWidth: CGFloat = 72
    private let gap: CGFloat = Theme.Space.s
    /// How far the button is open: 0 when closed, `buttonWidth` when open. A drag past that stretches a little.
    @State private var reveal: CGFloat = 0
    /// The reveal when the drag started.
    @State private var resting: CGFloat = 0

    private var isOpen: Bool { resting != 0 }
    private var progress: CGFloat { min(1, reveal / buttonWidth) }

    var body: some View {
        ZStack(alignment: .trailing) {
            content()
                .padding(.trailing, reveal > 0 ? reveal + gap * progress : 0)
                .onTapGesture {
                    if isOpen { settle(to: 0) } else { onTap() }
                }
                .simultaneousGesture(swipe)

            Button(action: delete) {
                Image(systemName: "archivebox")
                    .font(.appBody.weight(.semibold))
                    .foregroundStyle(.white)
                    .scaleEffect(0.6 + 0.4 * progress)
                    .opacity(Double(progress))
                    .frame(width: reveal)
                    .frame(maxHeight: .infinity)
                    .background(Color.red, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
            }
            .buttonStyle(.plain)
            .frame(width: reveal)
            .clipped()
            .opacity(reveal > 0 ? 1 : 0)
            .accessibilityLabel("Archive session")
            .accessibilityHidden(reveal == 0)
        }
    }

    private var swipe: some Gesture {
        DragGesture(minimumDistance: 16)
            .onChanged { value in
                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                let raw = resting - value.translation.width
                // Past the button width the drag stretches at a third of the speed, like a system list.
                reveal = raw <= buttonWidth ? max(0, raw) : buttonWidth + (raw - buttonWidth) / 3
            }
            .onEnded { value in
                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                settle(to: reveal > buttonWidth / 2 ? buttonWidth : 0)
            }
    }

    private func settle(to target: CGFloat) {
        resting = target
        withAnimation(.snappy) { reveal = target }
    }

    private func delete() {
        settle(to: 0)
        onDelete()
    }
}

/// Covers the Sessions tab while a Claude session starts on the Mac, which takes a few seconds.
private struct StartingCard: View {
    var name: String

    var body: some View {
        ZStack {
            Color.black.opacity(0.4).ignoresSafeArea()
            VStack(spacing: Theme.Space.m) {
                ProgressView()
                Text("Starting \(Text(name).font(Theme.mono).bold())")
                    .font(.appSubheadline)
                    .foregroundStyle(Theme.textPrimary)
            }
            .padding(Theme.Space.xl)
            .card()
            .background(Theme.background, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    SessionsView()
        .environment(AppStore.preview)
        .environment(MacLink(host: AppStore.preview.hosts[0]))
        .preferredColorScheme(.dark)
}

private struct ArchiveFailure: LocalizedError {
    var errorDescription: String? { "The Mac did not confirm the archive." }
}

/// Archived sessions, in two groups: the ones the assistant started and the ones Zach started.
/// A tap or a right swipe restores one; a left swipe removes the record. Removing asks nothing,
/// because Claude Code keeps the conversation itself, and `claude --resume` can still open it.
struct ArchivedSessionsView: View {
    var link: MacLink
    @Binding var archived: [ArchivedSession]
    var onRestore: (ArchivedSession) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                group("Started by you", archived.filter { !$0.fromAssistant })
                group("From the assistant", archived.filter(\.fromAssistant))
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Archived sessions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
            .overlay {
                if archived.isEmpty {
                    Text("No archived sessions.")
                        .font(.appSubheadline)
                        .foregroundStyle(Theme.textTertiary)
                }
            }
        }
    }

    @ViewBuilder
    private func group(_ title: String, _ items: [ArchivedSession]) -> some View {
        if !items.isEmpty {
            Section(title) {
                ForEach(items) { session in
                    Button { restore(session) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(session.name).font(Theme.mono.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                                Spacer()
                                Text(session.date, format: .relative(presentation: .numeric, unitsStyle: .abbreviated))
                                    .font(.appCaption)
                                    .foregroundStyle(Theme.textTertiary)
                            }
                            Text(session.path)
                                .font(Theme.mono)
                                .foregroundStyle(Theme.textSecondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            if session.sessionId.isEmpty {
                                Text("Starts a new Claude session")
                                    .font(.appCaption)
                                    .foregroundStyle(Theme.textTertiary)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(Theme.surface)
                    .swipeActions(edge: .leading, allowsFullSwipe: true) {
                        Button { restore(session) } label: { Label("Restore", systemImage: "arrow.uturn.backward") }
                            .tint(Theme.online)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) { forget(session) } label: { Label("Remove", systemImage: "trash") }
                    }
                }
            }
        }
    }

    private func restore(_ session: ArchivedSession) {
        withAnimation { archived.removeAll { $0.id == session.id } }
        dismiss()
        onRestore(session)
    }

    private func forget(_ session: ArchivedSession) {
        withAnimation { archived.removeAll { $0.id == session.id } }
        Task { _ = try? await link.run(Tmux.forgetArchivedCommand(session)) }
    }
}
