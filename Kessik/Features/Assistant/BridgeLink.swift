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
    func unshare(_ id: String) async throws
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

    /// The shareable preferences as the bridge last exported them.
    func preferences() async throws -> Bridge.Shared {
        _ = try await link.ensureConnected()
        return Bridge.parsePreferences(try await link.run(Bridge.readPreferencesCommand))
    }

    /// Adds the text as a shareable preference and returns its id. Only text Zach marked leaves the phone.
    func share(_ text: String) async throws -> String {
        guard let text = Bridge.shareableText(text) else { throw Bridge.BadArgument() }
        return try await call(Bridge.PreferenceID.self, "prefs-add", payload: ["text": text]).id
    }

    func unshare(_ id: String) async throws {
        guard id.range(of: Bridge.preferenceID, options: .regularExpression) != nil else { throw Bridge.BadArgument() }
        _ = try await call(Bridge.PreferenceID.self, "prefs-del", payload: ["id": id])
    }

    /// Turns the breaker off with a signature at level 3, so Face ID runs first.
    func breakerOff() async throws {
        let payload = try await signed(kind: "breaker-off", target: "breaker", level: 3, reason: "Turn the breaker off")
        _ = try await call(AssistantReply.Empty.self, "breaker", "off", payload: payload)
    }

    /// A signed payload for one action on this Mac. Every signature carries level 3 or more, so the
    /// key is `biometric` and `ApprovalKey.unlock` asks for Face ID before the signature.
    func signed(kind: String, target: String, level: Int, reason: String) async throws -> [String: Any] {
        let host = try await hostID()
        let use = try Approval.use(for: kind, level: level)
        let context = try await ApprovalKey.unlock(use, reason: reason)
        return try Approval.sign(kind: kind, target: target, level: level, host: host,
                                 time: Int(Date().timeIntervalSince1970)) { use, message in
            try ApprovalKey.sign(use, message, context: context)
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

/// The approval keys: two P-256 keys made in the Secure Enclave, apart from the SSH login key, so a
/// login key that leaks or is replaced never signs an approval. `tap` signs with no prompt, only below
/// `Approval.faceIDLevel`, so no signature picks it today; `biometric` needs Face ID as it is set up
/// now (`.biometryCurrentSet`, level 3 and 4). The private
/// keys never leave the Enclave; the Keychain holds only each key's handle for this phone. Kessik
/// shows the public lines; Zach adds them to `approval-keys.txt` in his library himself.
enum ApprovalKey {
    struct Failure: LocalizedError {
        var errorDescription: String?
    }

    private static let keychain = Keychain(service: "Kessik.approval")

    private static func account(_ use: Approval.Use) -> String { "approval-\(use.rawValue)" }

    static var isAvailable: Bool { SecureEnclave.isAvailable }

    static var exists: Bool { Approval.Use.allCases.allSatisfy { keychain.data(for: account($0)) != nil } }

    /// The key without unlocking it: it gives its public key, and a biometric key asks for Face ID to sign.
    private static func load(_ use: Approval.Use, context: LAContext? = nil) -> SecureEnclave.P256.Signing.PrivateKey? {
        guard isAvailable, let data = keychain.data(for: account(use)) else { return nil }
        return try? SecureEnclave.P256.Signing.PrivateKey(dataRepresentation: data, authenticationContext: context)
    }

    /// The lines for `approval-keys.txt`, tap first, or nil when the keys are not made.
    static func lines() -> [String]? {
        let lines = Approval.Use.allCases.compactMap { use in
            load(use).map { Approval.keyLine(use: use, x963: $0.publicKey.x963Representation) }
        }
        return lines.count == Approval.Use.allCases.count ? lines : nil
    }

    /// Makes both keys in place of any old ones and returns their lines. The old lines stop working.
    @discardableResult
    static func generate() throws -> [String] {
        guard isAvailable else { throw Failure(errorDescription: "This iPhone has no Secure Enclave, so it cannot sign approvals.") }
        var error: NSError?
        guard LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            throw Failure(errorDescription: "Set up Face ID on this iPhone first. Level 3 and 4 approvals need it.")
        }
        var made: [(Approval.Use, SecureEnclave.P256.Signing.PrivateKey)] = []
        for use in Approval.Use.allCases {
            made.append((use, try SecureEnclave.P256.Signing.PrivateKey(accessControl: try accessControl(use))))
        }
        for (use, key) in made {
            keychain.delete(account(use))
            try keychain.set(key.dataRepresentation, for: account(use), accessible: kSecAttrAccessibleWhenUnlockedThisDeviceOnly)
        }
        return made.map { Approval.keyLine(use: $0.0, x963: $0.1.publicKey.x963Representation) }
    }

    /// For the biometric key: asks for Face ID and returns the context that signs without asking
    /// again. Face ID runs here, before the signature, as in EnclaveKey.unlock. Nil for the tap key.
    static func unlock(_ use: Approval.Use, reason: String) async throws -> LAContext? {
        guard use == .biometric else { return nil }
        let context = LAContext()
        do {
            guard try await context.evaluateAccessControl(accessControl(use), operation: .useKeySign, localizedReason: reason) else {
                throw LoginGate.Failure.failed
            }
        } catch {
            throw LoginGate.Failure(error)
        }
        return context
    }

    /// The 64-byte raw signature (r || s) of `message`, hashed with SHA-256 inside ECDSA.
    static func sign(_ use: Approval.Use, _ message: Data, context: LAContext?) throws -> Data {
        guard let key = load(use, context: context) else {
            throw Failure(errorDescription: "Make the approval keys in About me first.")
        }
        do {
            return try key.signature(for: message).rawRepresentation
        } catch {
            throw Failure(errorDescription: "The approval key no longer signs. Make new keys in About me and add them to the Mac again.")
        }
    }

    private static func accessControl(_ use: Approval.Use) throws -> SecAccessControl {
        let flags: SecAccessControlCreateFlags = use == .biometric ? [.privateKeyUsage, .biometryCurrentSet] : [.privateKeyUsage]
        var error: Unmanaged<CFError>?
        guard let access = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenUnlockedThisDeviceOnly, flags, &error) else {
            throw error.map { $0.takeRetainedValue() as Error } ?? Failure(errorDescription: "Could not set up the approval key.")
        }
        return access
    }
}
