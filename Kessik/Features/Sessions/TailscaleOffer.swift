import SwiftUI

struct TailscaleOffer: View {
    @Environment(AppStore.self) private var store
    @Environment(MacLink.self) private var link
    @AppStorage("tailscaleOfferDismissed") private var dismissed = ""
    @State private var checking = false
    @State private var problem: String?
    @State private var guide: Guide?

    var body: some View {
        let hostname = link.host.hostname
        if TailscaleAddress.mayBeLanOnly(hostname), dismissed != hostname {
            if let address = link.tailscaleAddress, address != hostname {
                card(icon: "network",
                     title: "Use this Mac away from home",
                     text: "The saved address works only on this Wi-Fi. The Mac also has a Tailscale address, which works on any network while Tailscale is on.",
                     action: CalmAction("Use the Tailscale address") { Task { await use(address) } })
            } else if link.tailscaleMissing {
                card(icon: "wifi",
                     title: "This Mac works on this Wi-Fi only",
                     text: "To connect away from home, put the Mac and this phone on Tailscale. The app finds the Mac the next time you connect.",
                     action: CalmAction("How to connect") { guide = .connectMac })
            }
        }
    }

    private func card(icon: String, title: String, text: String, action: CalmAction) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            CalmCard(header: CardHeaderRow(icon: icon, title: title)) {
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    Text(verbatim: text)
                        .font(.appSubheadline)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let problem {
                        Text(verbatim: problem)
                            .font(.appSubheadline)
                            .foregroundStyle(Theme.warning)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Button(action: action.run) {
                        if checking { ProgressView().tint(.white) } else { Text(action.title) }
                    }
                    .buttonStyle(.calmPrimary)
                    .disabled(checking)
                    CalmActionButton(CalmAction("Not now", role: .plain) { dismissed = link.host.hostname })
                }
                .padding(Theme.Space.l)
            }
        }
        .sheet(item: $guide) { GuideSheet(guide: $0, from: .sessions) }
    }

    /// Checks that this phone reaches the address first, so a phone without Tailscale on keeps the
    private func use(_ address: String) async {
        checking = true
        problem = nil
        defer { checking = false }
        let old = link.host
        var host = old
        host.hostname = address
        guard await MacFinder.canReach(address, port: host.port) else {
            problem = "This phone cannot reach the Tailscale address. Turn on Tailscale on this phone, then try again."
            return
        }
        TOFUHostKeyValidator.copyTrust(from: old, to: host)
        if let password = SavedPassword.get(for: old) {
            SavedPassword.save(password, for: host)
        }
        store.saveMac(host, activate: true)
        link.use(host)
        if Credentials.available(for: host) {
            link.connect(password: nil)
        }
    }
}
