import SwiftUI

/// A terminal to open from this tab: the command it types, the status line title, and the tmux
/// session a reconnect attaches to. A snippet command has no tmux session.
struct SessionLaunch: Identifiable {
    let id = UUID()
    var command: String
    var title: String
    var tmuxName: String?
    /// The row it opened from, for the zoom. Nil opens it with the plain cover.
    var sourceID: String?
}

/// A Claude session that is running on the Mac, waiting for the user to pick the Claude app or the terminal.
struct ReadySession: Identifiable {
    let id = UUID()
    var name: String
    /// True when the session was already there, so nothing new started.
    var alreadyRunning: Bool
}

/// The three groups the Sessions sheet draws (item 138): Working, Your turn, then Earlier, each
/// newest first. A session that asks a question is the person's turn, so it joins Your turn. A
/// session whose state no hook reported (`unknown`) and a plain shell go to Earlier. A session
/// this phone is starting stays at the top of Working until a check finds it. Pure, so a test
/// drives it.
struct SessionSections: Equatable {
    var working: [SessionEntry] = []
    var yourTurn: [SessionEntry] = []
    /// The live sessions of Earlier. The archived and unreachable rows stay in `SessionGroups.earlier`.
    var earlier: [SessionEntry] = []

    init(working: [SessionEntry] = [], yourTurn: [SessionEntry] = [], earlier: [SessionEntry] = []) {
        self.working = working
        self.yourTurn = yourTurn
        self.earlier = earlier
    }

    init(_ groups: SessionGroups) {
        let starting = groups.working.filter(\.starting)
        working = starting + Self.newestFirst(groups.working.filter { !$0.starting })
        yourTurn = Self.newestFirst(groups.needsInput + groups.yourTurn.filter { $0.state != .unknown })
        earlier = Self.newestFirst(groups.yourTurn.filter { $0.state == .unknown } + groups.shells)
    }

    /// The time a row sorts by: the last state change its hook wrote, else the start of the session.
    static func time(of entry: SessionEntry) -> Date {
        entry.session.status.changed ?? entry.session.created
    }

    /// Newest first. Rows with the same time keep their order (the order of the saved Macs).
    static func newestFirst(_ entries: [SessionEntry]) -> [SessionEntry] {
        entries.enumerated()
            .sorted { lhs, rhs in
                let left = time(of: lhs.element), right = time(of: rhs.element)
                return left != right ? left > right : lhs.offset < rhs.offset
            }
            .map(\.element)
    }
}

#if DEBUG
/// Made-up sessions on two made-up Macs, for screenshots of the grouped list. Only with the
/// `-KessikSampleSessions` launch argument; it reads no Mac and runs no action. Debug builds only.
@MainActor
enum SessionsSample {
    static var on: Bool { SampleFlag.on("-KessikSampleSessions") }

    /// One made-up session: its name, state and the minutes since its last change.
    typealias Row = (name: String, state: SessionState, minutes: Double)
    /// The sessions of the two Macs that a UI test fixture sets, in place of the usual six.
    static var fixture: [[Row]]?

    static var sheet: some View {
        let store = AppStore.preview
        let model = SessionsModel(defaults: nil)
        let now = Date.now
        func session(_ name: String, _ state: SessionState, minutes: Double) -> TmuxSession {
            let at = now.addingTimeInterval(-60 * minutes)
            let status = state == .unknown ? SessionStatus.unknown : SessionStatus(state: state, source: .agentStatus, changed: at)
            return TmuxSession(name: name, path: "~/work/\(name)", windows: 1, attached: false,
                               created: at.addingTimeInterval(-3600), status: status)
        }
        let first = store.hosts[0], second = store.hosts[1]
        let rows: [[Row]] = fixture ?? [
            [("site-build", .working, 2), ("notes", .yourTurn, 40), ("scratch", .unknown, 0)],
            [("api-tests", .working, 9), ("docs", .needsInput, 5), ("zsh", .shell, 0)],
        ]
        model.results = Dictionary(uniqueKeysWithValues: zip([first, second], rows).map { mac, list in
            (mac.id, MacSessions(id: mac.id, macName: mac.name, outcome: .sessions(
                list.map { session($0.name, $0.state, minutes: $0.minutes) })))
        })
        model.loaded = true
        model.showsLive = true
        let none = SessionsActions(attach: { _ in }, archive: { _ in }, restore: { _ in }, newSession: { _ in },
                                   addMac: {}, openShell: {}, otherHost: {}, showTmuxHelp: {}, showArchived: {},
                                   runSnippet: { _ in }, refresh: {})
        return NavigationStack {
            SessionsSheet(model: model, actions: none)
                .background(Theme.background)
                .modifier(SessionPageHeader())
        }
        .environment(store)
        .environment(MacLink(host: first))
    }
}
#endif

/// The host of the Sessions sheet: the public Sessions tab and the Kessik Home sheet both show
/// this. It owns the actions (start, attach, archive, restore, the terminals and the step flow
/// that adds a Mac) and hands the drawing to `SessionsSheet`.
struct SessionsView: View {
    @Environment(AppStore.self) private var store
    @Environment(MacLink.self) private var link
    @State private var model = SessionsModel.shared
    @State private var showTmuxHelp = false
    @State private var showPicker = false
    @State private var launch: SessionLaunch?
    @State private var ready: ReadySession?
    /// A session that opened in the terminal to answer Claude Code's trust question. The card for it
    /// shows when the terminal closes, if the session is still running.
    @State private var readyAfterTerminal: ReadySession?
    @State private var showArchived = false
    /// The toast at the bottom: a done action (archive with Undo, restore) or a failed one.
    @State private var toast: ToastMessage?
    /// Goes up when a pull to refresh ends, for the haptic.
    @State private var refreshes = 0
    @Namespace private var zoomSpace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pendingSnippet: Snippet?
    /// A plain shell without tmux, on the active Mac or on a host typed in Connect to another host.
    @State private var shellHost: Host?
    @State private var quickConnect = false
    /// The host typed in Connect to another host. Its shell opens after the sheet closes.
    @State private var quickHost: Host?
    /// The connect step flow, opened by Add a Mac (the same flow as Settings and the empty page).
    @State private var addingMac = false
    /// A Claude session opens in the reader, the chat view of the terminal screen (item 138). The
    /// terminal screen reads the same setting, and its Reader and Terminal picker stays one tap away.
    @AppStorage(SettingsKey.readerView) private var opensReader = true
    #if KESSIK_HOME
    /// The assistant's login, for the job record a `job-N` restore needs (item 143). Optional, so a
    /// view without it refuses a job restore instead of failing.
    @Environment(AssistantLink.self) private var assistant: AssistantLink?
    @AppStorage(SettingsKey.assistantUser) private var assistantUser = "agent"
    #endif

    /// Item 63's channel filter. Nil lists every session.
    var channel: ((TmuxSession) -> Bool)?

    init(channel: ((TmuxSession) -> Bool)? = nil) {
        self.channel = channel
    }

    var body: some View {
        #if DEBUG
        if SessionsSample.on {
            SessionsSample.sheet
        } else {
            live
        }
        #else
        live
        #endif
    }

    private var live: some View {
        NavigationStack {
            SessionsSheet(model: model, actions: actions, channel: channel, zoom: zoom)
            .refreshable {
                await refresh()
                refreshes += 1
            }
            .sensoryFeedback(.impact(weight: .light), trigger: refreshes)
            .background(Theme.background)
            .modifier(SessionPageHeader())
            .sheet(isPresented: $showTmuxHelp) {
                // No Done button: a swipe down closes the sheet.
                VStack(alignment: .leading, spacing: Theme.Space.m) {
                    Text("Mac needs one more tool")
                        .font(.appTitle2.weight(.bold))
                        .foregroundStyle(Theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Text("Sessions run in tmux. Open Terminal on the Mac, run brew install tmux, then pull down here to refresh.")
                        .font(.appBody)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    InsetQuote(text: "brew install tmux", mono: true)
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.horizontal, Theme.Space.l)
                .padding(.top, Theme.Space.xl)
                .background(Theme.background)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
            .task(id: link.state) {
                // A change of the link state reads every Mac only once the active Mac is logged in.
                // Otherwise it only sets the active Mac's own state. It never starts a login.
                await model.refresh(store: store, link: link, full: link.state == .connected)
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
                    .zoomDestination(id: launch.sourceID, in: zoom)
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
            .sheet(isPresented: $showArchived) {
                ArchivedSessionsView(link: link, loading: model.loadingArchive,
                                     archived: Binding(get: { model.archived }, set: { model.archived = $0 })) { session in
                    Task { await restore(session) }
                }
            }
            .toast($toast)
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

    private var actions: SessionsActions {
        SessionsActions(
            attach: { entry in Task { await attach(entry) } },
            archive: { entry in Task { await archive(entry) } },
            restore: { session in Task { await restore(session) } },
            newSession: { host in Task { await newSession(on: host) } },
            addMac: { addingMac = true },
            openShell: { shellHost = link.host },
            otherHost: { quickConnect = true },
            showTmuxHelp: { showTmuxHelp = true },
            showArchived: { showArchived = true },
            runSnippet: { pendingSnippet = $0 },
            refresh: { await refresh() },
            preview: { await screen(of: $0) })
    }

    /// The zoom from a row into its terminal. Reduce Motion keeps the plain cover.
    private var zoom: Namespace.ID? { reduceMotion ? nil : zoomSpace }

    private func refresh() async {
        await model.refresh(store: store, link: link)
    }

    /// A failed action: the toast in its error tone, with the error haptic. The text starts with
    /// the action, such as "Could not archive the session."
    private func fail(_ text: String) {
        toast = ToastMessage(text: text, tone: .error, duration: 6)
    }

    private func notReached(_ action: String, _ name: String) -> String {
        "Could not \(action). \(name) did not answer. Open it in Computers and log in, then try again."
    }

    /// The last lines of a session's screen, for the menu preview. Only the active Mac over a
    /// link that is up: the preview never starts a login.
    private func screen(of entry: SessionEntry) async -> String? {
        guard entry.macID == link.host.id, link.state == .connected else { return nil }
        let target = Tmux.quote("=" + entry.session.name + ":")
        let command = "tmux capture-pane -p -J -t \(target) 2>/dev/null | sed '/^[[:space:]]*$/d' | tail -n 14"
        guard let output = try? await link.run(command) else { return nil }
        let text = output.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    /// Makes a saved Mac the active one and logs in, because attach, archive and the folder list
    /// run over the one shared link. False when the Mac does not answer.
    private func activate(_ id: UUID) async -> Bool {
        if link.host.id != id {
            guard let host = store.hosts.first(where: { $0.id == id }) else { return false }
            store.useMac(host)
            link.use(store.activeMac ?? .unset)
        }
        guard (try? await link.ensureConnected()) != nil else { return false }
        return true
    }

    /// Opens the folder picker. A Mac that is not the active one becomes it first.
    private func newSession(on host: Host?) async {
        if let host {
            guard await activate(host.id) else { fail(notReached("start a session", host.name)); return }
        } else {
            guard (try? await link.ensureConnected()) != nil else { fail(notReached("start a session", link.host.name)); return }
        }
        showPicker = true
    }

    private func attach(_ entry: SessionEntry) async {
        guard await activate(entry.macID) else { fail(notReached("open the session", entry.macName)); return }
        let name = entry.session.name
        // A tap on a row opens the reader, not the raw terminal. A shell has no conversation, so
        // the terminal screen shows its terminal whatever this says.
        opensReader = true
        launch = SessionLaunch(command: Tmux.attachCommand(name), title: name, tmuxName: name, sourceID: entry.id)
    }

    /// Starts Claude in a tmux session on the Mac without attaching to it, then offers the Claude app or
    /// the terminal. A folder that already has a session starts nothing and offers the same two.
    /// The row shows in Working at once with "Starting"; the list stays usable. A failed start
    /// takes the row away and shows the error toast. The check after the start replaces the row.
    private func start(name: String, path: String) async {
        let row = withAnimation(Theme.Motion.standard) { model.beginStart(name: name, path: path, on: link.host) }
        var failed = false
        var live = false
        do {
            let output = try await link.run(Tmux.startDetachedCommand(name: name, path: path))
            switch Tmux.parseStart(output) {
            case .started:
                live = true
                ready = ReadySession(name: name, alreadyRunning: false)
            case .alreadyRunning:
                live = true
                ready = ReadySession(name: name, alreadyRunning: true)
            case .needsTrust:
                // Claude Code is waiting for a person to trust the folder, so the Claude app has nothing to
                // show yet. Open the terminal to answer it, then offer the card when the terminal closes.
                readyAfterTerminal = ReadySession(name: name, alreadyRunning: false)
                launch = SessionLaunch(command: Tmux.attachCommand(name), title: name, tmuxName: name)
            case .exitedAtOnce:
                failed = true
                fail("Could not start the session. Claude Code ended as soon as it started. Check that `claude` runs in Terminal on the Mac, then try again.")
            case .noTmux:
                failed = true
                fail("Could not start the session. tmux is not installed on the Mac. Run `brew install tmux` there, then try again.")
            case nil:
                failed = true
                fail("Could not tell if the session started. Pull down to check.")
            }
        } catch {
            failed = true
            fail("Could not start the session. \(SSHSession.calm(SSHSession.message(for: error, host: link.host), host: link.host))")
        }
        if failed { withAnimation(Theme.Motion.standard) { model.endStart(row.id) } }
        await refresh()
        // A check that already ran takes this one as one more pass; wait for it to end.
        while model.refreshing { try? await Task.sleep(for: .milliseconds(250)) }
        // The Mac said the session runs (started, or already running), but no check settled the
        // row: the success haptic still plays once.
        if live, model.starting.contains(where: { $0.id == row.id }) { model.startedLive += 1 }
        withAnimation(Theme.Motion.standard) { model.endStart(row.id) }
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
    private func archive(_ entry: SessionEntry) async {
        let session = entry.session
        withAnimation {
            store.sessions.removeAll { $0.id == session.id }
            if case .sessions(var list) = model.results[entry.macID]?.outcome {
                list.removeAll { $0.id == session.id }
                model.results[entry.macID]?.outcome = .sessions(list)
            }
        }
        do {
            let output = try await link.run(Tmux.archiveCommand(session.name))
            guard output.contains(Tmux.archivedMarker) else { throw ArchiveFailure() }
            await model.reloadArchive(link: link)
            let name = session.name
            toast = ToastMessage(text: "Archived \(name)", action: ToastAction(title: "Undo") {
                guard let archived = model.archived.first(where: { $0.name == name }) else { return }
                Task { await restore(archived) }
            })
            await refresh()
        } catch {
            fail("Could not archive the session. \(SSHSession.calm(SSHSession.message(for: error, host: link.host), host: link.host))")
            await refresh()
        }
    }

    /// Starts the session again in its folder under its name, resuming the same Claude conversation,
    /// then takes it out of the archive. A name that is running already is left as it is. A `job-N`
    /// session restores with its job options or not at all (item 143); see `SessionRestore`.
    private func restore(_ session: ArchivedSession) async {
        toast = nil
        let arguments: [String]
        switch await restorePlan(for: session) {
        case .run(let planned):
            arguments = planned
        case .refuse(let line):
            fail(line)
            await refresh()
            return
        }
        do {
            let output = try await link.run(Tmux.startDetachedCommand(name: session.name, path: session.path, claudeArguments: arguments))
            switch Tmux.parseStart(output) {
            case .started, .alreadyRunning, .needsTrust:
                _ = try await link.run(Tmux.forgetArchivedCommand(session))
                toast = ToastMessage(text: "Restored \(session.name)")
            case .exitedAtOnce:
                fail("Could not restore the session. Claude Code ended as soon as \(session.name) started. The folder may be gone.")
            case .noTmux, nil:
                fail("Could not tell if \(session.name) started. Pull down to check.")
            }
        } catch {
            fail("Could not restore the session. \(SSHSession.calm(SSHSession.message(for: error, host: link.host), host: link.host))")
        }
        await refresh()
    }

    /// The arguments a restore runs with. A plain session needs nothing from the Mac. A `job-N` session
    /// needs its job record from the assistant and the Mac's repo list, as the Jobs page reads them;
    /// anything missing refuses it.
    private func restorePlan(for session: ArchivedSession) async -> SessionRestore.Plan {
        guard SessionRestore.isJob(session.name) else { return SessionRestore.plan(for: session) }
        #if KESSIK_HOME
        // The assistant answers for the active Mac, so the job record is only this Mac's when the page is on it.
        guard let assistant, let mac = store.activeMac, mac.sameLogin(as: link.host) else {
            return SessionRestore.plan(for: session, jobs: nil, home: nil)
        }
        var jobs: [Assistant.Job]?
        if let live = try? await assistant.call(AssistantReply.Jobs.self, to: mac, user: assistantUser, "jobs").jobs,
           let archived = try? await assistant.call(AssistantReply.Jobs.self, to: mac, user: assistantUser, "archived-jobs").jobs {
            jobs = live + archived
        }
        let home = (try? await link.run(JobStart.reposCommand)).flatMap { JobStart.parseRepos($0)?.home }
        if let home { assistant.macHome = home }
        return SessionRestore.plan(for: session, jobs: jobs, home: home)
        #else
        return SessionRestore.plan(for: session)
        #endif
    }
}

/// How the Sessions page restores an archived session (item 143). A plain session resumes its Claude
/// conversation as before. A `job-N` session is an assistant job: it restores only with the options
/// `JobStart.restoreArguments` builds (item 142), or it is refused with a line that points to the Jobs
/// page. It never runs with a bare `--resume`, which gave the job the owner's settings and no sandbox.
/// Pure, so a test drives it.
enum SessionRestore {
    enum Plan: Equatable {
        case run([String])
        case refuse(String)
    }

    /// `job-` and digits: the name the assistant gives a job's tmux session.
    static func isJob(_ name: String) -> Bool {
        name.range(of: #"^job-[0-9]+$"#, options: .regularExpression) != nil
    }

    /// A plain session: resume the saved conversation, or start a new one when there is none.
    static func plainArguments(_ session: ArchivedSession) -> [String] {
        session.sessionId.isEmpty ? [] : ["--resume", session.sessionId]
    }

    /// The line a refused job restore shows.
    static func refusal(_ name: String, _ reason: String) -> String {
        "Could not restore \(name) here: \(reason). Restore it from Jobs, Archived jobs, so it keeps its job rules."
    }

    /// The plan with no job record to read (the public app has no assistant): a job session is refused.
    static func plan(for session: ArchivedSession) -> Plan {
        isJob(session.name) ? .refuse(refusal(session.name, "this app cannot read the job")) : .run(plainArguments(session))
    }

    #if KESSIK_HOME
    /// The plan with the assistant's jobs and the Mac's home folder. Nil for either means it could not be read.
    static func plan(for session: ArchivedSession, jobs: [Assistant.Job]?, home: String?) -> Plan {
        guard isJob(session.name) else { return .run(plainArguments(session)) }
        guard let jobs else { return .refuse(refusal(session.name, "the assistant's job list could not be read")) }
        guard let home, !home.isEmpty else { return .refuse(refusal(session.name, "the Mac's repo list could not be read")) }
        guard let job = jobs.first(where: { $0.session == session.name }) else {
            return .refuse(refusal(session.name, "the assistant has no job with this session"))
        }
        do {
            return .run(try JobStart.restoreArguments(for: job, saved: session, home: home))
        } catch {
            return .refuse(refusal(session.name, (error as? JobStart.Rejected)?.reason ?? error.localizedDescription))
        }
    }
    #endif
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
    let loading: Bool
    @Binding var archived: [ArchivedSession]
    var onRestore: (ArchivedSession) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if archived.isEmpty {
                    ListPlaceholder(loading: loading, name: "archived sessions",
                                    empty: .init(symbol: "archivebox", title: "No archived sessions.",
                                                 detail: "Archive a session to keep it here for later."))
                        .listRowBackground(Color.clear)
                }
                group("Started by you", archived.filter { !$0.fromAssistant })
                group("From the assistant", archived.filter(\.fromAssistant))
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Archived sessions")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDragIndicator(.visible)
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


private struct SessionPageHeader: ViewModifier {
    @Environment(\.pageBack) private var back

    func body(content: Content) -> some View {
        if back != nil {
            content.navigationTitle("Sessions").navigationBarTitleDisplayMode(.inline)
                .modifier(PageBack())
        } else {
            content.toolbar(.hidden, for: .navigationBar)
        }
    }
}
