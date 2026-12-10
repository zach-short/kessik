import SwiftUI
import Citadel

// The Sessions sheet (design 5.6 of docs/design/duet-gap-2026-12-10.md): every tmux session on
// every saved Mac in one list, grouped by what it needs from the person, then Earlier, then the
// Computers card. `SessionsView` is the host and owns the actions; this file holds the reading of
// the Macs, the grouping and the layout. It compiles in both editions.

// MARK: Grouping

/// The sessions of every saved Mac, in the groups of the sheet. Pure data, so the rules test
/// without a screen or a Mac.
struct SessionGroups: Equatable {
    var needsInput: [SessionEntry] = []
    var working: [SessionEntry] = []
    var yourTurn: [SessionEntry] = []
    var shells: [SessionEntry] = []
    var earlier: [EarlierEntry] = []
    /// Macs that answered the last check, with a session or none.
    var macCount = 0
    /// The names of the Macs that did not answer.
    var didNotAnswer: [String] = []
    /// The names of the Macs that were not read because Face ID is on.
    var needFaceID: [String] = []
    /// The names of the Macs that have no login now. They are not "did not answer".
    var notLoggedIn: [String] = []

    var liveCount: Int { needsInput.count + working.count + yourTurn.count + shells.count }

    /// "6 sessions on 2 Macs. 1 needs you."
    var statusSentence: String {
        guard liveCount > 0 else { return "No sessions. Start one to run Claude." }
        var text = "\(liveCount) session\(liveCount == 1 ? "" : "s") on \(macCount) Mac\(macCount == 1 ? "" : "s")."
        if !needsInput.isEmpty {
            text += needsInput.count == 1 ? " 1 needs you." : " \(needsInput.count) need you."
        }
        return text
    }
}

enum SessionGrouping {
    /// How many archived sessions Earlier lists. The rest sit behind "Archived sessions".
    static let earlierArchivedLimit = 5

    /// `results` holds the last answer of each Mac, `lastKnown` the sessions each Mac had when it
    /// last answered: a Mac that does not answer shows those in Earlier. `archived` belongs to the
    /// active Mac. A session with no known state goes to Your turn. `channel` is item 63's filter;
    /// nil keeps every session.
    static func make(macs: [Host], results: [UUID: MacSessions], lastKnown: [UUID: [TmuxSession]],
                     archived: [ArchivedSession], activeID: UUID?, gated: Set<UUID> = [], loggedOut: Set<UUID> = [],
                     jobs: (any SessionJobProviding)?, channel: ((TmuxSession) -> Bool)?) -> SessionGroups {
        var groups = SessionGroups()
        var away: [EarlierEntry] = []
        for host in macs {
            guard let result = results[host.id] else { continue }
            switch result.outcome {
            case .sessions(let sessions):
                groups.macCount += 1
                for session in sessions where channel?(session) ?? true {
                    let job = jobs?.job(forSession: session.name, path: session.path, mac: host.name)
                    let entry = SessionEntry(macID: host.id, macName: host.name, session: session, job: job)
                    switch session.status.state {
                    case .needsInput: groups.needsInput.append(entry)
                    case .working: groups.working.append(entry)
                    case .yourTurn, .unknown: groups.yourTurn.append(entry)
                    case .shell: groups.shells.append(entry)
                    }
                }
            case .noTmux:
                groups.macCount += 1
            case .notReachable where gated.contains(host.id):
                groups.needFaceID.append(host.name)
            case .notReachable where loggedOut.contains(host.id):
                groups.notLoggedIn.append(host.name)
            case .notReachable:
                groups.didNotAnswer.append(host.name)
                for session in lastKnown[host.id] ?? [] where channel?(session) ?? true {
                    away.append(EarlierEntry(macID: host.id, macName: host.name, kind: .unreachable(session)))
                }
            }
        }
        if let active = macs.first(where: { $0.id == activeID }) {
            groups.earlier = archived.prefix(earlierArchivedLimit)
                .map { EarlierEntry(macID: active.id, macName: active.name, kind: .archived($0)) }
        }
        groups.earlier += away
        return groups
    }
}

// MARK: Reading the Macs

/// What the sheet knows after the last check of the saved Macs. One Mac at a time, the active Mac
/// first, each with one short SSH login and one or two commands. One model is shared by every
/// sheet, so the last known sessions stay across opens and two sheets never read a Mac at once.
/// The model never starts a login of the active Mac: it reads that Mac only while the shared link
/// is connected, so a Disconnect stays disconnected and a refused login cannot loop.
@MainActor
@Observable
final class SessionsModel {
    static let shared = SessionsModel()

    var results: [UUID: MacSessions] = [:]
    var reach: [UUID: MacReach] = [:]
    var checked: [UUID: Date] = [:]
    /// The sessions of each Mac at its last answer.
    var lastKnown: [UUID: [TmuxSession]] = [:]
    /// Macs that were not read in the background because a Face ID check stands in front of the login.
    var gated: Set<UUID> = []
    /// Macs with no login now (the active Mac before it connects, or a Mac with no key or saved password).
    var loggedOut: Set<UUID> = []
    /// The archive of the active Mac.
    var archived: [ArchivedSession] = []
    var tmuxMissing = false
    var refreshing = false
    var loaded = false
    var checkedAt: Date?

    /// The most time one Mac gets to log in, and again to answer each command.
    static let loginSeconds = 15.0
    static let commandSeconds = 15.0

    /// The login gate. Tests inject their own.
    @ObservationIgnored var gate: LoginGate = .live
    @ObservationIgnored private var again = false
    /// The Mac whose archive `archived` holds.
    @ObservationIgnored var archivedFor: UUID?

    /// A background login of another Mac would show a Face ID prompt; it is skipped then.
    var mayReadOthersInBackground: Bool {
        !(gate.isRequired() || gate.usesEnclaveKey())
    }

    /// `full` reads every saved Mac. Without it only the active Mac's own state is set, which is
    /// what a change of the link state needs. A full call while a check runs asks for one more
    /// pass when this one ends; a light call while a check runs does nothing.
    func refresh(store: AppStore, link: MacLink, full: Bool = true) async {
        if refreshing {
            // A light call must not be lost: the active Mac's state is set at once, and one more
            // pass runs when this one ends.
            again = true
            if !full, link.state != .connected { markLoggedOut(store: store, link: link) }
            return
        }
        refreshing = true
        var pass = full
        repeat {
            again = false
            await check(store: store, link: link, full: pass)
            pass = true
        } while again
        refreshing = false
        loaded = true
    }

    private func check(store: AppStore, link: MacLink, full: Bool) async {
        let macs = store.hosts.filter(\.isSet)
        let saved = Set(macs.map(\.id))
        results = results.filter { saved.contains($0.key) }
        gated = gated.intersection(saved)
        loggedOut = loggedOut.intersection(saved)
        let activeID = link.host.id
        if archivedFor != activeID {
            archived = []
            archivedFor = nil
            tmuxMissing = false
        }
        let phoneTailscale = TailnetName.phoneHasTailscale
        let ordered = macs.filter { $0.id == activeID } + macs.filter { $0.id != activeID }
        for host in ordered {
            let active = host.id == activeID
            if !active && !full { continue }
            gated.remove(host.id)
            loggedOut.remove(host.id)
            let miss = MacSessions(id: host.id, macName: host.name, outcome: .notReachable(MacSessions.didNotAnswer))
            let result: MacSessions
            if active {
                guard link.state == .connected else {
                    markActive(host, link: link, phoneTailscale: phoneTailscale)
                    continue
                }
                result = await SessionStateReader.read(mac: host) { try await link.run($0) }
                // The person may have switched Macs while this one was read.
                guard link.host.id == activeID else { continue }
            } else if !mayReadOthersInBackground {
                gated.insert(host.id)
                results[host.id] = miss
                reach[host.id] = .needsFaceID
                continue
            } else if !Credentials.available(for: host) {
                loggedOut.insert(host.id)
                results[host.id] = miss
                checked[host.id] = .now
                reach[host.id] = .notLoggedIn
                continue
            } else {
                result = await readOther(host, miss: miss)
            }
            results[host.id] = result
            checked[host.id] = .now
            var answered = false
            switch result.outcome {
            case .sessions(let sessions):
                answered = true
                lastKnown[host.id] = sessions
                if active {
                    tmuxMissing = false
                    store.sessions = sessions
                    await reloadArchive(link: link)
                }
            case .noTmux:
                answered = true
                lastKnown[host.id] = []
                if active {
                    tmuxMissing = true
                    store.sessions = []
                    archived = []
                    archivedFor = activeID
                }
            case .notReachable:
                break
            }
            reach[host.id] = MacReach.of(answered: answered, host: host, phoneTailscaleUp: phoneTailscale)
        }
        checkedAt = .now
    }

    /// The active Mac has no login now: a failed login is "did not answer", any other state is
    /// "Not logged in".
    private func markActive(_ host: Host, link: MacLink, phoneTailscale: Bool) {
        results[host.id] = MacSessions(id: host.id, macName: host.name, outcome: .notReachable(MacSessions.didNotAnswer))
        checked[host.id] = .now
        if case .failed = link.state {
            loggedOut.remove(host.id)
            reach[host.id] = MacReach.of(answered: false, host: host, phoneTailscaleUp: phoneTailscale)
        } else {
            loggedOut.insert(host.id)
            reach[host.id] = .notLoggedIn
        }
    }

    private func markLoggedOut(store: AppStore, link: MacLink) {
        guard let host = store.hosts.first(where: { $0.id == link.host.id }), host.isSet else { return }
        markActive(host, link: link, phoneTailscale: TailnetName.phoneHasTailscale)
    }

    /// Reads the archive of the active Mac over the shared link.
    func reloadArchive(link: MacLink) async {
        let id = link.host.id
        guard link.state == .connected else { return }
        let list = Tmux.parseArchived((try? await link.run(Tmux.listArchivedCommand)) ?? "")
        guard link.host.id == id else { return }
        archived = list
        archivedFor = id
    }

    /// Reads a Mac that is not the active one, over its own login that closes after the read. It
    /// needs a key or a saved password: a Mac that would ask for a password does not answer here.
    private func readOther(_ host: Host, miss: MacSessions) async -> MacSessions {
        guard Credentials.available(for: host) else { return miss }
        guard let client = await Self.connect(host) else { return miss }
        let result = await SessionStateReader.read(mac: host) { command in
            let output = try await withTimeout(Self.commandSeconds) { try await client.executeCommand(command) }
            return String(buffer: output)
        }
        try? await client.close()
        return result
    }

    /// A login with a time limit. A login that finishes after the limit is closed, not left open.
    nonisolated static func connect(_ host: Host) async -> SSHClient? {
        let task = Task { try await SSHClient.connect(to: host, typed: nil) }
        do {
            return try await withTimeout(loginSeconds) { try await task.value }
        } catch {
            task.cancel()
            Task {
                if let late = try? await task.value { try? await late.close() }
            }
            return nil
        }
    }
}

// MARK: The sheet

/// What the host does when the person taps something. The sheet draws; the host acts.
struct SessionsActions {
    var attach: (SessionEntry) -> Void
    var archive: (SessionEntry) -> Void
    var restore: (ArchivedSession) -> Void
    /// A Mac to start on, or nil for the active one.
    var newSession: (Host?) -> Void
    var addMac: () -> Void
    var openShell: () -> Void
    var otherHost: () -> Void
    var showTmuxHelp: () -> Void
    var showArchived: () -> Void
    var runSnippet: (Snippet) -> Void
    var refresh: () async -> Void
}

struct SessionsSheet: View {
    var model: SessionsModel
    var actions: SessionsActions
    /// Item 63's channel filter. Nil lists every session.
    var channel: ((TmuxSession) -> Bool)?

    @Environment(AppStore.self) private var store
    @Environment(MacLink.self) private var link
    @Environment(ConnectionState.self) private var connection
    @Environment(\.sessionJobs) private var jobs
    @State private var editing: Host?
    @State private var showRemote = false

    private var groups: SessionGroups {
        SessionGrouping.make(macs: store.hosts, results: model.results, lastKnown: model.lastKnown,
                             archived: model.archived, activeID: link.host.id, gated: model.gated, loggedOut: model.loggedOut, jobs: jobs, channel: channel)
    }

    var body: some View {
        let groups = groups
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            PageHeader(title: "Sessions", state: headerState(groups)) {
                Button { Task { await actions.refresh() } } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: 32, height: 32)
                        .background(Theme.surfaceRaised, in: Circle())
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .disabled(model.refreshing)
                .accessibilityLabel("Refresh")
            }
            .padding(.horizontal, -Theme.Space.l)

            if store.hosts.isEmpty && !link.host.isSet {
                ConnectCard(link: link) { actions.addMac() }
            } else {
                if link.host.isSet, link.state != .connected {
                    ConnectCard(link: link) { actions.addMac() }
                }
                if model.tmuxMissing {
                    CalmActionButton(CalmAction("Show how", role: .plain, run: actions.showTmuxHelp))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                newSessionButton
                    .padding(.horizontal, Theme.Space.l)
                groupCard("Needs input", groups.needsInput)
                groupCard("Working", groups.working)
                groupCard("Your turn", groups.yourTurn)
                groupCard("Shells", groups.shells)
                earlierCard(groups)
                ForEach(groups.didNotAnswer, id: \.self) { name in
                    Text("\(name) did not answer.")
                        .font(.appSubheadline)
                        .foregroundStyle(Theme.textTertiary)
                        .padding(.horizontal, Theme.Space.l)
                }
                ForEach(groups.needFaceID, id: \.self) { name in
                    Text("\(name): open it to check, Face ID is on.")
                        .font(.appSubheadline)
                        .foregroundStyle(Theme.textTertiary)
                        .padding(.horizontal, Theme.Space.l)
                }
                ForEach(groups.notLoggedIn, id: \.self) { name in
                    Text("\(name) is not logged in.")
                        .font(.appSubheadline)
                        .foregroundStyle(Theme.textTertiary)
                        .padding(.horizontal, Theme.Space.l)
                }
                snippetsCard
                ComputersCard(macs: store.hosts, activeID: link.host.isSet ? link.host.id : nil,
                              reach: model.reach, checked: model.checked, checkedAt: model.checkedAt,
                              checking: model.refreshing,
                              onEdit: { editing = $0 },
                              onCheckAgain: { Task { await actions.refresh() } },
                              onRemote: { showRemote = true },
                              onShell: actions.openShell,
                              onOtherHost: actions.otherHost,
                              onAddMac: actions.addMac)
                TailscaleOffer()
            }
        }
        .sheet(item: $editing) { host in MacFormSheet(editing: host) }
        .sheet(isPresented: $showRemote) { RemoteView() }
    }

    // MARK: Header

    /// The one sentence under the title, in the order: no Mac, loading, no Mac answered, ready.
    private func headerState(_ groups: SessionGroups) -> PageState {
        if store.hosts.isEmpty && !link.host.isSet {
            return .empty("No Mac yet. Add one to start a session.", CalmAction("Add Mac", run: actions.addMac))
        }
        if !model.loaded { return .loading("Loading sessions...") }
        if model.tmuxMissing, groups.macCount == 1 { return .error("Mac needs one more tool.", nil) }
        if groups.macCount == 0 {
            return connection.pageState(ready: .error("No Mac answered. Check again.", nil))
        }
        return .ready(groups.statusSentence)
    }

    // MARK: New session

    @ViewBuilder
    private var newSessionButton: some View {
        if store.hosts.count > 1 {
            Menu {
                ForEach(store.hosts) { host in
                    Button(host.name, systemImage: host.id == link.host.id ? "checkmark" : "desktopcomputer") {
                        actions.newSession(host)
                    }
                }
            } label: {
                SessionPillButton(title: "New session", systemImage: "plus", filled: true, action: nil)
            }
            .accessibilityHint("Pick the Mac, then a folder")
        } else {
            SessionPillButton(title: "New session", systemImage: "plus", filled: true) { actions.newSession(nil) }
        }
    }

    // MARK: Groups

    @ViewBuilder
    private func groupCard(_ title: String, _ entries: [SessionEntry]) -> some View {
        if !entries.isEmpty {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                SectionLabel(title).padding(.horizontal, Theme.Space.l)
                CalmCard {
                    ForEach(entries) { entry in
                        row(entry)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func row(_ entry: SessionEntry) -> some View {
        let canArchive = entry.macID == link.host.id
        let attach = { actions.attach(entry) }
        if canArchive {
            SwipeToDelete {
                actions.archive(entry)
            } onTap: {
                attach()
            } content: {
                SessionRow(entry: entry, onAttach: attach) { actions.archive(entry) }
            }
        } else {
            SessionRow(entry: entry, onAttach: attach, onArchive: nil)
                .onTapGesture(perform: attach)
        }
    }

    @ViewBuilder
    private func earlierCard(_ groups: SessionGroups) -> some View {
        if !groups.earlier.isEmpty || !model.archived.isEmpty {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                SectionLabel("Earlier").padding(.horizontal, Theme.Space.l)
                CalmCard {
                    ForEach(groups.earlier) { entry in
                        switch entry.kind {
                        case .archived(let session):
                            Button { actions.restore(session) } label: { EarlierRow(entry: entry) }
                                .buttonStyle(.plain)
                                .accessibilityHint("Restores the session")
                        case .unreachable:
                            EarlierRow(entry: entry)
                        }
                    }
                    if model.archived.count > SessionGrouping.earlierArchivedLimit {
                        Button(action: actions.showArchived) {
                            ListRow("Archived sessions", subtitle: "\(model.archived.count) in all", icon: "archivebox") {
                                Image(systemName: "chevron.right")
                                    .font(.appFootnote.weight(.semibold))
                                    .foregroundStyle(Theme.textQuaternary)
                                    .accessibilityHidden(true)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var snippetsCard: some View {
        let commands = store.snippets(.command)
        if !commands.isEmpty {
            CalmCard(header: CardHeaderRow(icon: "bolt", title: "Snippets", subtitle: "Saved commands")) {
                ForEach(commands) { snippet in
                    SnippetRow(snippet: snippet) { actions.runSnippet(snippet) }
                }
            }
        }
    }
}
