import SwiftUI
import PhotosUI
import SafariServices
import SwiftTerm
import UniformTypeIdentifiers

/// Full-screen terminal for one host: password prompt, live shell, and clear error states.
struct TerminalScreen: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase
    @Environment(AppStore.self) private var store
    @AppStorage(SettingsKey.terminalFontSize) private var fontSize = 13.0
    @AppStorage(SettingsKey.rememberPasswords) private var remember = true
    @AppStorage(SettingsKey.hapticsEnabled) private var hapticsEnabled = true
    @State private var session: SSHSession
    @State private var watch: ScreenWatch
    @State private var password = ""
    @State private var replyCount = 0
    @State private var typingReply = false
    @FocusState private var passwordFocused: Bool
    @AppStorage(SettingsKey.previewPort) private var previewPort = 3000
    @State private var composing = false
    @State private var searching = false
    @State private var pickingImage = false
    @State private var pickedImage: PhotosPickerItem?
    @State private var pickingFile = false
    @State private var askingPort = false
    @State private var portText = ""
    @State private var forward: PortForward?
    @State private var showPreview = false
    /// Shown in place of the state label while an upload or a forward starts.
    @State private var busy: String?
    @State private var toolError: String?
    /// A Claude Code session opens as the reader. The choice stays for the next session.
    @AppStorage(SettingsKey.readerView) private var prefersReader = true
    @State private var feed = ReaderFeed()
    @State private var openInReader = false
    private let title: String?
    private let tmuxName: String?

    init(host: Host) {
        let session = SSHSession(host: host)
        _session = State(initialValue: session)
        _watch = State(initialValue: ScreenWatch(session: session))
        title = nil
        tmuxName = nil
    }

    /// Opens a shell on the Sessions tab's connection and types `command` into it. A tmux command
    /// closes the terminal when tmux detaches, and after a drop Reconnect attaches to `tmuxName`
    /// again. `title` goes in the status line.
    init(link: MacLink, command: String, title: String, tmuxName: String?, openInReader: Bool = false) {
        _openInReader = State(initialValue: openInReader)
        let session = SSHSession(link: link, startCommand: command, tmuxName: tmuxName)
        _session = State(initialValue: session)
        _watch = State(initialValue: ScreenWatch(session: session))
        self.title = title
        self.tmuxName = tmuxName
    }

    var body: some View {
        VStack(spacing: 0) {
            statusLine
            // While Claude Code asks a question, its options take the replies' place.
            if showsReader {
                // The reader draws the menu and the replies itself.
            } else if watch.showingSetup {
                // Keep the full panel visible. Reply shortcuts can activate the wrong control.
            } else if let menu = watch.menu, session.state == .connected {
                MenuOptionBar(menu: menu) { watch.choose($0) }
            } else if !store.snippets(.reply).isEmpty, session.state == .connected {
                replyBar
            }
            ZStack {
                Theme.background
                // The terminal stays live under the reader: it keeps the session and reads the menu.
                TerminalHostView(session: session, fontSize: fontSize, watch: watch) { composing = true }
                    .opacity(showsReader ? 0 : terminalOpacity)
                    .allowsHitTesting(!showsReader)
                    .accessibilityHidden(showsReader)
                if showsReader {
                    ReaderView(feed: feed, menu: watch.menu, replies: store.snippets(.reply),
                               choose: { watch.choose($0) },
                               send: { if !watch.showingSetup { paste($0, send: true) } },
                               stop: { session.send([0x1b]) },
                               showingSetup: watch.showingSetup,
                               dismissSetup: { watch.dismissSetup() })
                }
                overlay
                if watch.inHistory, session.state == .connected, !showsReader {
                    LatestOutputButton { watch.leaveHistory() }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                }
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .task(id: tmuxName) {
            guard let tmuxName else { return }
            await feed.run(session: tmuxName,
                           client: { session.state == .connected ? session.sshClient : nil },
                           outputCount: { watch.outputCount },
                           active: { showsReader })
        }
        .onChange(of: showsReader) { _, reader in
            if reader {
                _ = watch.terminal?.resignFirstResponder()
            } else {
                refocusTerminal()
            }
        }
        .onAppear {
            if !session.ownsClient {
                session.start()
            } else if Credentials.available(for: session.host) {
                session.connect(password: nil)
            }
        }
        .onDisappear {
            forward?.stop()
            session.disconnect()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { session.checkAlive() }
        }
        .onChange(of: NetworkMonitor.shared.changes) { session.checkAlive() }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                if UIApplication.shared.applicationState == .active { session.checkAlive() }
            }
        }
        .onChange(of: session.state) { _, state in
            // tmux detached or exited: go back to the session list.
            if state == .disconnected, !session.ownsClient { dismiss() }
            // The terminal takes the keyboard only when it is live, so it never competes with
            // the password field.
            if state == .connected { refocusTerminal() }
        }
        .sheet(isPresented: $composing, onDismiss: refocusTerminal) {
            ComposeSheet { text, send in paste(text, send: send) }
        }
        .sheet(isPresented: $searching, onDismiss: refocusTerminal) {
            if let client = session.sshClient, let tmuxName {
                ScrollbackSearchSheet(client: client, session: tmuxName)
            }
        }
        .photosPicker(isPresented: $pickingImage, selection: $pickedImage, matching: .images)
        .onChange(of: pickedImage) { _, item in
            if let item { upload(item) }
            pickedImage = nil
        }
        .fileImporter(isPresented: $pickingFile, allowedContentTypes: [.item]) { result in
            if case .success(let url) = result { upload(url) }
        }
        .alert("Preview a port", isPresented: $askingPort) {
            TextField("Port", text: $portText)
                .keyboardType(.numberPad)
            Button("Open") { startPreview() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Opens a server that runs on the Mac, such as a dev server, in a browser on this phone.")
        }
        .alert("Could not finish", isPresented: Binding(get: { toolError != nil }, set: { if !$0 { toolError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(toolError ?? "")
        }
        .sheet(isPresented: $showPreview, onDismiss: refocusTerminal) {
            if let forward {
                SafariView(url: forward.url).ignoresSafeArea()
            }
        }
    }

    // MARK: Status line

    private var statusLine: some View {
        HStack(spacing: Theme.Space.s) {
            Button {
                session.disconnect()
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 32, height: 32)
                    .background(Theme.surfaceRaised, in: Circle())
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Close")

            VStack(alignment: .leading, spacing: 0) {
                Text(title ?? "Mac")
                    .font(.appHeadline)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                    .truncationMode(.middle)
                    .fixedSize(horizontal: false, vertical: true)
                if let label = busy ?? stateLabel {
                    Text(label)
                        .font(.appSubheadline)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            if canRead { viewPicker }
            // The tools need a live shell, so the menu shows only then.
            if session.state == .connected { toolsMenu }
        }
        .padding(.horizontal, Theme.Space.s)
        .frame(minHeight: 44)
    }

    // MARK: Reader

    /// The reader needs a tmux session that runs Claude Code. A plain shell has no conversation.
    private var canRead: Bool {
        tmuxName != nil && session.state == .connected && feed.phase != .notClaude
    }

    private var showsReader: Bool { canRead && (openInReader || prefersReader) }

    private func selectReader(_ active: Bool) {
        openInReader = false
        prefersReader = active
    }

    /// Reader or Terminal, as two words side by side. At large text sizes one button names the
    /// other view, so the title keeps its room.
    @ViewBuilder
    private var viewPicker: some View {
        if typeSize.isAccessibilitySize {
            Button(showsReader ? "Terminal" : "Reader") { selectReader(!showsReader) }
                .font(.appSubheadline.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
                .frame(minHeight: 44)
        } else {
            HStack(spacing: 0) {
                viewButton("Reader", selected: showsReader) { selectReader(true) }
                viewButton("Terminal", selected: !showsReader) { selectReader(false) }
            }
            .padding(3)
            .background(Theme.surfaceRaised, in: Capsule())
            .fixedSize()
        }
    }

    private func viewButton(_ label: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.appSubheadline.weight(.semibold))
                .foregroundStyle(selected ? Theme.background : Theme.textSecondary)
                .padding(.horizontal, Theme.Space.m)
                .frame(minHeight: 38)
                .background(selected ? Theme.textPrimary : .clear, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: Tools

    private var toolsMenu: some View {
        Menu {
            Button("Write a prompt", systemImage: "square.and.pencil") { composing = true }
            // tmux holds the history, so search needs a tmux session.
            if tmuxName != nil {
                Button("Search the scrollback", systemImage: "magnifyingglass") { searching = true }
            }
            Button("Send an image", systemImage: "photo") { pickingImage = true }
            Button("Send a file", systemImage: "doc") { pickingFile = true }
            Button("Preview a port", systemImage: "safari") {
                portText = String(previewPort)
                askingPort = true
            }
            if let forward {
                Button("Stop port \(forward.remotePort)", systemImage: "xmark.circle") {
                    forward.stop()
                    self.forward = nil
                }
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 32, height: 32)
                .background(Theme.surfaceRaised, in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Tools")
        .disabled(session.state != .connected || busy != nil)
    }

    /// The text goes in as one paste. Return, when asked for, follows after a pause, as for replies.
    private func paste(_ text: String, send: Bool) {
        watch.leaveHistory()
        let bracketed = watch.terminal?.getTerminal().bracketedPasteMode ?? false
        session.send(PasteText.bytes(text, bracketed: bracketed))
        guard send else { return }
        Task {
            try? await Task.sleep(for: .milliseconds(150))
            session.send("\r")
        }
    }

    /// Puts the image on the Mac and types its path, so it can go into the prompt.
    private func upload(_ item: PhotosPickerItem) {
        guard let client = session.sshClient else { return }
        busy = "Uploading…"
        Task {
            defer { busy = nil }
            do {
                guard let data = try await item.loadTransferable(type: Data.self) else { throw ImageUpload.Unreadable() }
                let path = try await ImageUpload.upload(data, client: client)
                watch.leaveHistory()
                session.send(path + " ")
                refocusTerminal()
            } catch {
                toolError = (error as? LocalizedError)?.errorDescription ?? "The upload failed: \(error)"
            }
        }
    }

    /// Puts a file from Files on the Mac as it is and types its path, like an image.
    private func upload(_ url: URL) {
        guard let client = session.sshClient else { return }
        busy = "Uploading…"
        Task {
            defer { busy = nil }
            do {
                let file = try await ImageUpload.read(url)
                let path = try await ImageUpload.upload(file.data, original: file.name, client: client)
                watch.leaveHistory()
                session.send(path + " ")
                refocusTerminal()
            } catch {
                toolError = (error as? LocalizedError)?.errorDescription ?? "The upload failed: \(error)"
            }
        }
    }

    private func startPreview() {
        guard let port = Int(portText.trimmingCharacters(in: .whitespaces)), (1...65535).contains(port) else {
            toolError = "Type a port number from 1 to 65535."
            return
        }
        guard let client = session.sshClient else { return }
        previewPort = port
        // One forward at a time: the same port opens the browser again on the open forward.
        if let forward, forward.remotePort == port {
            showPreview = true
            return
        }
        forward?.stop()
        forward = nil
        busy = "Opening port \(port)…"
        Task {
            defer { busy = nil }
            do {
                forward = try await PortForward.start(client: client, remotePort: port)
                showPreview = true
            } catch {
                toolError = (error as? LocalizedError)?.errorDescription ?? "The port could not open: \(error)"
            }
        }
    }

    /// The reader has its own text field, so the terminal takes the keyboard only when it shows.
    private func refocusTerminal() {
        guard !showsReader else { return }
        DispatchQueue.main.async { _ = watch.terminal?.becomeFirstResponder() }
    }

    // MARK: Replies

    /// One tap types a saved reply, such as "continue", into the shell or Claude session.
    private var replyBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Theme.Space.s) {
                ForEach(store.snippets(.reply)) { snippet in
                    Button { type(snippet) } label: {
                        Text(snippet.label)
                            .font(.appSubheadline.weight(.medium))
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(1)
                            .padding(.horizontal, Theme.Space.m)
                            .frame(minHeight: 32)
                            .background(Theme.surfaceRaised, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Types \(snippet.text) and Return")
                }
            }
            .padding(.horizontal, Theme.Space.m)
        }
        .padding(.bottom, Theme.Space.s)
        .sensoryFeedback(trigger: replyCount) { _, _ in hapticsEnabled ? .impact(weight: .light) : nil }
    }

    private func type(_ snippet: Snippet) {
        // A double tap would type the text twice before either Return.
        guard !typingReply else { return }
        typingReply = true
        watch.leaveHistory()
        session.send(snippet.text)
        replyCount += 1
        // Claude Code can read one burst of text as a paste, where Return adds a new line instead
        // of sending. A short pause makes Return a key press of its own.
        Task {
            try? await Task.sleep(for: .milliseconds(150))
            session.send("\r")
            typingReply = false
        }
    }

    /// One short line under the title. Nil when connected, and when the card in the middle
    /// already says what went wrong.
    private var stateLabel: String? {
        switch session.state {
        case .needsPassword: "Enter the password to open the session."
        case .connecting: "Connecting to Mac..."
        case .connected, .dropped, .failed: nil
        case .disconnected: "The session ended."
        }
    }

    /// The last screen stays visible, dimmed, behind the reconnect card.
    private var terminalOpacity: Double {
        switch session.state {
        case .connected, .disconnected: 1
        case .dropped: 0.3
        default: 0
        }
    }

    // MARK: Overlays

    @ViewBuilder
    private var overlay: some View {
        switch session.state {
        case .needsPassword:
            passwordCard
        case .connecting:
            VStack(spacing: Theme.Space.s) {
                ConnectingAnimation()
                Text("Connecting to Mac...")
                    .font(.appBody)
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, Theme.Space.xl)
        case .failed(let message):
            messageCard(message: message, retry: "Try again")
        case .dropped(let message):
            messageCard(message: message, retry: "Reconnect")
        case .disconnected:
            VStack {
                Spacer()
                CalmActionButton(CalmAction("Reconnect") { session.reconnect() })
                    .padding(.horizontal, Theme.Space.xl)
                    .padding(.bottom, Theme.Space.xl)
            }
        case .connected:
            EmptyView()
        }
    }

    /// The password card: the field, one filled button and a plain "Remember" switch. The
    /// status line above it carries the sentence, and no user name or address shows.
    private var passwordCard: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                SecureField("Password", text: $password)
                    .textContentType(.password)
                    .focused($passwordFocused)
                    .submitLabel(.go)
                    .onSubmit(connect)
                    .padding(.horizontal, Theme.Space.m)
                    .frame(minHeight: 44)
                    .card()
                Button(action: connect) { Text("Connect") }
                    .buttonStyle(.calmPrimary)
                    .disabled(password.isEmpty)
                PasswordSaveToggle(remember: $remember)
            }
            .padding(Theme.Space.l)
            .card()
            .padding(Theme.Space.xl)
        }
        .scrollBounceBehavior(.basedOnSize)
        .onAppear { passwordFocused = true }
    }

    /// One calm sentence, one filled button and one plain button. The sentence never holds a
    /// hostname, an address or a raw error.
    private func messageCard(message: String, retry: String) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                Text(verbatim: SSHSession.calm(message, host: session.host))
                    .font(.appBody)
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                CalmActionButton(CalmAction(retry) { session.reconnect() })
                if session.ownsClient {
                    CalmActionButton(CalmAction("Enter password", role: .plain) { session.reset() })
                } else {
                    CalmActionButton(CalmAction("Close", role: .plain) { dismiss() })
                }
            }
            .padding(Theme.Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
            .padding(Theme.Space.xl)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private func connect() {
        guard !password.isEmpty else { return }
        session.connect(password: password, remember: remember)
        password = ""
    }
}

/// The "Remember" switch under a password field: it saves the password in the Keychain.
struct PasswordSaveToggle: View {
    @Binding var remember: Bool

    var body: some View {
        Toggle("Remember", isOn: $remember)
            .tint(Theme.textSecondary)
            .font(.appSubheadline)
            .foregroundStyle(Theme.textSecondary)
            .accessibilityHint("Saves the password in the Keychain")
    }
}

/// Safari inside the app. The app stays in the foreground, so iOS keeps the port forward open.
struct SafariView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url)
    }

    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}
