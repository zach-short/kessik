import SwiftUI
import Citadel

// MARK: Grouping

struct SessionGroups: Equatable {
    var needsInput: [SessionEntry] = []
    var working: [SessionEntry] = []
    var yourTurn: [SessionEntry] = []
    var shells: [SessionEntry] = []
    var earlier: [EarlierEntry] = []
    var macCount = 0
    var didNotAnswer: [String] = []
    var needFaceID: [String] = []
    var notLoggedIn: [String] = []

    var liveCount: Int { needsInput.count + working.count + yourTurn.count + shells.count }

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
    static let earlierArchivedLimit = 5

    static func make(macs: [Host], results: [UUID: MacSessions], lastKnown: [UUID: [TmuxSession]],
                     archived: [ArchivedSession], activeID: UUID?, gated: Set<UUID> = [], loggedOut: Set<UUID> = [],
                     jobs: (any SessionJobProviding)?, channel: ((TmuxSession) -> Bool)?,
                     starting: [SessionEntry] = []) -> SessionGroups {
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
        let live = Set((groups.needsInput + groups.working + groups.yourTurn + groups.shells).map(\.id))
        let saved = Set(macs.map(\.id))
        let pending = starting.filter { !live.contains($0.id) && saved.contains($0.macID) }
        groups.working.insert(contentsOf: pending, at: 0)
        return groups
    }
}

struct NeedsInputSignal: Equatable {
    var pass: Int
    var ids: Set<String>

    static func shouldWarn(old: NeedsInputSignal, new: NeedsInputSignal) -> Bool {
        old.pass > 0 && !new.ids.subtracting(old.ids).isEmpty
    }
}

// MARK: The stored summary

struct StoredSessions: Codable, Equatable {
    struct Item: Codable, Equatable {
        var name: String
        var state: String
    }

    struct Mac: Codable, Equatable {
        var id: UUID
        var sessions: [Item]
    }

    var macs: [Mac] = []

    static let key = "sessions.lastSummary"

    var isEmpty: Bool { macs.allSatisfy(\.sessions.isEmpty) }

    init(macs: [Mac] = []) { self.macs = macs }

    init(lastKnown: [UUID: [TmuxSession]], macs hosts: [Host]) {
        macs = hosts.compactMap { host in
            lastKnown[host.id].map { list in
                Mac(id: host.id, sessions: list.map { Item(name: $0.name, state: $0.status.state.rawValue) })
            }
        }
    }

    func merging(answered: [UUID: [TmuxSession]], macs hosts: [Host]) -> StoredSessions {
        let fresh = StoredSessions(lastKnown: answered, macs: hosts)
        return StoredSessions(macs: hosts.compactMap { host in
            fresh.macs.first(where: { $0.id == host.id }) ?? macs.first(where: { $0.id == host.id })
        })
    }

    static func load(from defaults: UserDefaults?) -> StoredSessions? {
        guard let data = defaults?.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(StoredSessions.self, from: data)
    }

    func save(to defaults: UserDefaults?) {
        guard let defaults, let data = try? JSONEncoder().encode(self) else { return }
        defaults.set(data, forKey: Self.key)
    }

    func groups(macs hosts: [Host], channel: ((TmuxSession) -> Bool)?) -> SessionGroups {
        var results: [UUID: MacSessions] = [:]
        for mac in macs {
            guard let host = hosts.first(where: { $0.id == mac.id }) else { continue }
            let list = mac.sessions.map { item in
                TmuxSession(name: item.name, path: "", windows: 1, attached: false, created: .distantPast,
                            status: SessionStatus(state: SessionState(rawValue: item.state) ?? .unknown, source: .none))
            }
            results[host.id] = MacSessions(id: host.id, macName: host.name, outcome: .sessions(list))
        }
        var groups = SessionGrouping.make(macs: hosts, results: results, lastKnown: [:], archived: [],
                                          activeID: nil, jobs: nil, channel: channel)
        func mark(_ list: [SessionEntry]) -> [SessionEntry] { list.map { var entry = $0; entry.stored = true; return entry } }
        groups.needsInput = mark(groups.needsInput)
        groups.working = mark(groups.working)
        groups.yourTurn = mark(groups.yourTurn)
        groups.shells = mark(groups.shells)
        return groups
    }
}

// MARK: Reading the Macs

@MainActor
@Observable
final class SessionsModel {
    static let shared = SessionsModel()

    var results: [UUID: MacSessions] = [:]
    var reach: [UUID: MacReach] = [:]
    var checked: [UUID: Date] = [:]
    var lastKnown: [UUID: [TmuxSession]] = [:]
    var gated: Set<UUID> = []
    var loggedOut: Set<UUID> = []
    var archived: [ArchivedSession] = []
    private var archiveReads = 0
    var loadingArchive: Bool { !loaded || refreshing || archiveReads > 0 }
    var tmuxMissing = false
    var refreshing = false
    var loaded = false
    var checkedAt: Date?
    var stored: StoredSessions?
    var starting: [SessionEntry] = []
    var startedLive = 0
    var passes = 0
    var showsLive = false

    @ObservationIgnored let defaults: UserDefaults?

    init(defaults: UserDefaults? = .standard) {
        self.defaults = defaults
        stored = StoredSessions.load(from: defaults)
    }

    static let loginSeconds = 15.0
    static let commandSeconds = 15.0

    @ObservationIgnored var gate: LoginGate = .live
    @ObservationIgnored private var again = false
    @ObservationIgnored var archivedFor: UUID?

    var mayReadOthersInBackground: Bool {
        !(gate.isRequired() || gate.usesEnclaveKey())
    }

    func refresh(store: AppStore, link: MacLink, full: Bool = true) async {
        if refreshing {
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
        passes += 1
    }

    // MARK: Starting

    @discardableResult
    func beginStart(name: String, path: String, on host: Host) -> SessionEntry {
        let session = TmuxSession(name: name, path: path, windows: 1, attached: false, created: .now,
                                  status: SessionStatus(state: .working, source: .none))
        var entry = SessionEntry(macID: host.id, macName: host.name, session: session)
        entry.starting = true
        starting.removeAll { $0.id == entry.id }
        starting.append(entry)
        return entry
    }

    func endStart(_ id: String) {
        starting.removeAll { $0.id == id }
    }

    func settleStarts() {
        let before = starting.count
        starting.removeAll { entry in
            guard case .sessions(let list) = results[entry.macID]?.outcome else { return false }
            return list.contains { $0.name == entry.session.name }
        }
        startedLive += before - starting.count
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
        var answeredNow: [UUID: [TmuxSession]] = [:]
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
                answeredNow[host.id] = sessions
                if active {
                    showsLive = true
                    tmuxMissing = false
                    store.sessions = sessions
                    await reloadArchive(link: link)
                }
            case .noTmux:
                answered = true
                lastKnown[host.id] = []
                answeredNow[host.id] = []
                if active {
                    showsLive = true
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
        settleStarts()
        if full { showsLive = true }
        let summary = (stored ?? StoredSessions()).merging(answered: answeredNow, macs: macs)
        if summary != stored {
            stored = summary
            summary.save(to: defaults)
        }
    }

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

    func reloadArchive(link: MacLink) async {
        let id = link.host.id
        guard link.state == .connected else { return }
        archiveReads += 1
        defer { archiveReads -= 1 }
        let list = Tmux.parseArchived((try? await link.run(Tmux.listArchivedCommand)) ?? "")
        guard link.host.id == id else { return }
        archived = list
        archivedFor = id
    }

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

struct SessionsActions {
    var attach: (SessionEntry) -> Void
    var archive: (SessionEntry) -> Void
    var restore: (ArchivedSession) -> Void
    var newSession: (Host?) -> Void
    var addMac: () -> Void
    var openShell: () -> Void
    var otherHost: () -> Void
    var showTmuxHelp: () -> Void
    var showArchived: () -> Void
    var runSnippet: (Snippet) -> Void
    var refresh: () async -> Void
    var preview: (SessionEntry) async -> String? = { _ in nil }
}

struct SessionsSheet: View {
    var model: SessionsModel
    var actions: SessionsActions
    var channel: ((TmuxSession) -> Bool)?
    var zoom: Namespace.ID?

    @Environment(AppStore.self) private var store
    @Environment(MacLink.self) private var link
    @Environment(ConnectionState.self) private var connection
    @Environment(\.sessionJobs) private var jobs
    @State private var editing: Host?
    @State private var showRemote = false
    @State private var archives = 0

    private var groups: SessionGroups {
        SessionGrouping.make(macs: store.hosts, results: model.results, lastKnown: model.lastKnown,
                             archived: model.archived, activeID: link.host.id, gated: model.gated, loggedOut: model.loggedOut,
                             jobs: jobs, channel: channel, starting: model.starting)
    }

    private var storedGroups: SessionGroups? {
        guard !model.showsLive, let stored = model.stored, !stored.isEmpty else { return nil }
        var groups = stored.groups(macs: store.hosts, channel: channel)
        guard groups.liveCount > 0 else { return nil }
        let saved = Set(store.hosts.map(\.id))
        let starting = model.starting.filter { saved.contains($0.macID) }
        let startingIDs = Set(starting.map(\.id))
        groups.needsInput.removeAll { startingIDs.contains($0.id) }
        groups.working.removeAll { startingIDs.contains($0.id) }
        groups.yourTurn.removeAll { startingIDs.contains($0.id) }
        groups.shells.removeAll { startingIDs.contains($0.id) }
        groups.working.insert(contentsOf: starting, at: 0)
        return groups
    }

    var body: some View {
        let live = groups
        let stored = storedGroups
        let shown = stored ?? live
        List {
            Section {
                PageHeader(title: "Sessions", state: headerState(live, stored: stored != nil))
                    .padding(.horizontal, -Theme.Space.l)
                    .pageRow()
                if store.hosts.isEmpty && !link.host.isSet {
                    ConnectCard(link: link) { actions.addMac() }.pageRow()
                } else {
                    if link.host.isSet, link.state != .connected {
                        ConnectCard(link: link) { actions.addMac() }.pageRow()
                    }
                    if model.tmuxMissing {
                        CalmActionButton(CalmAction("Show how", role: .plain, run: actions.showTmuxHelp))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .pageRow()
                    }
                    newSessionButton
                        .padding(.horizontal, Theme.Space.l)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .pageRow()
                    if !model.loaded && stored == nil && link.host.isSet {
                        SkeletonRows(count: 3).pageRow()
                    }
                }
            }
            if !(store.hosts.isEmpty && !link.host.isSet) {
                let sections = SessionSections(shown)
                groupSection("Working", sections.working, stale: stored != nil)
                groupSection("Your turn", sections.yourTurn, stale: stored != nil)
                earlierSection(live, sessions: sections.earlier, stale: stored != nil)
                snippetsSection
                ComputersCard(macs: store.hosts, activeID: link.host.isSet ? link.host.id : nil,
                              reach: model.reach, checked: model.checked, checkedAt: model.checkedAt,
                              checking: model.refreshing,
                              onEdit: { editing = $0 },
                              onCheckAgain: { Task { await actions.refresh() } },
                              onRemote: { showRemote = true },
                              onShell: actions.openShell,
                              onOtherHost: actions.otherHost,
                              onAddMac: actions.addMac)
                Section {
                    TailscaleOffer().pageRow()
                }
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(.compact)
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .sensoryFeedback(.impact(weight: .medium), trigger: archives)
        .sensoryFeedback(.success, trigger: model.startedLive)
        .sensoryFeedback(trigger: NeedsInputSignal(pass: model.showsLive ? model.passes : 0, ids: Set(live.needsInput.map(\.id)))) { old, new in
            NeedsInputSignal.shouldWarn(old: old, new: new) ? .warning : nil
        }
        .sheet(item: $editing) { host in MacFormSheet(editing: host) }
        .sheet(isPresented: $showRemote) { RemoteView() }
    }

    // MARK: Header

    private func headerState(_ groups: SessionGroups, stored: Bool) -> PageState {
        if store.hosts.isEmpty && !link.host.isSet {
            return .empty("No Mac yet. Add one to start a session.", CalmAction("Add Mac", run: actions.addMac))
        }
        if !model.loaded { return .loading(stored ? "Checking the last known sessions..." : "Loading sessions...") }
        if stored {
            return model.refreshing ? .loading("Checking the last known sessions...")
                : .ready("Last known sessions. Log in to update them.")
        }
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
    private func groupSection(_ title: String, _ entries: [SessionEntry], stale: Bool) -> some View {
        if !entries.isEmpty {
            Section {
                ForEach(entries) { entry in
                    row(entry)
                        .opacity(stale && entry.stored ? 0.6 : 1)
                        .disabled(stale && entry.stored)
                }
            } header: {
                SectionLabel(title).textCase(nil)
            }
        }
    }

    @ViewBuilder
    private func row(_ entry: SessionEntry) -> some View {
        if entry.stored {
            SessionRow(entry: entry)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(entry.title), last known: \(SessionLine.text(for: entry))")
                .sessionListRow()
        } else if entry.starting {
            SessionRow(entry: entry)
                .accessibilityElement(children: .combine)
                .sessionListRow()
        } else {
            let canArchive = entry.macID == link.host.id
            let attach = { actions.attach(entry) }
            let archive = {
                archives += 1
                actions.archive(entry)
            }
            Button(action: attach) {
                SessionRow(entry: entry, onAttach: attach, onArchive: canArchive ? archive : nil) {
                    await actions.preview(entry)
                }
            }
            .zoomSource(id: entry.id, in: zoom)
            .sessionListRow()
            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                if canArchive {
                    Button(role: .destructive, action: archive) {
                        Label("Archive", systemImage: "archivebox")
                    }
                    .tint(Theme.danger)
                }
            }
            .swipeActions(edge: .leading) {
                Button(action: attach) {
                    Label("Open", systemImage: "arrow.right.circle")
                }
                .tint(Theme.online)
            }
        }
    }

    @ViewBuilder
    private func earlierSection(_ groups: SessionGroups, sessions: [SessionEntry], stale: Bool) -> some View {
        if !sessions.isEmpty || !groups.earlier.isEmpty || !model.archived.isEmpty {
            Section {
                ForEach(sessions) { entry in
                    row(entry)
                        .opacity(stale && entry.stored ? 0.6 : 1)
                        .disabled(stale && entry.stored)
                }
                ForEach(groups.earlier) { entry in
                    switch entry.kind {
                    case .archived(let session):
                        Button { actions.restore(session) } label: { EarlierRow(entry: entry) }
                            .accessibilityHint("Restores the session")
                            .sessionListRow()
                    case .unreachable:
                        EarlierRow(entry: entry).sessionListRow()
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
                    .sessionListRow()
                }
            } header: {
                SectionLabel("Earlier").textCase(nil)
            }
        }
    }

    @ViewBuilder
    private var snippetsSection: some View {
        let commands = store.snippets(.command)
        if !commands.isEmpty {
            Section {
                ForEach(commands) { snippet in
                    SnippetRow(snippet: snippet) { actions.runSnippet(snippet) }
                        .sessionListRow()
                }
            } header: {
                SectionLabel("Snippets").textCase(nil)
            }
        }
    }
}

// MARK: List rows

extension View {
    func sessionListRow() -> some View {
        self
            .listRowInsets(EdgeInsets())
            .listRowBackground(Theme.surface)
    }

    func pageRow() -> some View {
        self
            .listRowInsets(EdgeInsets(top: Theme.Space.xs, leading: 0, bottom: Theme.Space.xs, trailing: 0))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }

    @ViewBuilder
    func zoomSource(id: String, in namespace: Namespace.ID?) -> some View {
        if #available(iOS 18.0, *), let namespace {
            matchedTransitionSource(id: id, in: namespace)
        } else {
            self
        }
    }

    @ViewBuilder
    func zoomDestination(id: String?, in namespace: Namespace.ID?) -> some View {
        if #available(iOS 18.0, *), let namespace, let id {
            navigationTransition(.zoom(sourceID: id, in: namespace))
        } else {
            self
        }
    }
}
