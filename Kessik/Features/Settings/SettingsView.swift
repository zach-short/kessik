import SwiftUI

enum SettingsKey {
    static let terminalFontSize = "terminalFontSize"
    /// Family name of the mono font. See `MonoFont`.
    static let monoFont = "monoFont"
    static let hapticsEnabled = "hapticsEnabled"
    /// Read once to move an address typed before Settings had a Mac section. See `SavedMac`.
    static let sessionsAddress = "sessionsAddress"
    static let rememberPasswords = "rememberPasswords"
    static let appearance = "appearance"
    /// The last port opened with Preview a port.
    static let previewPort = "previewPort"
    /// Id of the terminal palette. See `TerminalPalette`.
    static let terminalPalette = "terminalPalette"
    /// Raw value of the cursor shape. See `CursorShape`.
    static let cursorShape = "cursorShape"
    static let cursorBlink = "cursorBlink"
    /// Shows the Assistant tab. Off by default: it needs the home assistant on the Mac.
    static let assistantEnabled = "assistantEnabled"
    /// The Mac user whose key is forced to the assistant command. See `AssistantLink`.
    static let assistantUser = "assistantUser"
    /// Shows the Remote tab. Off by default: it needs Kessik Remote on the Mac.
    static let remoteEnabled = "remoteEnabled"
    /// Raw value of the pad mode in the Remote tab. See `RemotePad`.
    static let remotePad = "remotePad"
    /// Set once the launch splash has played on this phone. A cold install sees it once. See `KessikApp`.
    static let hasSeenSplash = "hasSeenSplash"
}

/// The pages of Settings, so code can open one (item 105): `SettingsView` takes a path of them,
/// and the agent's place cards name them in `AgentSurface`.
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

    /// The page this one is pushed from, nil for a page of the first list.
    var parent: SettingsPage? {
        switch self {
        case .keybar, .snippets: .appearance
        case .changelog: .about
        case .macs, .appearance, .tabs, .security, .about: nil
        }
    }

    /// The path that shows this page: its parents first.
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
    @State private var setup: TabSetup?
    /// The pages pushed over the first list. A place card can start Settings on a page.
    @State private var path: [SettingsPage] = []
    /// The pages to show when the sheet opens. A stack drops a path it holds before it appears,
    /// so the path is set once the list is on screen, with no push animation.
    private let start: [SettingsPage]
    @State private var started = false

    init(start: [SettingsPage] = [], setup: TabSetup? = nil) {
        self.start = start
        _setup = State(initialValue: setup)
    }

    /// The edition named in the footer. The Home build sets KESSIK_HOME.
    private var edition: String {
        #if KESSIK_HOME
        "Kessik Home"
        #else
        "Kessik"
        #endif
    }

    var body: some View {
        NavigationStack(path: $path) {
            // The five pages in one grouped list. The footer names the edition and the version.
            Form {
                Section {
                    NavigationLink(value: SettingsPage.macs) {
                        LabeledContent { Text(store.activeMac?.name ?? "None") } label: { pageLabel(.macs) }
                    }
                    NavigationLink(value: SettingsPage.appearance) {
                        LabeledContent { Text(appearance.label) } label: { pageLabel(.appearance) }
                    }
                    NavigationLink(value: SettingsPage.tabs) { pageLabel(.tabs) }
                    NavigationLink(value: SettingsPage.security) { pageLabel(.security) }
                    NavigationLink(value: SettingsPage.about) {
                        LabeledContent { Text(Bundle.main.shortVersion) } label: { pageLabel(.about) }
                    }
                } footer: {
                    Text("\(edition) \(Bundle.main.shortVersion)")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Settings")
            .navigationDestination(for: SettingsPage.self) { page($0) }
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

    private func pageLabel(_ page: SettingsPage) -> some View {
        Label(page.title, systemImage: page.symbol)
    }

    /// One page of Settings. Every page has a value, so a path can open any of them.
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

    private var appearancePage: some View {
        Section {
            Picker("Theme", selection: $appearance) {
                ForEach(AppAppearance.allCases) { option in
                    Text(option.label).tag(option)
                }
            }
            TerminalColorsPicker(paletteID: $paletteID) { PaletteSwatch(colors: $0) }
            Picker("Cursor", selection: $cursorShape) {
                ForEach(CursorShape.allCases) { shape in
                    Text(shape.label).tag(shape)
                }
            }
            Toggle("Blink cursor", isOn: $cursorBlink)
            NavigationLink {
                FontPicker()
            } label: {
                LabeledContent("Font", value: MonoFont.named(fontFamily).family)
            }
            Stepper(value: $fontSize, in: 9...24, step: 1) {
                LabeledContent("Text size") {
                    Text("\(Int(fontSize)) pt")
                        .font(Theme.mono)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            Text("claude --continue")
                .font(Font(MonoFont.named(fontFamily).uiFont(size: fontSize)))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
            NavigationLink(SettingsPage.keybar.title, value: SettingsPage.keybar)
            NavigationLink(value: SettingsPage.snippets) {
                LabeledContent(SettingsPage.snippets.title, value: "\(store.snippets.count)")
            }
            Toggle("Haptics", isOn: $hapticsEnabled)
        } footer: {
            Text("Small taps when you press a key, send a message or finish an action. Turn this off to keep the phone still.")
        }
    }

    @ViewBuilder
    private var tabsPage: some View {
        Section {
            NavigationLink {
                TabSettings(title: "Remote") { RemoteSection() }
            } label: {
                LabeledContent("Remote", value: remoteEnabled ? "On" : "Off")
            }
            // The Assistant is Kessik Home only; the public edition does not compile it.
            #if KESSIK_HOME
            NavigationLink {
                TabSettings(title: "Assistant") {
                    AssistantSection()
                    Section {
                        SetupRow(title: "Set up the Assistant") { setup = .assistant }
                    }
                }
            } label: {
                LabeledContent("Assistant", value: assistantEnabled ? "On" : "Off")
            }
            #endif
            SetupRow(title: "Use away from home") { setup = .tailscale }
        }
    }

    private var aboutPage: some View {
        Section {
            NavigationLink {
                GuideList()
            } label: {
                Label("Guides", systemImage: "book")
            }
            NavigationLink(value: SettingsPage.changelog) { pageLabel(.changelog) }
            HStack(spacing: Theme.Space.m) {
                Image("AppMark")
                    .resizable()
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Kessik")
                        .font(.appHeadline)
                    Text("Version \(Bundle.main.shortVersion)")
                        .font(.appSubheadline)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }
}

/// The setup flows for the optional parts (design 7). Settings > Tabs, About > Guides and the
/// Remote tab open them. The Assistant flow is Kessik Home only.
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
    /// Shows the setup flow in `setup` over the whole screen, and clears it when the flow closes.
    func tabSetupCover(_ setup: Binding<TabSetup?>) -> some View {
        fullScreenCover(item: setup) { flow in
            TabSetupFlow(setup: flow) { setup.wrappedValue = nil }
        }
    }
}

/// The flow for one `TabSetup`.
struct TabSetupFlow: View {
    var setup: TabSetup
    var onClose: () -> Void

    @Environment(RemoteLink.self) private var remote

    var body: some View {
        switch setup {
        case .remote:
            // The check leaves the remote connected. The Remote tab connects it again when it shows.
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

/// A Settings row that opens a setup flow: a title, an optional icon (as the other rows of its
/// list have) and a chevron.
struct SetupRow: View {
    var title: String
    var icon: String? = nil
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Theme.Space.m) {
                if let icon {
                    Label {
                        Text(title).foregroundStyle(Theme.textPrimary)
                    } icon: {
                        Image(systemName: icon).foregroundStyle(Theme.accent)
                    }
                } else {
                    Text(title).foregroundStyle(Theme.textPrimary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.appFootnote.weight(.semibold))
                    .foregroundStyle(Theme.textQuaternary)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// A tab's switch and its setup text on their own screen. The sections belong to the tab's feature.
private struct TabSettings<Content: View>: View {
    var title: String
    @ViewBuilder var content: Content

    var body: some View {
        Form { content }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
    }
}

/// Settings > Guides: every guide, then the setup flows for the optional parts. The Sessions help
/// buttons open the same guides in a sheet.
private struct GuideList: View {
    @State private var setup: TabSetup?

    var body: some View {
        List {
            Section {
                ForEach(Guide.all) { guide in
                    NavigationLink {
                        GuideView(guide: guide, from: .settings)
                    } label: {
                        Label(guide.title, systemImage: guide.symbol)
                    }
                }
            }
            Section("Set up") {
                ForEach(TabSetup.allCases) { flow in
                    SetupRow(title: flow.title, icon: flow.symbol) { setup = flow }
                }
            }
        }
        .tabSetupCover($setup)
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Guides")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The palette's background with its text color and six ANSI colors on it.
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

/// The Settings pages, so code can open one (`SettingsView` takes a path of them).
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
