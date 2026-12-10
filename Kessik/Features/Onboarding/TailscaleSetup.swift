import SwiftUI

/// The result of the live check at the end of the Tailscale setup flow, as one calm sentence. It
/// never holds the Tailscale address or the saved hostname: those show in Edit Mac only.
enum TailscaleCheck: Equatable {
    /// The saved address is already the Mac's Tailscale address, and this phone reaches it.
    case works
    /// The Mac has a Tailscale address that this phone reaches. Kessik can switch to it.
    /// `keyLogin` is true when a login with the phone's key alone worked on the old address, so
    /// the session can connect again on the new one without a password.
    case ready(address: String, keyLogin: Bool)
    /// Kessik switched the saved Mac to its Tailscale address.
    case switched
    /// The Mac has no Tailscale address.
    case macMissing
    /// The Mac has a Tailscale address, but this phone does not reach it.
    case phoneMissing
    /// No Mac is saved yet.
    case noMac
    /// The Mac has no key or saved password, so the check cannot log in alone.
    case needsLogin
    /// Any other failure, as the calm sentence Sessions shows for it.
    case other(String)

    var sentence: String {
        switch self {
        case .works: "The Mac already uses Tailscale. It works away from home while Tailscale is on."
        case .ready(_, true): "The Mac answers on Tailscale. Open sessions connect again on the new address with this phone's key."
        case .ready(_, false): "The Mac answers on Tailscale. Open sessions connect again on the new address, and Sessions asks for the Mac password."
        case .switched: "Kessik now uses the Tailscale address. It works on any network while Tailscale is on."
        case .macMissing: "The Mac is not on Tailscale yet. Open Tailscale on the Mac and log in, then check again."
        case .phoneMissing: "The Mac is on Tailscale, but this phone does not reach it. Turn on Tailscale on this phone, then check again."
        case .noMac: "No Mac yet. Add a Mac in Sessions, then check again."
        case .needsLogin: "Log in on Sessions first, then check again."
        case .other(let text): text
        }
    }

    /// True when the switch can connect again alone: the phone's key was proved on the old address.
    var reconnectsAlone: Bool {
        if case .ready(_, true) = self { return true }
        return false
    }

    /// Reads the Mac's answer to `TailscaleAddress.command`. A saved name under `.ts.net`, or a
    /// saved address that is the Mac's own Tailscale address, is already a Tailscale address.
    /// `keyWorks` logs in with the phone's key alone on the old address; it runs only when there
    /// is an address to switch to.
    static func evaluate(hostname: String, port: Int, output: String,
                         reach: (String, Int) async -> Bool,
                         keyWorks: () async -> Bool = { false }) async -> TailscaleCheck {
        let address = TailscaleAddress.parse(output)
        let saved = hostname.lowercased()
        if saved.hasSuffix(".ts.net") || (address != nil && address == hostname) {
            return await reach(hostname, port) ? .works : .phoneMissing
        }
        guard let address else { return .macMissing }
        guard await reach(address, port) else { return .phoneMissing }
        return .ready(address: address, keyLogin: await keyWorks())
    }

    /// Runs the check. `fetch` logs in and runs `TailscaleAddress.command` on the Mac; `reach`
    /// tries a connection from this phone; `keyWorks` logs in with the key alone. All three are
    /// seams for tests.
    @MainActor static func run(hasMac: Bool, canLogIn: Bool, host: Host,
                               fetch: () async throws -> String,
                               reach: (String, Int) async -> Bool,
                               keyWorks: () async -> Bool = { false }) async -> TailscaleCheck {
        guard hasMac else { return .noMac }
        guard canLogIn else { return .needsLogin }
        let output: String
        do {
            output = try await fetch()
        } catch is MacLink.NeedsLogin {
            return .needsLogin
        } catch {
            return .other(SSHSession.calm(SSHSession.message(for: error, host: host), host: host))
        }
        return await evaluate(hostname: host.hostname, port: host.port, output: output, reach: reach,
                              keyWorks: keyWorks)
    }

    /// The saved Mac with its Tailscale address in place of the old one. The name, the user name,
    /// the port and the rest stay.
    static func switching(_ host: Host, to address: String) -> Host {
        var moved = host
        moved.hostname = address
        return moved
    }
}

/// The Tailscale setup flow (design 7): reach the Mac away from home. Put the Mac on Tailscale,
/// put this phone on Tailscale, then a live check that logs in to the Mac, asks for its Tailscale
/// address and tries it from this phone. No step asks for a password, and the flow saves none.
struct TailscaleSetupFlow: View {
    var onClose: () -> Void

    @Environment(AppStore.self) private var store
    @Environment(MacLink.self) private var link
    @State private var index = 0
    @State private var busy = false
    @State private var check: TailscaleCheck?

    private let eyebrow = "Use away from home"

    var body: some View {
        StepFlow(steps: steps, index: $index, onClose: onClose)
    }

    private var steps: [FlowStep] {
        [
            FlowStep(id: "mac", eyebrow: eyebrow, question: "Put the Mac on Tailscale.",
                     sentence: "Tailscale makes a private network for your own devices, so this phone reaches the Mac from any network. On the Mac, install Tailscale and log in.",
                     primary: CalmAction("Next") { next() }) {
                ShowDetails {
                    Text("Tailscale is free for personal use. Get it from the Mac App Store or from tailscale.com. Kessik does not need any other change on the Mac.")
                        .font(.appSubheadline)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            },
            FlowStep(id: "phone", eyebrow: eyebrow, question: "Put this phone on Tailscale.",
                     sentence: "Install Tailscale from the App Store on this phone. Log in with the same account as the Mac, then turn it on.",
                     primary: CalmAction("Next") { next() }),
            FlowStep(id: "check", eyebrow: eyebrow, question: "Check the Mac.",
                     sentence: "Kessik logs in to the Mac, asks for its Tailscale address, and tries that address from this phone.",
                     primary: checkAction, busy: busy) {
                if let check {
                    Text(verbatim: check.sentence)
                        .font(.appBody)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            },
        ]
    }

    /// One primary action for each result: check, use the address, or done.
    private var checkAction: CalmAction {
        switch check {
        case nil: CalmAction("Check") { Task { await runCheck() } }
        case .ready(let address, let keyLogin)?:
            CalmAction("Use the Tailscale address") { use(address, reconnect: keyLogin) }
        case .works?, .switched?: CalmAction("Done", run: onClose)
        default: CalmAction("Check again") { Task { await runCheck() } }
        }
    }

    private func next() {
        withAnimation(.snappy) { index += 1 }
    }

    private func runCheck() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        check = nil
        let host = link.host
        let canLogIn = link.state == .connected || Credentials.available(for: host)
        check = await TailscaleCheck.run(
            hasMac: store.activeMac != nil, canLogIn: canLogIn, host: host,
            fetch: {
                _ = try await link.ensureConnected()
                return try await link.run(TailscaleAddress.command)
            },
            reach: { await MacFinder.canReach($0, port: $1) },
            keyWorks: { await OnboardingFlow.checkKey(on: host) == .works })
    }

    /// Saves the Mac with its Tailscale address. The saved host key carries over, so the next login
    /// does not ask to trust the Mac again. A saved password does not carry over: this flow saves
    /// no password. The session connects again alone only when the check proved the key; otherwise
    /// Sessions asks for the password, as the sentence before the tap said.
    private func use(_ address: String, reconnect: Bool) {
        let old = link.host
        let host = TailscaleCheck.switching(old, to: address)
        TOFUHostKeyValidator.copyTrust(from: old, to: host)
        store.saveMac(host, activate: true)
        link.use(host)
        if reconnect { link.connect(password: nil) }
        check = .switched
    }
}

#Preview {
    TailscaleSetupFlow {}
        .environment(AppStore.preview)
        .environment(MacLink(host: AppStore.preview.hosts[0]))
        .preferredColorScheme(.dark)
}
