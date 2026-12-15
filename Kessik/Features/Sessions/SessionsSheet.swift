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
    /// nil keeps every session. `starting` holds the rows of sessions this phone is starting: each
    /// goes to the top of Working until a check finds the real session, which takes its place.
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

/// When the Needs input group gains a session while the sheet is open, the phone gives the
/// warning haptic. Pass 0 is the first check, which finds what was there before, so it is quiet.
struct NeedsInputSignal: Equatable {
    var pass: Int
    var ids: Set<String>

    static func shouldWarn(old: NeedsInputSignal, new: NeedsInputSignal) -> Bool {
        old.pass > 0 && !new.ids.subtracting(old.ids).isEmpty
    }
}

// MARK: The stored summary

/// The last sessions of each saved Mac, kept on the phone so the sheet has something to show
/// before the first check of a launch lands. Names and states only: no folder, no time and no
/// text from a session.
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

    /// The summary of `lastKnown`, in the order of the saved Macs.
    init(lastKnown: [UUID: [TmuxSession]], macs hosts: [Host]) {
        macs = hosts.compactMap { host in
            lastKnown[host.id].map { list in
                Mac(id: host.id, sessions: list.map { Item(name: $0.name, state: $0.status.state.rawValue) })
            }
        }
    }

    /// This summary with the Macs that answered in a pass put in. A saved Mac that was not read,
    /// was skipped for Face ID or did not answer keeps its stored entry. A Mac that is no longer
    /// saved goes.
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

    /// The groups to draw dimmed, for the Macs that are still saved. Every row is marked stored.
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
    private var archiveReads = 0
    var loadingArchive: Bool { !loaded || refreshing || archiveReads > 0 }
    var tmuxMissing = false
    var refreshing = false
    var loaded = false
    var checkedAt: Date?
    /// The summary from the last launch, drawn dimmed until the first check lands.
    var stored: StoredSessions?
    /// The rows of sessions this phone is starting, until a check finds them.
    var starting: [SessionEntry] = []
    /// Goes up each time a check finds a session that was starting. The sheet gives a haptic.
    var startedLive = 0
    /// Goes up at the end of each refresh.
    var passes = 0
    /// False until a full pass ends or the active Mac answers. Until then the sheet draws the
    /// stored summary: a light pass while the link is down must not end it.
    var showsLive = false

    /// Where the summary is kept. Nil keeps nothing.
    @ObservationIgnored let defaults: UserDefaults?

    init(defaults: UserDefaults? = .standard) {
        self.defaults = defaults
        stored = StoredSessions.load(from: defaults)
    }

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
        passes += 1
    }

    // MARK: Starting

    /// Adds the row of a session that starts now, at the top of Working.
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

    /// Takes the starting row away: the start failed, or the check after it is done.
    func endStart(_ id: String) {
        starting.removeAll { $0.id == id }
    }

    /// A starting row whose session a check has found gives its place to the real row.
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
        /// The Macs that answered in this pass. Only these replace their stored summary.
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
        archiveReads += 1
        defer { archiveReads -= 1 }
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
    /// The last lines of a session's screen, for the menu preview. Nil when it cannot be read.
    var preview: (SessionEntry) async -> String? = { _ in nil }
}

/// The sheet is one system list: the header, the state groups, Earlier, Snippets and Computers
/// are its sections. Rows use the system highlight and the system swipe: a full swipe to the
/// left archives (active Mac only), a swipe to the right opens.
struct SessionsSheet: View {
    var model: SessionsModel
    var actions: SessionsActions
    /// Item 63's channel filter. Nil lists every session.
    var channel: ((TmuxSession) -> Bool)?
    /// The namespace of the zoom from a row into its terminal. Nil draws no zoom.
    var zoom: Namespace.ID?

    @Environment(AppStore.self) private var store
    @Environment(MacLink.self) private var link
    @Environment(ConnectionState.self) private var connection
    @Environment(\.sessionJobs) private var jobs
    @State private var editing: Host?
    @State private var showRemote = false
    /// Goes up at each archive from a swipe or the menu, for the haptic.
    @State private var archives = 0

    private var groups: SessionGroups {
        SessionGrouping.make(macs: store.hosts, results: model.results, lastKnown: model.lastKnown,
                             archived: model.archived, activeID: link.host.id, gated: model.gated, loggedOut: model.loggedOut,
                             jobs: jobs, channel: channel, starting: model.starting)
    }

    /// The stored summary, until a full pass ends or the active Mac answers. A session that is
    /// starting shows over it, at the top of Working.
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
                // Working, Your turn, then Earlier, newest first in each (item 138).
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

    /// The one sentence under the title, in the order: no Mac, loading, no Mac answered, ready.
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
                    // A starting row over the stored ones stays at full strength.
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
                // Sessions whose state no hook reported, and plain shells. They open as the others do.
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
    /// A row of a group: the card surface, and no inset, because the row draws its own padding.
    func sessionListRow() -> some View {
        self
            .listRowInsets(EdgeInsets())
            .listRowBackground(Theme.surface)
    }

    /// Content that sits on the page, not in a card: no background, no inset and no separator.
    func pageRow() -> some View {
        self
            .listRowInsets(EdgeInsets(top: Theme.Space.xs, leading: 0, bottom: Theme.Space.xs, trailing: 0))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }

    /// The source of the zoom into a session's terminal (iOS 18). Nil draws no zoom.
    @ViewBuilder
    func zoomSource(id: String, in namespace: Namespace.ID?) -> some View {
        if #available(iOS 18.0, *), let namespace {
            matchedTransitionSource(id: id, in: namespace)
        } else {
            self
        }
    }

    /// The end of the zoom from a row (iOS 18). Nil, or no source, draws the plain cover.
    @ViewBuilder
    func zoomDestination(id: String?, in namespace: Namespace.ID?) -> some View {
        if #available(iOS 18.0, *), let namespace, let id {
            navigationTransition(.zoom(sourceID: id, in: namespace))
        } else {
            self
        }
    }
}
