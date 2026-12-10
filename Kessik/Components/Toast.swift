import SwiftUI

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
}

/// The one toast view.
struct Toast: View {
    var message: ToastMessage

    var body: some View {
        Label {
            Text(message.text).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: message.tone == .error ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                .foregroundStyle(message.tone == .error ? Theme.danger : Theme.online)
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
        .accessibilityElement(children: .combine)
    }
}

private struct ToastModifier: ViewModifier {
    @Binding var message: ToastMessage?

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if let message {
                    Toast(message: message)
                        .transition(.move(edge: .bottom).combined(with: .opacity).combined(with: .scale(scale: 0.96)))
                        .task(id: message.id) {
                            try? await Task.sleep(for: .seconds(3))
                            if !Task.isCancelled { self.message = nil }
                        }
                }
            }
            .animation(Theme.Motion.settle, value: message)
            .sensoryFeedback(trigger: message?.id) { _, new in
                new == nil ? nil : message?.tone.feedback
            }
    }
}

extension View {
    /// Shows `message` as a toast above the bottom chrome for three seconds, then clears it.
    func toast(_ message: Binding<ToastMessage?>) -> some View {
        modifier(ToastModifier(message: message))
    }
}

#Preview {
    @Previewable @State var message: ToastMessage? = ToastMessage(text: "Session archived")
    VStack {
        Button("Success") { message = ToastMessage(text: "Session archived") }
        Button("Error") { message = ToastMessage(text: "Could not archive the session", tone: .error) }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Theme.background)
    .toast($message)
}
