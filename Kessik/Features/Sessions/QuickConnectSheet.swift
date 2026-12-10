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
        NavigationStack {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                CommandBar(text: $address, prompt: "user@host") { connect() }
                    .focused($focused)
                if invalid {
                    Notice("Type the address as user@host or user@host:port.",
                           icon: "exclamationmark.triangle", tone: .warning)
                }
                Text("Opens a shell without tmux. The address is not saved.")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                Spacer(minLength: 0)
            }
            .padding(Theme.Space.l)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Theme.background)
            .navigationTitle("Connect to another host")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Connect") { connect() }
                        .disabled(address.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear { focused = true }
        }
        .presentationDetents([.medium])
    }

    private func connect() {
        guard let host = Host(quickConnect: address) else {
            invalid = true
            return
        }
        onConnect(host)
    }
}
