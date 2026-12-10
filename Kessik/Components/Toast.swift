import SwiftUI
import UIKit

/// An action on a toast, such as Undo.
struct ToastAction {
    var title: String
    var run: () -> Void
}

/// A short message that slides up above the bottom chrome.
struct ToastMessage: Equatable, Identifiable {
    enum Tone: Equatable {
        case success, error

        /// The haptic that goes with the tone.
        var feedback: SensoryFeedback {
            switch self {
            case .success: .success
            case .error: .error
            }
        }
    }

    let id = UUID()
    var text: String
    var tone: Tone = .success
    var action: ToastAction?
    /// Seconds on screen. Nil picks 3, or 5 when there is an action.
    var duration: TimeInterval?

    /// Seconds the toast stays. VoiceOver users get twice as long.
    func seconds(voiceOver: Bool) -> TimeInterval {
        let base = duration ?? (action == nil ? 3 : 5)
        return voiceOver ? base * 2 : base
    }

    static func == (lhs: ToastMessage, rhs: ToastMessage) -> Bool {
        lhs.id == rhs.id && lhs.text == rhs.text && lhs.tone == rhs.tone
    }
}

/// The one toast view.
struct Toast: View {
    var message: ToastMessage
    var onAction: () -> Void = {}

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            Label {
                Text(message.text).fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: message.tone == .error ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                    .foregroundStyle(message.tone == .error ? Theme.danger : Theme.online)
            }
            if let action = message.action {
                Button(action.title, action: onAction)
                    .font(.appSubheadline.weight(.semibold))
                    .foregroundStyle(Theme.accent)
            }
        }
        .font(.appSubheadline.weight(.semibold))
        .foregroundStyle(Theme.textPrimary)
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, Theme.Space.m)
        .background(Theme.surfaceRaised, in: Capsule())
        .background(.regularMaterial, in: Capsule())
        .floatingShadow()
        .padding(.horizontal, Theme.Space.l)
        .padding(.bottom, Theme.Space.s)
    }
}

private struct ToastModifier: ViewModifier {
    @Binding var message: ToastMessage?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if let message {
                    Toast(message: message) {
                        message.action?.run()
                        self.message = nil
                    }
                    .transition(reduceMotion ? .opacity
                        : .move(edge: .bottom).combined(with: .opacity).combined(with: .scale(scale: 0.96)))
                    .task(id: message.id) {
                        let seconds = message.seconds(voiceOver: UIAccessibility.isVoiceOverRunning)
                        try? await Task.sleep(for: .seconds(seconds))
                        if !Task.isCancelled { self.message = nil }
                    }
                }
            }
            .animation(reduceMotion ? Theme.Motion.fade : Theme.Motion.settle, value: message)
            .sensoryFeedback(trigger: message?.id) { _, new in
                new == nil ? nil : message?.tone.feedback
            }
            .onChange(of: message?.id) {
                if let message { AccessibilityNotification.Announcement(message.text).post() }
            }
    }
}

extension View {
    /// Shows `message` as a toast above the bottom chrome, then clears it.
    func toast(_ message: Binding<ToastMessage?>) -> some View {
        modifier(ToastModifier(message: message))
    }
}

#Preview {
    @Previewable @State var message: ToastMessage? = ToastMessage(text: "Session archived")
    VStack {
        Button("Success") { message = ToastMessage(text: "Session archived") }
        Button("Undo") { message = ToastMessage(text: "Session archived", action: ToastAction(title: "Undo") {}) }
        Button("Error") { message = ToastMessage(text: "Could not archive the session", tone: .error) }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Theme.background)
    .toast($message)
}
