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
    @State private var home: String?
    @State private var tmuxMissing = false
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
    @State private var pendingKill: TmuxSession?
    @State private var pendingSnippet: Snippet?
    /// A plain shell without tmux, on the active Mac or on a host typed in Connect to another host.
    @State private var shellHost: Host?
    @State private var quickConnect = false
    /// The host typed in Connect to another host. Its shell opens after the sheet closes.
    @State private var quickHost: Host?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.m) {
                    MacMenu {
                        shellHost = link.host
                    } onConnectOther: {
                        quickConnect = true
                    } onRefresh: {
                        Task { await refresh() }
                    }
                    if link.state == .connected {
                        connectedContent
                    } else {
                        ConnectCard(link: link)
                    }
                }
                .padding(.horizontal, Theme.Space.l)
                .padding(.bottom, Theme.Space.xl)
            }
            .refreshable { await refresh() }
            .background(Theme.background)
            .navigationTitle("Sessions")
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
            .alert("Could not start the session", isPresented: Binding(get: { startError != nil }, set: { if !$0 { startError = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(startError ?? "")
            }
            .confirmationDialog(
                "Kill \(pendingKill?.name ?? "")?",
                isPresented: Binding(get: { pendingKill != nil }, set: { if !$0 { pendingKill = nil } }),
                titleVisibility: .visible,
                presenting: pendingKill
            ) { session in
                Button("Kill session", role: .destructive) { Task { await kill(session) } }
            } message: { _ in
                Text("Everything running in it stops, including Claude and dev servers.")
            }
            .confirmationDialog(
                "Run \(pendingSnippet?.label ?? "")?",
                isPresented: Binding(get: { pendingSnippet != nil }, set: { if !$0 { pendingSnippet = nil } }),
                titleVisibility: .visible,
                presenting: pendingSnippet
            ) { snippet in
                Button("Run on \(link.host.name)") {
                    launch = SessionLaunch(command: snippet.text, title: snippet.label)
                }
            } message: { snippet in
                Text(snippet.text)
            }
        }
    }

    @ViewBuilder
    private var connectedContent: some View {
        TailscaleOffer()

        NewClaudeSessionButton { showPicker = true }

        HStack {
            SectionLabel("Sessions")
            Spacer()
            if loading {
                ProgressView().controlSize(.small).tint(Theme.textTertiary)
            }
        }
        .padding(.top, Theme.Space.m)

        if tmuxMissing {
            Notice("tmux is not installed on the Mac. Run `brew install tmux` there, then refresh.",
                   icon: "exclamationmark.triangle")
        } else if let loadError {
            Notice(loadError, icon: "exclamationmark.triangle")
        } else if store.sessions.isEmpty, !loading {
            EmptyState(art: "EmptyTmux", title: "No sessions",
                       message: "Start a Claude session above. It keeps running on the Mac after you close the app.")
        }

        ForEach(store.sessions) { session in
            let attach = { launch = SessionLaunch(command: Tmux.attachCommand(session.name), title: session.name, tmuxName: session.name) }
            SwipeToDelete {
                pendingKill = session
            } onTap: {
                attach()
            } content: {
                SessionRow(session: session, onAttach: attach) {
                    pendingKill = session
                }
            }
        }

        let commands = store.snippets(.command)
        if !commands.isEmpty {
            SectionLabel("Snippets")
                .padding(.top, Theme.Space.m)
            VStack(spacing: 0) {
                ForEach(Array(commands.enumerated()), id: \.element.id) { index, snippet in
                    if index > 0 { Divider().padding(.leading, Theme.Space.l) }
                    SnippetRow(snippet: snippet) { pendingSnippet = snippet }
                }
            }
            .card()
        }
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
        } catch {
            loadError = "Could not list sessions: \(SSHSession.message(for: error, host: link.host))"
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
                startError = "Claude Code ended as soon as it started on \(link.host.name). Check that `claude` runs in Terminal on the Mac, then try again."
            case .noTmux:
                startError = "tmux is not installed on the Mac. Run `brew install tmux` there, then try again."
            case nil:
                startError = "The Mac did not say whether the session started. Refresh the list to check."
            }
        } catch {
            startError = "Could not start the session: \(SSHSession.message(for: error, host: link.host))"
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

    private func kill(_ session: TmuxSession) async {
        pendingKill = nil
        do {
            _ = try await link.run(Tmux.killCommand(session.name))
        } catch {
            loadError = "Could not kill \(session.name): \(SSHSession.message(for: error, host: link.host))"
        }
        await refresh()
    }
}

/// Password prompt for the Sessions tab's connection. The Mac itself is set in Settings, and so is
/// the switch that saves passwords in the Keychain.
struct ConnectCard: View {
    var link: MacLink
    @Environment(\.showTab) private var showTab
    @AppStorage(SettingsKey.rememberPasswords) private var remember = true
    @State private var password = ""
    @State private var guide: Guide?

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            if link.host.isSet {
                if case .failed(let message) = link.state {
                    Notice(message, icon: "exclamationmark.triangle",
                           actionTitle: "Connection help") { guide = .connectMac }
                }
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
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            Image("EmptyLink")
                .resizable()
                .scaledToFit()
                .frame(maxHeight: 110)
                .frame(maxWidth: .infinity)
                .padding(.vertical, Theme.Space.s)
                .accessibilityHidden(true)
            Label("No Mac set", systemImage: "laptopcomputer")
                .font(.headline)
                .foregroundStyle(Theme.textPrimary)
            Text("Add the Mac's hostname and username in Settings. Then connect here to see sessions.")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button { showTab(.settings) } label: {
                Text("Open Settings").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            Button { guide = .connectMac } label: {
                Text("How to connect to a Mac").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .tint(Theme.textPrimary)
            .controlSize(.large)
        }
        .padding(Theme.Space.l)
        .card()
    }

    /// One card: the address, the password and Connect as plain rows.
    private var loginForm: some View {
        VStack(alignment: .leading, spacing: 0) {
            if link.state == .connecting {
                ConnectingAnimation()
                    .frame(maxWidth: .infinity)
                    .padding(.top, Theme.Space.l)
            }
            HStack(spacing: Theme.Space.s) {
                Text(link.host.address)
                    .font(Theme.mono)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: Theme.Space.s)
                Button("Edit") { showTab(.settings) }
                    .font(.subheadline)
            }
            .padding(.horizontal, Theme.Space.l)
            .padding(.vertical, Theme.Space.s)
            .frame(minHeight: 44)
            Divider()
                .padding(.leading, Theme.Space.l)
            SecureField("Password", text: $password)
                .textContentType(.password)
                .submitLabel(.go)
                .onSubmit(connect)
                .padding(.horizontal, Theme.Space.l)
                .padding(.vertical, Theme.Space.s)
                .frame(minHeight: 44)
            Divider()
                .padding(.leading, Theme.Space.l)
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                Button(action: connect) {
                    Group {
                        if link.state == .connecting {
                            ProgressView()
                        } else {
                            Text("Connect")
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(!canConnect)
                Text(PhoneKey.exists
                     ? "Connect to see sessions and start Claude in a folder. This phone's SSH key is tried first."
                     : "Connect to see sessions and start Claude in a folder.")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(Theme.Space.l)
        }
        .card()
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

/// The way into a new Claude session, at the top of the list.
struct NewClaudeSessionButton: View {
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            ListRow("New Claude session", subtitle: "Pick a folder", icon: "sparkles", iconTint: Theme.accent) {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.textTertiary)
            }
            .card(tint: Theme.accent)
        }
        .buttonStyle(.plain)
    }
}

/// A saved command. Tapping it asks first, then runs it in a new terminal on the Mac.
struct SnippetRow: View {
    var snippet: Snippet
    var onRun: () -> Void

    var body: some View {
        Button(action: onRun) {
            ListRow(snippet.label, subtitle: snippet.text, icon: "bolt", monoSubtitle: true) {
                Image(systemName: "play.fill")
                    .font(.footnote)
                    .foregroundStyle(Theme.textTertiary)
            }
        }
        .buttonStyle(.plain)
    }
}

/// One tmux session on the Mac, in its own card so it can slide to show the kill button.
struct SessionRow: View {
    var session: TmuxSession
    var onAttach: () -> Void = {}
    var onKill: () -> Void = {}

    var body: some View {
        ListRow(session.name,
                subtitle: "\(session.path) · \(session.windows) window\(session.windows == 1 ? "" : "s")",
                icon: "terminal", monoSubtitle: true, monoTitle: true) {
            VStack(alignment: .trailing, spacing: Theme.Space.xs) {
                Text(session.created, format: .relative(presentation: .numeric, unitsStyle: .abbreviated))
                    .font(.caption)
                    .foregroundStyle(Theme.textTertiary)
                    .lineLimit(1)
                if session.attached {
                    Text("attached")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Theme.online)
                        .lineLimit(1)
                        .padding(.horizontal, Theme.Space.s)
                        .padding(.vertical, 2)
                        .background(Theme.online.opacity(0.12), in: Capsule())
                }
            }
        }
        .card()
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
        // A tap gesture, not a Button: a Button still fires when a swipe ends, which opened the session.
        .contextMenu {
            Button("Attach", systemImage: "arrow.right.circle", action: onAttach)
            Button("Kill session", systemImage: "xmark.circle", role: .destructive, action: onKill)
        }
    }
}

/// Slides a row left to show a red delete button behind it. Tapping the button calls `onDelete`.
/// A tap on the row calls `onTap`, or closes the row when it is open. Vertical drags are ignored, so the list still scrolls.
struct SwipeToDelete<Content: View>: View {
    var onDelete: () -> Void
    var onTap: () -> Void = {}
    @ViewBuilder var content: () -> Content

    private let buttonWidth: CGFloat = 72
    @State private var offset: CGFloat = 0
    /// The offset when the drag started. Zero when closed, `-buttonWidth` when open.
    @State private var resting: CGFloat = 0

    private var isOpen: Bool { resting != 0 }

    var body: some View {
        ZStack(alignment: .trailing) {
            Button(action: delete) {
                Image(systemName: "trash")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: buttonWidth)
                    .frame(maxHeight: .infinity)
                    .background(Color.red, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Delete session")
            .opacity(offset < 0 ? 1 : 0)

            content()
                .offset(x: offset)
                .onTapGesture {
                    if isOpen { settle(to: 0) } else { onTap() }
                }
                .simultaneousGesture(swipe)
        }
    }

    private var swipe: some Gesture {
        DragGesture(minimumDistance: 16)
            .onChanged { value in
                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                offset = min(0, max(-buttonWidth, resting + value.translation.width))
            }
            .onEnded { value in
                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                settle(to: offset < -buttonWidth / 2 ? -buttonWidth : 0)
            }
    }

    private func settle(to target: CGFloat) {
        resting = target
        withAnimation(.snappy) { offset = target }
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
                    .font(.subheadline)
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
