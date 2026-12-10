import SwiftUI

/// The Mac menu at the top right of the Sessions page: use another Mac, the saved Macs to switch
/// to, Refresh and Disconnect, and under a divider a plain shell without tmux. The state of the
/// connection is the page sentence, so the menu holds no dot and no name.
struct MacMenu: View {
    @Environment(AppStore.self) private var store
    @Environment(MacLink.self) private var link
    var onOpenShell: () -> Void
    var onConnectOther: () -> Void
    var onRefresh: () -> Void

    var body: some View {
        Menu {
            Section {
                Button("Use another Mac", systemImage: "network", action: onConnectOther)
            }
            if store.hosts.count > 1 {
                Section("Mac") {
                    Picker("Mac", selection: activeID) {
                        ForEach(store.hosts) { host in
                            Text(host.name).tag(Optional(host.id))
                        }
                    }
                    .pickerStyle(.inline)
                }
            }
            if link.state == .connected {
                Section {
                    Button("Refresh", systemImage: "arrow.clockwise", action: onRefresh)
                    Button("Disconnect", systemImage: "bolt.horizontal.circle") { link.disconnect() }
                }
            }
            Section {
                Button("Open a shell", systemImage: "apple.terminal", action: onOpenShell)
                    .disabled(!link.host.isSet)
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 32, height: 32)
                .background(Theme.surfaceRaised, in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
                .accessibilityLabel("Mac menu")
        }
        .accessibilityHint("Opens the Mac menu")
    }

    /// Picking a Mac makes the Sessions tab use it, as a tap in Settings > Macs does.
    private var activeID: Binding<UUID?> {
        Binding {
            store.activeMac?.id
        } set: { id in
            guard let host = store.hosts.first(where: { $0.id == id }) else { return }
            store.useMac(host)
            link.use(store.activeMac ?? .unset)
        }
    }
}
