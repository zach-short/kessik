import SwiftUI

/// Asks for `user@host` or `user@host:port` and hands back the host, to open a plain shell on it.
/// The address is not saved. Macs to keep are added in Settings.
struct QuickConnectSheet: View {
    var onConnect: (Host) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var address = ""
    @State private var invalid = false
    @FocusState private var focused: Bool

    var body: some View {
        SheetScaffold(title: "Use another Mac",
                      context: "Opens a shell without tmux. Nothing is saved.",
                      primary: CalmAction("Connect") { connect() },
                      secondary: CalmAction("Cancel", role: .plain) { dismiss() }) {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                CommandBar(text: $address, prompt: "user@host") { connect() }
                    .focused($focused)
                if invalid {
                    Text("Type it as user@host or user@host:port.")
                        .font(.appSubheadline)
                        .foregroundStyle(Theme.warning)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .onAppear { focused = true }
        .presentationDetents([.medium, .large])
    }

    private func connect() {
        guard !address.trimmingCharacters(in: .whitespaces).isEmpty,
              let host = Host(quickConnect: address) else {
            invalid = true
            return
        }
        onConnect(host)
    }
}
