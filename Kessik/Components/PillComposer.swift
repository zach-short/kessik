import SwiftUI

/// The large pill composer: a leading + button, a text field that grows to a limit, an optional
/// mic, and a trailing round button that is the voice button while the field is empty and the
/// send button once it has text. It returns the text through `onSend` and never talks to a
/// server. The +, mic and voice buttons show only when their handler is passed: dictation and
/// voice mode pass theirs in later rows, and this file has no speech code.
struct PillComposer: View {
    @Environment(\.channelAccent) private var channelAccent
    @Environment(\.colorScheme) private var scheme
    @Binding var text: String
    var prompt: String = "Message"
    var onSend: (String) -> Void
    var onAdd: (() -> Void)?
    var onMic: (() -> Void)?
    var onVoice: (() -> Void)?
    /// Optional focus hook: set it to true to put the cursor in the box (a starter sample tap
    /// does this). The box sets it back to false when it loses focus.
    var isFocused: Binding<Bool>?
    /// True inside the iOS 26 tab bar accessory, which draws the glass and the padding itself:
    /// the box then has no surface of its own and stays one line high.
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

    /// The most lines the field grows to before it scrolls.
    static let maxLines = 6

    /// What the trailing round button is for the given text.
    enum Trailing: Equatable {
        case voice
        case send(enabled: Bool)
    }

    /// One button of the composer, for the layout and the tests.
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

    /// The text that a send returns: the field without blank space at either end.
    static func sendable(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Voice while the field is empty and voice mode is wired in, else send, which is on only when
    /// the field has text.
    static func trailing(text: String, hasVoice: Bool) -> Trailing {
        let empty = sendable(text).isEmpty
        if empty && hasVoice { return .voice }
        return .send(enabled: !empty)
    }

    /// The buttons that show, from leading to trailing.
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

    /// The send count after a send attempt: one more for a field with text, the same for an
    /// empty one. The bounce and the haptic follow this count.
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
        // `onSend` may put the text back at once (a send that must wait). Keep that text.
        if Self.sendable(text) == value { return }
        let binding = $text
        DispatchQueue.main.async {
            if Self.sendable(binding.wrappedValue) == value { binding.wrappedValue = "" }
        }
    }

    /// The pill's measures. The pill is `height` high on one line. Each button slot is a square
    /// of that height, so every button keeps a target of at least 44 pt, and the visible circle
    /// inside it is smaller by `inset` on every side. The send circle therefore has the same
    /// margin to the top, the bottom and the right edge of the pill, and it stays in the bottom
    /// right corner when the field grows to more lines.
    enum Layout {
        /// The one-line height of the pill.
        static let height: CGFloat = BottomBarMetrics.height
        /// The margin between a button circle and the pill edge.
        static let inset: CGFloat = BottomBarMetrics.inset
        /// The visible circle of the send, voice, + and mic buttons.
        static let circle: CGFloat = height - 2 * inset
        /// The square slot (and tap target) of each button.
        static let slot: CGFloat = height
        /// The space before the text when there is no + button. The round end of the pill is
        /// half the height, so the text starts clear of the curve.
        static let textLeading: CGFloat = Theme.Space.l
        /// The space between the text and a button beside it.
        static let textGap: CGFloat = Theme.Space.xs
    }

    /// Half the one-line height, so one line reads as a pill and more lines keep round ends.
    static let corner = Layout.height / 2

    /// The largest text size inside the iOS 26 tab bar accessory, whose height the system fixes.
    /// One line of body text at this size still fits inside the pill height.
    static let accessoryTextLimit = DynamicTypeSize.xxxLarge

    /// The size of a button slot. The leading slot (+, item 68) and the slot before the send
    /// button (mic, item 69) are the same size as the send slot, so a button that drops into one
    /// changes no height and no inset.
    static func slotSize(_ control: Control) -> CGFloat { Layout.slot }

    /// The fill of the send button. It follows the channel color (owner's call A of the reference
    /// observation).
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
                // One line sits on the center line of the pill, the same line as the circles.
                .frame(minHeight: Layout.height, alignment: .center)
                .focused($fieldFocused)
                // Catch taps in the padding while the field handles cursor placement and selection.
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
        .modifier(ComposerSurface(inAccessory: inAccessory, quiet: quiet))
        .sensoryFeedback(trigger: sentCount) { _, _ in hapticsEnabled ? .impact(weight: .light) : nil }
        .onChange(of: isFocused?.wrappedValue ?? false) { _, wanted in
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
        var quiet: Bool

        @ViewBuilder
        func body(content: Content) -> some View {
            #if KESSIK_HOME
            if quiet {
                let shape = RoundedRectangle(cornerRadius: PillComposer.corner, style: .continuous)
                content
                    .contentShape(shape)
                    .background(QuietStyle.composerFill, in: shape)
                    .overlay(shape.strokeBorder(Theme.stroke).allowsHitTesting(false))
            } else {
                standard(content)
            }
            #else
            standard(content)
            #endif
        }

        @ViewBuilder private func standard(_ content: Content) -> some View {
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

    /// The round button at the end. It is one button whose symbol and fill change, so the voice
    /// symbol morphs into the send symbol and the fill animates. Send is the one filled button of
    /// the composer; the voice button is a neutral circle, so the accent marks only the action
    /// that sends.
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
