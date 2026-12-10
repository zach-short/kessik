import SwiftUI

/// The active Mac's name and status dot at the top of the Sessions tab. A tap opens the Mac
/// menu: a plain shell without tmux, a shell on another host, the saved Macs to switch to,
/// Refresh and Disconnect.
struct MacMenu: View {
    @Environment(AppStore.self) private var store
    @Environment(MacLink.self) private var link
    var onOpenShell: () -> Void
    var onConnectOther: () -> Void
    var onRefresh: () -> Void

    var body: some View {
        Menu {
            Section {
                Button("Open a shell", systemImage: "apple.terminal", action: onOpenShell)
                    .disabled(!link.host.isSet)
                Button("Connect to another host", systemImage: "network", action: onConnectOther)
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
        } label: {
            HStack(spacing: Theme.Space.s) {
                StatusDot(status: status)
                Text(name)
                    .font(.headline)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Image(systemName: "chevron.down")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.textTertiary)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(name), \(stateText)")
        }
        .accessibilityHint("Opens the Mac menu")
    }

    private var name: String { link.host.isSet ? link.host.name : "No Mac" }

    private var status: Host.Status {
        switch link.state {
        case .connected: .online
        case .failed: .unreachable
        case .connecting, .needsPassword: .unknown
        }
    }

    private var stateText: String {
        switch link.state {
        case .connected: "connected"
        case .connecting: "connecting"
        case .failed: "not reachable"
        case .needsPassword: "not connected"
        }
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
