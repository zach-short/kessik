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

    var body: some View {
        NavigationStack {
            Form {
                MacsSection()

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
                } header: {
                    Text("Appearance")
                } footer: {
                    Text("Default terminal colors follow the theme.")
                }

                Section {
                    NavigationLink("Key bar") { KeyBarEditor() }
                    NavigationLink {
                        SnippetsEditor()
                    } label: {
                        LabeledContent("Snippets", value: "\(store.snippets.count)")
                    }
                    Toggle("Haptics on key taps", isOn: $hapticsEnabled)
                } header: {
                    Text("Terminal")
                } footer: {
                    Text("Haptics play on the key bar and reply chips.")
                }

                Section("Tabs") {
                    NavigationLink {
                        TabSettings(title: "Remote") { RemoteSection() }
                    } label: {
                        LabeledContent("Remote", value: remoteEnabled ? "On" : "Off")
                    }
                    // The Assistant is Kessik Home only; the public edition does not compile it.
                    #if KESSIK_HOME
                    NavigationLink {
                        TabSettings(title: "Assistant") { AssistantSection() }
                    } label: {
                        LabeledContent("Assistant", value: assistantEnabled ? "On" : "Off")
                    }
                    #endif
                }

                SecuritySection()

                Section("About") {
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
                                .font(.headline)
                            Text("Version \(Bundle.main.shortVersion)")
                                .font(.subheadline)
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Settings")
        }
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

/// Settings > Guides: every guide. The Sessions help buttons open the same guides in a sheet.
private struct GuideList: View {
    var body: some View {
        List(Guide.all) { guide in
            NavigationLink {
                GuideView(guide: guide, from: .settings)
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

/// The palette's background with its text color and six ANSI colors on it.
private struct PaletteSwatch: View {
    let colors: TerminalPalette.Colors

    var body: some View {
        HStack(spacing: 2) {
            Text("A")
                .font(.caption2.weight(.bold).monospaced())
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
        .preferredColorScheme(.dark)
}
