import SwiftUI

/// The large pill composer: a leading + button, a text field that grows to a limit, an optional
/// mic, and a trailing round button that is the voice button while the field is empty and the
/// send button once it has text. It returns the text through `onSend` and never talks to a
/// server. The +, mic and voice buttons show only when their handler is passed: dictation and
/// voice mode pass theirs in later rows, and this file has no speech code.
struct PillComposer: View {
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

    @FocusState private var fieldFocused: Bool
    @State private var sentCount = 0
    @AppStorage(SettingsKey.hapticsEnabled) private var hapticsEnabled = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(text: Binding<String>, prompt: String = "Message", isFocused: Binding<Bool>? = nil,
         inAccessory: Bool = false, onAdd: (() -> Void)? = nil, onMic: (() -> Void)? = nil, onVoice: (() -> Void)? = nil,
         onSend: @escaping (String) -> Void) {
        _text = text
        self.isFocused = isFocused
        self.inAccessory = inAccessory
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

    /// Sends the field and clears it. An empty field sends nothing.
    func submit() {
        let value = Self.sendable(text)
        guard !value.isEmpty else { return }
        sentCount = Self.nextSentCount(sentCount, text: text)
        onSend(value)
        text = ""
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: Theme.Space.xs) {
            if let onAdd { iconButton(.add, action: onAdd) }
            TextField(prompt, text: $text, axis: .vertical)
                .font(.appBody)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1...(inAccessory ? 1 : Self.maxLines))
                .padding(.vertical, Theme.Space.m)
                .padding(.leading, onAdd == nil ? Theme.Space.m : 0)
                .frame(minHeight: FloatingButtonMetrics.diameter)
                .focused($fieldFocused)
            if let onMic { iconButton(.mic, action: onMic) }
            trailingButton
        }
        .modifier(ComposerSurface(inAccessory: inAccessory))
        .sensoryFeedback(trigger: sentCount) { _, _ in hapticsEnabled ? .impact(weight: .light) : nil }
        .onChange(of: isFocused?.wrappedValue ?? false) { _, wanted in
            if wanted != fieldFocused { fieldFocused = wanted }
        }
        .onChange(of: fieldFocused) { _, now in
            if let isFocused, isFocused.wrappedValue != now { isFocused.wrappedValue = now }
        }
    }

    private struct ComposerSurface: ViewModifier {
        var inAccessory: Bool

        @ViewBuilder
        func body(content: Content) -> some View {
            if inAccessory {
                content
            } else {
                content.padding(Theme.Space.xs)
                    .floatingSurface(in: RoundedRectangle(cornerRadius: PillComposer.corner, style: .continuous))
            }
        }
    }

    /// Half the one-line height, so one line reads as a pill and more lines keep round ends.
    static let corner = (FloatingButtonMetrics.diameter + 2 * Theme.Space.xs) / 2

    private func iconButton(_ control: Control, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: control.systemImage)
                .font(.appBody.weight(.semibold))
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .foregroundStyle(Theme.textSecondary)
                .frame(width: FloatingButtonMetrics.diameter, height: FloatingButtonMetrics.diameter)
                .contentShape(Circle())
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
            ink = Theme.textPrimary
            enabled = true
            action = { onVoice?() }
        case .send(let isOn):
            control = .send
            fill = isOn ? Theme.accent : Theme.surfaceRaised
            ink = isOn ? Color.white : Theme.textTertiary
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
                .frame(width: FloatingButtonMetrics.diameter, height: FloatingButtonMetrics.diameter)
                .background(fill, in: Circle())
                .contentShape(Circle())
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
