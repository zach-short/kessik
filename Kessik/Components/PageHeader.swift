import SwiftUI

/// How a `PageHeader` draws its title. Large titles are only for tab roots (item 84, finding N3):
/// a sheet that shows a page asks for `.inline`, or for `.hidden` when the sheet's navigation bar
/// already shows the title.
enum PageHeaderTitle: Equatable {
    case large, inline, hidden

    var font: Font {
        switch self {
        case .large: .appLargeTitle.weight(.bold)
        case .inline, .hidden: .appTitle3
        }
    }

    var showsTitle: Bool { self != .hidden }

    /// The space above the title. A sheet's own top inset and drag indicator sit above it, so an
    /// inline header adds the most room and nothing at the top of the sheet is cut off.
    var topPadding: CGFloat {
        switch self {
        case .large: Theme.Space.s
        case .inline: Theme.Space.l
        case .hidden: 0
        }
    }
}

extension EnvironmentValues {
    /// How the page headers below draw their title. Tab pages keep the default, `.large`.
    @Entry var pageHeaderTitle: PageHeaderTitle = .large
}

/// The top of a page: a large title, then one plain sentence that states the page ("2 jobs run.
/// One waits for you."). Status lives in that sentence, never in a dot, badge or banner beside
/// the title. `trailing` holds a menu or a toolbar-style button, if the page needs one.
struct PageHeader<Trailing: View>: View {
    @Environment(\.pageHeaderTitle) private var titleStyle
    var title: String
    var status: Text
    @ViewBuilder var trailing: () -> Trailing

    init(title: String, status: Text, @ViewBuilder trailing: @escaping () -> Trailing) {
        self.title = title
        self.status = status
        self.trailing = trailing
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            HStack(alignment: .firstTextBaseline, spacing: Theme.Space.m) {
                if titleStyle.showsTitle {
                    Text(title)
                        .font(titleStyle.font)
                        .foregroundStyle(Theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                }
                Spacer(minLength: 0)
                trailing()
            }
            status
                .font(.appBody)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Theme.Space.l)
        .padding(.top, titleStyle.topPadding)
        .padding(.bottom, Theme.Space.m)
    }
}

extension PageHeader where Trailing == EmptyView {
    init(title: String, status: Text) {
        self.init(title: title, status: status) { EmptyView() }
    }

    init(title: String, state: PageState) {
        self.init(title: title, status: StatusSentence.text(state)) { EmptyView() }
    }
}

extension PageHeader {
    /// A header whose sentence is the sentence of the page's one state.
    init(title: String, state: PageState, @ViewBuilder trailing: @escaping () -> Trailing) {
        self.init(title: title, status: StatusSentence.text(state), trailing: trailing)
    }
}

/// The page sentence for a `PageState`, in the muted body style. It takes the place of state
/// words such as "Failed" or "Not connected" next to a title.
struct StatusSentence: View {
    var state: PageState

    init(_ state: PageState) { self.state = state }

    static func text(_ state: PageState) -> Text { Text(verbatim: state.sentence) }

    var body: some View {
        Self.text(state)
            .font(.appBody)
            .foregroundStyle(Theme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#Preview {
    VStack(alignment: .leading) {
        PageHeader(title: "Jobs", status: Text("2 jobs run now. 5 are done."))
        PageHeader(title: "Sessions", state: .ready("3 sessions on Mac. 1 waits for you.")) {
            Image(systemName: "ellipsis.circle").foregroundStyle(Theme.textSecondary)
        }
        StatusSentence(.offline("Jobs show when Mac is back.", nil)).padding(.horizontal)
    }
    .background(Theme.background)
}
