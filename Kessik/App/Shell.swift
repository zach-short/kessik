import Combine
import SwiftUI

// The floating shell (design 5.1, answer 1, item 60). Round top buttons, a floating pill tab bar
// and a drawer, drawn over the pages with the parts of item 59. The system tab bar is not used:
// item 59 found that the iOS 26 tab API does not fit (the app deploys to iOS 17, and a search
// role tab is a tab, not a button that opens a sheet).

/// The tabs of the pill bar, per edition.
///
/// - Kessik Home: Chat, Tasks and Work (answer 1).
/// - Kessik: Chat, Sessions and Remote (the owner's call of item 60). Remote shows only while
///   Settings turns it on. Chat is the agent chat of item 75 (AgentChatView), which shows a
///   setup card until an agent passes the capability check.
enum ShellTab: String, CaseIterable, Identifiable {
    #if KESSIK_HOME
    case chat, tasks, work
    #else
    case chat, sessions, remote
    #endif

    var id: String { rawValue }

    var title: String {
        switch self {
        case .chat: "Chat"
        #if KESSIK_HOME
        case .tasks: "Tasks"
        case .work: "Work"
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
        case .work: "square.stack"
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

    /// Whether the chat box shows on this tab. Kessik Home draws one chat box in the shell above
    /// the bar, on every tab. The public edition draws its box inside the Chat page, so only there.
    var showsComposer: Bool {
        #if KESSIK_HOME
        true
        #else
        self == .chat
        #endif
    }

    /// Whether the shell itself draws the chat box (Kessik Home), rather than the Chat page.
    static var shellOwnsComposer: Bool {
        #if KESSIK_HOME
        true
        #else
        false
        #endif
    }

    /// The tab that a send from `tab` lands on: always Chat.
    static func tabAfterSend(from tab: ShellTab) -> ShellTab { .chat }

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
enum ShellPlace: String, CaseIterable, Identifiable {
    #if KESSIK_HOME
    case remote, drafts, aboutMe, health, archived
    #else
    case macs, archived, guides
    #endif

    var id: String { rawValue }

    var title: String {
        switch self {
        case .archived: "Archived sessions"
        #if KESSIK_HOME
        case .remote: "Remote"
        case .drafts: "Drafts"
        case .aboutMe: "About me"
        case .health: "Health"
        #else
        case .macs: "Macs"
        case .guides: "Guides"
        #endif
        }
    }

    var symbol: String {
        switch self {
        case .archived: "archivebox"
        #if KESSIK_HOME
        case .remote: "av.remote"
        case .drafts: "envelope.open"
        case .aboutMe: "person.text.rectangle"
        case .health: "stethoscope"
        #else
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
            case .drafts, .aboutMe, .health: assistant
            case .archived: true
            }
        }
        #else
        allCases
        #endif
    }
}

/// Where the shell sends the parts that later rows replace. Each later row changes one line.
/// The Kessik Home routes are not compiled into the public edition.
enum ShellRoute: Equatable {
    #if KESSIK_HOME
    case jobsList
    case tasksNotice
    case sessionsSheet
    case macMenu
    case capabilities
    #endif
    case connectionDetail

    #if KESSIK_HOME
    /// The Work tab: today's jobs list, until item 67 brings the Work page.
    static let work = ShellRoute.jobsList
    /// The Tasks tab: one sentence about what arrives, until item 66 brings the task list.
    static let tasks = ShellRoute.tasksNotice
    /// The round Sessions button: today's Sessions screen as a sheet, until item 62.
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
        case .jobsList, .tasksNotice, .macMenu: nil
        #endif
        }
    }
}

/// The sheets the shell opens.
enum ShellSheet: String, Identifiable {
    case sessions, settings, remote, connection, macs, guides, quickConnect
    #if KESSIK_HOME
    case drafts, aboutMe, health, capabilities
    #endif

    var id: String { rawValue }
}

/// What a link to an old place opens in the new shell: a tab or a sheet.
enum ShellDestination: Equatable {
    case tab(ShellTab)
    case sheet(ShellSheet)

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
        // The archived list is inside the Sessions screen until item 62.
        case .archived: return of(.sessions, remoteOn: false)
        #if KESSIK_HOME
        case .remote: return .sheet(.remote)
        case .drafts: return .sheet(.drafts)
        case .aboutMe: return .sheet(.aboutMe)
        case .health: return .sheet(.health)
        #else
        case .macs: return .sheet(.macs)
        case .guides: return .sheet(.guides)
        #endif
        }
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

    var spoken: String {
        switch self {
        case .online: "Mac connected"
        case .waitsForYou: "Mac waits for you"
        case .offline: "Mac offline"
        }
    }
}

/// The app's shell: the pages of the tabs, the floating top and bottom chrome, the drawer and the
/// sheets for the places that are not tabs.
struct Shell: View {
    @Environment(AppStore.self) private var store
    @Environment(MacLink.self) private var link
    @Environment(ConnectionState.self) private var connection
    var assistantEnabled: Bool
    var remoteEnabled: Bool

    @State private var tab = ShellTab.start
    /// Tabs opened once stay alive, so a tab keeps its scroll and navigation when the user comes back.
    @State private var opened: Set<ShellTab> = [ShellTab.start]
    @State private var drawerOpen = false
    @State private var sheet: ShellSheet?
    /// A sheet asked for while another one is open. It opens when the first one is gone.
    @State private var nextSheet: ShellSheet?
    @State private var keyboardShown = false
    /// iOS 26: the system accessory sits under the keyboard, so while the user types the chat box
    /// moves into a bottom inset that rides the keyboard (same draft, so no text is lost).
    @State private var typing = false
    @State private var typingFocus = false
    /// A plain shell from the Mac menu, and the host typed in Use another Mac.
    @State private var shellHost: Host?
    @State private var quickHost: Host?
    #if KESSIK_HOME
    /// The one chat box of Kessik Home and the message it hands to the open chat.
    @State private var outbox = ChatOutbox()
    #endif

    private var tabs: [ShellTab] { ShellTab.visible(remote: remoteEnabled) }

    /// On iOS 26 and later the tabs are the system tab bar (item 82); before that, `PillTabBar`.
    private var usesSystemTabBar: Bool {
        if #available(iOS 26.0, *) { true } else { false }
    }

    #if KESSIK_HOME
    private var showsComposer: Bool { assistantEnabled && !(tab == .chat && outbox.boxHidden) }
    #endif

    /// The pages of the tabs. iOS 26 and later: the system `TabView`, icons only, with the chat box
    /// in the bottom accessory above the bar. Before that: the pages stacked, under `PillTabBar`.
    @ViewBuilder
    private var pages: some View {
        if #available(iOS 26.0, *) {
            systemTabs
        } else {
            ZStack {
                ForEach(tabs) { item in
                    if opened.contains(item) {
                        page(item)
                            .opacity(item == tab ? 1 : 0)
                            .allowsHitTesting(item == tab)
                            .accessibilityHidden(item != tab)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @available(iOS 26.0, *)
    private var systemTabs: some View {
        systemTabView
        #if KESSIK_HOME
            .modifier(ComposerAccessory(shown: showsComposer && !typing) { composerBox(inAccessory: true) })
            .overlay(alignment: .bottom) {
                composerNotice
                    .padding(.horizontal, Theme.Space.l)
                    .padding(.bottom, 110)
                    .allowsHitTesting(false)
            }
        #endif
    }

    @available(iOS 26.0, *)
    private var systemTabView: some View {
        TabView(selection: $tab) {
            ForEach(tabs) { item in
                Tab(value: item) {
                    page(item)
                } label: {
                    // Icon only. The name is the VoiceOver label.
                    Image(systemName: item.symbol)
                        .accessibilityLabel(item.title)
                }
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
    }

    var body: some View {
        // The top bar sits above the pages, not over them: every page keeps its own header,
        // and a page header under glass would show through it.
        VStack(spacing: 0) {
            topBar
            pages
        }
        .background(Theme.background.ignoresSafeArea())
        // The tab bar steps aside while the keyboard is up. In Kessik Home the chat box stays and
        // rides the keyboard; it steps aside only on a page pushed from Chat that has its own
        // text field (Drafts, About me), so two fields never stack.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            #if KESSIK_HOME
            if usesSystemTabBar, typing, showsComposer {
                sharedComposer
                    .onChange(of: typingFocus) { _, now in if !now { typing = false } }
                    .task { typingFocus = true }
            }
            #endif
            if !usesSystemTabBar {
                VStack(spacing: Theme.Space.xs) {
                    #if KESSIK_HOME
                    if showsComposer { sharedComposer }
                    #endif
                    if !keyboardShown { bottomBar.transition(.opacity) }
                }
            }
        }
        .overlay {
            Drawer(isOpen: $drawerOpen, places: places) { open(ShellDestination.of($0)) }
                .allowsHitTesting(drawerOpen)
        }
        .sheet(item: $sheet, onDismiss: sheetClosed) { item in
            sheetContent(item)
        }
        .fullScreenCover(item: $shellHost) { host in TerminalScreen(host: host) }
        .environment(\.showTab) { open(ShellDestination.of($0, remoteOn: remoteEnabled)) }
        #if KESSIK_HOME
        .environment(outbox)
        #endif
        .sensoryFeedback(.selection, trigger: tab)
        .animation(.snappy, value: keyboardShown)
        .onChange(of: tab) { _, now in opened.insert(now) }
        .onChange(of: remoteEnabled) { _, _ in
            if let fixed = PillTabBar<ShellTab, EmptyView>.resolve(tab, in: pillTabs), fixed != tab { tab = ShellTab.start }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            keyboardShown = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardShown = false
        }
    }

    // MARK: Routing

    private func open(_ destination: ShellDestination) {
        switch destination {
        case .tab(let item):
            sheet = nil
            drawerOpen = false
            tab = item
        case .sheet(let item):
            present(item)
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

    private func sheetClosed() {
        if let quickHost {
            shellHost = quickHost
            self.quickHost = nil
        }
        if let nextSheet {
            self.nextSheet = nil
            sheet = nextSheet
        }
    }

    // MARK: Pages

    @ViewBuilder
    private func page(_ item: ShellTab) -> some View {
        switch item {
        #if KESSIK_HOME
        case .chat: assistantGate { AssistantView() }
        case .tasks: assistantGate { route(ShellRoute.tasks) }
        case .work: assistantGate { route(ShellRoute.work) }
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
        case .jobsList:
            NavigationStack { JobsView() }
        case .tasksNotice:
            CalmState(.empty("Your tasks will show here, with the board rows beside them.", nil))
                .frame(maxHeight: .infinity)
        case .macMenu:
            ShellMacsMenu(onOpenShell: { shellHost = link.host },
                          onConnectOther: { present(.quickConnect) },
                          onManage: { present(.macs) },
                          onShowSessions: { present(.sessions) })
        case .sessionsSheet, .connectionDetail, .capabilities:
            FloatingButton(systemImage: "desktopcomputer", accessibilityLabel: "Macs", inCapsule: true) {
                perform(route)
            }
        }
    }
    #endif

    #if KESSIK_HOME
    /// The Settings switch still turns the assistant on or off. While it is off, the three tabs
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
        tabs.map { PillTab($0, label: $0.title, systemImage: $0.symbol) }
    }

    private var places: [DrawerPlace<ShellPlace>] {
        ShellPlace.visible(remote: remoteEnabled, assistant: assistantEnabled)
            .map { DrawerPlace($0, label: $0.title, systemImage: $0.symbol) }
    }

    private var topBar: some View {
        let tone = ShellStatusTone(connection.status)
        return ShellGlassGroup {
            // VoiceOver reads the bar from the left: the menu, Connection, Macs, Settings.
            ZStack {
                HStack {
                    FloatingButton(systemImage: "line.3.horizontal", accessibilityLabel: "Open the menu") {
                        drawerOpen = true
                    }
                    .accessibilitySortPriority(3)
                    Spacer(minLength: Theme.Space.s)
                    FloatingCapsule {
                        #if KESSIK_HOME
                        route(ShellRoute.macsButton)
                        #endif
                        FloatingButton(systemImage: "person.crop.circle", accessibilityLabel: "Settings",
                                       inCapsule: true) { present(.settings) }
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilitySortPriority(1)
                }
                FloatingButton(accessibilityLabel: "Connection, \(tone.spoken)") {
                    perform(ShellRoute.statusButton)
                } label: {
                    StatusMark(tint: tone.color)
                }
                .accessibilitySortPriority(2)
            }
            .accessibilityElement(children: .contain)
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, Theme.Space.xs)
    }

    #if KESSIK_HOME
    /// The chat box above the bar on every tab. Sending from another tab opens Chat first, then
    /// hands the text to the open chat. It is one view, so typed text stays when the tab changes.
    private var sharedComposer: some View {
        VStack(spacing: Theme.Space.xs) {
            composerNotice
            ShellGlassGroup { composerBox(inAccessory: false) }
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.bottom, keyboardShown ? Theme.Space.xs : 0)
    }

    private func composerBox(inAccessory: Bool) -> some View {
        let focus: Binding<Bool>? = usesSystemTabBar
            ? (inAccessory ? Binding(get: { false }, set: { if $0 { typing = true } }) : $typingFocus)
            : nil
        return PillComposer(text: $outbox.draft, isFocused: focus, inAccessory: inAccessory) { text in
            tab = ShellTab.tabAfterSend(from: tab)
            outbox.submit(text)
        }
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

    private var bottomBar: some View {
        ShellGlassGroup {
            PillTabBar(tabs: pillTabs, selection: $tab) {
                #if KESSIK_HOME
                FloatingButton(systemImage: "terminal", accessibilityLabel: "Sessions") {
                    perform(ShellRoute.sessionsButton)
                }
                #endif
            }
        }
    }

    // MARK: Sheets

    @ViewBuilder
    private func sheetContent(_ item: ShellSheet) -> some View {
        switch item {
        case .sessions:
            ShellSheetFrame(close: { sheet = nil }) {
                if remoteEnabled {
                    Button { present(.remote) } label: {
                        Label("Remote", systemImage: "av.remote")
                            .frame(minHeight: FloatingButtonMetrics.diameter)
                            .contentShape(Rectangle())
                    }
                }
            } content: {
                SessionsView()
            }
        case .settings:
            ShellSheetFrame(close: { sheet = nil }) { SettingsView() }
        case .remote:
            ShellSheetFrame(close: { sheet = nil }) { RemoteView() }
        case .connection:
            ConnectionDetail { sheet = nil } onOpenSessions: {
                open(ShellDestination.of(.sessions, remoteOn: remoteEnabled))
            }
            .presentationDetents([.medium, .large])
        case .macs:
            ShellSheetFrame(close: { sheet = nil }) {
                NavigationStack {
                    Form { MacsSection() }
                        .scrollContentBackground(.hidden)
                        .background(Theme.background)
                        .navigationTitle("Macs")
                        .navigationBarTitleDisplayMode(.inline)
                }
            }
        case .guides:
            ShellSheetFrame(close: { sheet = nil }) { GuidesList() }
        case .quickConnect:
            QuickConnectSheet { host in
                quickHost = host
                sheet = nil
            }
        #if KESSIK_HOME
        case .drafts:
            ShellSheetFrame(close: { sheet = nil }) { NavigationStack { DraftsView() } }
        case .aboutMe:
            ShellSheetFrame(close: { sheet = nil }) { NavigationStack { FactsView() } }
        case .health:
            HealthSheet()
        case .capabilities:
            ShellSheetFrame(close: { sheet = nil }) {
                CapabilitiesView {
                    open(ShellDestination.of(.sessions, remoteOn: remoteEnabled))
                }
            }
        #endif
        }
    }
}

// MARK: - Parts

#if KESSIK_HOME
/// The chat box in the system tab bar's bottom accessory (iOS 26). `isEnabled` needs 26.1; on 26.0
/// the accessory stays and is empty when the box is hidden.
@available(iOS 26.0, *)
private struct ComposerAccessory<Box: View>: ViewModifier {
    var shown: Bool
    @ViewBuilder var box: () -> Box

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.1, *) {
            content.tabViewBottomAccessory(isEnabled: shown) { box() }
        } else {
            content.tabViewBottomAccessory { if shown { box() } }
        }
    }
}
#endif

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

/// The Kessik mark in the status button, with a ring in the tint of the connection state.
private struct StatusMark: View {
    var tint: Color

    var body: some View {
        Image("AppMark")
            .resizable()
            .frame(width: 24, height: 24)
            .clipShape(RoundedRectangle(cornerRadius: Theme.Space.s - 2, style: .continuous))
            .padding(3)
            .overlay(RoundedRectangle(cornerRadius: Theme.Space.s + 1, style: .continuous)
                .strokeBorder(tint, lineWidth: 2))
            .accessibilityHidden(true)
    }
}

/// A sheet with a slim bar: an optional leading control and Done. The page under it keeps its
/// own title.
private struct ShellSheetFrame<Leading: View, Content: View>: View {
    var close: () -> Void
    @ViewBuilder var leading: () -> Leading
    @ViewBuilder var content: () -> Content

    init(close: @escaping () -> Void, @ViewBuilder leading: @escaping () -> Leading,
         @ViewBuilder content: @escaping () -> Content) {
        self.close = close
        self.leading = leading
        self.content = content
    }

    var body: some View {
        content()
            .safeAreaInset(edge: .top, spacing: 0) {
                HStack {
                    leading()
                    Spacer(minLength: Theme.Space.s)
                    Button(action: close) {
                        Text("Done")
                            .fontWeight(.semibold)
                            .frame(minWidth: FloatingButtonMetrics.diameter,
                                   minHeight: FloatingButtonMetrics.diameter)
                            .contentShape(Rectangle())
                    }
                }
                .font(.appBody)
                .foregroundStyle(Theme.accent)
                .padding(.horizontal, Theme.Space.l)
                .padding(.top, Theme.Space.xs)
                .background(Theme.background)
            }
            .background(Theme.background)
    }
}

extension ShellSheetFrame where Leading == EmptyView {
    init(close: @escaping () -> Void, @ViewBuilder content: @escaping () -> Content) {
        self.init(close: close, leading: { EmptyView() }, content: content)
    }
}

/// The middle status button opens this until item 71: the one connection sentence, and a way to
/// the Sessions screen when the Mac does not answer.
private struct ConnectionDetail: View {
    @Environment(ConnectionState.self) private var connection
    var onClose: () -> Void
    var onOpenSessions: () -> Void

    var body: some View {
        let problem = connection.status.isProblem
        SheetScaffold(title: "Connection",
                      context: connection.status.sentence ?? "The Mac answers.",
                      primary: problem ? CalmAction("Open Sessions", run: onOpenSessions)
                                       : CalmAction("Done", run: onClose),
                      secondary: problem ? CalmAction("Done", run: onClose) : nil) {
            EmptyView()
        }
    }
}

/// Every guide, for the drawer. Settings keeps its own list.
private struct GuidesList: View {
    var body: some View {
        NavigationStack {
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
            .navigationTitle("Guides")
            .navigationBarTitleDisplayMode(.inline)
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
                .foregroundStyle(Theme.textPrimary)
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
