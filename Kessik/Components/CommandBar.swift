import SwiftUI

/// Quick-connect / command field at the top of a screen.
struct CommandBar: View {
    @Binding var text: String
    var prompt: String = "Connect or run a command…"
    var onSubmit: () -> Void = {}

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            Image(systemName: "chevron.right")
                .font(.appFootnote.weight(.bold))
                .foregroundStyle(Theme.accent)
            TextField(prompt, text: $text)
                .font(Theme.mono)
                .foregroundStyle(Theme.textPrimary)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
                .submitLabel(.go)
                .onSubmit(onSubmit)
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, Theme.Space.m)
        .frame(minHeight: 44)
        .card()
    }
}
