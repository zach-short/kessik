import SwiftUI

/// Shown after a login to an address that works on one network only, such as a `.local` name or a
/// Wi-Fi address. It offers the Mac's Tailscale address, which works on any network. A Mac saved
/// with a Wi-Fi address in Tailscale's range gets the offer too. "Not now" hides it for that address.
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
                     text: "`\(link.host.hostname)` works only on this Wi-Fi. The Mac's Tailscale address, `\(address)`, works on any network while Tailscale is on.") {
                    Button {
                        Task { await use(address) }
                    } label: {
                        Group {
                            if checking { ProgressView() } else { Text("Use \(address)").lineLimit(1).truncationMode(.middle) }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(checking)
                }
            } else if link.tailscaleMissing {
                card(icon: "wifi",
                     title: "This Mac works on this Wi-Fi only",
                     text: "To connect away from home, put the Mac and this phone on Tailscale. The app finds the Mac's address the next time you connect.") {
                    Button {
                        guide = .connectMac
                    } label: {
                        Text("How to connect").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(Theme.textPrimary)
                }
            }
        }
    }

    /// The offer card, with the problem from a failed check as a notice under it.
    private func card(icon: String, title: String, text: String,
                      @ViewBuilder action: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                Label(title, systemImage: icon)
                    .font(.headline)
                    .foregroundStyle(Theme.textPrimary)
                Text(LocalizedStringKey(text))
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                action()
                    .controlSize(.large)
                    .padding(.top, Theme.Space.xs)
                Button("Not now") { dismissed = link.host.hostname }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .padding(Theme.Space.l)
            .card()
            if let problem {
                Notice(problem, icon: "exclamationmark.triangle")
            }
        }
        .sheet(item: $guide) { GuideSheet(guide: $0, from: .sessions) }
    }

    /// Checks that this phone reaches the address first, so a phone without Tailscale on keeps the
    /// address that works. The saved host key and password carry over to the new address.
    private func use(_ address: String) async {
        checking = true
        problem = nil
        defer { checking = false }
        let old = link.host
        var host = old
        host.hostname = address
        guard await MacFinder.canReach(address, port: host.port) else {
            problem = "This phone cannot reach \(address). Turn on Tailscale on this phone, then try again."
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
