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

/// Picks a channel's mark. A large live preview in the channel color sits over a row of the five
/// marks, each in a 56 pt well playing its idle loop. A tap selects a mark and the preview morphs;
/// a touch and hold on a well plays that mark through the other states. Stand-alone: the channel
/// sheets add it (row 63).
struct AgentMarkPicker: View {
    @Binding var selection: AgentMarkStyle
    /// The channel color.
    var tint: Color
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
                .accessibilityHidden(true)

            ScrollView(.horizontal, showsIndicators: false) {
                // Lazy, so a well scrolled off screen disappears and its loop pauses.
                LazyHStack(spacing: Theme.Space.m) {
                    ForEach(AgentMarkStyle.allCases) { style in
                        well(style)
                    }
                }
                .padding(.horizontal, Theme.Space.l)
            }
        }
        .sensoryFeedback(.selection, trigger: selection)
        .onDisappear { stopPreview() }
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
