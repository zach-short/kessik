import SwiftUI

struct FlowStep: Identifiable {
    var id: String
    var eyebrow: String
    var question: String
    var sentence: String?
    var primary: CalmAction?
    var primaryEnabled: Bool
    var busy: Bool
    var secondary: CalmAction?
    var content: AnyView

    init<Content: View>(id: String, eyebrow: String, question: String, sentence: String? = nil,
                        primary: CalmAction?, primaryEnabled: Bool = true, busy: Bool = false,
                        secondary: CalmAction? = nil, @ViewBuilder content: () -> Content) {
        self.id = id
        self.eyebrow = eyebrow
        self.question = question
        self.sentence = sentence
        self.primary = primary.map { CalmAction($0.title, role: .primary, run: $0.run) }
        self.primaryEnabled = primaryEnabled
        self.busy = busy
        self.secondary = secondary.map { CalmAction($0.title, role: .plain, run: $0.run) }
        self.content = AnyView(content())
    }

    init(id: String, eyebrow: String, question: String, sentence: String? = nil,
         primary: CalmAction?, primaryEnabled: Bool = true, busy: Bool = false, secondary: CalmAction? = nil) {
        self.init(id: id, eyebrow: eyebrow, question: question, sentence: sentence, primary: primary,
                  primaryEnabled: primaryEnabled, busy: busy, secondary: secondary) { EmptyView() }
    }
}

struct StepFlow: View {
    var steps: [FlowStep]
    @Binding var index: Int
    var onClose: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    init(steps: [FlowStep], index: Binding<Int>, onClose: @escaping () -> Void) {
        self.steps = steps
        self._index = index
        self.onClose = onClose
    }

    private var current: FlowStep? {
        steps.indices.contains(index) ? steps[index] : steps.last
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            StepProgress(count: steps.count, index: min(index, steps.count - 1))
                .padding(.horizontal, Theme.Space.l)
                .padding(.bottom, Theme.Space.s)
            if let step = current {
                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.Space.m) {
                        Text(verbatim: step.eyebrow.uppercased())
                            .font(.appCaption.weight(.semibold))
                            .tracking(0.6)
                            .foregroundStyle(Theme.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(verbatim: step.question)
                            .font(.appTitle.weight(.bold))
                            .foregroundStyle(Theme.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        if let sentence = step.sentence {
                            Text(verbatim: sentence)
                                .font(.appBody)
                                .foregroundStyle(Theme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        step.content
                            .padding(.top, Theme.Space.s)
                        if typeSize.isAccessibilitySize {
                            buttons(step)
                                .padding(.horizontal, -Theme.Space.l)
                                .padding(.top, Theme.Space.m)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Theme.Space.l)
                    .padding(.vertical, Theme.Space.m)
                }
                .scrollDismissesKeyboard(.interactively)
                .id(step.id)
                if !typeSize.isAccessibilitySize {
                    buttons(step)
                }
            }
        }
        .background(Theme.background)
    }

    private var topBar: some View {
        HStack {
            if index > 0 {
                Button {
                    withAnimation(.snappy) { index -= 1 }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.appBody.weight(.semibold))
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Back")
            }
            Spacer(minLength: 0)
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.appBody.weight(.semibold))
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Close")
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.textSecondary)
        .padding(.horizontal, Theme.Space.s)
        .frame(minHeight: 44)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityShowsLargeContentViewer()
    }

    private func buttons(_ step: FlowStep) -> some View {
        VStack(spacing: Theme.Space.xs) {
            if let primary = step.primary {
                Button(action: primary.run) {
                    if step.busy {
                        ProgressView().tint(.white)
                    } else {
                        Text(primary.title)
                    }
                }
                .buttonStyle(.calmPrimary)
                .disabled(!step.primaryEnabled || step.busy)
            }
            if let secondary = step.secondary {
                CalmActionButton(secondary)
                    .disabled(step.busy)
            }
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, Theme.Space.m)
    }
}

struct ShowDetails<Content: View>: View {
    @ViewBuilder var content: () -> Content
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            Button {
                withAnimation(.snappy) { open.toggle() }
            } label: {
                Text(open ? "Hide details" : "Show details")
            }
            .buttonStyle(.calmPlain)
            .padding(.horizontal, -Theme.Space.l)
            if open {
                content()
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

#Preview {
    StepFlow(steps: [
        FlowStep(id: "one", eyebrow: "Add a Mac", question: "Is the Mac on?",
                 sentence: "Wake the Mac.", primary: CalmAction("Next") {}),
        FlowStep(id: "two", eyebrow: "Add a Mac", question: "Turn on Remote Login",
                 sentence: "On the Mac, open System Settings.", primary: CalmAction("Next") {},
                 secondary: CalmAction("Not now", role: .plain) {}) {
            ShowDetails { InsetQuote(text: "whoami", mono: true) }
        },
    ], index: .constant(1)) {}
}
