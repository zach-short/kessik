import Observation
import SwiftUI

// Item 110: the Chat tab is one chat, and everything else the old Assistant page held is in the
// drawer. `ChatTabState` says which chat is on screen; `ChatList` holds the chats for the drawer;
// `ChatDrawer` is the Kessik Home drawer, shaped as a chat app's sidebar.

/// Which chat the Chat tab shows, and what is pushed over it. The chat on screen is always the
/// chat a send goes to: a send pops any page pushed over the chat and lands in `shown`.
struct ChatTabState: Equatable {
    /// The chat at the root of the Chat tab.
    var shown: ChatTarget
    /// Pages pushed over the chat (a card's page, Recently deleted).
    var path: [AssistantRoute] = []
    /// True once the person chose a chat or sent one, so the first load does not swap the chat.
    var touched = false
    /// Chats whose delete is on its way to the Mac. None of them can be on screen or take a send.
    private(set) var deleting: Set<Int> = []

    init(mac: UUID?) {
        shown = ChatTarget(convID: nil, mac: mac)
    }

    /// A new empty chat on the root (the pen).
    mutating func newChat(mac: UUID?) {
        shown = ChatTarget(convID: nil, mac: mac)
        path = []
        touched = true
    }

    /// Shows a chat from the drawer. The chat already on screen stays as it is, so a reply that is
    /// being written keeps its screen.
    mutating func open(conv: Int, mac: UUID?) {
        guard !deleting.contains(conv) else { return }
        path = []
        touched = true
        if shown.convID == conv, shown.mac == mac { return }
        shown = ChatTarget(convID: conv, mac: mac)
    }

    /// The first load found chats: the newest one opens, unless the person already chose or sent.
    mutating func openNewest(_ convs: [Assistant.Conversation], mac: UUID?) {
        guard !touched, shown.convID == nil,
              let newest = ChatList.recents(convs.filter { !deleting.contains($0.id) }, query: "").first else { return }
        shown = ChatTarget(convID: newest.id, mac: mac)
        touched = true
    }

    /// The new chat on screen got its id from the Mac with its first message. The screen stays.
    mutating func adopt(conv: Int, for instance: UUID) {
        guard shown.instance == instance else { return }
        shown.convID = conv
    }

    /// Where a send goes: the chat on screen. A page pushed over it closes, so the person sees the
    /// chat that takes the message. A chat of another Mac gives way to a new chat on the active Mac.
    mutating func aimSend(activeMac: UUID?) -> UUID {
        path = []
        touched = true
        let underDelete = shown.convID.map(deleting.contains) ?? false
        if underDelete || ChatOutbox.decide(top: shown, activeMac: activeMac) == .startNew {
            shown = ChatTarget(convID: nil, mac: activeMac)
        }
        return shown.instance
    }

    /// A delete starts: the chats leave the screen at once, before the Mac answers, so a send in
    /// that time goes to the new empty chat and never to a chat being deleted.
    mutating func beginDelete(_ ids: [Int], mac: UUID?) {
        deleting.formUnion(ids)
        removed(ids, mac: mac)
    }

    /// The Mac answered, with success or failure. After a failure the screen stays on the new chat.
    mutating func endDelete(_ ids: [Int]) {
        deleting.subtract(ids)
    }

    /// Chats were deleted. When the chat on screen is one of them, a new empty chat takes its place.
    mutating func removed(_ ids: [Int], mac: UUID?) {
        guard let conv = shown.convID, ids.contains(conv) else { return }
        shown = ChatTarget(convID: nil, mac: mac)
        path = []
    }
}

/// The small mark after a chat's title in the drawer.
enum ChatMark: Equatable {
    case none
    /// A reply is being written.
    case writing
    /// The chat changed since it was last on screen.
    case unread
}

/// The chats of the drawer, the status line and the actions the old Assistant page held. The shell
/// owns one, so the drawer and the Chat tab read the same chats and the same chat on screen.
@MainActor
@Observable
final class ChatList {
    var state = ChatTabState(mac: nil)
    var convs: [Assistant.Conversation] = []
    var health: Assistant.Health?
    var error: String?
    var loading = false
    /// nil until a sync was tried. false when the Sessions login was not open, so the repo list
    /// did not go to the assistant.
    var reposSent: Bool?
    var toast: String?
    /// Chats deleted by the last delete, kept so the toast can undo it.
    var undoIDs: [Int] = []
    /// Chats whose reply is being written, as the chat screen reports it.
    var writing: Set<Int> = []
    /// Set by the drawer's Send digest place; the drawer asks first.
    var confirmDigest = false
    /// Per Mac, the hash of the app list the mini holds, as this run last saw it (item 105).
    private(set) var surfaceHeld: [UUID: String] = [:]
    /// When each chat was last on screen, per Mac: the key is the Mac id and the chat id, so two
    /// Macs with the same chat numbers keep their own marks.
    private var seenAt: [String: Date]
    private let defaults: UserDefaults

    private static let seenStore = "chatSeenAt"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        seenAt = (defaults.dictionary(forKey: Self.seenStore) as? [String: Date]) ?? [:]
    }

    nonisolated static func seenKey(mac: UUID?, conv: Int) -> String { "\(mac?.uuidString ?? "none")/\(conv)" }

    /// The record for one Mac, by chat id.
    func seen(for mac: UUID?) -> [Int: Date] {
        let prefix = "\(mac?.uuidString ?? "none")/"
        var out: [Int: Date] = [:]
        for (key, date) in seenAt where key.hasPrefix(prefix) {
            if let id = Int(key.dropFirst(prefix.count)) { out[id] = date }
        }
        return out
    }

    /// The chat was on screen now: when it loads, after a send, when a reply ends and when it
    /// leaves the screen. Its own messages then never show a dot.
    func noteSeen(conv: Int, mac: UUID?, at now: Date = .now) {
        seenAt[Self.seenKey(mac: mac, conv: conv)] = now
        save()
    }

    private func save() { defaults.set(seenAt, forKey: Self.seenStore) }

    // MARK: Rules

    /// The chats newest first, filtered by title (case and accents ignored) when a search is typed.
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

    /// Select all and Select none act on the rows on screen only, so a search never lets Delete
    /// reach a chat the person cannot see.
    nonisolated static func toggleAll(_ selection: Set<Int>, visible: [Assistant.Conversation]) -> Set<Int> {
        allSelected(selection, visible: visible) ? [] : Set(visible.map(\.id))
    }

    nonisolated static func allSelected(_ selection: Set<Int>, visible: [Assistant.Conversation]) -> Bool {
        let ids = Set(visible.map(\.id))
        return !ids.isEmpty && selection.isSuperset(of: ids)
    }

    nonisolated static func title(of conv: Assistant.Conversation) -> String { conv.title.isEmpty ? "Chat" : conv.title }

    /// A chat with a reply being written shows a spinner. A chat that changed after it was last on
    /// screen shows a dot, unless it is on screen now. A chat never seen on this Mac counts as
    /// changed only once the phone has a record for the Mac, so a first install shows no dots.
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

    /// After a load: the first time for a Mac every chat counts as seen; then the chat on screen.
    func noteLoaded(mac: UUID?, now: Date = .now) {
        if seen(for: mac).isEmpty {
            for conv in convs { seenAt[Self.seenKey(mac: mac, conv: conv.id)] = now }
            save()
        } else if let id = state.shown.convID {
            noteSeen(conv: id, mac: mac, at: now)
        }
    }

    func setWriting(_ conv: Int, _ on: Bool) {
        if on { writing.insert(conv) } else { writing.remove(conv) }
    }

    // MARK: Status

    func statusColor(_ assistant: AssistantLink) -> Color {
        switch assistant.state {
        case .connected: health.map { $0.primaryModel ? Theme.online : Theme.warning } ?? Theme.online
        case .failed: Theme.warning
        default: Theme.offline
        }
    }

    func statusText(_ assistant: AssistantLink, hasMac: Bool) -> String {
        if !hasMac { return "Add your Mac in Settings" }
        switch assistant.state {
        case .failed: return "Cannot reach the assistant"
        case .connecting: return "Connecting…"
        default:
            guard let health else { return "Your assistant" }
            return health.primaryModel ? "Mini online · local model ready" : "Mini online · model is loading"
        }
    }

    // MARK: Requests

    /// Reads the chats and the health. The first load opens the newest chat.
    func refresh(mac: Host?, assistant: AssistantLink, link: MacLink, user: String) async {
        guard let mac else {
            convs = []
            return
        }
        loading = true
        defer { loading = false }
        await syncRepos(mac: mac, assistant: assistant, link: link, user: user)
        await syncSurface(mac: mac, assistant: assistant, user: user,
                          remote: UserDefaults.standard.bool(forKey: SettingsKey.remoteEnabled))
        do {
            convs = try await assistant.call(AssistantReply.Convs.self, to: mac, user: user, "convs").convs
            health = try? await assistant.call(AssistantReply.HealthReply.self, to: mac, user: user, "health").health
            error = nil
            state.openNewest(convs, mac: mac.id)
            noteLoaded(mac: mac.id)
        } catch {
            self.error = SSHSession.message(for: error, host: AssistantLink.host(for: mac, user: user))
        }
    }

    /// Sends the repo list from the admin login, so the assistant knows names and folders but never
    /// reads the admin home itself. When the Mac needs a typed password, `reposSent` becomes false
    /// and the drawer says so.
    func syncRepos(mac: Host, assistant: AssistantLink, link: MacLink, user: String) async {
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

    /// Sends the app list (`AgentSurface`) when the mini holds another one: once per run and Mac
    /// while the list stays the same, and again after it changes (the Remote switch). `ping` says
    /// which hash the mini holds. A mini without the verb refuses, and nothing else changes.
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

    /// What `send` said the mini holds. When it is not this phone's list (the mini was reset or
    /// lost it), the cache for that Mac is dropped and the list goes once more. One check per send,
    /// so there is no loop.
    func noteSurface(_ held: String?, mac: Host, assistant: AssistantLink, user: String, remote: Bool) async {
        guard Self.needsResend(held: held, ours: AgentSurface.manifest(remote: remote).hash) else { return }
        surfaceHeld[mac.id] = nil
        await syncSurface(mac: mac, assistant: assistant, user: user, remote: remote)
    }

    /// True when the hash the mini reports is not the phone's own.
    nonisolated static func needsResend(held: String?, ours: String) -> Bool { held != ours }

    /// Removes the chats from the list at once, then tells the Mac. A failure puts them back. The
    /// chat on screen, when deleted, gives way to a new empty chat.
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

    /// The chat on screen deleted itself (its More menu): drop it from the list and show a new chat.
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

/// The short line that says a delete or the digest is done, with Undo after a delete.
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
                    .foregroundStyle(Theme.accent)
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

/// The Kessik Home drawer, shaped as a chat app's sidebar: the name and the status button at the
/// top, a short group of places (the less used ones under More), Recents (the chats, newest first,
/// with Recently deleted at the end), and a bar fixed at the bottom with the account button, a
/// search of the chat titles and the pen. It moves as `Drawer` does and uses its measures.
struct ChatDrawer: View {
    @Environment(AppStore.self) private var store
    @Environment(MacLink.self) private var link
    @Environment(AssistantLink.self) private var assistant
    @Environment(ChatList.self) private var chats
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(SettingsKey.assistantUser) private var user = "agent"

    @Binding var isOpen: Bool
    @Binding var progress: CGFloat
    var title: String
    var places: [ShellPlace]
    var assistantOn: Bool
    /// False on a pushed page, where the left edge belongs to the swipe to go back.
    var edgeSwipe: Bool
    var onPlace: (ShellPlace) -> Void
    /// Shows the Chat tab, after the drawer changed what it holds.
    var onShowChat: () -> Void
    var onAccount: () -> Void

    @State private var live: CGFloat?
    @State private var query = ""
    @State private var moreOpen = false
    @State private var selecting = false
    @State private var selection = Set<Int>()
    @FocusState private var searchFocused: Bool
    @AccessibilityFocusState private var titleFocused: Bool

    private typealias Measure = Drawer<ShellPlace, EmptyView>

    private var settle: Animation { reduceMotion ? Theme.Motion.fade : Theme.Motion.settle }
    private var shown: CGFloat { live ?? (isOpen ? 1 : 0) }

    private var primaryPlaces: [ShellPlace] { places.filter { !$0.folded } }
    private var foldedPlaces: [ShellPlace] { places.filter(\.folded) }
    private var recents: [Assistant.Conversation] { ChatList.recents(chats.convs, query: query) }

    var body: some View {
        GeometryReader { proxy in
            let width = Measure.width(in: proxy.size.width)
            let visible = shown > 0
            ZStack(alignment: .leading) {
                Theme.scrim
                    .ignoresSafeArea()
                    .opacity(shown)
                    .allowsHitTesting(visible)
                    .onTapGesture { close() }
                    .gesture(drag(start: 1, width: width))
                    .accessibilityLabel("Close the menu")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { close() }
                    .accessibilityHidden(!isOpen)
                panel
                    .frame(width: width)
                    .frame(maxHeight: .infinity)
                    .background {
                        let shape = UnevenRoundedRectangle(bottomTrailingRadius: Theme.Radius.sheet,
                                                           topTrailingRadius: Theme.Radius.sheet,
                                                           style: .continuous)
                        shape.fill(Theme.background)
                            .overlay(shape.fill(Theme.surface))
                            .shadow(color: .black.opacity(0.35 * shown), radius: 24, x: 8)
                            .ignoresSafeArea()
                    }
                    .offset(x: -width * (1 - shown))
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
            .onChange(of: shown) { _, now in
                if live != nil { progress = now }
            }
            .onChange(of: isOpen) { _, now in
                withAnimation(settle) { progress = now ? 1 : 0 }
                guard now else {
                    searchFocused = false
                    selecting = false
                    selection = []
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
                    progress = open ? 1 : 0
                }
            }
    }

    // MARK: Panel

    private var panel: some View {
        VStack(spacing: 0) {
            header
                .padding(.horizontal, Theme.Space.l)
                .padding(.top, Theme.Space.s)
                .padding(.bottom, Theme.Space.m)
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.l) {
                    placeGroup
                    if assistantOn { recentsSection }
                }
                .padding(.horizontal, Theme.Space.l)
                .padding(.bottom, Theme.Space.l)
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
            bottomBar
                .padding(.horizontal, Theme.Space.l)
                .padding(.vertical, Theme.Space.s)
        }
    }

    /// The name as a large title, the status line under it, and the round status button, which
    /// opens Server health.
    private var header: some View {
        HStack(alignment: .top, spacing: Theme.Space.m) {
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                Text(title)
                    .font(.appLargeTitle)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($titleFocused)
                if assistantOn { statusLine }
            }
            Spacer(minLength: Theme.Space.s)
            if assistantOn {
                FloatingButton(accessibilityLabel: "Server health, \(chats.statusText(assistant, hasMac: store.activeMac != nil))") {
                    close()
                    onPlace(.health)
                } label: {
                    Circle()
                        .fill(chats.statusColor(assistant))
                        .frame(width: 12, height: 12)
                }
            }
        }
    }

    @ViewBuilder
    private var statusLine: some View {
        if let error = chats.error {
            Text(verbatim: error)
                .font(.appFootnote)
                .foregroundStyle(Theme.warning)
                .lineLimit(2)
        } else {
            HStack(spacing: Theme.Space.s) {
                Text(chats.statusText(assistant, hasMac: store.activeMac != nil))
                    .font(.appFootnote)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                if chats.loading { ProgressView().controlSize(.mini).tint(Theme.textSecondary) }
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
            }
            .buttonStyle(.plain)
        }
    }

    /// The places: the often used ones, then More with the rest.
    private var placeGroup: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(primaryPlaces) { place in placeRow(place) }
            if !foldedPlaces.isEmpty {
                Button {
                    withAnimation(Theme.Motion.quick) { moreOpen.toggle() }
                } label: {
                    row(icon: "ellipsis.circle", label: "More") {
                        Image(systemName: "chevron.down")
                            .font(.appCaption.weight(.semibold))
                            .foregroundStyle(Theme.textTertiary)
                            .rotationEffect(.degrees(moreOpen ? 0 : -90))
                    }
                }
                .buttonStyle(.rowPress(in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)))
                .accessibilityLabel("More")
                .accessibilityValue(moreOpen ? "Open" : "Closed")
                if moreOpen {
                    ForEach(foldedPlaces) { place in placeRow(place) }
                }
            }
        }
    }

    private func placeRow(_ place: ShellPlace) -> some View {
        Button {
            close()
            onPlace(place)
        } label: {
            row(icon: place.symbol, label: place.title) { EmptyView() }
        }
        .buttonStyle(.rowPress(in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)))
        .accessibilityLabel(place.title)
    }

    private func row<Trailing: View>(icon: String, label: String, @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(spacing: Theme.Space.m) {
            Image(systemName: icon)
                .font(.appBody.weight(.semibold))
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 28)
                .accessibilityHidden(true)
            Text(label)
                .font(.appBody)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
            Spacer(minLength: Theme.Space.s)
            trailing()
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    // MARK: Recents

    private var recentsSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                SectionLabel(selecting ? (selection.isEmpty ? "Select chats" : "\(selection.count) selected") : "Recents")
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if !chats.convs.isEmpty {
                    Button(selecting ? "Done" : "Select") {
                        withAnimation(Theme.Motion.quick) {
                            selecting.toggle()
                            selection = []
                        }
                    }
                    .font(.appFootnote.weight(.semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(minHeight: 44)
                    .buttonStyle(.plain)
                }
            }
            if recents.isEmpty {
                Text(emptyText)
                    .font(.appFootnote)
                    .foregroundStyle(Theme.textTertiary)
                    .padding(.vertical, Theme.Space.s)
            } else {
                ForEach(recents) { conv in chatRow(conv) }
            }
            if !selecting {
                // The row reads its title and icon from the registry entry the agent names too.
                let deleted = AssistantRoute.Page.deleted.agentSource.ownEntry
                Button {
                    chats.state.path = [.deleted]
                    close()
                    onShowChat()
                } label: {
                    row(icon: deleted?.symbol ?? "trash", label: deleted?.title ?? "Recently deleted") { EmptyView() }
                }
                .buttonStyle(.rowPress(in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)))
                .padding(.top, Theme.Space.s)
            }
        }
    }

    private var emptyText: String {
        if store.activeMac == nil { return "Add your Mac in Settings to see your chats." }
        if chats.loading { return "Loading…" }
        if !query.isEmpty { return "No chat has that title." }
        return "No chats yet. Tap the pen to start one."
    }

    private func chatRow(_ conv: Assistant.Conversation) -> some View {
        let isShown = conv.id == chats.state.shown.convID
        let picked = selection.contains(conv.id)
        let mark = chats.mark(for: conv)
        return Button {
            if selecting {
                if picked { selection.remove(conv.id) } else { selection.insert(conv.id) }
            } else {
                chats.state.open(conv: conv.id, mac: store.activeMac?.id)
                close()
                onShowChat()
            }
        } label: {
            HStack(spacing: Theme.Space.m) {
                if selecting {
                    Image(systemName: picked ? "checkmark.circle.fill" : "circle")
                        .font(.appBody)
                        .foregroundStyle(picked ? Theme.accent : Theme.textTertiary)
                        .accessibilityHidden(true)
                }
                Text(ChatList.title(of: conv))
                    .font(.appBody)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: Theme.Space.s)
                switch mark {
                case .writing: ProgressView().controlSize(.small).tint(Theme.textSecondary)
                case .unread: Circle().fill(Theme.accent).frame(width: 8, height: 8)
                case .none: EmptyView()
                }
            }
            .padding(.horizontal, Theme.Space.s)
            .frame(minHeight: 44)
            .background(isShown && !selecting ? Theme.surfaceRaised : Color.clear,
                        in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.rowPress(in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)))
        .contextMenu {
            Button("Delete chat", systemImage: "trash", role: .destructive) { delete([conv.id]) }
        }
        .accessibilityLabel(ChatList.title(of: conv))
        .accessibilityValue(accessibilityValue(mark: mark, shown: isShown, picked: picked))
        .accessibilityAction(named: "Delete chat") { delete([conv.id]) }
    }

    private func accessibilityValue(mark: ChatMark, shown: Bool, picked: Bool) -> String {
        var parts: [String] = []
        if selecting { parts.append(picked ? "Selected" : "Not selected") }
        if shown { parts.append("On screen") }
        switch mark {
        case .writing: parts.append("Reply being written")
        case .unread: parts.append("New messages")
        case .none: break
        }
        return parts.joined(separator: ", ")
    }

    private func delete(_ ids: [Int]) {
        Task { await chats.delete(ids, mac: store.activeMac, assistant: assistant, user: user) }
    }

    // MARK: Bottom bar

    /// Fixed at the bottom: the account button, the search of chat titles and the pen. While
    /// selecting, Select all and Delete take the bar.
    @ViewBuilder
    private var bottomBar: some View {
        if selecting {
            HStack {
                Button(ChatList.allSelected(selection, visible: recents) ? "Select none" : "Select all") {
                    selection = ChatList.toggleAll(selection, visible: recents)
                }
                .foregroundStyle(Theme.accent)
                Spacer()
                Button("Delete", role: .destructive) {
                    // Only rows still on screen: a search typed after a pick hides some.
                    let ids = Array(selection.intersection(recents.map(\.id)))
                    withAnimation { selecting = false; selection = [] }
                    delete(ids)
                }
                .foregroundStyle(selection.isEmpty ? Theme.textTertiary : Theme.danger)
                .disabled(selection.isEmpty)
            }
            .font(.appSubheadline.weight(.semibold))
            .frame(minHeight: 44)
        } else {
            HStack(spacing: Theme.Space.s) {
                FloatingButton(systemImage: "person.crop.circle", accessibilityLabel: "Settings") {
                    close()
                    onAccount()
                }
                if assistantOn {
                    searchField
                    FloatingButton(systemImage: "square.and.pencil", accessibilityLabel: "New chat") {
                        chats.state.newChat(mac: store.activeMac?.id)
                        close()
                        onShowChat()
                    }
                } else {
                    Spacer()
                }
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: Theme.Space.s) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Theme.textTertiary)
                .accessibilityHidden(true)
            TextField("Search", text: $query)
                .font(.appBody)
                .foregroundStyle(Theme.textPrimary)
                .submitLabel(.search)
                .focused($searchFocused)
                .autocorrectionDisabled()
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.textTertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear the search")
            }
        }
        .padding(.horizontal, Theme.Space.m)
        .frame(minHeight: FloatingButtonMetrics.diameter)
        .floatingSurface(in: Capsule())
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Search chats")
    }
}
