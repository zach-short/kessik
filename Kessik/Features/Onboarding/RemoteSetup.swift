import SwiftUI

/// The result of the live check at the end of the Remote setup flow, as one calm sentence. It
/// never holds a raw error, a hostname or an address.
enum RemoteCheck: Equatable {
    /// Kessik Remote answered and the Mac lets it move the pointer.
    case works
    /// Kessik Remote answered, but Accessibility is off for it.
    case needsAccess
    /// The token file is not on the Mac: Kessik Remote was never opened there.
    case notInstalled
    /// The token is there, but nothing answers on the remote port.
    case notRunning
    /// Kessik Remote refused the token.
    case refused
    /// No Mac is saved yet.
    case noMac
    /// The Mac has no key or saved password, so the check cannot log in alone.
    case needsLogin
    /// Any other failure, as the calm sentence Sessions shows for it.
    case other(String)

    var sentence: String {
        switch self {
        case .works: "Kessik Remote answered, and the Mac lets it move the pointer."
        case .needsAccess: "Kessik Remote answered, but the Mac does not allow it yet. Turn it on under Accessibility, then check again."
        case .notInstalled: "Kessik Remote is not on the Mac yet. Install it and open it once, then check again."
        case .notRunning: "Kessik Remote is on the Mac, but it does not run. Open it on the Mac, then check again."
        case .refused: "Kessik Remote refused this phone. Quit it on the Mac, open it again, then check again."
        case .noMac: "No Mac yet. Add a Mac in Sessions, then check again."
        case .needsLogin: "Log in on Sessions first, then check again."
        case .other(let text): text
        }
    }

    /// Maps the remote's state after a connect. A state that is still idle or connecting means
    /// Kessik Remote did not answer in time.
    @MainActor static func classify(_ state: RemoteLink.State, host: Host) -> RemoteCheck {
        switch state {
        case .connected(trusted: true): return .works
        case .connected(trusted: false): return .needsAccess
        case .idle, .connecting: return .notRunning
        case .failed(let message):
            switch message {
            case RemoteLink.notInstalled: return .notInstalled
            case RemoteLink.notRunning, RemoteLink.closed: return .notRunning
            case RemoteLink.denied: return .refused
            case MacLink.NeedsLogin().errorDescription: return .needsLogin
            default: return .other(SSHSession.calm(message, host: host))
            }
        }
    }

    /// Runs the check. `connect` connects the remote and returns its state once it settles; it is
    /// a seam for tests.
    @MainActor static func run(hasMac: Bool, canLogIn: Bool, host: Host,
                               connect: () async -> RemoteLink.State) async -> RemoteCheck {
        guard hasMac else { return .noMac }
        guard canLogIn else { return .needsLogin }
        return classify(await connect(), host: host)
    }
}

/// The Remote setup flow (design 7): install Kessik Remote on the Mac, allow it under
/// Accessibility (with a picture of that System Settings page), then a live check. The last step
/// turns the Remote tab on. No step asks for a password.
struct RemoteSetupFlow: View {
    var onClose: () -> Void

    @Environment(AppStore.self) private var store
    @Environment(MacLink.self) private var link
    @Environment(RemoteLink.self) private var remote
    @AppStorage(SettingsKey.remoteEnabled) private var enabled = false
    @State private var index = 0
    @State private var busy = false
    @State private var check: RemoteCheck?

    private let eyebrow = "Set up Remote"

    var body: some View {
        StepFlow(steps: steps, index: $index, onClose: onClose)
    }

    private var steps: [FlowStep] {
        [
            FlowStep(id: "install", eyebrow: eyebrow, question: "Install Kessik Remote on the Mac.",
                     sentence: "Kessik Remote is a small Mac app. It moves the pointer and sends keys for this phone, for a Mac that is connected to a TV or monitor.",
                     primary: CalmAction("Next") { next() }) {
                ShowDetails {
                    VStack(alignment: .leading, spacing: Theme.Space.s) {
                        Text("To build it from the Kessik source, open Terminal on the Mac, go to the Kessik folder and run this command. It opens Kessik Remote when it is done.")
                            .font(.appSubheadline)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        InsetQuote(text: "scripts/kessik remote", mono: true)
                    }
                }
            },
            FlowStep(id: "access", eyebrow: eyebrow, question: "Allow Kessik Remote.",
                     sentence: "On the Mac, open System Settings > Privacy & Security > Accessibility, then turn on Kessik Remote.",
                     primary: CalmAction("Next") { next() }) {
                AccessibilityPicture()
            },
            FlowStep(id: "check", eyebrow: eyebrow, question: "Check the Mac.",
                     sentence: "Kessik logs in to the Mac and asks Kessik Remote to answer.",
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

    /// "Check" first; "Turn on Remote" once the check passes; "Check again" after a failure.
    private var checkAction: CalmAction {
        switch check {
        case .works?: CalmAction(enabled ? "Done" : "Turn on Remote") { finish() }
        case nil: CalmAction("Check") { Task { await runCheck() } }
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
        check = await RemoteCheck.run(hasMac: store.activeMac != nil, canLogIn: canLogIn, host: host) {
            await remote.connect(through: link)
            // Kessik Remote answers the token at once; RemoteLink gives up after 5 seconds.
            for _ in 0..<35 where remote.state == .connecting {
                try? await Task.sleep(for: .milliseconds(200))
            }
            return remote.state
        }
    }

    private func finish() {
        enabled = true
        onClose()
    }
}

/// A drawing of the System Settings page where Kessik Remote gets Accessibility: the path at the
/// top, then the app's row with its switch on. It stays a picture at accessibility sizes, and
/// VoiceOver reads it as one sentence.
struct AccessibilityPicture: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Theme.Space.s) {
                Image(systemName: "chevron.left")
                    .font(.appCaption.weight(.semibold))
                    .foregroundStyle(Theme.textTertiary)
                Text(verbatim: "Accessibility")
                    .font(.appSubheadline.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
            }
            .padding(.horizontal, Theme.Space.l)
            .padding(.vertical, Theme.Space.m)
            Hairline()
            Text(verbatim: "Allow the apps below to control your computer.")
                .font(.appCaption)
                .foregroundStyle(Theme.textSecondary)
                .padding(.horizontal, Theme.Space.l)
                .padding(.top, Theme.Space.m)
            HStack(spacing: Theme.Space.m) {
                Image(systemName: "av.remote")
                    .font(.appFootnote.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .frame(width: 28, height: 28)
                    .background(Theme.surfaceRaised, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                Text(verbatim: "Kessik Remote")
                    .font(.appSubheadline)
                    .foregroundStyle(Theme.textPrimary)
                Spacer(minLength: 0)
                Capsule()
                    // Neutral, so the one accent stays on the primary button. The knob on the
                    // right still reads as "on".
                    .fill(Theme.textSecondary)
                    .frame(width: 36, height: 22)
                    .overlay(alignment: .trailing) {
                        Circle().fill(.white).frame(width: 18, height: 18).padding(.trailing, 2)
                    }
            }
            .padding(Theme.Space.m)
            .background(Theme.surfaceRaised.opacity(0.5),
                        in: RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous))
            .padding(Theme.Space.m)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("A picture of System Settings on the Mac: Privacy & Security, Accessibility, with Kessik Remote turned on.")
    }
}

#Preview {
    RemoteSetupFlow {}
        .environment(AppStore.preview)
        .environment(MacLink(host: AppStore.preview.hosts[0]))
        .environment(RemoteLink())
        .preferredColorScheme(.dark)
}
