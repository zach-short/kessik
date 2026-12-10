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
                     archived: [ArchivedSession], activeID: UUID?,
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

/// What the sheet knows after the last check of the saved Macs. One Mac at a time, each with one
/// short SSH login and one or two commands, so no two reads share a connection.
@MainActor
@Observable
final class SessionsModel {
    var results: [UUID: MacSessions] = [:]
    var reach: [UUID: MacReach] = [:]
    var checked: [UUID: Date] = [:]
    /// The sessions of each Mac at its last answer.
    var lastKnown: [UUID: [TmuxSession]] = [:]
    /// The archive of the active Mac.
    var archived: [ArchivedSession] = []
    var tmuxMissing = false
    var refreshing = false
    var loaded = false
    var checkedAt: Date?

    /// The most time one Mac gets to log in, and again to answer each command.
    static let loginSeconds = 15.0
    static let commandSeconds = 15.0

    /// A second call while a check runs asks for one more pass when this one ends, so a login that
    /// finishes mid-check is not missed.
    func refresh(store: AppStore, link: MacLink) async {
        if refreshing { again = true; return }
        refreshing = true
        repeat {
            again = false
            await check(store: store, link: link)
        } while again
        refreshing = false
        loaded = true
    }

    @ObservationIgnored private var again = false

    private func check(store: AppStore, link: MacLink) async {
        let macs = store.hosts.filter(\.isSet)
        let saved = Set(macs.map(\.id))
        results = results.filter { saved.contains($0.key) }
        let phoneTailscale = TailnetName.phoneHasTailscale
        for host in macs {
            let active = host.id == link.host.id
            let result = await read(host, link: link, active: active)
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
                    archived = Tmux.parseArchived((try? await link.run(Tmux.listArchivedCommand)) ?? "")
                }
            case .noTmux:
                answered = true
                lastKnown[host.id] = []
                if active { tmuxMissing = true; store.sessions = [] }
            case .notReachable:
                break
            }
            reach[host.id] = MacReach.of(answered: answered, host: host, phoneTailscaleUp: phoneTailscale)
        }
        checkedAt = .now
    }

    /// Reads one Mac. The active Mac uses the shared link. Any other Mac gets its own login that
    /// closes after the read, and needs a key or a saved password: a Mac that would ask for a
    /// password does not answer here. A failure is `notReachable`, never a throw.
    private func read(_ host: Host, link: MacLink, active: Bool) async -> MacSessions {
        let miss = MacSessions(id: host.id, macName: host.name, outcome: .notReachable(MacSessions.didNotAnswer))
        if active {
            return await SessionStateReader.read(mac: host) { command in
                _ = try await link.ensureConnected()
                return try await link.run(command)
            }
        }
        guard Credentials.available(for: host) else { return miss }
        guard let client = try? await withTimeout(Self.loginSeconds, { try await SSHClient.connect(to: host, typed: nil) }) else {
            return miss
        }
        let result = await SessionStateReader.read(mac: host) { command in
            let output = try await withTimeout(Self.commandSeconds) { try await client.executeCommand(command) }
            return String(buffer: output)
        }
        try? await client.close()
        return result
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
                             archived: model.archived, activeID: link.host.id, jobs: jobs, channel: channel)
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
                                    .foregroundStyle(Theme.textTertiary)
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
