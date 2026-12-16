import Foundation
import CryptoKit
import LocalAuthentication
import Security

/// The bridge client (design 2.4, review A4). It runs the bridge CLI on the Mac over the admin login
/// that the Sessions tab keeps open, never over the assistant's own login: the assistant's user must
/// not reach the bridge. It logs in with the key or the saved password only; it never asks for a
/// password and never saves one.
/// The three preference calls About me makes. BridgeLink is the real one; tests use a fake.
@MainActor
protocol PreferenceBridge {
    func preferences() async throws -> Bridge.Shared
    func share(_ text: String) async throws -> String
    func unshare(_ pref: Bridge.Preference) async throws
}

@MainActor
struct BridgeLink: PreferenceBridge {
    let link: MacLink

    /// Runs one bridge verb and decodes its reply. `T` is the reply's own fields.
    func call<T: Decodable>(_ type: T.Type, _ verb: String, _ word: String? = nil,
                            payload: [String: Any]? = nil) async throws -> T {
        let line = try Bridge.line(verb, word, payload: payload)
        _ = try await link.ensureConnected()
        return try Bridge.decode(type, from: try await link.run(Bridge.command(line)))
    }

    /// The shareable preferences on the library's origin/main, read by the bridge's `prefs-list` verb
    /// (home-server item 160). A reply that is not a clean list reads as `.unreadable`; a failed call throws.
    func preferences() async throws -> Bridge.Shared {
        _ = try await link.ensureConnected()
        return try Bridge.sharedPreferences(fromReply: try await link.run(Bridge.command(Bridge.prefsListLine)))
    }

    /// Adds the text as a shareable preference and returns its id. Only text Zach marked leaves the phone.
    func share(_ text: String) async throws -> String {
        guard let text = Bridge.shareableText(text) else { throw Bridge.BadArgument() }
        return try await call(Bridge.PreferenceID.self, "prefs-add", payload: ["text": text]).id
    }

    /// Removes one shared line. The bridge needs the id and the text, and refuses the call when the
    /// text on origin/main is not the text the phone showed (home-server item 160).
    func unshare(_ pref: Bridge.Preference) async throws {
        let line = try Bridge.prefsDelLine(pref)
        _ = try await link.ensureConnected()
        _ = try Bridge.decode(Bridge.PreferenceID.self, from: try await link.run(Bridge.command(line)))
    }

    /// Turns the breaker off with a signature at level 3, so Face ID runs first.
    func breakerOff() async throws {
        let payload = try await signed(kind: "breaker-off", target: "breaker", level: 3, reason: "Turn the breaker off")
        _ = try await call(AssistantReply.Empty.self, "breaker", "off", payload: payload)
    }

    /// A signed payload for one action on this Mac. The key is always `biometric`, so
    /// `ApprovalKey.withKey` needs Face ID before the signature: the app unlock when its context opens
    /// the key (item 132), and a prompt of its own when not, also when the key does not sign with the
    /// app context after its check passed (`KeySignAccess.run`).
    func signed(kind: String, target: String, level: Int, reason: String) async throws -> [String: Any] {
        let host = try await hostID()
        let use = try Approval.use(for: kind, level: level)
        let app = await AppLock.shared.contextWhenUnlocked()
        return try await ApprovalKey.withKey(use, reason: reason, appContext: app) { context in
            try Approval.sign(kind: kind, target: target, level: level, host: host,
                              time: Int(Date().timeIntervalSince1970)) { use, message in
                try ApprovalKey.sign(use, message, context: context)
            }
        }
    }

    /// The id the Mac reports, checked against the pin for this saved Mac (`Approval.HostPin`).
    private func hostID() async throws -> String {
        _ = try await link.ensureConnected()
        guard let id = Approval.hostID(fromIoreg: try await link.run(Approval.hostCommand)) else {
            throw Approval.Invalid(reason: "the Mac did not give its host id")
        }
        return try Approval.HostPin().check(id, for: link.host.id)
    }

    /// One calm sentence for an error: no hostname, address or raw text.
    static func message(for error: Error, host: Host) -> String {
        SSHSession.calm(SSHSession.message(for: error, host: host), host: host)
    }
}

/// The approval key: one P-256 key made in the Secure Enclave, apart from the SSH login key, so a
/// login key that leaks or is replaced never signs an approval. It needs Face ID as it is set up now
/// (`.biometryCurrentSet`) for every signature. The old tap key, which signed with no prompt, is
/// retired (item 102): it is never made, listed or used, and `retireTapKey` deletes its Keychain item.
/// The private key never leaves the Enclave; the Keychain holds only its handle for this phone.
/// Kessik shows the public line; Zach adds it to `approval-keys.txt` in his library himself.
enum ApprovalKey {
    struct Failure: LocalizedError {
        var errorDescription: String?
    }

    static let keychain = Keychain(service: "Kessik.approval")

    static func account(_ use: Approval.Use) -> String { "approval-\(use.rawValue)" }

    /// The UserDefaults key set once the old tap key is deleted.
    static let tapRetiredKey = "approvalTapKeyRetired"

    static var isAvailable: Bool { SecureEnclave.isAvailable }

    static var exists: Bool { Approval.Use.made.allSatisfy { keychain.data(for: account($0)) != nil } }

    /// Deletes the old tap key's Keychain item, once: the first launch after item 102 runs it, and
    /// later launches skip it. To run it twice is safe: the delete of an item that is gone does
    /// nothing, and the biometric key is never touched. Its pin line on the Mac is for the owner to remove.
    static func retireTapKey(keychain: Keychain = ApprovalKey.keychain, defaults: UserDefaults = .standard) {
        guard !defaults.bool(forKey: tapRetiredKey) else { return }
        keychain.delete(account(.tap))
        defaults.set(true, forKey: tapRetiredKey)
    }

    /// The key without unlocking it: it gives its public key, and a biometric key asks for Face ID to sign.
    private static func load(_ use: Approval.Use, context: LAContext? = nil) -> SecureEnclave.P256.Signing.PrivateKey? {
        guard isAvailable, let data = keychain.data(for: account(use)) else { return nil }
        return try? SecureEnclave.P256.Signing.PrivateKey(dataRepresentation: data, authenticationContext: context)
    }

    /// The line for `approval-keys.txt` (the biometric key only), or nil when the key is not made.
    static func lines() -> [String]? {
        let lines = Approval.Use.made.compactMap { use in
            load(use).map { Approval.keyLine(use: use, x963: $0.publicKey.x963Representation) }
        }
        return lines.count == Approval.Use.made.count ? lines : nil
    }

    /// Makes the biometric key in place of an old one and returns its line. The old line stops
    /// working. Only Zach starts this, from About me: a new key needs a new pin on the Mac.
    @discardableResult
    static func generate() throws -> [String] {
        guard isAvailable else { throw Failure(errorDescription: "This iPhone has no Secure Enclave, so it cannot sign approvals.") }
        var error: NSError?
        guard LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            throw Failure(errorDescription: "Set up Face ID on this iPhone first. Every approval needs it.")
        }
        var made: [(Approval.Use, SecureEnclave.P256.Signing.PrivateKey)] = []
        for use in Approval.Use.made {
            made.append((use, try SecureEnclave.P256.Signing.PrivateKey(accessControl: try accessControl(use))))
        }
        for (use, key) in made {
            keychain.delete(account(use))
            try keychain.set(key.dataRepresentation, for: account(use), accessible: kSecAttrAccessibleWhenUnlockedThisDeviceOnly)
        }
        return made.map { Approval.keyLine(use: $0.0, x963: $0.1.publicKey.x963Representation) }
    }

    /// For the biometric key: returns the context that signs without asking again. Face ID runs here,
    /// before the signature, as in EnclaveKey.unlock. `appContext` is the context of the app unlock
    /// (item 132): when it opens the key with no prompt, the approval shows none. With no app context
    /// (the lock off), or one that does not open the key (a passcode unlock), this asks for Face ID for
    /// this one signature. Throws for the tap key.
    static func unlock(_ use: Approval.Use, reason: String, appContext: LAContext? = nil,
                       access: KeySignAccess = KeySignAccess()) async throws -> LAContext {
        try requireBiometric(use)
        let control: SecAccessControl
        do {
            control = try accessControl(use)
        } catch {
            throw LoginGate.Failure(error)
        }
        return try await access.context(for: control, app: appContext, reason: reason).0
    }

    /// Runs `body` (the signature) with a context from `unlock`'s rules. When the app context passed
    /// the check but `body` fails with it, `body` runs once more after a Face ID prompt of its own.
    static func withKey<T>(_ use: Approval.Use, reason: String, appContext: LAContext?,
                           access: KeySignAccess = KeySignAccess(), _ body: (LAContext) throws -> T) async throws -> T {
        try requireBiometric(use)
        let control: SecAccessControl
        do {
            control = try accessControl(use)
        } catch {
            throw LoginGate.Failure(error)
        }
        return try await access.run(for: control, app: appContext, reason: reason, body)
    }

    /// The 64-byte raw signature (r || s) of `message`, hashed with SHA-256 inside ECDSA. Only the
    /// biometric key signs: a call with any other use throws before a key is read (review N2).
    static func sign(_ use: Approval.Use, _ message: Data, context: LAContext?) throws -> Data {
        try requireBiometric(use)
        guard let key = load(use, context: context) else {
            throw Failure(errorDescription: "Make the approval key in About me first.")
        }
        do {
            return try key.signature(for: message).rawRepresentation
        } catch {
            throw Failure(errorDescription: "The approval key no longer signs. Make a new key in About me and add its line to the Mac again.")
        }
    }

    /// Throws unless `use` is the biometric key, the one key made with biometric access control.
    static func requireBiometric(_ use: Approval.Use) throws {
        guard use == .biometric else {
            throw Failure(errorDescription: "Only the Face ID approval key signs. The tap key is retired.")
        }
    }

    /// Every approval key is made with biometric access control, so Face ID guards each signature.
    private static func accessControl(_ use: Approval.Use) throws -> SecAccessControl {
        try requireBiometric(use)
        let flags: SecAccessControlCreateFlags = [.privateKeyUsage, .biometryCurrentSet]
        var error: Unmanaged<CFError>?
        guard let access = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenUnlockedThisDeviceOnly, flags, &error) else {
            throw error.map { $0.takeRetainedValue() as Error } ?? Failure(errorDescription: "Could not set up the approval key.")
        }
        return access
    }
}

/// The `prefs-list` verb (home-server item 160). It takes no payload, so it is built here and not
/// through `Bridge.line`, which only builds the verbs that carry one.
extension Bridge {
    static let prefsListLine = "prefs-list"

    /// The reply: `{"ok": true, "commit": "<sha>", "items": [{"id", "text"}]}`.
    struct PrefsList: Decodable {
        var commit: String
        var items: [Preference]
    }

    /// The whole `prefs-list` step after the run: decode the reply, then check the list.
    static func sharedPreferences(fromReply output: String) throws -> Shared {
        checkedPreferences(try decode(PrefsList.self, from: output).items)
    }

    /// The `prefs-del` line: the id and the exact text, as sorted-key base64url JSON.
    static func prefsDelLine(_ pref: Preference) throws -> String {
        guard pref.id.range(of: preferenceID, options: .regularExpression) != nil,
              shareableText(pref.text) == pref.text else { throw BadArgument() }
        let data = try JSONSerialization.data(withJSONObject: ["id": pref.id, "text": pref.text], options: [.sortedKeys])
        return "prefs-del " + AssistantRequest.base64url(data)
    }

    /// A list only when every id is valid and unique and every text is one clean line; otherwise `.unreadable`.
    static func checkedPreferences(_ items: [Preference]) -> Shared {
        var seen = Set<String>()
        for item in items {
            guard item.id.range(of: preferenceID, options: .regularExpression) != nil, seen.insert(item.id).inserted,
                  shareableText(item.text) == item.text else { return .unreadable }
        }
        return .list(items)
    }
}

/// The test job start (item 144). Only `TestJobStartSheet`'s Start button reaches `startTestJob`.
extension BridgeLink {
    /// HOME of the login the bridge runs on, as the path of the repo.
    func startPath(for repo: Bridge.StartRepo) async throws -> String {
        _ = try await link.ensureConnected()
        guard let path = Bridge.startPath(home: try await link.run(Bridge.homeCommand), repo: repo) else {
            throw Bridge.StartRefused(reason: "The Mac did not give a home folder the app can use.")
        }
        return path
    }

    func previewStart(_ fields: Bridge.StartFields) async throws -> Bridge.StartPreview {
        try await call(Bridge.StartPreview.self, "start-preview", payload: try Bridge.startPreviewPayload(fields))
    }

    /// Checks the preview, signs with the app unlock context (no second Face ID prompt), and starts.
    func startTestJob(_ fields: Bridge.StartFields, preview: Bridge.StartPreview) async throws -> Bridge.StartResult {
        let payload = try await Bridge.signedStartPayload(fields, preview: preview) { target, level in
            try await signed(kind: Bridge.startKind, target: target, level: level, reason: "Start test job \(fields.card)")
        }
        return try await call(Bridge.StartResult.self, "start", payload: payload)
    }
}

/// The calls of an approved job's start (item 195), on the admin login. Only `ChatView.approve` makes one, after
/// the owner's tap on Approve; the signature uses the app unlock context, as the test job does (item 144).
@MainActor
struct LinkStartCalls: JobStartCalls {
    let link: MacLink

    func connect() async throws { _ = try await link.ensureConnected() }

    func run(_ command: String) async throws -> String { try await link.run(command) }

    func sign(target: String, level: Int, job: Int) async throws -> [String: Any] {
        try await BridgeLink(link: link).signed(kind: Bridge.startKind, target: target, level: level, reason: "Start job \(job)")
    }
}

/// The calls of a bridge job's question card (item 196), on the admin login. Only the card makes them, after the
/// owner's tap on Answer opened it; the chat's own read of `pending` decides only whether Answer is offered.
@MainActor
protocol QuestionCalls {
    /// The bridge's open requests (`bridge pending`).
    func pending() async throws -> Bridge.Pending
    /// One reply (`bridge reply <payload>`). A refusal throws `Bridge.Refused` with the bridge's reason.
    func reply(_ payload: [String: Any]) async throws -> Bridge.ReplyResult
    /// A signed payload for a permission decision: Face ID, then the approval key.
    func sign(kind: String, target: String, job: Int, tool: String) async throws -> [String: Any]
}

@MainActor
struct LinkQuestionCalls: QuestionCalls {
    let link: MacLink

    /// Never connects (fix round 1): the chat's read runs only on a link that is already up, and the card opens
    /// only then; a dropped link fails the read instead of logging in again.
    func pending() async throws -> Bridge.Pending {
        return try Bridge.pending(fromReply: try await link.run(Bridge.command(Bridge.pendingLine)))
    }

    func reply(_ payload: [String: Any]) async throws -> Bridge.ReplyResult {
        try await BridgeLink(link: link).call(Bridge.ReplyResult.self, "reply", payload: payload)
    }

    func sign(kind: String, target: String, job: Int, tool: String) async throws -> [String: Any] {
        let verb = kind == Bridge.permissionAllowKind ? "Allow" : "Deny"
        return try await BridgeLink(link: link).signed(kind: kind, target: target, level: Approval.signedLevel,
                                                       reason: "\(verb) \(tool) for task \(job)")
    }
}
