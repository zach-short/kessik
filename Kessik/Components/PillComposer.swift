import SwiftUI

struct PillComposer: View {
    @Environment(\.channelAccent) private var channelAccent
    @Environment(\.colorScheme) private var scheme
    @Binding var text: String
    var prompt: String = "Message"
    var onSend: (String) -> Void
    var onAdd: (() -> Void)?
    var onMic: (() -> Void)?
    var onVoice: (() -> Void)?
    var isFocused: Binding<Bool>?
    var inAccessory = false
    var quiet = false
    var onJump: (() -> Void)?

    @FocusState private var fieldFocused: Bool
    @State private var sentCount = 0
    @AppStorage(SettingsKey.hapticsEnabled) private var hapticsEnabled = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(text: Binding<String>, prompt: String = "Message", isFocused: Binding<Bool>? = nil,
         inAccessory: Bool = false, onAdd: (() -> Void)? = nil, onMic: (() -> Void)? = nil, onVoice: (() -> Void)? = nil,
         quiet: Bool = false, onJump: (() -> Void)? = nil, onSend: @escaping (String) -> Void) {
        _text = text
        self.isFocused = isFocused
        self.inAccessory = inAccessory
        self.quiet = quiet
        self.onJump = onJump
        self.prompt = prompt
        self.onAdd = onAdd
        self.onMic = onMic
        self.onVoice = onVoice
        self.onSend = onSend
    }

    static let maxLines = 6

    enum Trailing: Equatable {
        case voice
        case send(enabled: Bool)
    }

    enum Control: Equatable {
        case add, mic, voice, send

        var accessibilityLabel: String {
            switch self {
            case .add: "Add to chat"
            case .mic: "Dictate"
            case .voice: "Voice mode"
            case .send: "Send"
            }
        }

        var systemImage: String {
            switch self {
            case .add: "plus"
            case .mic: "mic"
            case .voice: "waveform"
            case .send: "arrow.up"
            }
        }
    }

    static func sendable(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    static func trailing(text: String, hasVoice: Bool) -> Trailing {
        let empty = sendable(text).isEmpty
        if empty && hasVoice { return .voice }
        return .send(enabled: !empty)
    }

    static func controls(text: String, hasAdd: Bool, hasMic: Bool, hasVoice: Bool) -> [Control] {
        var list: [Control] = []
        if hasAdd { list.append(.add) }
        if hasMic { list.append(.mic) }
        switch trailing(text: text, hasVoice: hasVoice) {
        case .voice: list.append(.voice)
        case .send: list.append(.send)
        }
        return list
    }

    var trailing: Trailing { Self.trailing(text: text, hasVoice: onVoice != nil) }

    var controls: [Control] {
        Self.controls(text: text, hasAdd: onAdd != nil, hasMic: onMic != nil, hasVoice: onVoice != nil)
    }

    static func nextSentCount(_ count: Int, text: String) -> Int {
        sendable(text).isEmpty ? count : count + 1
    }

    /// Sends the field, clears it and lowers the keyboard. An empty field sends nothing.
    /// The field loses focus first: while it has focus, the keyboard can commit a pending
    /// autocorrection after the clear and put the sent text back. The clear runs again on the
    /// next turn of the main loop for the same reason, unless `onSend` put the text back.
    func submit() {
        let value = Self.sendable(text)
        guard !value.isEmpty else { return }
        sentCount = Self.nextSentCount(sentCount, text: text)
        fieldFocused = false
        text = ""
        onSend(value)
        if Self.sendable(text) == value { return }
        let binding = $text
        DispatchQueue.main.async {
            if Self.sendable(binding.wrappedValue) == value { binding.wrappedValue = "" }
        }
    }

    enum Layout {
        static let height: CGFloat = BottomBarMetrics.height
        static let inset: CGFloat = BottomBarMetrics.inset
        static let circle: CGFloat = height - 2 * inset
        static let slot: CGFloat = height
        static let textLeading: CGFloat = Theme.Space.l
        static let textGap: CGFloat = Theme.Space.xs
    }

    static let corner = Layout.height / 2

    /// The largest text size inside the iOS 26 tab bar accessory, whose height the system fixes.
    /// One line of body text at this size still fits inside the pill height.
    static let accessoryTextLimit = DynamicTypeSize.xxxLarge

    static func slotSize(_ control: Control) -> CGFloat { Layout.slot }

    static func sendFill(enabled: Bool, accent: Color = Theme.accent) -> Color {
        enabled ? accent : Theme.surfaceRaised
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            if let onAdd { iconButton(.add, action: onAdd) }
            if let onJump, text.isEmpty {
                Button(action: onJump) {
                    Image(systemName: "arrow.down.to.line")
                        .font(.appBody.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .frame(width: Layout.slot, height: Layout.slot)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Jump to latest message")
                .accessibilityInputLabels(["Jump to latest message", "Chat"])
                .buttonStyle(.press)
            }
            TextField(prompt, text: $text, prompt: quiet ? Text(prompt).foregroundColor(Theme.textSecondary) : nil, axis: .vertical)
                .font(.appBody)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1...(inAccessory ? 1 : Self.maxLines))
                .padding(.vertical, Theme.Space.s)
                .padding(.leading, onAdd == nil && (onJump == nil || !text.isEmpty) ? Layout.textLeading : Layout.textGap)
                .padding(.trailing, Layout.textGap)
                .frame(minHeight: Layout.height, alignment: .center)
                .focused($fieldFocused)
                .background {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture { fieldFocused = true }
                        .accessibilityHidden(true)
                }
            if let onMic { iconButton(.mic, action: onMic) }
            trailingButton
        }
        .frame(minHeight: Layout.height)
        .modifier(ComposerSurface(inAccessory: inAccessory))
        .sensoryFeedback(trigger: sentCount) { _, _ in hapticsEnabled ? .impact(weight: .light) : nil }
        .onChange(of: isFocused?.wrappedValue ?? false, initial: true) { _, wanted in
            if wanted != fieldFocused { fieldFocused = wanted }
        }
        .onChange(of: fieldFocused) { _, now in
            if let isFocused, isFocused.wrappedValue != now { isFocused.wrappedValue = now }
        }
    }

    /// Kessik's own floating surface, the same as the round buttons and the pill tab bar, not a
    /// system text field style. Inside the iOS 26 tab bar accessory the system draws its own glass
    /// under the box and no API turns it off, so the box adds no second surface there; the inset
    /// circles keep their margin inside it. The accessory also has a fixed height, so there the
    /// text stops growing at `accessoryTextLimit`; a tap moves the cursor into the full box, which
    /// grows with every text size.
    private struct ComposerSurface: ViewModifier {
        var inAccessory: Bool

        @ViewBuilder
        func body(content: Content) -> some View {
            if inAccessory {
                content.dynamicTypeSize(...PillComposer.accessoryTextLimit)
            } else {
                content
                    .contentShape(RoundedRectangle(cornerRadius: PillComposer.corner, style: .continuous))
                    .floatingSurface(in: RoundedRectangle(cornerRadius: PillComposer.corner, style: .continuous))
            }
        }
    }

    private var iconColor: Color {
        #if KESSIK_HOME
        channelAccent
        #else
        Theme.textSecondary
        #endif
    }

    private func iconButton(_ control: Control, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: control.systemImage)
                .font(.appBody.weight(.semibold))
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .foregroundStyle(iconColor)
                .frame(width: Layout.circle, height: Layout.circle)
                .frame(width: Self.slotSize(control), height: Self.slotSize(control))
                .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityLabel(control.accessibilityLabel)
        .accessibilityShowsLargeContentViewer {
            Image(systemName: control.systemImage)
            Text(control.accessibilityLabel)
        }
    }

    private var trailingButton: some View {
        let control: Control
        let fill: Color
        let ink: Color
        let enabled: Bool
        let action: () -> Void
        switch trailing {
        case .voice:
            control = .voice
            fill = Theme.surfaceRaised
            #if KESSIK_HOME
            ink = channelAccent
            #else
            ink = Theme.textPrimary
            #endif
            enabled = true
            action = { onVoice?() }
        case .send(let isOn):
            control = .send
            fill = Self.sendFill(enabled: isOn, accent: quiet ? Theme.textPrimary : channelAccent)
            #if KESSIK_HOME
            ink = isOn ? (scheme == .dark ? .black : .white) : Theme.textTertiary
            #else
            ink = isOn ? Color.white : Theme.textTertiary
            #endif
            enabled = isOn
            action = { submit() }
        }
        return Button(action: action) {
            Image(systemName: control.systemImage)
                .font(.appBody.weight(.bold))
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .foregroundStyle(ink)
                .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace.downUp))
                .symbolEffect(.bounce, options: .nonRepeating, value: reduceMotion ? 0 : sentCount)
                .frame(width: Layout.circle, height: Layout.circle)
                .background(fill, in: Circle())
                .frame(width: Self.slotSize(control), height: Self.slotSize(control))
                .contentShape(Rectangle())
        }
        .buttonStyle(.press(scale: 0.92))
        .disabled(!enabled)
        .animation(reduceMotion ? nil : Theme.Motion.quick, value: trailing)
        .accessibilityLabel(control.accessibilityLabel)
        .accessibilityShowsLargeContentViewer {
            Image(systemName: control.systemImage)
            Text(control.accessibilityLabel)
        }
    }
}

#Preview("Pill composer") {
    PillComposerPreview()
}

#Preview("Pill composer, AX5") {
    PillComposerPreview().environment(\.dynamicTypeSize, .accessibility5)
}

private struct PillComposerPreview: View {
    @State private var empty = ""
    @State private var typed = "Look at the failing test in the sessions list and tell me what broke"
    @State private var bare = ""

    var body: some View {
        VStack(spacing: Theme.Space.l) {
            PillComposer(text: $empty, onAdd: {}, onMic: {}, onVoice: {}) { _ in }
            PillComposer(text: $typed, onAdd: {}, onMic: {}, onVoice: {}) { _ in }
            PillComposer(text: $bare) { _ in }
        }
        .padding(Theme.Space.l)
        .background(Theme.background)
    }
}
