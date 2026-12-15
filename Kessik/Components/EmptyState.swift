import SwiftUI

/// Art, a title and a line of help for a list with nothing in it yet. The art is in the asset
/// catalog, drawn in Theme colors on a clear background.
struct EmptyState<Actions: View>: View {
    var art: String
    var title: String
    var message: String
    @ViewBuilder var actions: Actions

    var body: some View {
        VStack(spacing: Theme.Space.s) {
            Image(art)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: 240, maxHeight: 130)
                .padding(.bottom, Theme.Space.s)
                .accessibilityHidden(true)
            Text(title)
                .font(.appHeadline)
                .foregroundStyle(Theme.textPrimary)
            Text(message)
                .font(.appSubheadline)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            actions
                .padding(.top, Theme.Space.s)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, Theme.Space.xl)
    }
}

extension EmptyState where Actions == EmptyView {
    init(art: String, title: String, message: String) {
        self.init(art: art, title: title, message: message) { EmptyView() }
    }
}

#Preview {
    VStack {
        EmptyState(art: "EmptyTmux", title: "No sessions",
                   message: "Start a Claude session above. It keeps running on the Mac after you close the app.")
        EmptyState(art: "EmptyLink", title: "No Mac yet", message: "Add your Mac in Settings.") {
            Button("Open Settings") {}
                .buttonStyle(.borderedProminent)
        }
    }
    .background(Theme.background)
}

/// A single row for both phases so a refresh cannot leave an empty message below the placeholders.
struct ListPlaceholder: View {
    struct Message {
        let symbol: String
        let title: String
        let detail: String
    }

    let loading: Bool
    let name: String
    var accent: Color = Theme.accent
    let empty: Message

    var body: some View {
        if loading {
            ListSkeleton(name: name).transition(.identity)
        } else {
            VStack(spacing: Theme.Space.s) {
                Image(systemName: empty.symbol)
                    .font(.system(size: 30, weight: .medium))
                    .foregroundStyle(accent)
                    .frame(width: 72, height: 72)
                    .background(accent.opacity(0.11), in: Circle())
                    .padding(.bottom, Theme.Space.s)
                    .accessibilityHidden(true)
                Text(empty.title)
                    .font(.appTitle3.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                Text(empty.detail)
                    .font(.appSubheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: 270)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 3 * Theme.Space.xl)
            .transition(.identity)
        }
    }
}

private struct ListSkeleton: View {
    let name: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dim = false

    var body: some View {
        VStack(spacing: Theme.Space.xl) {
            ForEach([0.82, 0.60, 0.72], id: \.self) { width in
                HStack(alignment: .top, spacing: Theme.Space.xl) {
                    Circle().stroke(lineWidth: 2).frame(width: 18, height: 18)
                    GeometryReader { space in
                        VStack(alignment: .leading, spacing: Theme.Space.s) {
                            Capsule().frame(width: space.size.width * width, height: 13)
                            Capsule().frame(width: space.size.width * 0.36, height: 9).opacity(0.65)
                        }
                    }
                    .frame(height: 30)
                }
            }
        }
        .padding(.vertical, Theme.Space.xl)
        .foregroundStyle(Theme.textPrimary.opacity(0.14))
        .opacity(dim && !reduceMotion ? 0.5 : 1)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1).repeatForever()) { dim = true }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading \(name)")
    }
}
