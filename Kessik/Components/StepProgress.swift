import SwiftUI

struct StepProgress: View {
    var count: Int
    var index: Int

    var body: some View {
        HStack(spacing: Theme.Space.xs) {
            ForEach(0..<max(count, 1), id: \.self) { step in
                Capsule()
                    .fill(step <= index ? Theme.textPrimary : Theme.surfaceRaised)
                    .frame(height: 4)
            }
        }
        .animation(.snappy, value: index)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.label(count: count, index: index))
    }

    static func label(count: Int, index: Int) -> String {
        let total = max(count, 1)
        let step = min(max(index, 0), total - 1) + 1
        return "Step \(step) of \(total)"
    }
}

#Preview {
    VStack(spacing: Theme.Space.l) {
        StepProgress(count: 4, index: 0)
        StepProgress(count: 4, index: 2)
    }
    .padding(Theme.Space.l)
    .background(Theme.background)
}
