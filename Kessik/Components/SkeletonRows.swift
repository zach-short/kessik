import SwiftUI

/// Grey rows in the shape of `ListRow`s, shown while a list loads, in place of a black screen.
/// They pulse gently unless Reduce Motion is on. VoiceOver reads one "Loading" for the group.
struct SkeletonRows: View {
    var count: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .headline) private var titleHeight: CGFloat = 14
    @ScaledMetric(relativeTo: .subheadline) private var subtitleHeight: CGFloat = 11
    @State private var dim = false

    init(count: Int = 3) { self.count = max(count, 0) }

    var body: some View {
        CalmCard {
            ForEach(0..<count, id: \.self) { index in
                row(index)
            }
        }
        .opacity(dim ? 0.55 : 1)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1).repeatForever(autoreverses: true)) { dim = true }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading")
    }

    private func row(_ index: Int) -> some View {
        HStack(spacing: Theme.Space.m) {
            RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous)
                .fill(Theme.surfaceRaised)
                .frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                Capsule().fill(Theme.surfaceRaised)
                    .frame(height: titleHeight)
                    .frame(maxWidth: index.isMultiple(of: 2) ? 180 : 140, alignment: .leading)
                Capsule().fill(Theme.surfaceRaised)
                    .frame(height: subtitleHeight)
                    .frame(maxWidth: index.isMultiple(of: 2) ? 120 : 160, alignment: .leading)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, Theme.Space.m)
        .padding(.horizontal, Theme.Space.l)
    }
}

#Preview {
    SkeletonRows(count: 3)
        .padding(Theme.Space.l)
        .background(Theme.background)
}
