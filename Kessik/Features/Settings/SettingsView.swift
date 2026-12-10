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

    /// The edition named in the footer. The Home build sets KESSIK_HOME.
    private var edition: String {
        #if KESSIK_HOME
        "Kessik Home"
        #else
        "Kessik"
        #endif
    }

    var body: some View {
        NavigationStack {
            // The five pages in one grouped list. The footer names the edition and the version.
            Form {
                Section {
                    NavigationLink {
                        TabSettings(title: "Macs") { MacsSection() }
                    } label: {
                        LabeledContent { Text(store.activeMac?.name ?? "None") } label: { Label("Macs", systemImage: "laptopcomputer") }
                    }
                    NavigationLink {
                        TabSettings(title: "Appearance") {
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
                    NavigationLink("Key bar") { KeyBarEditor() }
                    NavigationLink {
                        SnippetsEditor()
                    } label: {
                        LabeledContent("Snippets", value: "\(store.snippets.count)")
                    }
                    Toggle("Haptics", isOn: $hapticsEnabled)
                            } footer: {
                                Text("Small taps when you press a key, send a message or finish an action. Turn this off to keep the phone still.")
                            }
                        }
                    } label: {
                        LabeledContent { Text(appearance.label) } label: { Label("Appearance", systemImage: "paintbrush") }
                    }
                    NavigationLink {
                        TabSettings(title: "Tabs") {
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
                    } label: {
                        Label("Tabs", systemImage: "square.grid.2x2")
                    }
                    NavigationLink {
                        TabSettings(title: "Security") { SecuritySection() }
                    } label: {
                        Label("Security", systemImage: "lock")
                    }
                    NavigationLink {
                        TabSettings(title: "About") {
                            Section {
                    NavigationLink {
                        GuideList()
                    } label: {
                        Label("Guides", systemImage: "book")
                    }
                    NavigationLink {
                        ChangelogView()
                    } label: {
                        Label("Changelog", systemImage: "list.bullet.rectangle")
                    }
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
                    } label: {
                        LabeledContent { Text(Bundle.main.shortVersion) } label: { Label("About", systemImage: "info.circle") }
                    }
                } footer: {
                    Text("\(edition) \(Bundle.main.shortVersion)")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Settings")
        }
        .tabSetupCover($setup)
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
