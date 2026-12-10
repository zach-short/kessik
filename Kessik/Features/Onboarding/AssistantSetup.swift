// The Assistant setup flow is Kessik Home only (design 7 and 8.1). The public edition compiles
// this file empty, so it holds no Assistant screen and no Assistant name.
#if KESSIK_HOME
import SwiftUI
import Citadel

/// The result of the live check at the end of the Assistant setup flow. It names the one part
/// that is missing on the Mac, as one calm sentence, and never holds a raw error or a hostname.
enum AssistantCheck: Equatable {
    /// The assistant answered and its model is loaded.
    case works
    /// The assistant answered, but its model is not loaded yet.
    case modelNotReady
    /// The assistant's Mac user logged in, but the assistant did not answer.
    case notInstalled
    /// The Mac refused the assistant's user: this phone's key is not on that user.
    case userRefused
    /// No Mac is saved yet.
    case noMac
    /// Any other failure, as the calm sentence Sessions shows for it.
    case other(String)

    var sentence: String {
        switch self {
        case .works: "The assistant runs on the Mac, and the model is ready."
        case .modelNotReady: "The assistant runs on the Mac, but the model is not ready yet. Check again in a minute."
        case .notInstalled: "The assistant user logs in, but the assistant is not installed on the Mac."
        case .userRefused: "The Mac refused the assistant user. Add this phone's key to that user on the Mac."
        case .noMac: "No Mac yet. Add a Mac in Sessions, then check again."
        case .other(let text): text
        }
    }

    /// Maps an error from the ping. A refused login means the key is not on the assistant's user;
    /// a reply that is not the assistant's, or a command that fails, means it is not installed.
    @MainActor static func classify(_ error: Error, host: Host) -> AssistantCheck {
        if case SSHClientError.allAuthenticationOptionsFailed = error { return .userRefused }
        if error is AssistantLink.Refused || error is SSHClient.CommandFailed { return .notInstalled }
        return .other(SSHSession.calm(SSHSession.message(for: error, host: host), host: host))
    }

    /// Runs the check: a ping, then the model state. `ping` and `modelReady` are seams for tests.
    /// A health reply that fails after a good ping does not fail the check: the ping proves the
    /// assistant runs.
    @MainActor static func run(hasMac: Bool, host: Host,
                               ping: () async throws -> Void,
                               modelReady: () async throws -> Bool) async -> AssistantCheck {
        guard hasMac else { return .noMac }
        do {
            try await ping()
        } catch {
            return classify(error, host: host)
        }
        guard let ready = try? await modelReady() else { return .works }
        return ready ? .works : .modelNotReady
    }
}

/// The Assistant setup flow (design 7, Kessik Home only): what the assistant needs on the Mac,
/// the Mac user it logs in as, then a live check that names what is missing. The last step turns
/// the Assistant tab on. No step asks for a password.
struct AssistantSetupFlow: View {
    var onClose: () -> Void

    @Environment(AppStore.self) private var store
    @Environment(AssistantLink.self) private var assistant
    @AppStorage(SettingsKey.assistantEnabled) private var enabled = false
    @AppStorage(SettingsKey.assistantUser) private var user = "agent"
    @State private var index = 0
    @State private var busy = false
    @State private var check: AssistantCheck?

    private let eyebrow = "Set up the Assistant"

    var body: some View {
        StepFlow(steps: steps, index: $index, onClose: onClose)
            .onChange(of: user) { assistant.disconnect() }
    }

    private var steps: [FlowStep] {
        [
            FlowStep(id: "needs", eyebrow: eyebrow, question: "What the Mac needs.",
                     sentence: "The assistant runs on your Mac, and chats and facts stay there. The Mac needs three parts.",
                     primary: CalmAction("Next") { next() }) {
                CalmCard {
                    ListRow("The assistant", subtitle: "Installed on the Mac", icon: "shippingbox")
                    ListRow("Its own Mac user", subtitle: "With this phone's key", icon: "person.badge.key")
                    ListRow("The local model", subtitle: "Loaded on the Mac", icon: "cpu")
                }
            },
            FlowStep(id: "user", eyebrow: eyebrow, question: "The assistant's Mac user.",
                     sentence: "The assistant logs in as its own user, not as you, so it can only answer chats. The usual name is agent.",
                     primary: CalmAction("Next") { next() },
                     primaryEnabled: !user.trimmingCharacters(in: .whitespaces).isEmpty) {
                TextField("Assistant user", text: $user, prompt: Text(verbatim: "agent"))
                    .textContentType(.username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.next)
                    .onSubmit { next() }
                    .padding(.horizontal, Theme.Space.l)
                    .padding(.vertical, Theme.Space.s)
                    .frame(minHeight: 44)
                    .card()
            },
            FlowStep(id: "check", eyebrow: eyebrow, question: "Check the Mac.",
                     sentence: "Kessik logs in as the assistant user and asks the assistant to answer.",
                     primary: checkAction, busy: busy) {
                if let check {
                    Text(verbatim: check.sentence)
                        .font(.body)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            },
        ]
    }

    /// "Check" first; "Turn on Assistant" once the check passes; "Check again" otherwise.
    private var checkAction: CalmAction {
        switch check {
        case .works?: CalmAction(enabled ? "Done" : "Turn on Assistant") { finish() }
        case nil: CalmAction("Check") { Task { await runCheck() } }
        default: CalmAction("Check again") { Task { await runCheck() } }
        }
    }

    private func next() {
        withAnimation(.snappy) { index = min(index + 1, 2) }
    }

    private func runCheck() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        check = nil
        let mac = store.activeMac
        let host = mac.map { AssistantLink.host(for: $0, user: user) } ?? .unset
        check = await AssistantCheck.run(
            hasMac: mac != nil, host: host,
            ping: {
                guard let mac else { return }
                _ = try await assistant.call(AssistantReply.Ping.self, to: mac, user: user, "ping")
            },
            modelReady: {
                guard let mac else { return false }
                return try await assistant.call(AssistantReply.HealthReply.self, to: mac, user: user, "health").health.primaryModel
            })
    }

    private func finish() {
        enabled = true
        onClose()
    }
}

#Preview {
    AssistantSetupFlow {}
        .environment(AppStore.preview)
        .environment(AssistantLink())
        .preferredColorScheme(.dark)
}
#endif
