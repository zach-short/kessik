import SwiftUI

/// The phone's record of which mark each channel uses (polish audit 7.5). The choice is cosmetic
/// and only the phone draws it, so it has no server field. Key `agentMark.<channel id>` holds the
/// style's raw value; `agentMark:everything` is Everything and the public edition's one agent. A later
/// channel color can sit beside it under its own key for the same channel id.
enum AgentMarkStore {
    static let prefix = "agentMark."
    /// Everything's key. It has no "." after "agentMark", so no channel id can take it.
    static let defaultKey = "agentMark:everything"
    /// The key Everything used first. Read once, moved to `defaultKey`, then removed.
    static let legacyDefaultKey = "agentMark.default"

    /// The key for a channel. `nil` is Everything and the public edition's agent.
    static func key(for channelID: String?) -> String {
        guard let channelID, !channelID.isEmpty else { return defaultKey }
        return prefix + channelID
    }

    /// The stored mark, else a stable one from the repo name for a project channel, else Prompt.
    static func style(for channelID: String?, repo: String? = nil,
                      defaults: UserDefaults = .standard) -> AgentMarkStyle {
        if channelID?.isEmpty ?? true, defaults.string(forKey: defaultKey) == nil,
           let old = defaults.string(forKey: legacyDefaultKey) {
            defaults.set(old, forKey: defaultKey)
            defaults.removeObject(forKey: legacyDefaultKey)
        }
        if let raw = defaults.string(forKey: key(for: channelID)), let style = AgentMarkStyle(rawValue: raw) {
            return style
        }
        if let repo, !repo.isEmpty { return .forRepo(repo) }
        return .standard
    }

    static func set(_ style: AgentMarkStyle, for channelID: String?, defaults: UserDefaults = .standard) {
        defaults.set(style.rawValue, forKey: key(for: channelID))
    }
}

/// Picks a channel's mark. A large live preview in the channel color sits over a grid of
/// marks, each in a 56 pt well playing its idle loop. A tap selects a mark and the preview morphs;
/// a touch and hold on a well plays that mark through the other states. Stand-alone: the channel
/// sheets add it (row 63).
struct AgentMarkPicker: View {
    @Binding var selection: AgentMarkStyle
    /// The channel color.
    var tint: Color
    var accessory: String? = nil
    var previewSize: CGFloat = 96

    @State private var held: AgentMarkStyle?
    @State private var heldMood: AgentMood = .idle
    @State private var cycle: Task<Void, Never>?
    @State private var previewed = false

    /// The states a touch and hold shows, in turn.
    static let previewMoods: [AgentMood] = [.idle, .working, .waiting, .notConnected, .error, .connecting, .warmingUp]

    var body: some View {
        VStack(spacing: Theme.Space.l) {
            AgentMark(style: held ?? selection, state: held == nil ? .idle : heldMood,
                      size: previewSize, channelColor: tint,
                      colorOverride: held == nil ? tint : nil)
                .overlay(alignment: .topTrailing) {
                    if let accessory {
                        Image(systemName: accessory).font(.system(size: 27)).foregroundStyle(tint)
                            .offset(x: 5, y: -6)
                    }
                }
                .accessibilityHidden(true)

            ViewThatFits(in: .horizontal) {
                #if KESSIK_HOME
                VStack(spacing: Theme.Space.m) {
                    wells(AgentMarkStyle.allCases.prefix(4))
                    wells(AgentMarkStyle.allCases.dropFirst(4))
                }
                .fixedSize(horizontal: true, vertical: false)
                #else
                wells(AgentMarkStyle.allCases[...]).fixedSize(horizontal: true, vertical: false)
                #endif
                ScrollView(.horizontal, showsIndicators: false) { wells(AgentMarkStyle.allCases[...]) }
            }
        }
        .sensoryFeedback(.selection, trigger: selection)
        .onDisappear { stopPreview() }
    }

    private func wells(_ styles: ArraySlice<AgentMarkStyle>) -> some View {
        HStack(spacing: Theme.Space.m) {
            ForEach(styles) { style in well(style) }
        }
        .padding(.horizontal, Theme.Space.l)
    }

    private func well(_ style: AgentMarkStyle) -> some View {
        let selected = style == selection
        return Button {
            // A hold that showed the other states does not also select.
            if previewed { previewed = false } else { selection = style }
        } label: {
            VStack(spacing: Theme.Space.xs) {
                AgentMark(style: style, state: held == style ? heldMood : .idle, size: 34,
                          channelColor: tint, colorOverride: held == style ? nil : tint)
                    .frame(width: 56, height: 56)
                    .background(Circle().fill(Theme.surfaceRaised))
                    .overlay(Circle().strokeBorder(selected ? tint : Theme.stroke, lineWidth: selected ? 2 : 1))
                Text(style.name)
                    .font(.appCaption)
                    .foregroundStyle(selected ? Theme.textPrimary : Theme.textSecondary)
                    .lineLimit(1)
                    .fixedSize()
            }
            .frame(minWidth: 56, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(WellPressStyle { pressing in
            if pressing { startPreview(style) } else { stopPreview() }
        })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(style.name) mark")
        .accessibilityHint("Touch and hold to see its other states.")
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }

    private func startPreview(_ style: AgentMarkStyle) {
        cycle?.cancel()
        previewed = false
        cycle = Task { @MainActor in
            // Wait for the hold, so a tap does not flash the other states.
            try? await Task.sleep(for: .milliseconds(400))
            var index = 1
            while !Task.isCancelled {
                previewed = true
                held = style
                heldMood = Self.previewMoods[index % Self.previewMoods.count]
                index += 1
                try? await Task.sleep(for: .milliseconds(1100))
            }
        }
    }

    private func stopPreview() {
        cycle?.cancel()
        cycle = nil
        held = nil
        heldMood = .idle
    }
}

/// Reports when a well is pressed and released, so a hold can play the states. A press shrinks
/// the well a little.
private struct WellPressStyle: ButtonStyle {
    var onPress: (Bool) -> Void

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(duration: 0.2), value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, pressing in onPress(pressing) }
    }
}

extension AgentMarkPicker {
    /// A picker that reads and writes the phone's record for one channel. `nil` is Everything.
    struct Stored: View {
        var channelID: String?
        var repo: String?
        var tint: Color
        var defaults: UserDefaults = .standard

        @State private var selection: AgentMarkStyle?

        var body: some View {
            AgentMarkPicker(
                selection: Binding(
                    get: { selection ?? AgentMarkStore.style(for: channelID, repo: repo, defaults: defaults) },
                    set: { new in
                        selection = new
                        AgentMarkStore.set(new, for: channelID, defaults: defaults)
                    }),
                tint: tint)
            .onChange(of: channelID) { selection = nil }
            .onChange(of: repo) { selection = nil }
        }
    }
}

extension EnvironmentValues {
    @Entry var channelAccent: Color = Theme.accent
}

#if KESSIK_HOME
enum ChatTone: String, CaseIterable {
    case coral, rose, plum, violet, blue, sky, teal, moss, graphite

    private var pair: (light: Int, dark: Int) {
        switch self {
        case .coral: (0xD9403B, 0xFF615C)
        case .rose: (0xC2417A, 0xF07AA8)
        case .plum: (0x9140A8, 0xC77DDB)
        case .violet: (0x5B4AC4, 0x9C8CF2)
        case .blue: (0x2F64D1, 0x6FA2FF)
        case .sky: (0x1C83A6, 0x5CC6E8)
        case .teal: (0x128A74, 0x4FD1B8)
        case .moss: (0x5E7A22, 0xA9C46A)
        case .graphite: (0x5C5C66, 0xA3A3AD)
        }
    }

    var color: Color {
        if self == .coral { return Theme.accent }
        return Color(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? pair.dark : pair.light
            return UIColor(red: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255,
                           blue: CGFloat(hex & 255) / 255, alpha: 1)
        })
    }

    static func initial(_ style: AgentMarkStyle) -> Self {
        switch style {
        case .prompt: .coral
        case .orb: .violet
        case .pulse: .teal
        case .orbit: .blue
        case .pixel: .rose
        case .tern: .sky
        case .sprig: .moss
        case .bloom: .plum
        }
    }
}

struct ChatProfile: Equatable {
    var style: AgentMarkStyle
    var tone: ChatTone
    var accent: Color { tone.color }
}

/// Each project and Everything have independent artwork. Only explicit choices go to disk.
/// A mark remembers its own color when the owner switches away and back.
@Observable final class ChatProfiles {
    private let defaults: UserDefaults?
    var names: [String: String] = [:] {
        didSet { defaults?.set(names, forKey: "appearance.names") }
    }
    var accessories: [String: String] = [:] {
        didSet { defaults?.set(accessories, forKey: "appearance.accessories") }
    }
    var rotateDaily = false {
        didSet { defaults?.set(rotateDaily, forKey: "appearance.daily") }
    }
    var today = Date.now
    var completionRepo: String?
    var completion = 0
    var scene: TideScene = .harbor {
        didSet { defaults?.set(scene.rawValue, forKey: TideScene.key) }
    }
    private var selections: [String: ChatProfile] = [:]
    private var colors: [String: ChatTone] = [:]

    init(defaults: UserDefaults? = .standard) {
        #if DEBUG && targetEnvironment(simulator)
        if UITestMode.isOn { self.defaults = nil; return }
        #endif
        self.defaults = defaults
        names = defaults?.dictionary(forKey: "appearance.names") as? [String: String] ?? [:]
        accessories = defaults?.dictionary(forKey: "appearance.accessories") as? [String: String] ?? [:]
        rotateDaily = defaults?.bool(forKey: "appearance.daily") ?? false
        if let name = defaults?.string(forKey: TideScene.key), let saved = TideScene(rawValue: name) {
            scene = saved
        }
    }

    private func channel(_ repo: String?) -> String? { repo.map { "repo:" + $0 } }

    private func colorKey(_ repo: String?) -> String {
        "channelColor." + (channel(repo) ?? "everything")
    }

    func profile(_ repo: String? = nil) -> ChatProfile {
        let key = colorKey(repo)
        if let cached = selections[key] { return cached }
        let style = defaults.map { AgentMarkStore.style(for: channel(repo), repo: repo, defaults: $0) }
            ?? repo.map(AgentMarkStyle.forRepo) ?? .standard
        let tone = defaults?.string(forKey: key).map { ChatTone(rawValue: $0) ?? .coral }
        return ChatProfile(style: style, tone: tone ?? .initial(style))
    }

    func select(_ style: AgentMarkStyle, repo: String? = nil, tone: ChatTone? = nil) {
        let key = colorKey(repo)
        let saved = "profileColor." + style.rawValue + "." + key
        let picked = tone ?? colors[saved] ?? defaults?.string(forKey: saved).flatMap(ChatTone.init(rawValue:))
            ?? .initial(style)
        colors[saved] = picked
        selections[key] = ChatProfile(style: style, tone: picked)
        if let defaults {
            AgentMarkStore.set(style, for: channel(repo), defaults: defaults)
            defaults.set(picked.rawValue, forKey: key)
            defaults.set(picked.rawValue, forKey: saved)
        }
    }
}

struct ChatAppearance: View {
    @Environment(ChatProfiles.self) private var profiles
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss
    var repo: String? = nil

    var body: some View {
        let profile = profiles.profile(repo)
        NavigationStack {
            ScrollView {
                VStack(spacing: Theme.Space.xl) {
                    AgentMarkPicker(selection: Binding(get: { profiles.profile(repo).style }, set: {
                        profiles.select($0, repo: repo)
                    }), tint: profile.accent, accessory: profiles.accessory(repo), previewSize: 92)
                    VStack(spacing: Theme.Space.s) {
                        Text(profile.tone.rawValue.capitalized)
                            .font(.appSubheadline.weight(.medium))
                            .foregroundStyle(Theme.textSecondary)
                        HStack(spacing: Theme.Space.m) {
                            ForEach(ChatTone.allCases.prefix(5), id: \.self) { swatch($0, profile) }
                        }
                        HStack(spacing: Theme.Space.m) {
                            ForEach(ChatTone.allCases.dropFirst(5), id: \.self) { swatch($0, profile) }
                        }
                    }
                    .sensoryFeedback(.selection, trigger: profile.tone)
                    PersonalChoices(repo: repo)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, Theme.Space.l)
                .animation(reduced ? nil : Theme.Motion.quick, value: profile)
            }
            .frame(maxWidth: .infinity)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle(repo ?? "Chat appearance")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Surprise me", systemImage: "dice") { profiles.shuffle(repo) }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button { dismiss() } label: { Image(systemName: "checkmark") }
                        .accessibilityLabel("Close appearance")
                }
            }
            .tint(profile.accent)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private func swatch(_ tone: ChatTone, _ profile: ChatProfile) -> some View {
        let selected = profile.tone == tone
        return Button {
            profiles.select(profile.style, repo: repo, tone: tone)
        } label: {
            Circle().fill(tone.color)
                .frame(width: 32, height: 32)
                .overlay {
                    if selected {
                        Image(systemName: "checkmark").font(.body.bold()).dynamicTypeSize(...DynamicTypeSize.large)
                            .foregroundStyle(scheme == .dark ? Color.black : Color.white)
                        Circle().stroke(Theme.textPrimary, lineWidth: 2).padding(-4)
                    }
                }
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tone.rawValue.capitalized)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
#endif
