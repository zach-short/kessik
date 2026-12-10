import SwiftUI
import Darwin

// The Computers part of the Sessions sheet (design 5.6): one row per saved Mac with its name, when
// it was checked and one state line, then Check again, a Remote row and the Add a Mac button.
// A Mac shows by its short name only, never by an address.

/// What the last check found about one Mac.
enum MacReach: Equatable {
    case reachable
    case asleepOrOff
    case tailscaleOffOnPhone
    /// The active Mac has no login now. The sheet does not start one.
    case notLoggedIn
    /// Face ID is on, so a background check would show a Face ID prompt.
    case needsFaceID

    /// The one state line of a Computers row.
    var line: String {
        switch self {
        case .reachable: "Reachable"
        case .asleepOrOff: "Asleep or off the network"
        case .tailscaleOffOnPhone: "Tailscale is off on this phone"
        case .notLoggedIn: "Not logged in"
        case .needsFaceID: "Open it to check, Face ID is on"
        }
    }

    /// A Mac that did not answer is Tailscale-off only when it is saved by a tailnet name or a
    /// tailnet address and this phone has no Tailscale address now. Any other miss is the Mac.
    static func of(answered: Bool, host: Host, phoneTailscaleUp: Bool) -> MacReach {
        if answered { return .reachable }
        if TailnetName.matches(host.hostname), !phoneTailscaleUp { return .tailscaleOffOnPhone }
        return .asleepOrOff
    }
}

/// Tells a tailnet name or address from a Wi-Fi one, and whether this phone has a tailnet address.
enum TailnetName {
    static func matches(_ hostname: String) -> Bool {
        let name = hostname.lowercased()
        if name.hasSuffix(".ts.net") { return true }
        return isTailnetAddress(name)
    }

    /// 100.64.0.0/10, the range Tailscale hands out.
    static func isTailnetAddress(_ text: String) -> Bool {
        let parts = text.split(separator: ".", omittingEmptySubsequences: false).compactMap { Int($0) }
        guard parts.count == 4, parts.allSatisfy({ (0...255).contains($0) }) else { return false }
        return parts[0] == 100 && (64...127).contains(parts[1])
    }

    /// True when a `utun` interface of this phone holds an address in the tailnet range, which is
    /// where Tailscale puts its own. A VPN of another kind has other addresses.
    static var phoneHasTailscale: Bool {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return false }
        defer { freeifaddrs(list) }
        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let entry = cursor?.pointee {
            defer { cursor = entry.ifa_next }
            guard let address = entry.ifa_addr, address.pointee.sa_family == sa_family_t(AF_INET),
                  String(cString: entry.ifa_name).hasPrefix("utun") else { continue }
            let value = address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { UInt32(bigEndian: $0.pointee.sin_addr.s_addr) }
            let high = Int(value >> 24), next = Int((value >> 16) & 0xFF)
            if high == 100, (64...127).contains(next) { return true }
        }
        return false
    }
}

/// A pill button: a capsule with a label. `filled` uses the accent.
struct SessionPillButton: View {
    var title: String
    var systemImage: String?
    var filled = false
    var action: (() -> Void)?

    var body: some View {
        if let action {
            Button(action: action) { label }.buttonStyle(.plain)
        } else {
            label
        }
    }

    var label: some View {
        HStack(spacing: Theme.Space.s) {
            if let systemImage { Image(systemName: systemImage).font(.appSubheadline.weight(.semibold)) }
            Text(title).font(.appSubheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(filled ? Color.white : Theme.textPrimary)
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, Theme.Space.s)
        .frame(minHeight: 44)
        .background(filled ? Theme.accent : Theme.surfaceRaised, in: Capsule())
        .contentShape(Capsule())
    }
}

struct ComputersCard: View {
    var macs: [Host]
    var activeID: UUID?
    var reach: [UUID: MacReach]
    var checked: [UUID: Date]
    var checkedAt: Date?
    var checking: Bool
    var onEdit: (Host) -> Void
    var onCheckAgain: () -> Void
    var onRemote: () -> Void
    var onShell: () -> Void
    var onOtherHost: () -> Void
    var onAddMac: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    /// Two sections of the Sessions list: the Macs and their tools, then the check line and Add a
    /// Mac on the page. Each Mac is one row with its state as the subtitle; a Mac that did not
    /// answer, is not logged in or waits for Face ID says so there, not in a line of its own.
    var body: some View {
        Group {
            Section {
                ForEach(macs) { host in
                    Button { onEdit(host) } label: { macRow(host) }
                        .accessibilityHint("Opens Edit Mac")
                        .sessionListRow()
                }
                if activeID != nil {
                    Button(action: onRemote) {
                        ListRow("Remote", subtitle: "Use the active Mac as a trackpad", icon: "av.remote") { chevron }
                    }
                    .sessionListRow()
                    Button(action: onShell) {
                        ListRow("Open a shell", subtitle: "A plain terminal on the active Mac", icon: "apple.terminal") { chevron }
                    }
                    .sessionListRow()
                }
                Button(action: onOtherHost) {
                    ListRow("Connect to another host", subtitle: "One time, without saving it", icon: "network") { chevron }
                }
                .sessionListRow()
            } header: {
                SectionLabel("Computers").textCase(nil)
            }
            Section {
                checkedLine
                    .padding(.horizontal, Theme.Space.l)
                    .pageRow()
                SessionPillButton(title: "Add a Mac", systemImage: "plus", action: onAddMac)
                    .padding(.horizontal, Theme.Space.l)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .pageRow()
            }
        }
    }

    private var chevron: some View {
        Image(systemName: "chevron.right")
            .font(.appFootnote.weight(.semibold))
            .foregroundStyle(Theme.textQuaternary)
            .accessibilityHidden(true)
    }

    private func macRow(_ host: Host) -> some View {
        let state = reach[host.id]
        return HStack(spacing: Theme.Space.m) {
            Image(systemName: "desktopcomputer")
                .font(.appBody.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 40, height: 40)
                .background(Theme.surfaceRaised, in: RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: Theme.Space.s) {
                    Text(host.name)
                        .font(.appHeadline)
                        .foregroundStyle(Theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    if host.id == activeID {
                        Text("Active")
                            .font(.appCaption.weight(.semibold))
                            .foregroundStyle(Theme.accent)
                    }
                }
                Text(state?.line ?? "Not checked yet")
                    .font(.appSubheadline)
                    .foregroundStyle(state == .reachable ? Theme.online : Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if checked[host.id] != nil {
                    Text(checkedText(host))
                        .font(.appSubheadline)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            chevron
        }
        .padding(.vertical, Theme.Space.m)
        .padding(.horizontal, Theme.Space.l)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func checkedText(_ host: Host) -> String {
        checked[host.id].map { "Checked \(SessionAge.text($0))" } ?? "Not checked yet"
    }

    private var checkedLine: some View {
        let text = checking ? "Checking..." : (checkedAt.map { "Checked \(SessionAge.text($0))" } ?? "Not checked yet")
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.xs))
            : AnyLayout(HStackLayout(spacing: Theme.Space.s))
        return layout {
            Text(text)
                .font(.appSubheadline)
                .foregroundStyle(Theme.textSecondary)
            if !typeSize.isAccessibilitySize { Text("·").foregroundStyle(Theme.textQuaternary).accessibilityHidden(true) }
            Button("Check again", action: onCheckAgain)
                .buttonStyle(.borderless)
                .font(.appSubheadline.weight(.semibold))
                .foregroundStyle(Theme.accent)
                .frame(minHeight: 44)
                .disabled(checking)
        }
    }
}
