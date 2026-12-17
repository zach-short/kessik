import Combine
import SwiftUI

// The floating shell (design 5.1, answer 1, item 60). Round top buttons, the tab bar and a
// drawer, drawn over the pages with the parts of item 59. iOS 26 and later use the system tab
// bar (items 81 and 82); iOS 17 and 18 keep the floating `PillTabBar`.
//
// Item 84: the top buttons are one layer over the pages, so content scrolls under them and fades
// at the top edge. A tab change moves (fade and a small scale), the bottom bar follows the
// keyboard's own curve, and the shell sheets use system detents and a Close button.
//
// Item 96: on iOS 26 `SystemTabShell` holds the pages, and each tab's page carries the top layer
// and the chat box. The top layer gives every navigation stack its room under the buttons.

/// The tabs of the pill bar, per edition.
///
/// - Kessik Home: Chat and Tasks share a switch in the header or an optional tab bar.
/// - Kessik: Chat, Sessions and Remote (the owner's call of item 60). Remote shows only while
///   Settings turns it on. Chat is the agent chat of item 75 (AgentChatView), which shows a
///   setup card until an agent passes the capability check.
enum ShellTab: String, CaseIterable, Identifiable {
    #if KESSIK_HOME
    case chat, tasks
    #else
    case chat, sessions, remote
    #endif

    var id: String { rawValue }

    var title: String {
        switch self {
        case .chat: "Chat"
        #if KESSIK_HOME
        case .tasks: "Tasks"
        #else
        case .sessions: "Sessions"
        case .remote: "Remote"
        #endif
        }
    }

    var symbol: String {
        switch self {
        case .chat: "bubble.left.and.text.bubble.right"
        #if KESSIK_HOME
        case .tasks: "checklist"
        #else
        case .sessions: "terminal"
        case .remote: "av.remote"
        #endif
        }
    }

    /// The tab the app opens on. The public edition opens on Sessions, so a fresh install looks
    /// as it did before the new shell; its Chat shows a setup card until an agent is added.
    static var start: ShellTab {
        #if KESSIK_HOME
        .chat
        #else
        .sessions
        #endif
    }

    var showsComposer: Bool { self == .chat }

    /// Whether the shell itself draws the chat box (Kessik Home), rather than the Chat page.
    static var shellOwnsComposer: Bool {
        #if KESSIK_HOME
        true
        #else
        false
        #endif
    }

    /// Whether this tab's page can push a page of its own. The drawer's edge swipe stays off on a
    /// tab that can push until the page reports that it is at its root (`shellPagePushed`), so the
    /// left edge keeps its swipe to go back.
    var pushesPages: Bool {
        switch self {
        #if KESSIK_HOME
        case .chat, .tasks: true
        #else
        case .chat, .sessions, .remote: false
        #endif
        }
    }

    /// The tabs to show. Remote is a tab only in the public edition, and only while it is on.
    static func visible(remote: Bool) -> [ShellTab] {
        #if KESSIK_HOME
        allCases
        #else
        allCases.filter { $0 != .remote || remote }
        #endif
    }
}

/// The places in the drawer that are not tabs. Item 63 adds the Channels section above them.
/// Kessik Home (item 110): the places the old Assistant page held are here, and Send digest is an
/// action. Tasks has its own tab.
enum ShellPlace: String, CaseIterable, Identifiable {
    #if KESSIK_HOME
    case remote, drafts, aboutMe, health, sessions, digest
    #else
    case macs, archived, guides
    #endif

    var id: String { rawValue }

    var title: String {
        switch self {
        #if KESSIK_HOME
        case .sessions: "Sessions"
        case .remote: "Remote"
        case .drafts: "Shadow drafts"
        case .aboutMe: "About me"
        case .health: "Server health"
        case .digest: "Send digest"
        #else
        case .archived: "Archived sessions"
        case .macs: "Macs"
        case .guides: "Guides"
        #endif
        }
    }

    var symbol: String {
        switch self {
        #if KESSIK_HOME
        case .sessions: "terminal"
        case .remote: "av.remote"
        case .drafts: "envelope.open"
        case .aboutMe: "person.text.rectangle"
        case .health: "waveform.path.ecg"
        case .digest: "paperplane"
        #else
        case .archived: "archivebox"
        case .macs: "laptopcomputer"
        case .guides: "book"
        #endif
        }
    }

    /// The places to show. In Kessik Home, Remote needs its Settings switch and the assistant
    /// places need the assistant switch. The public edition shows all three.
    static func visible(remote: Bool, assistant: Bool) -> [ShellPlace] {
        #if KESSIK_HOME
        allCases.filter { place in
            switch place {
            case .remote: remote
            case .drafts, .aboutMe, .health, .digest: assistant
            case .sessions: true
            }
        }
        #else
        allCases
        #endif
    }

    /// The less used places, which the Kessik Home drawer folds under More so its place group
    /// stays short. The public drawer shows every place.
    var folded: Bool {
        switch self {
        #if KESSIK_HOME
        case .health, .remote, .digest: true
        case .drafts, .aboutMe, .sessions: false
        #else
        case .macs, .archived, .guides: false
        #endif
        }
    }
}

/// Where the shell sends the parts that later rows replace. Each later row changes one line.
/// The Kessik Home routes are not compiled into the public edition.
enum ShellRoute: Equatable {
    #if KESSIK_HOME
    case tasksList
    case sessionsSheet
    case macMenu
    case capabilities
    #endif
    case connectionDetail

    #if KESSIK_HOME
    static let tasks = ShellRoute.tasksList
    /// The optional shortcut opens the same Sessions page as the drawer.
    static let sessionsButton = ShellRoute.sessionsSheet
    /// The Macs button: today's Mac menu, until item 62 opens the Computers part.
    static let macsButton = ShellRoute.sessionsSheet
    /// The middle status button: "What the assistant can do" (item 71).
    static let statusButton = ShellRoute.capabilities
    #else
    /// The middle status button: the connection detail.
    static let statusButton = ShellRoute.connectionDetail
    #endif

    /// The sheet that a button with this route opens. `nil` for a tab page or a menu, which the
    /// shell draws in place.
    var opens: ShellSheet? {
        switch self {
        case .connectionDetail: .connection
        #if KESSIK_HOME
        case .sessionsSheet: .sessions
        case .capabilities: .capabilities
        case .tasksList, .macMenu: nil
        #endif
        }
    }
}

/// The sheets the shell opens.
enum ShellSheet: String, CaseIterable, Identifiable {
    case sessions, settings, remote, connection, macs, guides, quickConnect
    #if KESSIK_HOME
    case drafts, aboutMe, health, capabilities
    #endif

    var id: String { rawValue }

    var fullPage: Bool {
        #if KESSIK_HOME
        switch self {
        case .remote, .aboutMe, .drafts, .health, .capabilities, .settings, .sessions, .macs, .guides: true
        case .quickConnect, .connection: false
        }
        #else
        false
        #endif
    }

    /// The heights the sheet stops at (item 84, finding T6). Sessions opens half way and lets the
    /// page behind take touches; Health and Connection open short; the rest open full height.
    /// Quick connect keeps the detents of its own view.
    var detents: Set<PresentationDetent> {
        switch self {
        case .sessions: [.medium, .large]
        case .connection: [.height(320), .large]
        case .quickConnect: [.medium, .large]
        #if KESSIK_HOME
        case .health: [.height(320), .large]
        #endif
        default: [.large]
        }
    }

    /// Every sheet shows the system drag indicator: a swipe down closes it, and no sheet has a
    /// Done or Close button (the owner's feedback, 2026-12-10).
    var dragIndicator: Visibility { .visible }

    /// Whether the page behind takes touches while the sheet is at its medium height.
    var allowsBackgroundInteraction: Bool { self == .sessions }

    /// Whether the shell draws the sheet's navigation bar, with its title and the Close button.
    /// The other sheets own a `NavigationStack` (Settings, Sessions, Capabilities, Health) or a
    /// sheet layout (Connection, Quick connect) of their own.
    var shellOwnsNavigation: Bool {
        switch self {
        case .remote, .macs, .guides: true
        #if KESSIK_HOME
        case .drafts, .aboutMe: true
        #endif
        default: false
        }
    }
}

/// What a link to an old place opens in the new shell: a tab or a sheet.
enum ShellDestination: Equatable {
    case tab(ShellTab)
    case sheet(ShellSheet)
    #if KESSIK_HOME
    /// Send digest: the drawer asks first, then sends.
    case confirmDigest
    #endif

    /// Every old route (`showTab` from Guides, Remote and the Assistant) still lands on its place.
    static func of(_ place: AppTab, remoteOn: Bool) -> ShellDestination {
        switch place {
        case .settings: return .sheet(.settings)
        #if KESSIK_HOME
        case .sessions: return .sheet(.sessions)
        case .remote: return .sheet(.remote)
        case .assistant: return .tab(.chat)
        #else
        case .sessions: return .tab(.sessions)
        case .remote: return remoteOn ? .tab(.remote) : .sheet(.settings)
        #endif
        }
    }

    /// What a drawer place opens.
    static func of(_ place: ShellPlace) -> ShellDestination {
        switch place {
        #if KESSIK_HOME
        // All sessions one level down (item 95): the Sessions sheet, with Archived inside it.
        case .sessions: return .sheet(ShellRoute.sessionsSheet.opens ?? .sessions)
        case .remote: return .sheet(.remote)
        case .drafts: return .sheet(.drafts)
        case .aboutMe: return .sheet(.aboutMe)
        case .health: return .sheet(.health)
        case .digest: return .confirmDigest
        #else
        // The archived list is inside the Sessions screen until item 62.
        case .archived: return of(.sessions, remoteOn: false)
        case .macs: return .sheet(.macs)
        case .guides: return .sheet(.guides)
        #endif
        }
    }
}

// MARK: - Agent surface (item 105)

// Each shell type describes itself to the agent here, in an exhaustive switch: a new tab, place
// or sheet does not compile without an entry or the id of the entry that covers it.

extension ShellTab {
    var agentSource: AgentSurfaceSource {
        switch self {
        #if KESSIK_HOME
        case .chat:
            .entry(.place("chat", "Chat", "The chat with the assistant, on the chat on screen",
                          symbol: symbol, path: "Chat", target: .tab(.chat)))
        case .tasks:
            .entry(.place("tasks", "Tasks", "The task list", symbol: symbol, path: "Tasks", target: .tab(.tasks)))
        #else
        case .chat:
            .entry(.place("chat", "Chat", "The agent chat", symbol: symbol, path: "Chat", target: .tab(.chat)))
        case .sessions:
            .entry(.place("sessions", "Sessions", "Terminal sessions on your Macs, with archived sessions",
                          symbol: symbol, path: "Sessions", target: .tab(.sessions)))
        case .remote:
            .entry(.place("remote", "Remote", "Control the Mac with a remote pad. Shows only while the Remote switch is on",
                          symbol: symbol, path: "Remote", target: .tab(.remote), needsRemote: true))
        #endif
        }
    }
}

extension ShellPlace {
    var agentSource: AgentSurfaceSource {
        switch self {
        #if KESSIK_HOME
        case .remote:
            .entry(.place("remote", title, "Control the Mac with a remote pad. Shows only while the Remote switch is on",
                          symbol: symbol, path: "Menu > More > Remote", target: .place(self), needsRemote: true))
        case .drafts:
            .entry(.place("drafts", title, "Mail replies the assistant drafted for review. None of them is sent",
                          symbol: symbol, path: "Menu > Shadow drafts", target: .place(self)))
        case .aboutMe:
            .entry(.place("about-me", title, "The facts the assistant keeps about you",
                          symbol: symbol, path: "Menu > About me", target: .place(self)))
        case .health:
            .entry(.place("health", title, "The mini's health: the model, the jobs and the loops",
                          symbol: symbol, path: "Menu > More > Server health", target: .place(self)))
        case .sessions:
            .entry(.place("sessions", title, "Terminal sessions on your Macs, with archived sessions inside",
                          symbol: symbol, path: "Menu > Sessions", target: .place(self)))
        case .digest:
            // It sends: an action, which item 107's cards will draw. Not published before then.
            .entry(AgentSurfaceEntry(id: "digest", kind: .action, title: title,
                                     summary: "Sends the digest to Telegram, with counts only",
                                     safety: .act, symbol: symbol, path: "Menu > More > Send digest",
                                     target: .place(self)))
        #else
        case .macs:
            .entry(.place("macs", title, "Your Macs: add, edit and choose one",
                          symbol: symbol, path: "Menu > Macs", target: .place(self)))
        case .archived:
            .entry(.place("sessions.archived", title, "Sessions you archived",
                          symbol: symbol, path: "Menu > Archived sessions", target: .place(self)))
        case .guides:
            .entry(.place("guides", title, "Help: how-to guides for setup, keys, Claude and the terminal",
                          symbol: symbol, path: "Menu > Guides", target: .place(self)))
        #endif
        }
    }
}

extension ShellSheet {
    var agentSource: AgentSurfaceSource {
        switch self {
        case .sessions: .covered(by: "sessions")
        case .remote: .covered(by: "remote")
        case .settings:
            .entry(.place("settings", "Settings", "All settings: Macs, Appearance, Tabs, Security and About",
                          symbol: "gearshape", path: "Settings", target: .sheet(.settings)))
        case .connection:
            .entry(.place("connection", "Connection", "The connection to your Mac, and what to do when it fails",
                          symbol: "dot.radiowaves.left.and.right", path: "Status button", target: .sheet(.connection)))
        case .quickConnect:
            .entry(.place("quick-connect", "Use another Mac", "Connect to a Mac that is not saved",
                          symbol: "network", path: "Macs button > Use another Mac", target: .sheet(.quickConnect)))
        #if KESSIK_HOME
        case .macs:
            .entry(.place("macs", "Macs", "Your Macs: add, edit and choose one",
                          symbol: "laptopcomputer", path: "Macs button > Manage Macs", target: .sheet(.macs)))
        case .guides:
            .entry(.place("guides", "Guides", "Help: how-to guides for setup, keys, Claude and the terminal",
                          symbol: "book", path: "Settings > About > Guides", target: .sheet(.guides)))
        case .drafts: .covered(by: "drafts")
        case .aboutMe: .covered(by: "about-me")
        case .health: .covered(by: "health")
        case .capabilities:
            .entry(.place("capabilities", "What the assistant can do", "The parts of the assistant and what each may do",
                          symbol: "checklist", path: "Status button", target: .sheet(.capabilities)))
        #else
        case .macs: .covered(by: "macs")
        case .guides: .covered(by: "guides")
        #endif
        }
    }
}

/// Where the next Settings or Guides sheet starts. A reference, so the sheet's content reads the
/// value the router wrote in the same update: a plain `@State` value read there was still the old
/// one when the sheet was built (item 105).
final class ShellSheetStart {
    var settings: [SettingsPage] = []
    var setup: TabSetup?
    var guide: String?

    func clear() {
        settings = []
        setup = nil
        guide = nil
    }
}

/// The tint of the status button: the one shared connection state in three words.
enum ShellStatusTone: Equatable {
    case online, waitsForYou, offline

    init(_ status: ConnectionStatus) {
        switch status {
        case .connected: self = .online
        case .connecting, .needsLogin: self = .waitsForYou
        case .phoneOffline, .macNotAnswering: self = .offline
        }
    }

    var color: Color {
        switch self {
        case .online: Theme.online
        case .waitsForYou: Theme.warning
        case .offline: Theme.offline
        }
    }

    /// The state label (item 84, finding C1).
    var spoken: String {
        switch self {
        case .online: "Connected to your Mac"
        case .waitsForYou: "Needs you"
        case .offline: "Mac offline"
        }
    }

    /// The label of the centre button. Kessik Home names the agent, whose page it opens; the
    /// public edition names the connection. Both keep the connection state.
    static func centreLabel(_ status: ConnectionStatus) -> String {
        #if KESSIK_HOME
        "Kessik, \(spoken(status))"
        #else
        "Connection, \(spoken(status))"
        #endif
    }

    /// What VoiceOver reads on the status button: the connection in words. A login is named, so
    /// the owner knows what the Mac needs.
    static func spoken(_ status: ConnectionStatus) -> String {
        switch status {
        case .needsLogin: "Your Mac needs a login"
        case .connecting: "Connecting to your Mac"
        default: ShellStatusTone(status).spoken
        }
    }
}

/// What the always visible chrome holds, per edition. Item 95 makes Kessik Home chat-first: it
/// sets the two Kessik Home values to false and opens Sessions from a drawer place instead.
enum ShellChrome {
    #if KESSIK_HOME
    /// The round Sessions button beside the tab bar (iOS 17 and 18; the system bar has none).
    static let sessionsButton = false
    /// The Macs button in the top right capsule.
    static let macsButton = false
    #else
    static let sessionsButton = false
    static let macsButton = false
    #endif
}

/// How a tab change moves on iOS 17 and 18 (item 84, finding M1). iOS 26 and later use the system
/// tab bar, which moves on its own.
enum ShellTabMotion {
    /// The scale of a page that is not selected. Reduce Motion keeps every page at 1.
    static let hiddenScale: CGFloat = 0.985

    static func scale(selected: Bool, reduceMotion: Bool) -> CGFloat {
        selected || reduceMotion ? 1 : hiddenScale
    }

    static func opacity(selected: Bool) -> Double { selected ? 1 : 0 }

    static func animation(reduceMotion: Bool) -> Animation {
        reduceMotion ? Theme.Motion.fade : .snappy(duration: 0.22)
    }
}

/// The keyboard's own motion, read from its notification (item 84, finding N8), so the bottom bar
/// leaves and comes back with the keyboard and not a frame after it.
enum KeyboardMotion {
    /// The animation for a keyboard that moves for `duration` seconds with the `UIView`
    /// animation curve `curve`. The keyboard uses a private curve (7); a timing curve close to it
    /// stands in for it. Nil when the keyboard does not animate.
    static func animation(duration: Double, curve: Int?) -> Animation? {
        guard duration > 0 else { return nil }
        switch curve {
        case UIView.AnimationCurve.easeInOut.rawValue: return .easeInOut(duration: duration)
        case UIView.AnimationCurve.easeIn.rawValue: return .easeIn(duration: duration)
        case UIView.AnimationCurve.easeOut.rawValue: return .easeOut(duration: duration)
        case UIView.AnimationCurve.linear.rawValue: return .linear(duration: duration)
        default: return .timingCurve(0.38, 0.7, 0.125, 1, duration: duration)
        }
    }

    static func animation(_ note: Notification) -> Animation? {
        let info = note.userInfo
        let duration = (info?[UIResponder.keyboardAnimationDurationUserInfoKey] as? NSNumber)?.doubleValue ?? 0
        let curve = (info?[UIResponder.keyboardAnimationCurveUserInfoKey] as? NSNumber)?.intValue
        return animation(duration: duration, curve: curve)
    }
}

/// The app's shell: the pages of the tabs, the floating top and bottom chrome, the drawer and the
/// sheets for the places that are not tabs.
struct Shell: View {
    @Environment(AppStore.self) private var store
    @Environment(MacLink.self) private var link
    @Environment(ConnectionState.self) private var connection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var assistantEnabled: Bool
    var remoteEnabled: Bool
    /// True when any channel has unread messages: the menu button carries a dot. Item 63 brings
    /// the channels and passes this in.
    var unreadChannels = false

    @State private var tab = ShellTab.start
    /// Tabs opened once stay alive, so a tab keeps its scroll and navigation when the user comes back.
    @State private var opened: Set<ShellTab> = [ShellTab.start]
    @State private var drawerOpen = false
    #if !KESSIK_HOME
    @State private var drawerProgress: CGFloat = 0
    #endif
    /// Per tab, whether its page shows a pushed page, as the page reports it.
    @State private var pushed: [ShellTab: Bool] = [:]
    #if KESSIK_HOME
    /// The Tasks tab's stack path, owned by the shell so a push is read from the path (a cover
    /// over the page cannot fake one).
    @State private var workPath = NavigationPath()
    #endif
    @State private var sheet: ShellSheet?
    /// A sheet asked for while another one is open. It opens when the first one is gone.
    @State private var nextSheet: ShellSheet?
    /// Where an agent place card starts Settings and Guides (item 105). Cleared when the sheet closes.
    @State private var start = ShellSheetStart()  // one object for the life of the shell
    @State private var keyboardShown = false
    /// iOS 26: a tap on the resting chat box swaps it for the focused box in the same place (same
    /// draft, so no text is lost).
    @State private var typing = false
    @State private var typingFocus = false
    /// A plain shell from the Mac menu, and the host typed in Use another Mac.
    @State private var shellHost: Host?
    @State private var quickHost: Host?
    #if KESSIK_HOME
    /// The one chat box of Kessik Home and the message it hands to the open chat.
    @State private var outbox = ChatOutbox()
    /// The chats of the drawer and the chat the Chat tab shows (item 110).
    @State private var chats = ChatList()
    @State private var profiles = ChatProfiles()
    @State private var completions = CompletionTracker()
    /// The tasks that need input: the Tasks tab's badge (item 131).
    @State private var tasksWaiting = 0
    @AppStorage(SettingsKey.pinSessions) private var pinSessions = false
    @AppStorage(SettingsKey.chatTabs) private var chatTabs = false
    @State private var showsHome = TideFocus.startsAtHome
    /// What Home shows, kept across reads (item 189).
    @State private var feed = HomeFeed()
    private var account: AssistantListAccount { AssistantListAccount(store.activeMac, assistantUser) }
    private var atHome: Bool {
        showsHome && tab == .chat && assistantEnabled && chats.state.path.isEmpty && outbox.pending == nil
    }
    @Environment(AssistantLink.self) private var assistant
    @Environment(DeskStore.self) private var desk
    @AppStorage(SettingsKey.assistantUser) private var assistantUser = "agent"
    @Environment(\.scenePhase) private var scenePhase
    #endif

    private var tabs: [ShellTab] { ShellTab.visible(remote: remoteEnabled) }

    /// True while the page asks for the bottom of the screen (`ShellBottomBarsHidden`), iOS 17 and 18.
    @State private var bottomHidden = false
    /// Last measured top of the chat box. Keep it through tab changes.
    @State private var composerTop: CGFloat?

    /// True when the selected tab shows its root page. A tab that can push and has not reported
    /// counts as pushed, so the left edge keeps its swipe to go back.
    private var isRootPage: Bool { !(pushed[tab] ?? tab.pushesPages) }

    /// On iOS 26 and later the tabs are the system tab bar (item 82); before that, `PillTabBar`.
    private var usesSystemTabBar: Bool {
        if #available(iOS 26.0, *) { true } else { false }
    }

    #if KESSIK_HOME
    private var showsComposer: Bool { assistantEnabled && tab.showsComposer && !outbox.boxHidden }
    #endif

    /// Keep both roots in the same navigation mode. The public app always uses tabs.
    private var headerNavigation: Bool {
        #if KESSIK_HOME
        assistantEnabled && !chatTabs
        #else
        false
        #endif
    }

    /// The pages of the tabs. iOS 26 and later: `SystemTabShell`, the system tab bar with each
    /// page carrying the round buttons and the chat box itself (item 96). Before that: the pages
    /// stacked under one top layer, with `PillTabBar` in the bottom layer.
    @ViewBuilder
    private var pages: some View {
        if #available(iOS 26.0, *) {
            SystemTabShell(tabs: tabs, selection: $tab, onChatReselected: returnToLatestChat, onSessions: sessionsCorner, composerOnly: headerNavigation) { item in
                scrollingPage(item)
            } topBar: {
                topBar
            } composer: { down in
                #if KESSIK_HOME
                if showsComposer { tabComposer(drop: down) }
                else { pinnedTaskSessions }
                #endif
            } tabStrip: { selection in
                #if KESSIK_HOME
                if assistantEnabled {
                    rootNavigation(compact: false, selection: selection)
                } else {
                    PillTabBar(tabs: pillTabs, selection: selection, bottomGap: Theme.Space.xs, fills: true)
                }
                #else
                PillTabBar(tabs: pillTabs, selection: selection, bottomGap: Theme.Space.xs, fills: true)
                #endif
            } badge: { item in
                badgeCount(item)
            }
        } else {
            ZStack {
                ForEach(tabs) { item in
                    if opened.contains(item) {
                        scrollingPage(item)
                            .opacity(ShellTabMotion.opacity(selected: item == tab))
                            .scaleEffect(ShellTabMotion.scale(selected: item == tab, reduceMotion: reduceMotion))
                            .allowsHitTesting(item == tab)
                            .accessibilityHidden(item != tab)
                    }
                }
            }
            .animation(ShellTabMotion.animation(reduceMotion: reduceMotion), value: tab)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // One top layer: the round buttons float over the pages, which scroll under them and
            // fade at the top edge (item 84, finding L1). The pages sit in this view's own safe
            // area, so each one starts below the buttons.
            // A pushed page shows only its back button: no round buttons and no bottom bars.
            .modifier(ShellTopLayer(hidden: pushed[tab] == true) { topBar })
            // The bar steps aside while the keyboard is up. In Kessik Home the chat box stays and
            // rides the keyboard; it steps aside only on a page pushed from Chat that has its own
            // text field (Drafts, About me), so two fields never stack.
            .onPreferenceChange(ShellBottomBarsHidden.self) { hidden in withAnimation { bottomHidden = hidden } }
            .modifier(ShellBottomLayer { if !bottomHidden && pushed[tab] != true { bottomLayer } })
        }
    }

    /// A page with the shell's scroll settings. They go on the page only, never on the top and
    /// bottom layers, so the chat box's own text field keeps its own scrolling (item 96 audit).
    private func scrollingPage(_ item: ShellTab) -> some View {
        trackedPage(item)
            .contentMargins(.bottom, ShellTab.shellOwnsComposer && item == .chat ? 0 : Theme.Space.xl, for: .scrollContent)
            .scrollDismissesKeyboard(.interactively)
            .environment(\.shellComposerTop, composerTop)
    }

    var body: some View {
        pages
            #if KESSIK_HOME
            .accessibilityHidden(atHome)
            .allowsHitTesting(!atHome)
            .animation(nil, value: atHome)
            .overlay {
                if atHome {
                    TideHome(feed: feed.account == account ? feed : HomeFeed(account: account),
                             header: { topBar },
                             footer: { if !headerNavigation { homeBottomBar } },
                             openChat: { focus in
                                 showsHome = false
                                 if focus { focusChatComposer() }
                             }, tasks: showHomeTasks, settings: { present(.settings) },
                             openDigest: { feed.digestOpened = true; showHomeTasks(nil) })
                        .id(account)
                        .transition(.opacity)
                }
            }
            .animation(reduceMotion ? Theme.Motion.fade : .easeInOut(duration: 0.28), value: atHome)
            .onChange(of: outbox.pending) { _, pending in
                if pending != nil { showsHome = false }
            }
            // The composer and messages share this space. Only the sidebar moves.
            .coordinateSpace(name: "KessikPage")
            #else
            .scaleEffect(Drawer<ShellPlace, EmptyView>.pageScale(progress: drawerProgress, reduceMotion: reduceMotion),
                         anchor: .trailing)
            #endif
            .background(Theme.background.ignoresSafeArea())
            .overlay {
                // The drawer passes touches through itself while it is closed, except the edge strip.
                #if KESSIK_HOME
                ChatDrawer(isOpen: $drawerOpen, title: profiles.name(nil),
                           places: ShellPlace.visible(remote: remoteEnabled, assistant: assistantEnabled),
                           assistantOn: assistantEnabled, edgeSwipe: isRootPage,
                           atHome: atHome, tab: tab, waitingCount: tasksWaiting, onHome: showHome,
                           onPlace: { open(ShellDestination.of($0)) },
                           onShowChat: { showsHome = false; open(.tab(.chat)) },
                           onAccount: { present(.settings) })
                #else
                Drawer(isOpen: $drawerOpen, places: places, edgeSwipe: isRootPage, progress: $drawerProgress) {
                    open(ShellDestination.of($0))
                }
                #endif
            }
            .fullScreenCover(item: presentation(page: true), onDismiss: sheetClosed) { item in
                sheetContent(item)
                    .environment(\.pageBack, { sheet = nil })
            }
            .sheet(item: presentation(page: false), onDismiss: sheetClosed) { item in
                sheetContent(item)
                    .modifier(ShellSheetPresentation(sheet: item) { sheet = nil })
            }
            .fullScreenCover(item: $shellHost) { host in TerminalScreen(host: host) }
            #if DEBUG && targetEnvironment(simulator)
            .onChange(of: sheet, initial: true) { _, now in DebugState.shared.sheet = now?.rawValue }
            #endif
            .environment(\.showTab) { open(ShellDestination.of($0, remoteOn: remoteEnabled)) }
            .environment(\.openAgentTarget) { go($0) }
            .agentIntentRouting { go($0) }
            #if KESSIK_HOME
            .environment(outbox)
            .onChange(of: typingFocus) { outbox.focused = typingFocus && tab == .chat }
            .environment(chats)
            .environment(profiles)
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
                profiles.today = .now
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    profiles.today = .now
                    flushDeskOutboxIfReachable()
                }
                else { completions = CompletionTracker(); feed.leave() }
            }
            .onChange(of: NetworkMonitor.shared.isOnline) { _, online in
                if online { flushDeskOutboxIfReachable() }
            }
            .onChange(of: link.state) { _, state in
                if state == .connected { flushDeskOutboxIfReachable() }
            }
            .onChange(of: desk.tasksReadAt) { _, readAt in
                syncDeskHomeFeed()
                if readAt != nil, desk.failure == nil { flushDeskOutboxIfReachable() }
            }
            .onChange(of: desk.failure) { _, _ in syncDeskHomeFeed() }
            .onChange(of: store.hosts.map(\.id), initial: true) { _, macs in
                desk.removeOutbox(keepingMacs: Set(macs))
            }
            .onChange(of: store.activeMac?.id, initial: true) { _, id in
                desk.reloadOutbox(for: id)
                syncDeskHomeFeed()
            }
            .environment(\.channelAccent, profiles.profile().accent)
            .tint(profiles.profile().accent)
            // The badge reads the jobs again when the connection, the tab or the app's phase changes.
            .task(id: BadgeRead(account: account, tab: tab, phase: scenePhase,
                                enabled: assistantEnabled, home: atHome, connected: assistant.state == .connected,
                                review: chats.reviewRevision, projects: atHome ? chats.repos : [],
                                linked: link.state == .connected, watch: chatWatch)) {
                    await loadTaskBadge()
                }
            .task(id: DeskRefreshKey(hostID: store.activeMac?.id, isDesk: store.activeMac?.isDesk == true,
                                     enabled: assistantEnabled, active: scenePhase == .active)) {
                guard assistantEnabled, scenePhase == .active, let mac = store.activeMac, mac.isDesk else { return }
                await desk.runForegroundRefreshLoop(host: mac, link: link, isForeground: { scenePhase == .active })
            }
            #endif
            .sensoryFeedback(.selection, trigger: tab)
            .onChange(of: tab) { _, now in
                opened.insert(now)
                #if KESSIK_HOME
                // Home covers Chat. Leaving Home for Tasks must also uncover Chat for a tab tap.
                if now == .tasks { showsHome = false }
                #endif
            }
            .onChange(of: remoteEnabled) { _, _ in
                if let fixed = PillTabBar<ShellTab, EmptyView>.resolve(tab, in: pillTabs), fixed != tab { tab = ShellTab.start }
            }
            // The bar leaves and comes back on the keyboard's own curve and duration.
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { note in
                withAnimation(KeyboardMotion.animation(note)) { keyboardShown = true }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { note in
                withAnimation(KeyboardMotion.animation(note)) { keyboardShown = false }
            }
    }

    /// What sits at the bottom on iOS 17 and 18: the chat box and the pill bar. The bar steps
    /// aside while the keyboard is up.
    private var bottomLayer: some View {
        VStack(spacing: Theme.Space.xs) {
            #if KESSIK_HOME
            if showsComposer { sharedComposer }
            else { pinnedTaskSessions }
            #endif
            if !keyboardShown && !headerNavigation {
                #if KESSIK_HOME
                if assistantEnabled { homeBottomBar.transition(.opacity) }
                else { bottomBar.transition(.opacity) }
                #else
                bottomBar.transition(.opacity)
                #endif
            }
        }
    }

    /// A tab's page, which reports whether it shows a pushed page.
    private func trackedPage(_ item: ShellTab) -> some View {
        page(item)
            .onPreferenceChange(ShellPagePushedKey.self) { value in
                if let value { pushed[item] = value }
            }
    }

    private func returnToLatestChat() {
        #if KESSIK_HOME
        guard showsComposer, !atHome, chats.state.path.isEmpty else { return }
        outbox.jumpRevision += 1
        #endif
    }

    // MARK: Routing

    #if KESSIK_HOME
    private func focusChatComposer() {
        if usesSystemTabBar { typing = true } else { typingFocus = true }
    }

    private func showHomeTasks(_ repo: String?) {
        workPath = NavigationPath()
        chats.tasksGroup = TasksGroupRequest(repo: repo)
        tab = .tasks
    }

    private func showHome() {
        typing = false
        typingFocus = false
        chats.state.path = []
        showsHome = true
        tab = .chat
    }

    private func syncDeskHomeFeed() {
        guard assistantEnabled, let mac = store.activeMac, mac.isDesk else { return }
        let source = account
        if feed.account != source { feed.begin(source, enabled: assistantEnabled) }
        guard desk.hostID == mac.id else { return }
        tasksWaiting = DeskTaskSelection.waitingCount(desk.tasks)
        if desk.loaded && desk.failure == nil {
            let picked = TideFocus.pickDesk(desk.tasks, projects: desk.projects, readAt: desk.tasksReadAt)
            feed.found(picked, at: desk.tasksReadAt ?? .now, settled: false)
            feed.ranked(HomeSuggestion.rankedDesk(
                tasks: desk.tasks,
                projects: desk.projects,
                readAt: desk.tasksReadAt,
                excludingTaskID: picked?.deskID
            ))
        } else if desk.failure != nil {
            feed.fail()
        }
    }

    private func flushDeskOutboxIfReachable() {
        guard assistantEnabled,
              scenePhase == .active,
              NetworkMonitor.shared.isOnline,
              let mac = store.activeMac,
              mac.isDesk else { return }
        desk.reloadOutbox(for: mac.id)
        guard desk.hasQueuedWrites else { return }
        Task {
            let results = await desk.flushQueuedWrites(on: mac, link: link)
            if results.contains(where: { $0.state.isConfirmedByMac }) {
                await desk.refresh(host: mac, link: link, full: false)
            }
        }
    }
    #endif

    private func open(_ destination: ShellDestination) {
        switch destination {
        case .tab(let item):
            sheet = nil
            drawerOpen = false
            #if KESSIK_HOME
            if item == .chat { showsHome = false }
            if item == .tasks { workPath = NavigationPath() }
            #endif
            tab = item
        case .sheet(let item):
            present(item)
        #if KESSIK_HOME
        case .confirmDigest:
            drawerOpen = false
            chats.confirmDigest = true
        #endif
        }
    }

    /// Opens a sheet. A sheet that is already open closes first; the new one opens after it.
    private func present(_ item: ShellSheet) {
        if sheet == nil {
            sheet = item
        } else if sheet != item {
            nextSheet = item
            sheet = nil
        }
    }

    private func presentation(page: Bool) -> Binding<ShellSheet?> {
        Binding(get: { sheet?.fullPage == page ? sheet : nil }, set: { value in
            if value != nil || sheet?.fullPage == page { sheet = value }
        })
    }

    private func sheetClosed() {
        if let quickHost {
            shellHost = quickHost
            self.quickHost = nil
        }
        if let nextSheet {
            self.nextSheet = nil
            sheet = nextSheet
        } else {
            start.clear()
        }
    }

    /// Opens a sheet fresh: one already open closes first, even the same one, so a new start page
    /// takes effect.
    private func reopen(_ item: ShellSheet) {
        if sheet == nil {
            sheet = item
        } else {
            nextSheet = item
            sheet = nil
        }
    }

    /// What an agent place card opens (item 105): the drawer closes, then the tab, sheet or page.
    /// A page pushed in a tab closes any sheet first.
    private func go(_ target: AgentTarget) {
        drawerOpen = false
        switch target {
        case .tab(let item):
            open(.tab(item))
        case .place(let place):
            open(ShellDestination.of(place))
        case .sheet(let item):
            reopen(item)
        case .settings(let path, let setup):
            start.settings = path
            start.setup = setup
            reopen(.settings)
        case .guide(let id):
            start.guide = id
            reopen(.guides)
        #if KESSIK_HOME
        case .composeChat:
            chats.state.path = []
            open(.tab(.chat))
            focusChatComposer()
        case .chatPage(let route):
            if route == .jobs { open(.tab(.tasks)); return }
            showsHome = false
            sheet = nil
            tab = .chat
            chats.state.path = [route]
        case .newChat:
            showsHome = false
            sheet = nil
            chats.state.newChat(mac: store.activeMac?.id)
            tab = .chat
        case .archivedJobs:
            sheet = nil
            tab = .tasks
            workPath = NavigationPath([ArchivedJobsRoute()])
        case .job:
            // The chat opens a job's activity itself; it holds the sheet.
            break
        #endif
        }
    }

    // MARK: Pages

    @ViewBuilder
    private func page(_ item: ShellTab) -> some View {
        switch item {
        #if KESSIK_HOME
        case .chat: assistantGate { AssistantView().environment(\.chatVisible, tab == .chat && !atHome) }
        case .tasks: assistantGate { route(ShellRoute.tasks) }
        #else
        case .chat: AgentChatView()
        case .sessions: SessionsView()
        case .remote: RemoteView()
        #endif
        }
    }

    /// What a button with a route does: open its sheet.
    private func perform(_ route: ShellRoute) {
        if let item = route.opens { present(item) }
    }

    #if KESSIK_HOME
    /// The page or the control that a route draws in place.
    @ViewBuilder
    private func route(_ route: ShellRoute) -> some View {
        switch route {
        case .tasksList:
            NavigationStack(path: $workPath) {
                JobsView()
                    .shellPagePushed(!workPath.isEmpty)
            }
        case .macMenu:
            ShellMacsMenu(onOpenShell: { shellHost = link.host },
                          onConnectOther: { present(.quickConnect) },
                          onManage: { present(.macs) },
                          onShowSessions: { present(.sessions) })
        case .sessionsSheet, .connectionDetail, .capabilities:
            FloatingButton(systemImage: "desktopcomputer", accessibilityLabel: "Macs",
                           tint: navigationTint, inCapsule: true) {
                perform(route)
            }
        }
    }
    #endif

    #if KESSIK_HOME
    /// The Settings switch still turns the assistant on or off. While it is off, both tabs
    /// say so and link to the switch.
    @ViewBuilder
    private func assistantGate<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        if assistantEnabled {
            content()
        } else {
            CalmState(.empty("The assistant is off. Turn it on in Settings.",
                             CalmAction("Open Settings") { present(.settings) }))
                .frame(maxHeight: .infinity)
        }
    }
    #endif

    // MARK: Chrome

    private var pillTabs: [PillTab<ShellTab>] {
        tabs.map { item in
            let count = badgeCount(item)
            return PillTab(item, label: item.title, systemImage: item.symbol, badge: count > 0 ? .count(count) : nil)
        }
    }

    /// The badge of a tab: in Kessik Home, the tasks that need input on Tasks. Zero shows none.
    private func badgeCount(_ item: ShellTab) -> Int {
        #if KESSIK_HOME
        ShellTaskBadge.count(for: item, waiting: tasksWaiting)
        #else
        0
        #endif
    }

    #if KESSIK_HOME
    private struct DeskRefreshKey: Equatable {
        let hostID: UUID?
        let isDesk: Bool
        let enabled: Bool
        let active: Bool
    }

    private struct BadgeRead: Equatable {
        let account: AssistantListAccount
        let tab: ShellTab
        let phase: ScenePhase
        let enabled: Bool
        let home: Bool
        let connected: Bool
        let review: Int
        let projects: [String]
        let linked: Bool
        let watch: ChatTaskWatch?
    }

    private var chatWatch: ChatTaskWatch? {
        guard tab == .chat, !atHome, chats.state.path.isEmpty, scenePhase == .active,
              let watch = chats.taskWatch, watch.instance == chats.state.shown.instance,
              watch.account == account else { return nil }
        return watch
    }

    /// Item 191: the read-only git check, once for each job end, on the admin login for this Mac. It runs beside
    /// the poll, never in its way; its words are stored on the phone and the chat shows them.
    private func checkGit(_ jobs: [Assistant.Job], mac: Host) {
        JobGitCheck.poll(jobs, mac: mac, user: assistantUser, link: link) { chats.reviewRevision += 1 }
    }

    private func loadTaskBadge() async {
        let source = account
        let watch = chatWatch
        // Item 189: the last known state stays on Home while the read runs.
        if source != feed.account || !assistantEnabled { tasksWaiting = 0 }
        feed.begin(source, enabled: assistantEnabled)
        guard assistantEnabled else { return }
        #if DEBUG
        if TaskSamples.any {
            let jobs = TaskSamples.on ? TaskSamples.jobs : []
            tasksWaiting = ShellTaskBadge.waiting(jobs)
            #if targetEnvironment(simulator)
            if let watch, UITestMode.isOn, UITestMode.fixtureName == "liveChatTask" {
                await UITestFixtures.followTask(watch, chats: chats)
                return
            }
            if UITestMode.isOn, SampleFlag.on("-KessikPreviewNext") {
                var old = jobs.first
                old?.archivedAt = "archived"
                let current = [old].compactMap { $0 }
                feed.found(TideFocus.pick(current, mac: nil), at: .now, settled: false)
                let boards = [
                    ProjectInspection.OpenItem(repo: "sample-app", title: "Restore the draft after a restart",
                                               source: "Open in TODO.md", modified: 2),
                    ProjectInspection.OpenItem(repo: "sample-site", title: "Check the mobile checkout flow",
                                               source: "Open in PASSOFF.md", modified: 1)
                ]
                feed.ranked(HomeSuggestion.ranked(jobs: current, notes: [], projects: boards.map(\.repo),
                                                  pinned: ["sample-site"], boards: boards, excluding: nil))
                return
            }
            #endif
            feed.found(TideFocus.pick(jobs, mac: nil), at: .now, settled: false)
            feed.ranked(HomeSuggestion.ranked(jobs: jobs, notes: TaskSamples.notes, projects: [],
                                              pinned: [], boards: [], excluding: feed.item?.repo))
            return
        }
        #endif
        guard scenePhase == .active, let mac = store.activeMac else { feed.stop(); return }
        if mac.isDesk {
            await desk.refresh(host: mac, link: link, full: false)
            guard !Task.isCancelled, account == source else { return }
            syncDeskHomeFeed()
            if !desk.loaded && desk.failure == nil { feed.stop() }
            return
        }
        guard assistant.state == .connected else {
            if let watch {
                chats.taskUpdate = .init(watch: watch, jobs: [], attempt: 0, failed: true)
            }
            feed.stop()
            return
        }
        do {
            let rules = TaskRules(mac: mac, user: assistantUser)
            var notes = [Assistant.Task]()
            var boards = [ProjectInspection.OpenItem]()
            var projects = [String]()
            let followUntil = Date.now.addingTimeInterval(JobFollow.Schedule.maxQuiet)
            for attempt in 0...300 {
                let jobs = try await assistant.call(AssistantReply.Jobs.self, to: mac, user: assistantUser, "jobs").jobs
                guard !Task.isCancelled, account == source, watch == chatWatch else { return }
                let update = watch.map { ChatTaskWatch.Update(watch: $0, jobs: jobs, attempt: attempt) }
                if let update { chats.taskUpdate = update }
                checkGit(jobs, mac: mac)
                var pending = false
                for job in jobs {
                    guard let check = rules.check(job), check.verifiedVersion != job.updatedAt else { continue }
                    if job.status == "started" || job.status == "approved" { pending = true }
                    guard TaskRules.canVerify(job), link.host.id == mac.id, link.host.sameLogin(as: mac),
                          link.host.jump == mac.jump, link.state == .connected,
                          let actual = await ReadmeTest.digest(job.path, link: link),
                          !Task.isCancelled, account == source else { continue }
                    if rules.verify(job, actual: actual) { chats.reviewRevision += 1 }
                }
                guard !Task.isCancelled, account == source else { return }
                if scenePhase == .active, let repo = completions.observe(jobs, account: source) {
                    profiles.completionRepo = repo
                    profiles.completion += 1
                    FinishSound.playSelection()
                }
                tasksWaiting = ShellTaskBadge.waiting(jobs)
                var picked = TideFocus.pick(jobs, mac: mac.id, rules: rules)
                if atHome, let item = picked, !item.verified, let id = item.jobID,
                   let session = item.session, session == "job-\(id)",
                   link.host.id == mac.id, link.host.sameLogin(as: mac), link.host.jump == mac.jump,
                   link.state == .connected,
                   let output = try? await link.run(Tmux.styledPaneCommand(session: session)),
                   !Task.isCancelled, account == source {
                    let capture = JobReply.paneRead(output).capture
                    if let question = TaskQuestion.read(capture) {
                        picked?.question = question
                        picked?.look = TaskLook(state: .needsInput)
                    } else {
                        picked?.workerUpdate = WorkerUpdate.headline(capture, lastEvent: item.lastEvent)
                    }
                }
                guard !Task.isCancelled, account == source else { return }
                feed.found(picked, at: .now, settled: !atHome)
                feed.observe(jobs, rules: rules, mac: mac.id)
                if atHome, attempt == 0 {
                    notes = (try? await assistant.call(AssistantReply.Tasks.self, to: mac, user: assistantUser,
                                                          "tasks", payload: ["filter": "all"]).tasks) ?? []
                    let pins = rules.pins
                    projects = chats.repoAccount == source ? chats.repos.sorted { pins.contains($0) && !pins.contains($1) } : []
                    boards = await ProjectInspection.openItems(names: projects, mac: mac, link: link)
                    guard !Task.isCancelled, account == source else { return }
                }
                if atHome {
                    feed.ranked(HomeFeed.suggest(jobs: jobs, notes: notes, projects: projects, pinned: rules.pins,
                                                 boards: boards, excluding: picked?.repo, mac: mac.id))
                }
                let following = atHome && feed.item?.look.state == .working
                if let update, let delay = update.delay {
                    if attempt == 300 || Date.now >= followUntil {
                        chats.taskUpdate = .init(watch: update.watch, jobs: [], attempt: attempt, failed: true)
                        return
                    }
                    try await Task.sleep(for: .seconds(pending ? 5 : delay))
                } else {
                    guard attempt < 60, pending || following else { return }
                    try await Task.sleep(for: .seconds(pending ? 5 : 30))
                }
            }
        } catch {
            guard !Task.isCancelled, account == source else { return }
            if let watch, watch == chatWatch {
                chats.taskUpdate = .init(watch: watch, jobs: [], attempt: 0, failed: true)
            }
            feed.fail()
        }
    }
    #endif

    private var places: [DrawerPlace<ShellPlace>] {
        ShellPlace.visible(remote: remoteEnabled, assistant: assistantEnabled)
            .map { DrawerPlace($0, label: $0.title, systemImage: $0.symbol) }
    }

    private var navigationTint: Color {
        #if KESSIK_HOME
        assistantEnabled ? Theme.textPrimary : profiles.profile().accent
        #else
        Theme.textPrimary
        #endif
    }

    private var topBar: some View {
        let tone = ShellStatusTone(connection.status)
        return ShellGlassGroup {
            // Leave the page visible between the glass controls.
            ZStack {
                HStack {
                    FloatingButton(systemImage: "line.3.horizontal", accessibilityLabel: "Open the menu",
                                   tint: navigationTint) {
                        drawerOpen = true
                    }
                    .overlay(alignment: .topTrailing) {
                        if unreadChannels { UnreadDot() }
                    }
                    .accessibilityValue(unreadChannels ? "Unread messages" : "")
                    .accessibilitySortPriority(3)
                    Spacer(minLength: Theme.Space.s)
                    #if KESSIK_HOME
                    if headerNavigation {
                        rootNavigation(compact: true, selection: $tab)
                    } else if !assistantEnabled {
                        FloatingButton(systemImage: "person.crop.circle", accessibilityLabel: "Settings",
                                       tint: navigationTint) { present(.settings) }
                    } else {
                        Color.clear.frame(width: FloatingButtonMetrics.diameter, height: 1)
                    }
                    #else
                    FloatingCapsule {
                        FloatingButton(systemImage: "person.crop.circle", accessibilityLabel: "Settings",
                                       inCapsule: true) { present(.settings) }
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilitySortPriority(1)
                    #endif
                }
                #if KESSIK_HOME
                if tab == .tasks {
                    Text("Tasks").font(.appHeadline).accessibilityAddTraits(.isHeader)
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .frame(maxWidth: 64)
                        .accessibilityIdentifier("tasks-page-title")
                } else {
                    connectionButton(tone)
                }
                #else
                connectionButton(tone)
                #endif
            }
            .accessibilityElement(children: .contain)
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, Theme.Space.xs)
    }

    #if KESSIK_HOME
    private func rootNavigation(compact: Bool, selection: Binding<ShellTab>) -> some View {
        let current: HomeDestination = atHome ? .home : (tab == .chat ? .chat : .tasks)
        return HomeNavigation(current: current, waiting: tasksWaiting, compact: compact) { next in
            if next == current {
                if next == .chat { returnToLatestChat() }
                return
            }
            typingFocus = false
            typing = false
            switch next {
            case .home: showHome()
            case .chat:
                showsHome = false
                if tab != .chat { selection.wrappedValue = .chat }
            case .tasks:
                if atHome { showHomeTasks(nil) }
                else { selection.wrappedValue = .tasks }
            }
        }
    }

    private var homeBottomBar: some View {
        HStack(spacing: 0) {
            rootNavigation(compact: false, selection: $tab)
            if let sessionsCorner {
                SessionsCornerButton(action: sessionsCorner)
                    .padding(.trailing, BottomBarMetrics.side)
                    .padding(.bottom, Theme.Space.xs)
            }
        }
    }
    #endif

    private func connectionButton(_ tone: ShellStatusTone) -> some View {
        #if KESSIK_HOME
        let label = "\(profiles.name(nil)), \(ShellStatusTone.spoken(connection.status))"
        #else
        let label = ShellStatusTone.centreLabel(connection.status)
        #endif
        return FloatingButton(accessibilityLabel: label) {
            perform(ShellRoute.statusButton)
        } label: {
            StatusMark(tint: tone.color)
        }
        .accessibilitySortPriority(2)
    }

    #if KESSIK_HOME
    /// With tabs hidden, the optional Sessions shortcut stays in the same corner on Tasks.
    @ViewBuilder private var pinnedTaskSessions: some View {
        if headerNavigation, tab == .tasks, let sessionsCorner {
            SessionsCornerButton(action: sessionsCorner)
                .padding(.horizontal, Theme.Space.l)
                .padding(.bottom, Theme.Space.xs)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    /// Only Chat owns a message field. Personal notes use a separate editor.
    private var sharedComposer: some View {
        VStack(spacing: Theme.Space.xs) {
            composerNotice
            composerBox(inAccessory: false)
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.bottom, keyboardShown ? Theme.Space.xs : 0)
    }

    /// iOS 26: the chat box at the bottom of the selected tab, above the system tab bar. At rest a
    /// tap starts typing; while typing, the focused box takes its place in the same inset, so it
    /// rides the on-screen keyboard and, with a hardware keyboard, stays above the tab bar (item
    /// 95, finding F3). Item 40's notice that notifications are off goes in `notificationsSlot`.
    private func tabComposer(drop: CGFloat) -> some View {
        VStack(spacing: Theme.Space.xs) {
            notificationsSlot
            composerNotice
            Group {
                if typing {
                    composerBox(inAccessory: false)
                        .onChange(of: typingFocus) { _, now in if !now { typing = false } }
                        .task { typingFocus = true }
                        // The box is drawn again on a new tab; show it at rest there, so a typing
                        // box never stands without focus (item 96 audit, finding B).
                        .onChange(of: tab) { _, _ in typing = false }
                } else {
                    composerBox(inAccessory: false, atRest: true)
                }
            }
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.bottom, Theme.Space.xs)
        // Measure before the visible drop. An old field can disappear after its
        // replacement reports its frame, so only a new measurement changes this value.
        .visualEffect { content, _ in content.offset(y: drop) }
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("KessikPage")).minY } action: { composerTop = $0 }
    }

    /// The slot for item 40's `NotificationsNotice` (notifications are off, while a reply is
    /// pending). Empty until item 40 lands.
    private var notificationsSlot: some View { EmptyView() }

    private func composerBox(inAccessory: Bool, atRest: Bool = false) -> some View {
        let focus: Binding<Bool>? = usesSystemTabBar
            ? (inAccessory || atRest ? Binding(get: { false }, set: { if $0 { typing = true } }) : $typingFocus)
            : $typingFocus
        return HStack(alignment: .bottom, spacing: Theme.Space.s) {
            PillComposer(text: $outbox.draft, prompt: AnswerPrompt.prompt(AnswerPrompt.shared.title), isFocused: focus, inAccessory: inAccessory,
                         quiet: true, onJump: headerNavigation && outbox.showsJump && chats.state.path.isEmpty
                            ? returnToLatestChat : nil) { text in
                outbox.submit(text, fromComposer: true)
            }
            if headerNavigation, let sessionsCorner, !typingFocus {
                SessionsCornerButton(action: sessionsCorner)
            }
        }
        .environment(\.channelAccent, profiles.profile(outbox.draftProject).accent)
    }

    /// The line that says a send waited or failed. On iOS 26 it floats above the accessory, so the
    /// accessory stays one line high.
    @ViewBuilder
    private var composerNotice: some View {
        if let notice = outbox.notice {
            Text(verbatim: notice)
                .font(.appFootnote)
                .foregroundStyle(Theme.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Theme.Space.s)
                .task(id: outbox.noticeID) {
                    try? await Task.sleep(for: .seconds(4))
                    if outbox.notice == notice { outbox.notice = nil }
                }
        }
    }
    #endif

    /// The Sessions corner button at the trailing end of the tab bar's line (item 138). Kessik Home
    /// only: the public edition has a Sessions tab.
    private var sessionsCorner: (() -> Void)? {
        #if KESSIK_HOME
        #if DEBUG
        if SampleFlag.on("-KessikSampleSessions") { return { perform(ShellRoute.sessionsButton) } }
        #endif
        guard pinSessions else { return nil }
        return { perform(ShellRoute.sessionsButton) }
        #else
        nil
        #endif
    }

    private var bottomBar: some View {
        ShellGlassGroup {
            PillTabBar(tabs: pillTabs, selection: Binding(get: { tab }, set: { next in
                if next == .chat && tab == .chat { returnToLatestChat() }
                else { tab = next }
            })) {
                if let sessionsCorner { SessionsCornerButton(action: sessionsCorner) }
            }
        }
    }

    // MARK: Sheets

    /// A sheet's page. The shell draws the system navigation bar and the title for the pages that
    /// have no stack of their own. Full pages return through the leading Back button.
    @ViewBuilder
    private func sheetContent(_ item: ShellSheet) -> some View {
        switch item {
        case .sessions:
            // Remote is a drawer place, so the sheet needs no Remote button of its own.
            SessionsView()
                .environment(\.pageHeaderTitle, item.fullPage ? .hidden : .inline)
        case .settings:
            SettingsView(start: start.settings, setup: start.setup)
        case .remote:
            ShellSheetStack(title: "Remote") { RemoteView().environment(\.pageHeaderTitle, .hidden) }
        case .connection:
            ConnectionDetail {
                open(ShellDestination.of(.sessions, remoteOn: remoteEnabled))
            }
        case .macs:
            ShellSheetStack(title: "Macs") {
                CalmPage { MacsSection() }
            }
        case .guides:
            ShellSheetStack(title: "Guides") { GuidesList(start: start.guide) }
        case .quickConnect:
            QuickConnectSheet { host in
                quickHost = host
                sheet = nil
            }
        #if KESSIK_HOME
        case .drafts:
            ShellSheetStack { DraftsView() }
        case .aboutMe:
            ShellSheetStack { FactsView() }
        case .health:
            HealthSheet()
        case .capabilities:
            CapabilitiesView {
                open(ShellDestination.of(.sessions, remoteOn: remoteEnabled))
            }
        #endif
        }
    }
}

// MARK: - Parts

/// Groups neighboring floating parts so iOS 26 draws their glass as one layer and blends the
/// shapes, instead of one glass sampling the other (item 59, finding 3).
private struct ShellGlassGroup<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: Theme.Space.s) { content() }
        } else {
            content()
        }
    }
}

/// What a tab's page reports: true while it shows a pushed page. Nil when the page does not say.
struct ShellPagePushedKey: PreferenceKey {
    static var defaultValue: Bool? { nil }

    static func reduce(value: inout Bool?, nextValue: () -> Bool?) {
        if let next = nextValue() { value = (value ?? false) || next }
    }
}

private struct ShellComposerTopKey: EnvironmentKey {
    static let defaultValue: CGFloat? = nil
}

extension EnvironmentValues {
    /// The last measured top edge of the chat box in screen coordinates.
    /// A scrolling page that the box floats over uses it to keep its last row above the box (item 124).
    var shellComposerTop: CGFloat? {
        get { self[ShellComposerTopKey.self] }
        set { self[ShellComposerTopKey.self] = newValue }
    }
}

extension View {
    /// Tells the shell whether this tab page shows a pushed page, so the drawer's edge swipe is on
    /// only at the root and the left edge keeps its swipe to go back on a pushed page. A page with
    /// its own `NavigationStack(path:)` puts `.shellPagePushed(!path.isEmpty)` on the stack.
    func shellPagePushed(_ pushed: Bool) -> some View {
        preference(key: ShellPagePushedKey.self, value: pushed)
    }
}

/// The one top layer: the round buttons float over the pages. iOS 26: a safe area bar with the
/// soft scroll edge effect, on each tab's page (`SystemTabShell`). iOS 17 and 18: a safe area
/// inset over the page color, which fades to clear over 24 pt under the buttons.
///
/// A page's `NavigationStack` does not take the layer's safe area: its system bar and, with the
/// bar hidden, its content started under the buttons (items 101 and 104 held 52 pt stopgaps for
/// it). So the layer measures where the buttons end and `ShellNavigationInset` gives each stack
/// of the page the part of that room its own safe area does not already hold (item 96).
struct ShellTopLayer<Bar: View>: ViewModifier {
    /// True on a pushed page: no round buttons, only the page's own back button (owner, 2026-12-11).
    var hidden = false
    @ViewBuilder var bar: () -> Bar
    @State private var safeTop: CGFloat = 0
    @State private var barHeight: CGFloat = 0

    func body(content: Content) -> some View {
        layered(content.background { ShellNavigationInset(edge: safeTop + (hidden ? 0 : barHeight)) })
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { safeTop = $0 }
    }

    @ViewBuilder
    private func layered(_ content: some View) -> some View {
        if #available(iOS 26.0, *) {
            content
                .scrollEdgeEffectStyle(.soft, for: .top)
                .safeAreaBar(edge: .top, spacing: 0) { if !hidden { measuredBar } }
        } else {
            content
                .safeAreaInset(edge: .top, spacing: 0) {
                    if !hidden { measuredBar.background(alignment: .top) { EdgeFade(edge: .top) } }
                }
        }
    }

    private var measuredBar: some View {
        bar().onGeometryChange(for: CGFloat.self) { $0.size.height } action: { barHeight = $0 }
    }
}

/// The room a page's navigation stack needs at the top, so its bar and its content start below
/// the shell's buttons: what the buttons need (`edge`, measured from the top of the screen) less
/// what the stack's own safe area already holds. Never negative, so the gap is never doubled.
enum ShellTopInset {
    static func extra(edge: CGFloat, stackSafeTop: CGFloat) -> CGFloat { max(0, edge - stackSafeTop) }
}

/// Finds the navigation stacks of the page it sits behind and gives each the top room of
/// `ShellTopInset`. It also keeps the swipe from the left edge on a pushed page whose system bar
/// is hidden (the chat page of item 104): UIKit turns that swipe off with the bar, and the shell
/// turns it back on only while the stack has a page to go back to.
private struct ShellNavigationInset: UIViewControllerRepresentable {
    var edge: CGFloat

    func makeUIViewController(context: Context) -> Finder { Finder() }

    func updateUIViewController(_ finder: Finder, context: Context) {
        finder.edge = edge
        finder.apply()
    }

    final class Finder: UIViewController {
        var edge: CGFloat = 0
        /// The swipe delegates, held while their stack lives (a gesture holds its delegate weakly).
        private let backSwipes = NSMapTable<UINavigationController, BackSwipe>.weakToStrongObjects()

        override func loadView() {
            view = UIView()
            view.isUserInteractionEnabled = false
        }

        override func didMove(toParent parent: UIViewController?) {
            super.didMove(toParent: parent)
            apply()
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            apply()
        }

        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            // A tab's stack can arrive after this view: look again on the next turn.
            DispatchQueue.main.async { [weak self] in self?.apply() }
        }

        /// The stacks inside the page: the navigation controllers among the children of the view
        /// controller that hosts the page. A sheet or a cover is presented, not a child, so it is
        /// never touched.
        private var stacks: [UINavigationController] {
            guard let host = parent else { return [] }
            var found: [UINavigationController] = []
            var queue = host.children
            while !queue.isEmpty {
                let next = queue.removeFirst()
                if let stack = next as? UINavigationController {
                    found.append(stack)
                } else {
                    queue.append(contentsOf: next.children)
                }
            }
            return found
        }

        func apply() {
            for stack in stacks {
                let own = stack.view.safeAreaInsets.top - stack.additionalSafeAreaInsets.top
                let extra = ShellTopInset.extra(edge: edge, stackSafeTop: own)
                if abs(stack.additionalSafeAreaInsets.top - extra) > 0.5 {
                    stack.additionalSafeAreaInsets.top = extra
                }
                if let pop = stack.interactivePopGestureRecognizer, !(pop.delegate is BackSwipe) {
                    let swipe = BackSwipe(stack: stack, original: pop.delegate)
                    backSwipes.setObject(swipe, forKey: stack)
                    pop.delegate = swipe
                }
            }
        }
    }

    /// Lets the edge swipe of one stack go back on a pushed page whose bar is hidden, where UIKit
    /// says no. UIKit's own answer comes first and a yes from it stands: when the shell said no
    /// on a root page, the system tab bar stayed small after a scroll up. The other questions are
    /// not passed on, because UIKit's answer to them stops the swipe on the chat page.
    final class BackSwipe: NSObject, UIGestureRecognizerDelegate {
        weak var stack: UINavigationController?
        weak var original: UIGestureRecognizerDelegate?

        init(stack: UINavigationController, original: UIGestureRecognizerDelegate?) {
            self.stack = stack
            self.original = original
        }

        func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
            guard let stack else { return false }
            let shellYes = stack.viewControllers.count > 1 && stack.transitionCoordinator == nil
            // With UIKit's own delegate gone, only the shell's rule answers: never yes on a root
            // page or while a transition runs (item 96 audit, finding A).
            guard let original else { return shellYes }
            if original.gestureRecognizerShouldBegin?(gesture) ?? true { return true }
            return shellYes
        }
    }
}

/// The bottom layer of iOS 17 and 18: a safe area inset with a 24 pt fade above the pill bar,
/// so the last row does not rest under the pill. iOS 26 puts the chat box in each tab's page.
private struct ShellBottomLayer<Bar: View>: ViewModifier {
    @ViewBuilder var bar: () -> Bar

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom, spacing: 0) {
                bar().background(alignment: .bottom) { EdgeFade(edge: .bottom) }
            }
    }
}

/// The page color behind a bar, fading to clear over 24 pt on the side of the page (iOS 17 and 18).
private struct EdgeFade: View {
    var edge: VerticalEdge
    static let height: CGFloat = 24

    var body: some View {
        let fade = LinearGradient(colors: [Theme.background, Theme.background.opacity(0)],
                                  startPoint: edge == .top ? .top : .bottom,
                                  endPoint: edge == .top ? .bottom : .top)
            .frame(height: Self.height)
        VStack(spacing: 0) {
            if edge == .bottom { fade }
            Theme.background
            if edge == .top { fade }
        }
        .padding(edge == .top ? .bottom : .top, -Self.height)
        .ignoresSafeArea(edges: edge == .top ? .top : .bottom)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The presentation of every shell sheet (item 84, finding T6, and the owner's feedback of
/// 2026-12-10): its detents, the visible drag indicator (a swipe down closes every sheet, and no
/// sheet has a Done or Close button), the page color and the sheet radius. VoiceOver closes the
/// sheet with the escape gesture.
private struct ShellSheetPresentation: ViewModifier {
    var sheet: ShellSheet
    var close: () -> Void
    /// The height of the Sessions sheet, which opens at the large size (item 138).
    @State private var detent: PresentationDetent = .large

    func body(content: Content) -> some View {
        detents(content)
            .presentationDragIndicator(sheet.dragIndicator)
            .presentationBackgroundInteraction(sheet.allowsBackgroundInteraction
                                               ? .enabled(upThrough: .medium) : .automatic)
            .presentationBackground(Theme.background)
            .presentationCornerRadius(Theme.Radius.sheet)
    }

    @ViewBuilder
    private func detents(_ content: Content) -> some View {
        if sheet == .sessions {
            content.presentationDetents(sheet.detents, selection: $detent)
        } else {
            content.presentationDetents(sheet.detents)
        }
    }
}

/// A sheet page in the system navigation bar with an inline title (item 84, finding N3). No
/// Close or Done: a swipe down closes the sheet.
private struct ShellSheetStack<Content: View>: View {
    var title: String?
    @ViewBuilder var content: () -> Content

    init(title: String? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.content = content
    }

    var body: some View {
        NavigationStack {
            titled.navigationBarTitleDisplayMode(.inline).modifier(PageBack())
        }
    }

    @ViewBuilder
    private var titled: some View {
        if let title {
            content().navigationTitle(title)
        } else {
            content()
        }
    }
}

/// The dot on the menu button while a channel has unread messages.
private struct UnreadDot: View {
    static let size: CGFloat = 8

    var body: some View {
        Circle()
            .fill(Theme.accent)
            .frame(width: Self.size, height: Self.size)
            .offset(x: -Theme.Space.s, y: Theme.Space.s)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// The dot always reports the Mac connection, independent of the chosen appearance.
private struct StatusMark: View {
    #if KESSIK_HOME
    @Environment(ChatProfiles.self) private var profiles
    @Environment(ChatList.self) private var chats
    @Environment(ConnectionState.self) private var connection
    #endif
    var tint: Color
    static let dot: CGFloat = 9

    var body: some View {
        Group {
            #if KESSIK_HOME
            let profile = profiles.profile()
            let busy = chats.state.shown.convID.map { chats.writing.contains($0) } ?? false
            let mood = AgentMood.resolve(AgentSignals(link: .init(connection.status), working: busy))
            AgentMark(style: profile.style, state: mood, size: 28, colorOverride: profile.accent)
                .personalMark(profiles, repo: nil)
            #else
            AgentMark(style: AgentMarkStore.style(for: nil), state: .idle, size: 26,
                      colorOverride: Theme.accent, isActive: false)
            #endif
        }
            .frame(width: 30, height: 30)
            .overlay(alignment: .bottomTrailing) {
                Circle()
                    .fill(tint)
                    .frame(width: Self.dot, height: Self.dot)
                    .overlay(Circle().strokeBorder(Theme.background, lineWidth: 1.5).padding(-1.5))
                    .offset(x: 2, y: 1)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

#if KESSIK_HOME
/// The Tasks tab's badge: the jobs that wait for the owner, read the way the chat reads them.
enum ShellTaskBadge {
    static func waiting(_ jobs: [Assistant.Job]) -> Int {
        jobs.compactMap(TaskItem.init(job:)).filter { $0.look.state == .needsInput }.count
    }

    static func count(for tab: ShellTab, waiting: Int) -> Int {
        tab == .tasks ? max(waiting, 0) : 0
    }
}
#endif

/// The middle status button opens this until item 71: the one connection sentence, and a way to
/// the Sessions screen when the Mac does not answer. No Done button: a swipe down closes it.
struct ConnectionDetail: View {
    @Environment(ConnectionState.self) private var connection
    var onOpenSessions: () -> Void

    /// The sentence of the sheet (item 84, finding C3).
    static func sentence(_ status: ConnectionStatus) -> String {
        status.sentence ?? "Connected to your Mac"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                Text("Connection")
                    .font(.appTitle2.weight(.bold))
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text(verbatim: Self.sentence(connection.status))
                    .font(.appBody)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if connection.status.isProblem {
                    CalmActionButton(CalmAction("Open Sessions", run: onOpenSessions))
                        .padding(.top, Theme.Space.s)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Theme.Space.l)
            .padding(.top, Theme.Space.m)
        }
        .background(Theme.background)
    }
}

/// Every guide, for the drawer. Settings keeps its own list. The sheet's stack holds the bar.
/// A place card can open it on one guide (`start`, a guide id).
private struct GuidesList: View {
    @State private var opened: Guide?
    private let start: String?
    @State private var started = false

    init(start: String? = nil) {
        self.start = start
    }

    var body: some View {
        List(Guide.all) { guide in
            NavigationLink {
                // No guide step opens Remote, so every "Open Sessions" and "Open Settings"
                // button shows here.
                GuideView(guide: guide, from: .remote)
            } label: {
                Label(guide.title, systemImage: guide.symbol)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationDestination(item: $opened) { GuideView(guide: $0, from: .remote) }
        // A stack drops a page it holds before it appears, so the start guide opens once the
        // list is on screen, with no push animation.
        .onAppear {
            guard !started else { return }
            started = true
            var quiet = Transaction()
            quiet.disablesAnimations = true
            withTransaction(quiet) { opened = Guide.all.first { $0.id == start } }
        }
    }
}

#if KESSIK_HOME
/// The Macs button: today's Mac menu, until item 62 opens the Computers part of the Sessions sheet.
private struct ShellMacsMenu: View {
    @Environment(AppStore.self) private var store
    @Environment(MacLink.self) private var link
    var onOpenShell: () -> Void
    var onConnectOther: () -> Void
    var onManage: () -> Void
    var onShowSessions: () -> Void
    @ScaledMetric(relativeTo: .body) private var scaled: CGFloat = FloatingButtonMetrics.diameter

    var body: some View {
        let diameter = FloatingButtonMetrics.diameter(scaled: scaled)
        Menu {
            Section {
                Button("Sessions", systemImage: "terminal", action: onShowSessions)
                Button("Use another Mac", systemImage: "network", action: onConnectOther)
            }
            if store.hosts.count > 1 {
                Section("Mac") {
                    Picker("Mac", selection: activeID) {
                        ForEach(store.hosts) { host in
                            Text(host.name).tag(Optional(host.id))
                        }
                    }
                    .pickerStyle(.inline)
                }
            }
            Section {
                if link.state == .connected {
                    Button("Disconnect", systemImage: "bolt.horizontal.circle") { link.disconnect() }
                }
                Button("Open a shell", systemImage: "apple.terminal", action: onOpenShell)
                    .disabled(!link.host.isSet)
                Button("Manage Macs", systemImage: "laptopcomputer", action: onManage)
            }
        } label: {
            Image(systemName: "desktopcomputer")
                .font(.appBody.weight(.semibold))
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .foregroundStyle(.tint)
                .frame(width: diameter, height: diameter)
                .contentShape(Circle())
        }
        .accessibilityLabel("Macs")
        .accessibilityShowsLargeContentViewer { Text("Macs") }
    }

    /// Picking a Mac makes Sessions use it, as the Mac menu on the Sessions page does.
    private var activeID: Binding<UUID?> {
        Binding {
            store.activeMac?.id
        } set: { id in
            guard let host = store.hosts.first(where: { $0.id == id }) else { return }
            store.useMac(host)
            link.use(store.activeMac ?? .unset)
        }
    }
}
#endif

extension EnvironmentValues {
    @Entry var pageBack: (() -> Void)? = nil
}

/// Only the root of a full page gets this control. Deeper links use the native stack.
struct PageBack: ViewModifier {
    @Environment(\.pageBack) private var back

    func body(content: Content) -> some View {
        content.toolbar {
            if let back {
                ToolbarItem(placement: .topBarLeading) {
                    Button(action: back) {
                        Image(systemName: "chevron.left").fontWeight(.semibold)
                    }
                    .accessibilityLabel("Back")
                }
            }
        }
        .accessibilityAction(.escape) { back?() }
    }
}
