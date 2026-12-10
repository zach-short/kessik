import SwiftUI
import Citadel

extension SettingsKey {
    /// True once the first-run flow ended, by Done, by Skip or by Close. A phone that already has
    /// a Mac counts as done, so an update never shows the flow.
    static let onboardingDone = "onboardingDone"
}

/// When the first-run flow shows (design 7).
enum OnboardingGate {
    static func shouldShow(done: Bool, hasMacs: Bool) -> Bool { !done && !hasMacs }
}

/// The four first-run steps, in order (design 7).
enum OnboardingStep: Int, CaseIterable {
    case welcome, findMac, logIn, done
}

/// The Mac a flow is adding, before it is saved. A Mac found on this Wi-Fi fills the name,
/// hostname and port; a typed address fills what it holds. A plain value, so the rules test
/// without the app.
struct MacDraft: Equatable {
    var name = ""
    var hostname = ""
    var port = 22
    var username = ""
    /// The name of the found Mac that is picked, if one is.
    var pickedName: String?

    /// Uses a Mac from the Bonjour list. Its hostname is empty until Bonjour resolves it.
    mutating func pick(_ found: MacFinder.Found) {
        pickedName = found.name
        name = found.name
        hostname = found.hostname ?? ""
        port = found.port
    }

    /// Reads a typed address: a hostname, `user@host`, `user@host:port` or a pasted `ssh` line.
    /// A user in the line fills the user name; otherwise the user name stays as typed.
    mutating func enter(address text: String) {
        pickedName = nil
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let line = SSHLine.parse(trimmed) {
            hostname = line.hostname
            port = line.port
            if let user = line.username, !user.isEmpty { username = user }
        } else {
            hostname = trimmed.contains(where: \.isWhitespace) ? "" : trimmed
            port = 22
        }
        name = Self.shortName(for: hostname)
    }

    var hasAddress: Bool { !hostname.isEmpty }

    /// The Mac to save, or nil while the address or the user name is missing.
    var host: Host? {
        let user = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard hasAddress, !user.isEmpty else { return nil }
        return Host(name: name.isEmpty ? Self.shortName(for: hostname) : name,
                    hostname: hostname, port: port, username: user)
    }

    /// The Mac to save for `host`. A saved Mac with the same login (hostname, port and user name)
    /// and no jump host is used again, so running setup again does not add a second Mac.
    static func reusing(_ host: Host, from saved: [Host]) -> Host {
        saved.first { $0.jump == nil && $0.sameLogin(as: host) } ?? host
    }

    /// The first label of a hostname, such as "mac-mini" for `mac-mini.local`. An IP address
    /// gives the plain word "Mac", so a list never shows an address as a name.
    static func shortName(for hostname: String) -> String {
        let first = hostname.split(separator: ".").first.map(String.init) ?? ""
        if first.isEmpty || first.allSatisfy(\.isNumber) || hostname.contains(":") { return "Mac" }
        return first
    }
}

/// The one sentence for the search for Macs on this Wi-Fi. It is one state at a time, and it
/// never shows the raw error of the search.
enum MacSearch {
    static let blockedText = "Kessik cannot see this Wi-Fi. Turn on Local Network for Kessik in iOS Settings."

    static func state(foundCount: Int, problem: String?, waited: Bool, openSettings: CalmAction?) -> PageState {
        if let problem {
            if problem.contains("Local Network") { return .offline(blockedText, openSettings) }
            return .error("The search stopped. Enter an address instead.", nil)
        }
        if foundCount > 0 { return .ready("") }
        if !waited { return .loading("Looking for Macs on this Wi-Fi...") }
        return .empty("No Mac found on this Wi-Fi. Turn on Remote Login on the Mac, or enter an address.", nil)
    }
}

/// The result of a login in the "Log in with a key" step, as one calm sentence. It never holds
/// a raw error, a hostname or an address.
enum KeyCheck: Equatable {
    /// The Mac took the key alone.
    case works
    /// The Mac answered and refused the key: it is not in `authorized_keys` yet.
    case keyMissing
    /// The Mac refused the user name and password.
    case refused
    /// The Mac does not take password logins at all, so the key goes on by hand.
    case passwordsOff
    /// Face ID did not unlock the key.
    case unlockFailed
    /// The Mac sent a different host key than the one saved for it.
    case hostKeyChanged
    /// The phone could not make its key, for example Face ID is not set up.
    case keyNotMade
    /// The Mac took the password, but the command that adds the key failed.
    case installFailed
    /// Any other failure, as the calm sentence Sessions shows for it (no hostname, no raw error).
    case other(String)

    /// Thrown when the phone cannot make its key.
    struct KeyNotMade: Error {}
    /// Thrown when the command that adds the key exits with an error.
    struct InstallFailed: Error {}

    var sentence: String {
        switch self {
        case .works: "The Mac answered, and the key works."
        case .keyMissing: "The Mac answered, but the key is not on it yet. Tap Add key."
        case .refused: "The Mac refused the login. Check the user name and the password."
        case .passwordsOff: "This Mac does not take passwords over SSH, so Kessik cannot add the key for you. Add it on the Mac with the steps below."
        case .unlockFailed: "Face ID did not unlock the key. Try again."
        case .hostKeyChanged: "The Mac sent a new host key, so Kessik stopped the login."
        case .keyNotMade: "Kessik could not make a key on this phone. Check that Face ID is set up, then try again."
        case .installFailed: "The Mac took the password, but adding the key failed. Try again."
        case .other(let text): text
        }
    }

    /// Maps a login error. `keyOnly` is true for the live check, where a refused login means the
    /// key is not on the Mac; with a password it means the user name or password is wrong.
    @MainActor static func classify(_ error: Error, host: Host, keyOnly: Bool) -> KeyCheck {
        if case SSHClientError.allAuthenticationOptionsFailed = error { return keyOnly ? .keyMissing : .refused }
        if error is LoginMethods.PasswordsOff { return keyOnly ? .keyMissing : .passwordsOff }
        if error is LoginGate.Failure { return .unlockFailed }
        if error is TOFUHostKeyValidator.Mismatch { return .hostKeyChanged }
        if error is KeyNotMade { return .keyNotMade }
        if error is InstallFailed { return .installFailed }
        return .other(SSHSession.calm(SSHSession.message(for: error, host: host), host: host))
    }
}

/// First run, four steps, one question each, and Close on every step (design 7):
/// 1. what Kessik does, 2. find the Mac, 3. log in with a key, 4. done, which opens Sessions.
struct OnboardingFlow: View {
    /// Called when the flow ends, by Done or by Close.
    var onFinish: () -> Void
    /// Called instead of `onFinish` by "Open Sessions" on Done, when the flow opens over a page
    /// that is not Sessions (About > Guides). Nil means the Sessions tab is already under the flow.
    var onOpenSessions: (() -> Void)? = nil

    @Environment(AppStore.self) private var store
    @Environment(MacLink.self) private var link
    @State private var index = 0
    @State private var draft = MacDraft()
    @State private var enteringAddress = false
    @State private var password = ""
    @State private var busy = false
    @State private var check: KeyCheck?
    /// True when the key goes on the Mac by hand: the Mac takes no password, or the user chose it.
    @State private var byHand = false
    /// This phone's public key line, made when the by-hand steps show.
    @State private var keyLine: String?
    @State private var copied = false
    /// The Mac this flow saved, if it saved one.
    @State private var saved: Host?

    private let eyebrow = "Set up Kessik"

    var body: some View {
        StepFlow(steps: steps, index: $index, onClose: { finish(openSessions: false) })
            .onChange(of: index) { _, _ in check = check == .works ? check : nil }
    }

    private var steps: [FlowStep] {
        [
            FlowStep(id: "welcome", eyebrow: eyebrow,
                     question: "Kessik runs Claude Code and your terminal on your own Mac.",
                     sentence: "Setup takes a minute. Keep the Mac near and know its login password.",
                     primary: CalmAction("Continue") { go(.findMac) },
                     secondary: CalmAction("Skip setup", role: .plain, run: onFinish)),
            FlowStep(id: "find", eyebrow: eyebrow, question: "Find your Mac.",
                     sentence: "Macs on this Wi-Fi with Remote Login on show here.",
                     primary: CalmAction("Continue") { go(.logIn) },
                     primaryEnabled: draft.hasAddress,
                     secondary: CalmAction(enteringAddress ? "Use the list" : "Enter an address", role: .plain) {
                         enteringAddress.toggle()
                     }) {
                MacPicker(draft: $draft, enteringAddress: enteringAddress)
            },
            byHand
                ? FlowStep(id: "login", eyebrow: eyebrow, question: "Add the key on the Mac.",
                           sentence: "Kessik made a key on this phone. Put it on the Mac once, then Kessik logs in with it.",
                           primary: CalmAction("Check key") { Task { await checkByHand() } },
                           primaryEnabled: draft.host != nil && keyLine != nil, busy: busy,
                           secondary: CalmAction("Skip the key", role: .plain) { skipKey() }) {
                      byHandFields
                  }
                : FlowStep(id: "login", eyebrow: eyebrow, question: "Log in with a key.",
                           sentence: "Kessik makes a key on this phone and adds it to the Mac. It asks for the Mac password once.",
                           primary: CalmAction(check == .keyMissing ? "Add key" : "Log in") { Task { await logIn() } },
                           primaryEnabled: draft.host != nil, busy: busy,
                           secondary: CalmAction("Skip the key", role: .plain) { skipKey() }) {
                      loginFields
                  },
            FlowStep(id: "done", eyebrow: eyebrow, question: "Done.", sentence: doneSentence,
                     primary: CalmAction("Open Sessions") { finish(openSessions: true) }),
        ]
    }

    private var loginFields: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            VStack(spacing: 0) {
                TextField("Mac user name", text: $draft.username)
                    .textContentType(.username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(.horizontal, Theme.Space.l)
                    .padding(.vertical, Theme.Space.s)
                    .frame(minHeight: 44)
                Hairline()
                SecureField("Mac password", text: $password)
                    .textContentType(.password)
                    .submitLabel(.go)
                    .onSubmit { Task { await logIn() } }
                    .padding(.horizontal, Theme.Space.l)
                    .padding(.vertical, Theme.Space.s)
                    .frame(minHeight: 44)
            }
            .card()
            if let check {
                Text(verbatim: check.sentence)
                    .font(.appBody)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ShowDetails {
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    Text("The user name is the short name of your account on the Mac. To see it, open Terminal on the Mac and run this command.")
                        .font(.appSubheadline)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    InsetQuote(text: "whoami", mono: true)
                    Text("If the Mac does not take passwords over SSH, add the key on the Mac yourself.")
                        .font(.appSubheadline)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button { showByHand() } label: { Text("Add the key by hand").multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading) }
                        .buttonStyle(.calmPlain)
                        .padding(.horizontal, -Theme.Space.l)
                }
            }
        }
    }

    /// The by-hand steps: copy one command, run it in Terminal on the Mac, come back.
    private var byHandFields: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            TextField("Mac user name", text: $draft.username)
                .textContentType(.username)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(.horizontal, Theme.Space.l)
                .padding(.vertical, Theme.Space.s)
                .frame(minHeight: 44)
                .card()
            if let check {
                Text(verbatim: Self.byHandSentence(check))
                    .font(.appBody)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let keyLine {
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    ForEach(Array(Self.byHandSteps.enumerated()), id: \.offset) { number, text in
                        Text(verbatim: "\(number + 1). \(text)")
                            .font(.appBody)
                            .foregroundStyle(Theme.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Button(copied ? "Copied" : "Copy command", systemImage: copied ? "checkmark" : "doc.on.doc") {
                        UIPasteboard.general.string = DeviceKey.installCommand(for: keyLine)
                        copied = true
                    }
                    .buttonStyle(.calmPlain)
                    .padding(.horizontal, -Theme.Space.l)
                    ShareLink(item: keyLine) { Label("Share the public key instead", systemImage: "square.and.arrow.up") }
                        .buttonStyle(.calmPlain)
                        .padding(.horizontal, -Theme.Space.l)
                }
                .padding(Theme.Space.l)
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()
                ShowDetails {
                    VStack(alignment: .leading, spacing: Theme.Space.s) {
                        Text("The command adds this line to ~/.ssh/authorized_keys on the Mac. It is the public half of the key, so it is safe to share.")
                            .font(.appSubheadline)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        InsetQuote(text: keyLine, mono: true)
                    }
                }
            }
            Button { byHand = false; check = nil } label: { Text("Use a password instead").multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading) }
                .buttonStyle(.calmPlain)
                .padding(.horizontal, -Theme.Space.l)
        }
    }

    /// The by-hand steps, in order. Copy on the phone pastes on a Mac signed in to the same Apple ID.
    static let byHandSteps = [
        "Tap Copy command.",
        "On the Mac, open Terminal, paste, and press Return.",
        "Come back here and tap Check key.",
    ]

    /// The by-hand step says what to do next; the password step's "Tap Add key" does not fit here.
    static func byHandSentence(_ check: KeyCheck) -> String {
        switch check {
        case .keyMissing: "The Mac does not have the key yet. Run the command on the Mac, then tap Check key again."
        default: check.sentence
        }
    }

    private var doneSentence: String {
        if check == .works { return "Your Mac is ready. Sessions opens next." }
        if saved != nil { return "Your Mac is saved. Sessions asks for its password." }
        return "Add a Mac at any time from Sessions."
    }

    private func go(_ step: OnboardingStep) {
        withAnimation(.snappy) { index = step.rawValue }
    }

    /// Makes the key if the phone has none, logs in once with the typed password, adds the key,
    /// then logs in again with the key alone to prove it works.
    private func logIn() async {
        guard let host = draft.host, !busy else { return }
        busy = true
        defer { busy = false }
        check = nil
        let typed = password.isEmpty ? nil : password
        let result = await Self.addKey(to: host, typed: typed)
        check = result
        if result == .passwordsOff {
            Self.forgetPassword(&password)
            showByHand()
            return
        }
        guard result == .works else { return }
        password = ""
        save(host)
        go(.done)
    }

    /// Adds the phone's key to the Mac with one password login, then checks a login with the key
    /// alone. The password is used once and never saved: the key replaces it (design 7).
    /// `install` and `check` are seams for tests.
    static func addKey(to host: Host, typed: String?,
                       install: (Host, String?) async throws -> Void = { try await installKey(on: $0, typed: $1) },
                       check: (Host) async -> KeyCheck = checkKey) async -> KeyCheck {
        do {
            try await install(host, typed)
        } catch {
            return KeyCheck.classify(error, host: host, keyOnly: false)
        }
        return await check(host)
    }

    /// Makes the key if the phone has none, logs in with the typed password and adds the key.
    /// `send` logs in with the typed password and runs the command; it is a seam for tests.
    static func installKey(on host: Host, typed: String?,
                           send: (Host, String?, String) async throws -> Void = sendCommand) async throws {
        let kind = LoginKeyKind.current
        let line: String
        do {
            line = try PhoneKey.publicLine(kind) ?? PhoneKey.generate(kind)
        } catch {
            throw KeyCheck.KeyNotMade()
        }
        try await send(host, typed, DeviceKey.installCommand(for: line))
    }

    /// Logs in with the typed password and runs one command. A command that exits with an error
    /// throws `KeyCheck.InstallFailed`.
    static func sendCommand(to host: Host, typed: String?, command: String) async throws {
        let client = try await SSHClient.connect(to: host, typed: typed)
        defer { Task { try? await client.close() } }
        do {
            _ = try await withTimeout(20) { try await client.executeCommand(command) }
        } catch is SSHClient.CommandFailed {
            throw KeyCheck.InstallFailed()
        }
    }

    /// Skipping the key forgets the typed password, so it stays in memory no longer than needed.
    static func forgetPassword(_ password: inout String) {
        password = ""
    }

    /// One login with the key alone: no typed and no saved password.
    static func checkKey(on host: Host) async -> KeyCheck {
        var gate = LoginGate.live
        gate.readSavedPassword = { _ in nil }
        do {
            let client = try await SSHClient.connect(to: host, typed: nil, gate: gate)
            try? await client.close()
            return .works
        } catch {
            return KeyCheck.classify(error, host: host, keyOnly: true)
        }
    }

    /// Shows the by-hand steps and makes the phone's key if it has none.
    private func showByHand() {
        copied = false
        byHand = true
        if keyLine == nil {
            let kind = LoginKeyKind.current
            keyLine = try? PhoneKey.publicLine(kind) ?? PhoneKey.generate(kind)
        }
        if keyLine == nil { check = .keyNotMade }
    }

    /// One login with the key alone, after the user added it on the Mac.
    private func checkByHand() async {
        guard let host = draft.host, !busy else { return }
        busy = true
        defer { busy = false }
        let result = await Self.checkKey(on: host)
        check = result
        guard result == .works else { return }
        save(host)
        go(.done)
    }

    /// Saves the Mac without a key, when it has an address and a user name, and goes to Done.
    private func skipKey() {
        Self.forgetPassword(&password)
        if let host = draft.host { save(host) }
        go(.done)
    }

    private func save(_ host: Host) {
        let host = MacDraft.reusing(host, from: store.hosts)
        store.saveMac(host, activate: true)
        link.use(host)
        saved = host
    }

    private func finish(openSessions: Bool) {
        if saved != nil { link.connectSavedOnce() }
        if openSessions, let onOpenSessions { onOpenSessions() } else { onFinish() }
    }
}

/// The connect guide as a step flow (design 6.2): Is the Mac on, Turn on Remote Login, Find the
/// Mac, Your Mac user name. The last step saves the Mac and makes it the one Sessions uses, so
/// Add Mac on the empty Sessions page opens this flow too.
struct ConnectFlow: View {
    var onClose: () -> Void

    @Environment(AppStore.self) private var store
    @Environment(MacLink.self) private var link
    @State private var index = 0
    @State private var draft = MacDraft()
    @State private var enteringAddress = false

    private let eyebrow = "Add a Mac"

    var body: some View {
        StepFlow(steps: steps, index: $index, onClose: onClose)
    }

    private var steps: [FlowStep] {
        [
            FlowStep(id: "on", eyebrow: eyebrow, question: "Is the Mac on?",
                     sentence: "Wake the Mac and keep it on the same Wi-Fi as this phone. Away from home, both need Tailscale.",
                     primary: CalmAction("Next") { next() }),
            FlowStep(id: "remote-login", eyebrow: eyebrow, question: "Turn on Remote Login.",
                     sentence: "On the Mac, open System Settings > General > Sharing, then turn on Remote Login.",
                     primary: CalmAction("Next") { next() }) {
                ShowDetails {
                    Text("Remote Login lets the Mac accept SSH logins. Kessik uses it to open Claude Code and the terminal. Nothing else on the Mac changes.")
                        .font(.appSubheadline)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            },
            FlowStep(id: "find", eyebrow: eyebrow, question: "Find the Mac.",
                     sentence: "Macs on this Wi-Fi with Remote Login on show here.",
                     primary: CalmAction("Next") { next() },
                     primaryEnabled: draft.hasAddress,
                     secondary: CalmAction(enteringAddress ? "Use the list" : "Enter an address", role: .plain) {
                         enteringAddress.toggle()
                     }) {
                VStack(alignment: .leading, spacing: Theme.Space.m) {
                    MacPicker(draft: $draft, enteringAddress: enteringAddress)
                    ShowDetails {
                        Text("A name that ends in .local, such as mac-mini.local, works on this Wi-Fi only. Away from home, use the Mac's Tailscale name, such as studio.example.ts.net.")
                            .font(.appSubheadline)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            },
            FlowStep(id: "user", eyebrow: eyebrow, question: "Your Mac user name.",
                     sentence: "Kessik logs in as this user. Sessions asks for its password next.",
                     primary: CalmAction("Save Mac") { save() },
                     primaryEnabled: draft.host != nil) {
                VStack(alignment: .leading, spacing: Theme.Space.m) {
                    TextField("Mac user name", text: $draft.username)
                        .textContentType(.username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .onSubmit { save() }
                        .padding(.horizontal, Theme.Space.l)
                        .padding(.vertical, Theme.Space.s)
                        .frame(minHeight: 44)
                        .card()
                    ShowDetails {
                        VStack(alignment: .leading, spacing: Theme.Space.s) {
                            Text("It is the short name of your account on the Mac. To see it, open Terminal on the Mac and run this command.")
                                .font(.appSubheadline)
                                .foregroundStyle(Theme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                            InsetQuote(text: "whoami", mono: true)
                        }
                    }
                }
            },
        ]
    }

    private func next() {
        withAnimation(.snappy) { index += 1 }
    }

    private func save() {
        guard let draftHost = draft.host else { return }
        let host = MacDraft.reusing(draftHost, from: store.hosts)
        store.saveMac(host, activate: true)
        link.use(host)
        onClose()
    }
}

/// The Macs on this Wi-Fi as choice cards, or a field for an address. The search state is one
/// calm sentence; a found Mac shows its name only, never its hostname.
struct MacPicker: View {
    @Binding var draft: MacDraft
    var enteringAddress: Bool

    @State private var finder = MacFinder()
    @State private var waited = false
    @State private var address = ""
    @FocusState private var addressFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            if enteringAddress {
                TextField("Mac address", text: $address, prompt: Text(verbatim: "mac-mini.local"))
                    .textContentType(.URL)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($addressFocused)
                    .padding(.horizontal, Theme.Space.l)
                    .padding(.vertical, Theme.Space.s)
                    .frame(minHeight: 44)
                    .card()
                    .onAppear { addressFocused = true }
            } else {
                ForEach(finder.found) { mac in
                    ChoiceCard(title: mac.name,
                               subtitle: mac.hostname == nil ? "Looking it up..." : nil,
                               icon: "desktopcomputer",
                               selected: draft.pickedName == mac.name) {
                        draft.pick(mac)
                    }
                }
                CalmState(search)
            }
        }
        .onChange(of: address) { _, text in draft.enter(address: text) }
        .onChange(of: enteringAddress) { _, typing in
            if typing { draft.enter(address: address) } else { draft = MacDraft(username: draft.username) }
        }
        // A picked Mac gets its hostname when Bonjour resolves it, after the tap.
        .onChange(of: finder.found) { _, found in
            if let name = draft.pickedName, let mac = found.first(where: { $0.name == name }) { draft.pick(mac) }
        }
        .task {
            finder.start()
            try? await Task.sleep(for: .seconds(6))
            waited = true
        }
        .onDisappear { finder.stop() }
    }

    private var search: PageState {
        MacSearch.state(foundCount: finder.found.count, problem: finder.problem, waited: waited,
                        openSettings: CalmAction("Open iOS Settings", role: .plain) {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        })
    }
}

#Preview {
    OnboardingFlow {}
        .environment(AppStore.preview)
        .environment(MacLink(host: .unset))
        .preferredColorScheme(.dark)
}
