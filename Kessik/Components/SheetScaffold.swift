import SwiftUI

/// The shape of a sheet for a secondary task: a title, one line of context, the control, then
/// one primary button and at most one plain button. The body scrolls, so nothing clips at
/// accessibility sizes; the buttons stay at the bottom.
struct SheetScaffold<Content: View>: View {
    var title: String
    var context: String?
    var primary: CalmAction
    var secondary: CalmAction?
    @ViewBuilder var content: () -> Content

    init(title: String, context: String? = nil, primary: CalmAction, secondary: CalmAction? = nil,
         @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.context = context
        self.primary = CalmAction(primary.title, role: .primary, run: primary.run)
        self.secondary = secondary.map { CalmAction($0.title, role: .plain, run: $0.run) }
        self.content = content
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.m) {
                    Text(title)
                        .font(.appTitle2.weight(.bold))
                        .foregroundStyle(Theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    if let context {
                        Text(verbatim: context)
                            .font(.appBody)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    content()
                        .padding(.top, Theme.Space.s)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Theme.Space.l)
                .padding(.top, Theme.Space.s)
            }
            .modifier(NoTopScrollEdge())
            buttons
        }
        .background(Theme.background)
    }

    private var buttons: some View {
        VStack(spacing: Theme.Space.xs) {
            CalmActionButton(primary)
            if let secondary { CalmActionButton(secondary) }
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, Theme.Space.m)
    }
}

/// The sheet has no bar above its title, so the soft scroll edge at the top would blur the
/// title. This turns that edge off where iOS draws it.
private struct NoTopScrollEdge: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.scrollEdgeEffectHidden(true, for: .top)
        } else {
            content
        }
    }
}

#Preview {
    SheetScaffold(title: "New fact", context: "Only the model on your Mac reads it.",
                  primary: CalmAction("Save") {}, secondary: CalmAction("Cancel", role: .plain) {}) {
        TextField("My gym closes at 10 pm", text: .constant(""))
            .padding(Theme.Space.m)
            .card()
    }
}
