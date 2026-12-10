import SwiftUI

/// Draws a `CalmAction` as a button in the style its role asks for: `.calmPrimary` for the one
/// filled button, `.calmPlain` for the rest. The styles live in `Theme`.
struct CalmActionButton: View {
    var action: CalmAction

    init(_ action: CalmAction) { self.action = action }

    var body: some View {
        switch action.role {
        case .primary:
            Button(action: action.run) { Text(action.title) }
                .buttonStyle(.calmPrimary)
        case .plain:
            Button(action: action.run) { Text(action.title) }
                .buttonStyle(.calmPlain)
        }
    }
}

#Preview {
    VStack(spacing: Theme.Space.m) {
        CalmActionButton(CalmAction("Connect") {})
        CalmActionButton(CalmAction("Connection help", role: .plain) {})
        Button("Save") {}.buttonStyle(.calmPrimary).disabled(true)
    }
    .padding(Theme.Space.l)
    .background(Theme.background)
}
