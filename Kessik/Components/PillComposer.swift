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

    init(text: Binding<String>, prompt: String = "Message", onAdd: (() -> Void)? = nil,
         onMic: (() -> Void)? = nil, onVoice: (() -> Void)? = nil, onSend: @escaping (String) -> Void) {
        _text = text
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

    /// Sends the field and clears it. An empty field sends nothing.
    func submit() {
        let value = Self.sendable(text)
        guard !value.isEmpty else { return }
        onSend(value)
        text = ""
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: Theme.Space.xs) {
            if let onAdd { iconButton(.add, action: onAdd) }
            TextField(prompt, text: $text, axis: .vertical)
                .font(.appBody)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1...Self.maxLines)
                .padding(.vertical, Theme.Space.m)
                .padding(.leading, onAdd == nil ? Theme.Space.m : 0)
                .frame(minHeight: FloatingButtonMetrics.diameter)
            if let onMic { iconButton(.mic, action: onMic) }
            trailingButton
        }
        .padding(Theme.Space.xs)
        .floatingSurface(in: RoundedRectangle(cornerRadius: Self.corner, style: .continuous))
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
        .buttonStyle(.plain)
        .accessibilityLabel(control.accessibilityLabel)
        .accessibilityShowsLargeContentViewer {
            Image(systemName: control.systemImage)
            Text(control.accessibilityLabel)
        }
    }

    /// The round button at the end. Send is the one filled button of the composer; the voice
    /// button is a neutral circle, so the accent marks only the action that sends.
    @ViewBuilder private var trailingButton: some View {
        switch trailing {
        case .voice:
            roundButton(.voice, fill: Theme.surfaceRaised, ink: Theme.textPrimary, enabled: true) { onVoice?() }
        case .send(let enabled):
            roundButton(.send, fill: enabled ? Theme.accent : Theme.surfaceRaised,
                        ink: enabled ? Color.white : Theme.textTertiary, enabled: enabled) { submit() }
        }
    }

    private func roundButton(_ control: Control, fill: Color, ink: Color, enabled: Bool,
                             action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: control.systemImage)
                .font(.appBody.weight(.bold))
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .foregroundStyle(ink)
                .frame(width: FloatingButtonMetrics.diameter, height: FloatingButtonMetrics.diameter)
                .background(fill, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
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
