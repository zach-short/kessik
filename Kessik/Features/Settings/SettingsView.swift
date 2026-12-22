import SwiftUI

enum SettingsKey {
    static let terminalFontSize = "terminalFontSize"
    static let monoFont = "monoFont"
    static let hapticsEnabled = "hapticsEnabled"
    static let sessionsAddress = "sessionsAddress"
    static let rememberPasswords = "rememberPasswords"
    static let appearance = "appearance"
    static let previewPort = "previewPort"
    static let terminalPalette = "terminalPalette"
    static let cursorShape = "cursorShape"
    static let cursorBlink = "cursorBlink"
    static let assistantEnabled = "assistantEnabled"
    static let pinSessions = "pinSessions"
    static let chatTabs = "chat.showTabBar"
    static let assistantUser = "assistantUser"
    static let remoteEnabled = "remoteEnabled"
    static let remotePad = "remotePad"
    static let hasSeenSplash = "hasSeenSplash"
    static let bridgeStart = "jobs.startThroughBridge"
    static let bridgeStartDefault = false
}

enum SettingsPage: String, CaseIterable, Hashable, Identifiable {
    case macs, appearance, keybar, snippets, tabs, security, about, changelog

    var id: String { rawValue }

    var title: String {
        switch self {
        case .macs: "Macs"
        case .appearance: "Appearance"
        case .keybar: "Key bar"
        case .snippets: "Snippets"
        case .tabs: "Tabs"
        case .security: "Security"
        case .about: "About"
        case .changelog: "Changelog"
        }
    }

    var symbol: String {
        switch self {
        case .macs: "laptopcomputer"
        case .appearance: "paintbrush"
        case .keybar: "keyboard"
        case .snippets: "text.badge.plus"
        case .tabs: "square.grid.2x2"
        case .security: "lock"
        case .about: "info.circle"
        case .changelog: "list.bullet.rectangle"
        }
    }

    var parent: SettingsPage? {
        switch self {
        case .keybar, .snippets: .appearance
        case .changelog: .about
        case .macs, .appearance, .tabs, .security, .about: nil
        }
    }

    var chain: [SettingsPage] { (parent?.chain ?? []) + [self] }
}

struct SettingsView: View {
    @Environment(AppStore.self) private var store
    @AppStorage(SettingsKey.terminalFontSize) private var fontSize = 13.0
    @AppStorage(SettingsKey.monoFont) private var fontFamily = MonoFont.defaultFamily
    @AppStorage(SettingsKey.hapticsEnabled) private var hapticsEnabled = true
    @AppStorage(SettingsKey.appearance) private var appearance = AppAppearance.dark
    @AppStorage(SettingsKey.terminalPalette) private var paletteID = TerminalPalette.defaultID
    @AppStorage(SettingsKey.cursorShape) private var cursorShape = CursorShape.block
    @AppStorage(SettingsKey.cursorBlink) private var cursorBlink = CursorShape.defaultBlink
    @AppStorage(SettingsKey.remoteEnabled) private var remoteEnabled = false
    @AppStorage(SettingsKey.assistantEnabled) private var assistantEnabled = false
    @AppStorage(SettingsKey.pinSessions) private var pinSessions = false
    @AppStorage(SettingsKey.chatTabs) private var chatTabs = false
    @AppStorage(SettingsKey.bridgeStart) private var bridgeStart = SettingsKey.bridgeStartDefault
    @State private var setup: TabSetup?
    @State private var path: [SettingsPage] = []
    /// The pages to show when the sheet opens. A stack drops a path it holds before it appears,
    /// so the path is set once the list is on screen, with no push animation.
    private let start: [SettingsPage]
    @State private var started = false

    init(start: [SettingsPage] = [], setup: TabSetup? = nil) {
        self.start = start
        _setup = State(initialValue: setup)
    }

    private var edition: String {
        #if KESSIK_HOME
        "Kessik Home"
        #else
        "Kessik"
        #endif
    }

    var body: some View {
        NavigationStack(path: $path) {
            CalmPage("Settings", inline: false) {
                CalmCard {
                    link(.macs, value: store.activeMac?.name ?? "None")
                    link(.appearance, value: appearance.label)
                    #if KESSIK_HOME
                    NavigationLink { SceneChooser() } label: {
                        CalmLinkLabel("Landscape", icon: "photo")
                    }
                    .buttonStyle(.plain)
                    #endif
                    link(.tabs)
                    #if KESSIK_HOME
                    if assistantEnabled {
                        NavigationLink { TaskRuleSettings() } label: {
                            CalmLinkLabel("Task approvals", icon: "checklist.checked")
                        }
                        .buttonStyle(.plain)
                    }
                    #endif
                    link(.security)
                    link(.about, value: Bundle.main.shortVersion)
                    #if DEBUG && KESSIK_HOME
                    NavigationLink { DesignGallery() } label: {
                        CalmLinkLabel("Design gallery", icon: "square.grid.2x2")
                    }
                    .buttonStyle(.plain)
                    #endif
                }
                CalmFootnote("\(edition) \(Bundle.main.shortVersion)")
            }
            .navigationDestination(for: SettingsPage.self) { page($0) }
            .modifier(PageBack())
        }
        .onAppear {
            guard !started else { return }
            started = true
            var quiet = Transaction()
            quiet.disablesAnimations = true
            withTransaction(quiet) { path = start }
        }
        .tabSetupCover($setup)
    }

    private func link(_ page: SettingsPage, value: String? = nil) -> some View {
        NavigationLink(value: page) {
            CalmLinkLabel(page.title, value: value, icon: page.symbol)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func page(_ page: SettingsPage) -> some View {
        switch page {
        case .macs:
            TabSettings(title: page.title) { MacsSection() }
        case .appearance:
            TabSettings(title: page.title) { appearancePage }
        case .keybar:
            KeyBarEditor()
        case .snippets:
            SnippetsEditor()
        case .tabs:
            TabSettings(title: page.title) { tabsPage }
        case .security:
            TabSettings(title: page.title) { SecuritySection() }
        case .about:
            TabSettings(title: page.title) { aboutPage }
        case .changelog:
            ChangelogView()
        }
    }

    @ViewBuilder
    private var appearancePage: some View {
        CalmCard {
            CalmPickerRow("Theme", selection: $appearance) {
                ForEach(AppAppearance.allCases) { option in
                    Text(option.label).tag(option)
                }
            }
            TerminalColorsPicker(paletteID: $paletteID) { PaletteSwatch(colors: $0) }
            CalmPickerRow("Cursor", selection: $cursorShape) {
                ForEach(CursorShape.allCases) { shape in
                    Text(shape.label).tag(shape)
                }
            }
            CalmRow { Toggle("Blink cursor", isOn: $cursorBlink) }
            NavigationLink {
                FontPicker()
            } label: {
                CalmLinkLabel("Font", value: MonoFont.named(fontFamily).family)
            }
            .buttonStyle(.plain)
            CalmRow {
                Stepper(value: $fontSize, in: 9...24, step: 1) {
                    LabeledContent("Text size") {
                        Text("\(Int(fontSize)) pt")
                            .font(Theme.mono)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
            }
            CalmRow {
                Text("claude --continue")
                    .font(Font(MonoFont.named(fontFamily).uiFont(size: fontSize)))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
            }
            NavigationLink(value: SettingsPage.keybar) { CalmLinkLabel(SettingsPage.keybar.title) }
                .buttonStyle(.plain)
            NavigationLink(value: SettingsPage.snippets) {
                CalmLinkLabel(SettingsPage.snippets.title, value: "\(store.snippets.count)")
            }
            .buttonStyle(.plain)
        }
        CalmCard {
            CalmRow { Toggle("Haptics", isOn: $hapticsEnabled) }
        }
        CalmFootnote("Small taps when you press a key, send a message or finish an action. Turn this off to keep the phone still.")
    }

    @ViewBuilder
    private var tabsPage: some View {
        CalmCard {
            NavigationLink {
                TabSettings(title: "Remote") { RemoteSection() }
            } label: {
                CalmLinkLabel("Remote", value: remoteEnabled ? "On" : "Off")
            }
            .buttonStyle(.plain)
            #if KESSIK_HOME
            CalmRow { Toggle("Move navigation to the bottom", isOn: $chatTabs) }
            CalmRow { Toggle("Pin Sessions at the bottom", isOn: $pinSessions) }
            NavigationLink {
                TabSettings(title: "Assistant") {
                    AssistantSection()
                    CalmCard {
                        CalmRow { Toggle("Start jobs through the bridge", isOn: $bridgeStart) }
                    }
                    CalmFootnote("Approve asks the bridge on the Mac to start the job in its own copy of the repo, signed with your Face ID key. If the bridge refuses, the job does not start. Off starts jobs as before.")
                    CalmCard {
                        SetupRow(title: "Set up the Assistant") { setup = .assistant }
                    }
                }
            } label: {
                CalmLinkLabel("Assistant", value: assistantEnabled ? "On" : "Off")
            }
            .buttonStyle(.plain)
            #endif
            SetupRow(title: "Use away from home") { setup = .tailscale }
        }
    }

    @ViewBuilder
    private var aboutPage: some View {
        CalmCard {
            NavigationLink {
                GuideList()
            } label: {
                CalmLinkLabel("Guides", icon: "book")
            }
            .buttonStyle(.plain)
            NavigationLink(value: SettingsPage.changelog) {
                CalmLinkLabel(SettingsPage.changelog.title, icon: SettingsPage.changelog.symbol)
            }
            .buttonStyle(.plain)
            CalmRow {
                HStack(spacing: Theme.Space.m) {
                    Image("AppMark")
                        .resizable()
                        .frame(width: 44, height: 44)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Kessik")
                            .font(.appHeadline)
                            .foregroundStyle(Theme.textPrimary)
                        Text("Version \(Bundle.main.shortVersion)")
                            .font(.appSubheadline)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

enum TabSetup: String, Identifiable, CaseIterable {
    #if KESSIK_HOME
    case remote, assistant, tailscale
    #else
    case remote, tailscale
    #endif

    var id: String { rawValue }

    var title: String {
        switch self {
        case .remote: "Set up Remote"
        #if KESSIK_HOME
        case .assistant: "Set up the Assistant"
        #endif
        case .tailscale: "Use away from home"
        }
    }

    var symbol: String {
        switch self {
        case .remote: "av.remote"
        #if KESSIK_HOME
        case .assistant: "bubble.left.and.text.bubble.right"
        #endif
        case .tailscale: "network"
        }
    }
}

extension View {
    func tabSetupCover(_ setup: Binding<TabSetup?>) -> some View {
        fullScreenCover(item: setup) { flow in
            TabSetupFlow(setup: flow) { setup.wrappedValue = nil }
        }
    }
}

struct TabSetupFlow: View {
    var setup: TabSetup
    var onClose: () -> Void

    @Environment(RemoteLink.self) private var remote

    var body: some View {
        switch setup {
        case .remote:
            RemoteSetupFlow {
                remote.disconnect()
                onClose()
            }
        #if KESSIK_HOME
        case .assistant: AssistantSetupFlow(onClose: onClose)
        #endif
        case .tailscale: TailscaleSetupFlow(onClose: onClose)
        }
    }
}

struct SetupRow: View {
    var title: String
    var icon: String? = nil
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            CalmLinkLabel(title, icon: icon)
        }
        .buttonStyle(.plain)
    }
}

private struct TabSettings<Content: View>: View {
    var title: String
    @ViewBuilder var content: Content

    var body: some View {
        CalmPage(title) { content }
    }
}

private struct GuideList: View {
    @State private var setup: TabSetup?

    var body: some View {
        CalmPage("Guides") {
            CalmCard {
                ForEach(Guide.all) { guide in
                    NavigationLink {
                        GuideView(guide: guide, from: .settings)
                    } label: {
                        CalmLinkLabel(guide.title, icon: guide.symbol)
                    }
                    .buttonStyle(.plain)
                }
            }
            SectionLabel("Set up")
            CalmCard {
                ForEach(TabSetup.allCases) { flow in
                    SetupRow(title: flow.title, icon: flow.symbol) { setup = flow }
                }
            }
        }
        .tabSetupCover($setup)
    }
}

private struct PaletteSwatch: View {
    let colors: TerminalPalette.Colors

    var body: some View {
        HStack(spacing: 2) {
            Text("A")
                .font(.appCaption2.weight(.bold).monospaced())
                .foregroundStyle(color(colors.foreground))
            ForEach(Array(colors.ansi.dropFirst().prefix(6).enumerated()), id: \.offset) { _, hex in
                Circle()
                    .fill(color(hex))
                    .frame(width: 4, height: 4)
            }
        }
        .padding(.horizontal, Theme.Space.s)
        .frame(minHeight: 20)
        .background(color(colors.background), in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.stroke))
        .accessibilityHidden(true)
    }

    private func color(_ hex: String) -> Color {
        let rgb = RGB8(hex: hex) ?? RGB8(red: 0, green: 0, blue: 0)
        return Color(red: Double(rgb.red) / 255, green: Double(rgb.green) / 255, blue: Double(rgb.blue) / 255)
    }
}

private extension Bundle {
    var shortVersion: String {
        infoDictionary?["CFBundleShortVersionString"] as? String ?? "–"
    }
}

#Preview {
    SettingsView()
        .environment(AppStore.preview)
        .environment(MacLink(host: AppStore.preview.hosts[0]))
        .environment(RemoteLink())
        .preferredColorScheme(.dark)
}

// MARK: - Agent surface (item 105)

extension SettingsPage {
    var agentSource: AgentSurfaceSource {
        let summary: String = switch self {
        case .macs: "Your Macs and the active Mac"
        case .appearance: "Theme (dark mode, light mode), terminal colors, cursor, font, text size and haptics"
        case .keybar: "The keys above the keyboard in a terminal"
        case .snippets: "Saved commands to type in a terminal"
        case .tabs: "Turn on Remote and the Assistant, and use the app away from home"
        case .security: "Face ID, the device key and saved passwords. It opens only; each control keeps its own check"
        case .about: "The version, the guides and the changelog"
        case .changelog: "What changed in each version"
        }
        return .entry(.place("settings.\(rawValue)", title, summary, symbol: symbol,
                             path: (["Settings"] + chain.map(\.title)).joined(separator: " > "),
                             target: .settings(chain)))
    }
}

extension TabSetup {
    var agentSource: AgentSurfaceSource {
        let summary: String = switch self {
        case .remote: "The steps to set up Kessik Remote on the Mac"
        #if KESSIK_HOME
        case .assistant: "The steps to set up the home assistant"
        #endif
        case .tailscale: "The steps to reach the Mac away from home with Tailscale"
        }
        return .entry(.place("setup.\(rawValue)", title, summary, symbol: symbol,
                             path: "Settings > Tabs > \(title)", target: .settings([.tabs], setup: self)))
    }
}


#if KESSIK_HOME
struct TaskRuleSettings: View {
    @Environment(AppStore.self) private var store
    @Environment(MacLink.self) private var link
    @AppStorage(SettingsKey.assistantUser) private var user = "agent"
    @State private var paths: [String] = []
    @State private var reading = false
    @State private var unavailable = false
    private var host: Host? {
        #if DEBUG && targetEnvironment(simulator)
        if UITestMode.isOn && TaskSamples.on {
            var sample = Host(name: "Preview", hostname: "example.invalid", username: "preview")
            sample.id = UUID(uuidString: "EDFB8368-246F-48F7-BDC9-419964152110")!
            return sample
        }
        #endif
        return store.activeMac
    }
    private var account: AssistantListAccount { AssistantListAccount(host, user) }

    var body: some View {
        Form {
            if let mac = host {
                let rules = TaskRules(mac: mac, user: user)
                TaskRuleFields(rules: rules, path: nil)
                Section("Project overrides") {
                    if reading { ProgressView() }
                    if unavailable {
                        Button("Try loading projects again") { Task { await load(mac) } }
                    } else if paths.isEmpty && !reading {
                        Text("No projects found on this Mac.").foregroundStyle(.secondary)
                    }
                    ForEach(paths, id: \.self) { path in
                        let name = (path as NSString).lastPathComponent
                        NavigationLink(name) {
                            Form { TaskRuleFields(rules: rules, path: path) }
                                .scrollContentBackground(.hidden)
                                .background(Theme.background)
                                .navigationTitle(name)
                                .navigationBarTitleDisplayMode(.inline)
                        }
                        .accessibilityIdentifier("task-rules-project-" + name)
                    }
                }
            } else {
                Text("Choose a Mac to set task approvals.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Task approvals")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: account) {
            paths = []
            if let mac = host { await load(mac) }
        }
    }

    private func load(_ mac: Host) async {
        #if DEBUG && targetEnvironment(simulator)
        if UITestMode.isOn {
            paths = Set(TaskSamples.jobs.map(\.path)).sorted()
            return
        }
        #endif
        let source = account
        reading = true
        unavailable = false
        defer { if account == source { reading = false } }
        guard link.host.id == mac.id, link.host.sameLogin(as: mac), link.host.jump == mac.jump,
              (try? await link.ensureConnected()) != nil,
              let listing = try? await link.run(JobStart.reposCommand), !Task.isCancelled,
              account == source, link.host.id == mac.id, link.host.sameLogin(as: mac),
              let result = JobStart.parseRepos(listing) else {
            if account == source { unavailable = true }
            return
        }
        paths = result.repos.compactMap { $0["path"] }.sorted {
            ($0 as NSString).lastPathComponent.localizedStandardCompare(($1 as NSString).lastPathComponent) == .orderedAscending
        }
    }
}

private struct TaskRuleFields: View {
    let rules: TaskRules
    let path: String?
    @AppStorage private var start: TaskRules.Start
    @AppStorage private var review: TaskRules.Review

    init(rules: TaskRules, path: String?) {
        self.rules = rules
        self.path = path
        _start = AppStorage(wrappedValue: rules.start(path), rules.key(path) + ".start")
        _review = AppStorage(wrappedValue: rules.review(path), rules.key(path) + ".review")
    }

    var body: some View {
        Section {
            Picker("Before starting", selection: $start) {
                if path != nil { Text("Use default").tag(TaskRules.Start.inherit) }
                Text("Always ask").tag(TaskRules.Start.ask)
                Text("Allow README tests").tag(TaskRules.Start.tests)
            }
            .pickerStyle(.inline)
        } header: {
            Text(path == nil ? "Default for this Mac" : "This project")
        } footer: {
            let name = path.map { ($0 as NSString).lastPathComponent } ?? "[project]"
            Text("Send \"Run a test task in \(name)\" to add one line to README.md. Use this only for trusted projects. Other changes require approval.")
        }
        Section {
            Picker("When work ends", selection: $review) {
                if path != nil { Text("Use default").tag(TaskRules.Review.inherit) }
                Text("Review every result").tag(TaskRules.Review.always)
                Text("Skip verified tests").tag(TaskRules.Review.exceptions)
            }
            .pickerStyle(.inline)
        } footer: {
            Text("Only an exact match can skip review. Questions and failures still appear.")
        }
    }
}
#endif
