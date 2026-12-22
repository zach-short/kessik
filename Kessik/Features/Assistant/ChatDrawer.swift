import Observation
import SwiftUI

struct ChatTabState: Equatable {
    var shown: ChatTarget
    var path: [AssistantRoute] = []
    var touched = false
    private(set) var deleting: Set<Int> = []

    init(mac: UUID?) {
        shown = ChatTarget(convID: nil, mac: mac)
    }

    mutating func newChat(mac: UUID?) {
        shown = ChatTarget(convID: nil, mac: mac)
        path = []
        touched = true
    }

    mutating func open(conv: Int, mac: UUID?) {
        guard !deleting.contains(conv) else { return }
        path = []
        touched = true
        if shown.convID == conv, shown.mac == mac { return }
        shown = ChatTarget(convID: conv, mac: mac)
    }

    mutating func openNewest(_ convs: [Assistant.Conversation], primary: Int? = nil, mac: UUID?) {
        if let primary {
            showPrimary(primary, mac: mac)
            return
        }
        guard !touched, shown.convID == nil,
              let newest = ChatList.recents(convs.filter { !deleting.contains($0.id) }, query: "").first else { return }
        shown = ChatTarget(convID: newest.id, mac: mac)
        touched = true
    }

    /// The drawer's Everything row (item 130) and the earlier chat's way back (item 127): the
    /// primary thread, with nothing pushed over it. It opens by the `primary` id that `convs`
    /// returns. A mini older than home-server item 218 returns none; then the stand-in rule of item
    /// 130 holds: the newest chat that is not being deleted, or a new empty chat when there is none.
    /// The chat on screen stays as it is when it is that chat, so a reply being written keeps its
    /// screen.
    mutating func openPrimary(_ convs: [Assistant.Conversation], primary: Int? = nil, mac: UUID?) {
        path = []
        touched = true
        if let primary {
            showPrimary(primary, mac: mac)
            return
        }
        let newest = ChatList.recents(convs.filter { !deleting.contains($0.id) }, query: "").first
        if let newest {
            if shown.convID == newest.id, shown.mac == mac { return }
            shown = ChatTarget(convID: newest.id, mac: mac)
        } else if shown.convID != nil || shown.mac != mac {
            shown = ChatTarget(convID: nil, mac: mac)
        }
    }

    private mutating func showPrimary(_ primary: Int, mac: UUID?) {
        if shown.mac == mac, shown.convID == primary { return }
        if shown.mac == mac, shown.convID == nil {
            shown.convID = primary
        } else {
            shown = ChatTarget(convID: primary, mac: mac)
        }
        touched = true
    }

    mutating func openEarlier(conv: Int, mac: UUID?) {
        guard !deleting.contains(conv) else { return }
        path = [.chat(ChatTarget(convID: conv, mac: mac))]
    }

    mutating func adopt(conv: Int, for instance: UUID) {
        guard shown.instance == instance else { return }
        shown.convID = conv
    }

    mutating func aimSend(activeMac: UUID?) -> UUID {
        path = []
        touched = true
        let underDelete = shown.convID.map(deleting.contains) ?? false
        if underDelete || ChatOutbox.decide(top: shown, activeMac: activeMac) == .startNew {
            shown = ChatTarget(convID: nil, mac: activeMac)
        }
        return shown.instance
    }

    mutating func beginDelete(_ ids: [Int], mac: UUID?) {
        deleting.formUnion(ids)
        removed(ids, mac: mac)
    }

    mutating func endDelete(_ ids: [Int]) {
        deleting.subtract(ids)
    }

    mutating func removed(_ ids: [Int], mac: UUID?) {
        guard let conv = shown.convID, ids.contains(conv) else { return }
        shown = ChatTarget(convID: nil, mac: mac)
        path = []
    }
}

struct TasksGroupRequest: Equatable {
    var repo: String?
    var id = UUID()
}

enum ChatMark: Equatable {
    case none
    case writing
    case unread
}

@MainActor
@Observable
final class ChatList {
    var state = ChatTabState(mac: nil)
    var convs: [Assistant.Conversation] = []
    var health: Assistant.Health?
    var error: String?
    var loading = false
    var reposSent: Bool?
    private(set) var finishedFirstRepoRead = false
    var toast: String?
    var undoIDs: [Int] = []
    var writing: Set<Int> = []
    var confirmDigest = false
    var repos: [String] = []
    private(set) var repoAccount: AssistantListAccount?

    func selectProjects(for account: AssistantListAccount) {
        guard account != repoAccount else { return }
        repoAccount = account
        primaryIDs.removeAll()
        repos = []
        reposSent = nil
        finishedFirstRepoRead = false
        health = nil
        convs = []
        error = nil
    }
    var tasksGroup: TasksGroupRequest?
    var reviewRevision = 0
    var taskWatch: ChatTaskWatch? {
        didSet { if taskWatch != oldValue { taskUpdate = nil } }
    }
    var taskUpdate: ChatTaskWatch.Update?
    private(set) var primaryIDs: [UUID: Int] = [:]
    private(set) var surfaceHeld: [UUID: String] = [:]
    private var seenAt: [String: Date]
    private let defaults: UserDefaults

    private static let seenStore = "chatSeenAt"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        seenAt = (defaults.dictionary(forKey: Self.seenStore) as? [String: Date]) ?? [:]
    }

    nonisolated static func seenKey(mac: UUID?, conv: Int) -> String { "\(mac?.uuidString ?? "none")/\(conv)" }

    func seen(for mac: UUID?) -> [Int: Date] {
        let prefix = "\(mac?.uuidString ?? "none")/"
        var out: [Int: Date] = [:]
        for (key, date) in seenAt where key.hasPrefix(prefix) {
            if let id = Int(key.dropFirst(prefix.count)) { out[id] = date }
        }
        return out
    }

    func noteSeen(conv: Int, mac: UUID?, at now: Date = .now) {
        seenAt[Self.seenKey(mac: mac, conv: conv)] = now
        save()
    }

    private func save() { defaults.set(seenAt, forKey: Self.seenStore) }

    // MARK: Rules

    nonisolated static func recents(_ convs: [Assistant.Conversation], query: String) -> [Assistant.Conversation] {
        let words = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let sorted = convs.sorted { a, b in
            let da = Assistant.date(a.updatedAt), db = Assistant.date(b.updatedAt)
            if let da, let db, da != db { return da > db }
            if a.updatedAt != b.updatedAt { return a.updatedAt > b.updatedAt }
            return a.id > b.id
        }
        guard !words.isEmpty else { return sorted }
        return sorted.filter { title(of: $0).range(of: words, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }

    nonisolated static func title(of conv: Assistant.Conversation) -> String { conv.title.isEmpty ? "Chat" : conv.title }

    nonisolated static func repoNames(_ repos: [[String: String]]) -> [String] {
        repos.compactMap { $0["name"] }.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    nonisolated static let drawerProjectLimit = 8

    nonisolated static func drawerProjects(_ repos: [String]) -> (shown: [String], more: Bool) {
        (Array(repos.prefix(drawerProjectLimit)), repos.count > drawerProjectLimit)
    }

    nonisolated static func mark(for conv: Assistant.Conversation, writing: Set<Int>, seen: [Int: Date],
                                 shown: Int?) -> ChatMark {
        if writing.contains(conv.id) { return .writing }
        if conv.id == shown || seen.isEmpty { return .none }
        guard let last = seen[conv.id] else { return .unread }
        guard let updated = Assistant.date(conv.updatedAt) else { return .none }
        return updated > last ? .unread : .none
    }

    func mark(for conv: Assistant.Conversation) -> ChatMark {
        Self.mark(for: conv, writing: writing, seen: seen(for: state.shown.mac), shown: state.shown.convID)
    }

    func noteLoaded(mac: UUID?, now: Date = .now) {
        if seen(for: mac).isEmpty {
            for conv in convs { seenAt[Self.seenKey(mac: mac, conv: conv.id)] = now }
            save()
        } else if let id = state.shown.convID {
            noteSeen(conv: id, mac: mac, at: now)
        }
    }

    func primary(for mac: UUID?) -> Int? { mac.flatMap { primaryIDs[$0] } }

    func setWriting(_ conv: Int, _ on: Bool) {
        if on { writing.insert(conv) } else { writing.remove(conv) }
    }

    // MARK: Status

    var waitingForStatus: Bool { loading && health == nil && error == nil }

    func statusColor(_ assistant: AssistantLink) -> Color {
        switch assistant.state {
        case .connected: health.map { $0.primaryModel ? Theme.online : Theme.warning } ?? Theme.online
        case .failed: Theme.warning
        default: Theme.offline
        }
    }

    static let readyStatus = "Mini online · local model ready"

    func statusText(_ assistant: AssistantLink, hasMac: Bool) -> String {
        if !hasMac { return "Add your Mac in Settings" }
        switch assistant.state {
        case .failed: return "Cannot reach the assistant"
        case .connecting: return "Connecting…"
        default:
            guard let health else { return "Your assistant" }
            return health.primaryModel ? Self.readyStatus : "Mini online · model is loading"
        }
    }

    // MARK: Requests

    func refresh(mac: Host?, assistant: AssistantLink, link: MacLink, user: String) async {
        let source = AssistantListAccount(mac, user)
        selectProjects(for: source)
        guard let mac else {
            convs = []
            return
        }
        loading = true
        defer { loading = false }
        do {
            let list = try await assistant.call(AssistantReply.ConvList.self, to: mac, user: user, "convs")
            guard source == repoAccount, !Task.isCancelled else { return }
            convs = list.convs
            primaryIDs[mac.id] = list.primary
            state.openNewest(convs, primary: list.primary, mac: mac.id)
            noteLoaded(mac: mac.id)
            let status = try? await assistant.call(AssistantReply.HealthReply.self, to: mac, user: user, "health").health
            guard source == repoAccount, !Task.isCancelled else { return }
            health = status
            error = nil
        } catch {
            guard source == repoAccount, !Task.isCancelled else { return }
            self.error = SSHSession.message(for: error, host: AssistantLink.host(for: mac, user: user))
        }
        guard source == repoAccount, !Task.isCancelled else { return }
        await syncRepos(mac: mac, assistant: assistant, link: link, user: user)
        guard source == repoAccount, !Task.isCancelled else { return }
        await syncSurface(mac: mac, assistant: assistant, user: user,
                          remote: UserDefaults.standard.bool(forKey: SettingsKey.remoteEnabled))
    }

    /// Sends the repo list from the admin login, so the assistant knows names and folders but never
    /// reads the admin home itself. When the Mac needs a typed password, `reposSent` becomes false
    /// and the drawer says so.
    func syncRepos(mac: Host, assistant: AssistantLink, link: MacLink, user: String) async {
        let source = AssistantListAccount(mac, user)
        guard source == repoAccount else { return }
        defer { if source == repoAccount { finishedFirstRepoRead = true } }
        guard link.host.id == mac.id, link.host.sameLogin(as: mac), link.host.jump == mac.jump,
              (try? await link.ensureConnected()) != nil else {
            reposSent = false
            return
        }
        guard let output = try? await link.run(JobStart.reposCommand),
              source == repoAccount, link.host.id == mac.id, link.host.sameLogin(as: mac), link.host.jump == mac.jump,
              let parsed = JobStart.parseRepos(output) else { return }
        assistant.macHome = parsed.home
        repos = Self.repoNames(parsed.repos)
        if (try? await assistant.call(AssistantReply.Repos.self, to: mac, user: user, "repos-set",
                                      payload: ["repos": parsed.repos])) != nil, source == repoAccount {
            reposSent = true
        }
    }

    func syncSurface(mac: Host, assistant: AssistantLink, user: String, remote: Bool) async {
        let manifest = AgentSurface.manifest(remote: remote)
        guard surfaceHeld[mac.id] != manifest.hash else { return }
        if let ping = try? await assistant.call(AssistantReply.SurfacePing.self, to: mac, user: user, "ping"),
           ping.surface == manifest.hash {
            surfaceHeld[mac.id] = manifest.hash
            return
        }
        if let set = try? await assistant.call(AssistantReply.SurfaceSet.self, to: mac, user: user, "surface-set",
                                               payload: manifest.payload) {
            surfaceHeld[mac.id] = set.surface
        }
    }

    func noteSurface(_ held: String?, mac: Host, assistant: AssistantLink, user: String, remote: Bool) async {
        guard Self.needsResend(held: held, ours: AgentSurface.manifest(remote: remote).hash) else { return }
        surfaceHeld[mac.id] = nil
        await syncSurface(mac: mac, assistant: assistant, user: user, remote: remote)
    }

    nonisolated static func needsResend(held: String?, ours: String) -> Bool { held != ours }

    func delete(_ ids: [Int], mac: Host?, assistant: AssistantLink, user: String) async {
        guard let mac, !ids.isEmpty else { return }
        let before = convs
        withAnimation { convs.removeAll { ids.contains($0.id) } }
        state.beginDelete(ids, mac: mac.id)
        defer { state.endDelete(ids) }
        do {
            _ = try await assistant.call(AssistantReply.Empty.self, to: mac, user: user, "delete-conv", ids)
            undoIDs = ids
            show(ids.count == 1 ? "Chat deleted" : "\(ids.count) chats deleted", seconds: 4)
        } catch {
            withAnimation { convs = before }
            show(SSHSession.message(for: error, host: AssistantLink.host(for: mac, user: user)))
        }
    }

    func deletedOnScreen(_ id: Int, mac: UUID?) {
        convs.removeAll { $0.id == id }
        state.removed([id], mac: mac)
    }

    func restore(_ ids: [Int], mac: Host?, assistant: AssistantLink, user: String) async {
        guard let mac else { return }
        undoIDs = []
        withAnimation { toast = nil }
        do {
            _ = try await assistant.call(AssistantReply.Empty.self, to: mac, user: user, "restore-conv", ids)
            convs = try await assistant.call(AssistantReply.Convs.self, to: mac, user: user, "convs").convs
        } catch {
            show(SSHSession.message(for: error, host: AssistantLink.host(for: mac, user: user)))
        }
    }

    func sendDigest(mac: Host?, assistant: AssistantLink, user: String) async {
        guard let mac else { return }
        do {
            let r = try await assistant.call(AssistantReply.Digest.self, to: mac, user: user, "digest")
            show(r.sent ? "Digest sent" : "The digest did not send")
        } catch {
            show(SSHSession.message(for: error, host: mac))
        }
    }

    func show(_ text: String, seconds: Double = 2.5) {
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

struct ChatToast: View {
    var text: String
    var canUndo: Bool
    var undo: () -> Void

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            Text(text)
                .font(.appSubheadline.weight(.medium))
                .foregroundStyle(Theme.textPrimary)
            if canUndo {
                Button("Undo", action: undo)
                    .font(.appSubheadline.weight(.semibold))
                    .foregroundStyle(.tint)
                    .frame(minHeight: 44)
            }
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, canUndo ? 0 : Theme.Space.m)
        .background(.ultraThinMaterial, in: Capsule())
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

// MARK: - Drawer

enum DrawerTint {
    static let blue = RepoLook.palette[3]
    static let purple = RepoLook.palette[1]
    static let pink = RepoLook.palette[2]
    static let orange = RepoLook.palette[0]
    static let gold = RepoLook.palette[4]

    static func of(_ place: ShellPlace) -> Color {
        switch place {
        case .drafts: blue
        case .aboutMe: purple
        case .sessions: Theme.online
        case .health: Theme.accent
        case .remote: orange
        case .digest: gold
        }
    }
}

struct ChannelMenu: ViewModifier {
    @Environment(AppStore.self) private var store
    @Environment(ChatList.self) private var chats
    @AppStorage(SettingsKey.assistantUser) private var user = "agent"
    let repo: String?
    var openChat: (() -> Void)? = nil
    var projectDraft: ((String) -> Void)? = nil
    let showTasks: () -> Void
    @State private var editing = false

    func body(content: Content) -> some View {
        content
            .contextMenu {
                if let openChat {
                    Button("Open chat", systemImage: "bubble.left", action: openChat)
                }
                Button(repo == nil ? "Show all tasks" : "Show project tasks", systemImage: "checklist", action: showTasks)
                if let repo, let projectDraft {
                    Button("Draft a task", systemImage: "square.and.pencil") { projectDraft("Task in \(repo): ") }
                    Button("Ask for board rows", systemImage: "list.number") { projectDraft("Show board rows for \(repo)") }
                }
                if let repo, let mac = store.activeMac {
                    let rules = TaskRules(mac: mac, user: user)
                    let pinned = rules.pins.contains(repo)
                    Button(pinned ? "Unpin from Home" : "Pin on Home", systemImage: pinned ? "pin.slash" : "pin") {
                        rules.togglePin(repo)
                        chats.reviewRevision += 1
                    }
                }
                Button("Edit appearance", systemImage: "paintpalette") { editing = true }
            }
            .sheet(isPresented: $editing) { ChatAppearance(repo: repo) }
    }
}

struct ChatDrawer: View {
    @Environment(ChatProfiles.self) private var profiles
    @Environment(AppStore.self) private var store
    @Environment(MacLink.self) private var link
    @Environment(AssistantLink.self) private var assistant
    @Environment(ChatList.self) private var chats
    @Environment(ChatOutbox.self) private var outbox
    @AppStorage(SceneWeather.key) private var weather = SceneWeather.clear
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.openAgentTarget) private var openTarget
    @AppStorage(SettingsKey.assistantUser) private var user = "agent"

    @Binding var isOpen: Bool
    var title: String
    var places: [ShellPlace]
    var assistantOn: Bool
    var edgeSwipe: Bool
    var atHome: Bool
    var tab: ShellTab
    var waitingCount: Int
    var onHome: () -> Void
    var onPlace: (ShellPlace) -> Void
    var onShowChat: () -> Void
    var onAccount: () -> Void

    @State private var live: CGFloat?
    @State private var moreOpen = false
    @State private var searching = false
    @State private var filter = ""
    @State private var showAll = false
    @State private var appearance = false
    @FocusState private var searchFocus: Bool
    @State private var earlierOpen = false
    @AccessibilityFocusState private var titleFocused: Bool

    private typealias Measure = Drawer<ShellPlace, EmptyView>

    private var settle: Animation {
        reduceMotion ? Theme.Motion.fade : .timingCurve(0.22, 0.78, 0.18, 1, duration: 0.32)
    }
    private var shown: CGFloat { live ?? (isOpen ? 1 : 0) }

    private var primaryPlaces: [ShellPlace] { places.filter { !$0.folded } }
    private var foldedPlaces: [ShellPlace] { places.filter(\.folded) }
    private var hasMore: Bool { !foldedPlaces.isEmpty || assistantOn }
    private var rowShape: RoundedRectangle { RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous) }

    var body: some View {
        GeometryReader { proxy in
            let width = Measure.width(in: proxy.size.width)
            let visible = shown > 0
            let hasScene = !searching && profiles.displayScene != .plain
            let top = hasScene ? proxy.safeAreaInsets.top : 0
            ZStack(alignment: .leading) {
                Theme.scrim.ignoresSafeArea().opacity(shown).allowsHitTesting(false)
                if isOpen {
                    Button(action: close) {
                        Color.clear.contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close the menu")
                    .simultaneousGesture(drag(start: 1, width: width))
                    .ignoresSafeArea()
                }
                panel
                    .padding(.top, hasScene ? 46 - top : 0)
                    .padding(.bottom, top)
                    .frame(width: width)
                    .frame(maxHeight: .infinity)
                    .background {
                        let shape = UnevenRoundedRectangle(bottomTrailingRadius: Theme.Radius.sheet,
                                                           topTrailingRadius: Theme.Radius.sheet,
                                                           style: .continuous)
                        shape.fill(Theme.background)
                            .overlay(alignment: .top) {
                                if shown > 0, hasScene {
                                    TideArtwork(scene: profiles.displayScene, weather: weather)
                                        .overlay(Theme.background.opacity(0.22))
                                        .mask(LinearGradient(stops: [
                                            .init(color: .black, location: 0.42),
                                            .init(color: .clear, location: 1)
                                        ], startPoint: .top, endPoint: .bottom))
                                        .frame(height: 110)
                                }
                            }
                            .clipShape(shape)
                            .shadow(color: .black.opacity(0.35 * shown), radius: 24, x: 8)
                            .ignoresSafeArea()
                    }
                    .offset(x: reduceMotion ? 0 : -width * (1 - shown))
                    .opacity(reduceMotion ? shown : 1)
                    .allowsHitTesting(visible)
                    .simultaneousGesture(drag(start: 1, width: width))
                    .accessibilityElement(children: .contain)
                    .accessibilityAddTraits(.isModal)
                    .accessibilityAction(.escape) { close() }
                    .accessibilityHidden(!isOpen)
                if edgeSwipe, !isOpen {
                    Color.clear
                        .frame(width: Measure.edgeWidth)
                        .frame(maxHeight: .infinity)
                        .contentShape(Rectangle())
                        .gesture(drag(start: 0, width: width))
                        .accessibilityHidden(true)
                }
            }
            .animation(settle, value: isOpen)
            .onChange(of: isOpen) { _, now in
                guard now else {
                    filter = ""
                    searching = false
                    showAll = false
                    moreOpen = false
                    return
                }
                if assistantOn { Task { await refresh() } }
                Task {
                    try? await Task.sleep(for: .milliseconds(350))
                    titleFocused = true
                }
            }
        }
        .sensoryFeedback(.impact(flexibility: .soft), trigger: isOpen)
        .confirmationDialog("Send the digest now?", isPresented: Bindable(chats).confirmDigest, titleVisibility: .visible) {
            Button("Send digest") { Task { await chats.sendDigest(mac: store.activeMac, assistant: assistant, user: user) } }
        } message: {
            Text("It goes to Telegram with counts only.")
        }
        .sheet(isPresented: $appearance) { ChatAppearance(repo: nil) }
        .fullScreenCover(isPresented: $earlierOpen) {
            EarlierChatsView { conv in
                earlierOpen = false
                chats.state.openEarlier(conv: conv, mac: store.activeMac?.id)
                close()
                onShowChat()
            }
        }
    }

    private func close() { isOpen = false }

    private func refresh() async {
        await chats.refresh(mac: store.activeMac, assistant: assistant, link: link, user: user)
    }

    private func drag(start: CGFloat, width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                guard Measure.isHorizontal(value.translation) || live != nil else { return }
                live = Measure.fraction(start: start, translation: value.translation.width, width: width)
            }
            .onEnded { value in
                guard live != nil else { return }
                let open = Measure.settlesOpen(start: start, predictedEnd: value.predictedEndTranslation.width,
                                               width: width)
                withAnimation(settle) {
                    isOpen = open
                    live = nil
                }
            }
    }

    // MARK: Panel

    private var panel: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if !searching {
                        header
                        if assistantOn { navigation }
                    }
                    if assistantOn { projectRows }
                    if !searching { placeGroup }
                }
                .padding(.horizontal, Theme.Space.m)
                .padding(.bottom, Theme.Space.m)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollDismissesKeyboard(.interactively)
            .refreshable { if assistantOn { await refresh() } }
            .overlay(alignment: .bottom) {
                if let toast = chats.toast {
                    ChatToast(text: toast, canUndo: !chats.undoIDs.isEmpty) {
                        let ids = chats.undoIDs
                        Task { await chats.restore(ids, mac: store.activeMac, assistant: assistant, user: user) }
                    }
                    .padding(.bottom, Theme.Space.s)
                }
            }
            Divider().padding(.horizontal, Theme.Space.l)
            bottomBar
                .padding(.horizontal, Theme.Space.m)
                .padding(.vertical, Theme.Space.s)
        }
    }

    // MARK: Header

    private var accent: Color { profiles.profile().accent }

    private var header: some View {
        stack {
            AgentMark(style: profiles.profile().style, state: .idle, size: 30, colorOverride: accent, isActive: false)
                .adornment(profiles.accessory(nil), color: accent)
                .frame(width: 48, height: 48)
                .background(Theme.background, in: Circle())
                .overlay(Circle().stroke(accent.opacity(0.25)))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.appTitle2)
                    .foregroundStyle(Theme.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($titleFocused)
                if assistantOn { statusLine }
            }
        }
        .padding(.horizontal, Theme.Space.s)
        .padding(.bottom, Theme.Space.l)
        .padding(.top, profiles.displayScene == .plain ? 16 : 0)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var statusLine: some View {
        let failed = chats.error != nil
        let waiting = chats.waitingForStatus
        HStack(spacing: Theme.Space.s) {
            Circle()
                .fill(failed ? Theme.warning : chats.statusColor(assistant))
                .frame(width: 8, height: 8)
                .opacity(waiting ? 0 : 1)
                .overlay {
                    ProgressView()
                        .controlSize(.mini)
                        .tint(Theme.textSecondary)
                        .fixedSize()
                        .opacity(waiting ? 1 : 0)
                }
                .accessibilityHidden(true)
            ZStack(alignment: .leading) {
                Text(verbatim: ChatList.readyStatus).hidden().accessibilityHidden(true)
                Text(verbatim: chats.error ?? chats.statusText(assistant, hasMac: store.activeMac != nil))
            }
            .font(.appFootnote)
            .foregroundStyle(failed ? Theme.warning : Theme.textSecondary)
            .lineLimit(typeSize.isAccessibilitySize ? 6 : 2)
        }
        .accessibilityElement(children: .combine)
    }

    private var navigation: some View {
        VStack(spacing: 2) {
            route(.home, selected: atHome) {
                close()
                onHome()
            }
            route(.chat, selected: tab == .chat && !atHome) {
                if tab == .chat && !atHome && chats.state.path.isEmpty {
                    close()
                    outbox.jumpRevision += 1
                } else {
                    openEverything()
                }
            }
                .accessibilityLabel("Chat")
                .accessibilityIdentifier("Everything")
                .accessibilityInputLabels(["Chat", "Everything"])
                .modifier(ChannelMenu(repo: nil, openChat: openEverything) { showTasks(nil) })
            route(.tasks, selected: tab == .tasks, count: waitingCount) { showTasks(nil) }
        }
    }

    private func route(_ destination: HomeDestination, selected: Bool, count: Int = 0,
                       action: @escaping () -> Void) -> some View {
        Button(action: action) {
            let icon = DestinationIcon(destination: destination)
                .foregroundStyle(selected ? accent : Theme.textSecondary)
            row(label: destination.rawValue, icon: icon) {
                if count > 0 {
                    Text("\(count)").font(.appFootnote.weight(.semibold))
                        .padding(.horizontal, 8).frame(minHeight: 24)
                        .background(accent.opacity(0.16), in: Capsule())
                        .accessibilityLabel("\(count) need input")
                }
            }
            .fontWeight(selected ? .semibold : .regular)
            .background(selected ? accent.opacity(0.12) : .clear, in: rowShape)
        }
        .buttonStyle(.rowPress(in: rowShape))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func openEverything() {
        chats.state.openPrimary(chats.convs, primary: chats.primary(for: store.activeMac?.id),
                                mac: store.activeMac?.id)
        close()
        onShowChat()
    }

    // MARK: Projects

    private var projects: [String] {
        #if DEBUG
        if TaskSamples.on { return Set(TaskSamples.jobs.map(\.repo)).sorted() }
        #endif
        return chats.repos
    }

    private func heading(_ name: String) -> some View {
        Text(name)
            .font(.appFootnote.weight(.semibold))
            .foregroundStyle(Theme.textSecondary)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(.leading, Theme.Space.m)
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private var projectRows: some View {
        let names = projects
        if names.isEmpty && store.activeMac != nil && !chats.finishedFirstRepoRead {
            Divider().padding(.top, Theme.Space.m).padding(.horizontal, Theme.Space.m)
            heading("Projects")
            VStack(spacing: 0) {
                ForEach(0...ChatList.drawerProjectLimit, id: \.self) { _ in
                    row(icon: "folder", tint: Theme.textSecondary, label: "Project") { EmptyView() }
                }
            }
            .redacted(reason: .placeholder)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Loading projects")
        } else if !names.isEmpty || searching {
            Divider().padding(.top, Theme.Space.m).padding(.horizontal, Theme.Space.m)
            HStack(spacing: 0) {
                if searching {
                    TextField("Find a project", text: $filter)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($searchFocus)
                        .padding(.leading, Theme.Space.m)
                        .onAppear { searchFocus = true }
                } else {
                    heading("Projects")
                }
                Button {
                    filter = ""
                    searching.toggle()
                } label: {
                    Image(systemName: searching ? "xmark.circle.fill" : "magnifyingglass")
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .foregroundStyle(Theme.textSecondary)
                .accessibilityLabel(searching ? "End project search" : "Search projects")
            }
            let projects = ChatList.drawerProjects(names)
            let results = searching || showAll ? names : projects.shown
            let matches = results.filter { filter.isEmpty || $0.localizedCaseInsensitiveContains(filter)
                || profiles.name($0).localizedCaseInsensitiveContains(filter) }
            if matches.isEmpty {
                Text("No matching projects").foregroundStyle(Theme.textSecondary).padding()
            }
            ForEach(matches, id: \.self) { repo in
                HStack(spacing: 0) {
                    Button { showTasks(repo) } label: {
                        let profile = profiles.profile(repo)
                        row(label: profiles.name(repo), icon: AgentMark(style: profile.style, state: .idle, size: 22,
                                                         colorOverride: profile.accent, isActive: false)
                            .adornment(profiles.accessory(repo), color: profile.accent)
                            .frame(width: 24)
                            .accessibilityHidden(true)) { EmptyView() }
                    }
                    .buttonStyle(.rowPress(in: rowShape))
                    .accessibilityLabel(profiles.name(repo))
                    .accessibilityHint("Shows the tasks of this project.")
                    .modifier(ChannelMenu(repo: repo, projectDraft: { draft in
                        outbox.prepareProjectDraft(draft, project: repo)
                        openEverything()
                    }) { showTasks(repo) })
                    Button {
                        outbox.prepareProjectQuestion(repo)
                        openEverything()
                    } label: {
                        DestinationIcon(destination: .chat)
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .foregroundStyle(Theme.textSecondary)
                    .accessibilityLabel("Ask about \(profiles.name(repo))")
                    .accessibilityHint("Opens an editable question in Chat.")
                }
            }
            if projects.more && !searching {
                Button {
                    showAll.toggle()
                } label: {
                    row(icon: showAll ? "chevron.up" : "chevron.down", tint: Theme.textSecondary,
                        label: showAll ? "Show fewer" : "All projects (\(names.count))") { EmptyView() }
                }
                .buttonStyle(.rowPress(in: rowShape))
            }
        }
        if chats.reposSent == false, chats.error == nil {
            Button {
                close()
                onPlace(.sessions)
            } label: {
                Label("Repo list not sent. Log in on Sessions.", systemImage: "folder.badge.questionmark")
                    .font(.appFootnote)
                    .foregroundStyle(Theme.textSecondary)
                    .frame(minHeight: 44, alignment: .leading)
            }
            .buttonStyle(.plain)
        }
    }

    private func showTasks(_ repo: String?) {
        chats.tasksGroup = TasksGroupRequest(repo: repo)
        close()
        openTarget(.tab(.tasks))
    }

    // MARK: Places

    private var placeGroup: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            Divider().padding(.top, Theme.Space.m).padding(.horizontal, Theme.Space.m)
            heading("Tools")
            ForEach(primaryPlaces) { place in placeRow(place) }
            if hasMore {
                Button {
                    withAnimation(Theme.Motion.quick) { moreOpen.toggle() }
                } label: {
                    row(icon: "ellipsis", tint: Theme.textSecondary, label: "More") {
                        Image(systemName: "chevron.down")
                            .font(.appCaption.weight(.semibold))
                            .foregroundStyle(Theme.textTertiary)
                            .rotationEffect(.degrees(moreOpen ? 0 : -90))
                            .accessibilityHidden(true)
                    }
                }
                .buttonStyle(.rowPress(in: rowShape))
                .accessibilityLabel("More")
                .accessibilityValue(moreOpen ? "Open" : "Closed")
                if moreOpen {
                    ForEach(foldedPlaces) { place in placeRow(place) }
                    if assistantOn { chatHistoryRows }
                }
            }
        }
    }

    private func placeRow(_ place: ShellPlace) -> some View {
        Button {
            close()
            onPlace(place)
        } label: {
            row(icon: place.symbol, tint: DrawerTint.of(place), label: place.title) { EmptyView() }
        }
        .buttonStyle(.rowPress(in: rowShape))
        .accessibilityLabel(place.title)
    }

    @ViewBuilder
    private var chatHistoryRows: some View {
        Button {
            earlierOpen = true
        } label: {
            row(icon: "clock.arrow.circlepath", tint: DrawerTint.pink, label: "Earlier chats") { EmptyView() }
        }
        .buttonStyle(.rowPress(in: rowShape))
        .accessibilityLabel("Earlier chats")
        let deleted = AssistantRoute.Page.deleted.agentSource.ownEntry
        Button {
            chats.state.path = [.deleted]
            close()
            onShowChat()
        } label: {
            row(icon: deleted?.symbol ?? "trash", tint: Theme.danger,
                label: deleted?.title ?? "Recently deleted") { EmptyView() }
        }
        .buttonStyle(.rowPress(in: rowShape))
        .accessibilityLabel(deleted?.title ?? "Recently deleted")
    }

    private func row<Trailing: View>(icon: String, tint: Color, label: String,
                                     @ViewBuilder trailing: () -> Trailing) -> some View {
        let image = Image(systemName: icon)
            .font(.body.weight(.medium))
            .foregroundStyle(tint)
            .frame(width: 24)
            .accessibilityHidden(true)
        return row(label: label, icon: image, trailing: trailing)
    }

    private func row<Icon: View, Trailing: View>(label: String, icon: Icon,
                                                @ViewBuilder trailing: () -> Trailing) -> some View {
        stack {
            icon
            Text(label)
                .font(.appBody)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(typeSize.isAccessibilitySize ? 4 : 2)
            if !typeSize.isAccessibilitySize { Spacer(minLength: Theme.Space.s) }
            trailing()
        }
        .padding(.horizontal, Theme.Space.m)
        .padding(.vertical, typeSize.isAccessibilitySize ? Theme.Space.s : 0)
        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
        .contentShape(rowShape)
    }

    private func stack<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.s))
            : AnyLayout(HStackLayout(spacing: Theme.Space.m))
        return layout(content)
    }

    // MARK: Bottom

    private var bottomBar: some View {
        HStack(spacing: 0) {
            Button {
                close()
                onAccount()
            } label: {
                row(icon: "gearshape", tint: Theme.textSecondary, label: "Settings") { EmptyView() }
            }
            .buttonStyle(.rowPress(in: rowShape))
            if assistantOn {
                Button { appearance = true } label: {
                    Image(systemName: "paintpalette")
                        .frame(width: 44, height: 44)
                        .background(Theme.surface, in: Circle())
                }
                .foregroundStyle(Theme.textPrimary)
                .accessibilityLabel("Chat appearance")
            }
        }
    }
}
