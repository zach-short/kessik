import Foundation
import Security
import CryptoKit
import LocalAuthentication
import NIOSSH

extension SettingsKey {
    static let loginKeyKind = "loginKeyKind"
}

enum LoginKeyKind: String, CaseIterable, Identifiable {
    case ed25519
    case secureEnclave

    var id: String { rawValue }

    var label: String {
        switch self {
        case .ed25519: return "Ed25519"
        case .secureEnclave: return "Secure Enclave"
        }
    }

    static var current: LoginKeyKind {
        let saved = UserDefaults.standard.string(forKey: SettingsKey.loginKeyKind).flatMap(LoginKeyKind.init(rawValue:))
        // With no saved choice (a fresh install), use the key that is already in the Keychain. A new
        // key would not be on any Mac, so every login would fail until it was added again.
        return resolve(saved ?? (EnclaveKey.exists ? .secureEnclave : nil), enclaveAvailable: SecureEnclave.isAvailable)
    }

    static func resolve(_ saved: LoginKeyKind?, enclaveAvailable: Bool) -> LoginKeyKind {
        guard let saved, saved != .secureEnclave || enclaveAvailable else { return .ed25519 }
        return saved
    }
}

enum PhoneKey {
    static func publicLine(_ kind: LoginKeyKind = .current) -> String? {
        switch kind {
        case .ed25519: return DeviceKey.load().map(DeviceKey.publicLine(for:))
        case .secureEnclave: return EnclaveKey.load().map(EnclaveKey.publicLine(for:))
        }
    }

    static var exists: Bool {
        switch LoginKeyKind.current {
        case .ed25519: return DeviceKey.load() != nil
        case .secureEnclave: return EnclaveKey.exists
        }
    }

    static func generate(_ kind: LoginKeyKind) throws -> String {
        switch kind {
        case .ed25519: return DeviceKey.publicLine(for: try DeviceKey.generate())
        case .secureEnclave: return EnclaveKey.publicLine(for: try EnclaveKey.generate())
        }
    }

    static func delete(_ kind: LoginKeyKind) {
        switch kind {
        case .ed25519: DeviceKey.delete()
        case .secureEnclave: EnclaveKey.delete()
        }
    }
}

enum EnclaveKey {
    struct Failure: LocalizedError {
        var errorDescription: String?
    }

    private static let keychain = Keychain(service: "SSHTerm.key")
    private static let account = "secureEnclaveP256"
    static let comment = "kessik"
    static let aboutText = "A Secure Enclave key never leaves this iPhone, and it signs only after Face ID: the Face ID that unlocks Kessik, or a check of its own at login. "
        + "A reset of Face ID, or a new appearance added to it, stops the key working. macOS accepts this key type."

    static var isAvailable: Bool { SecureEnclave.isAvailable }

    static var exists: Bool { keychain.data(for: account) != nil }

    static func load() -> SecureEnclave.P256.Signing.PrivateKey? {
        guard isAvailable, let data = keychain.data(for: account) else { return nil }
        return try? SecureEnclave.P256.Signing.PrivateKey(dataRepresentation: data)
    }

    @discardableResult
    static func generate() throws -> SecureEnclave.P256.Signing.PrivateKey {
        guard isAvailable else {
            throw Failure(errorDescription: "This iPhone has no Secure Enclave. Use the ed25519 key.")
        }
        var error: NSError?
        guard LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            throw Failure(errorDescription: "Set up Face ID on this iPhone first. The Secure Enclave key needs it for each login.")
        }
        let key = try SecureEnclave.P256.Signing.PrivateKey(accessControl: try accessControl())
        keychain.delete(account)
        try keychain.set(key.dataRepresentation, for: account, accessible: kSecAttrAccessibleWhenUnlockedThisDeviceOnly)
        return key
    }

    static func delete() {
        keychain.delete(account)
    }

    static func publicLine(for key: SecureEnclave.P256.Signing.PrivateKey) -> String {
        publicLine(for: NIOSSHPrivateKey(secureEnclaveP256Key: key))
    }

    static func publicLine(for key: NIOSSHPrivateKey) -> String {
        String(openSSHPublicKey: key.publicKey) + " " + comment
    }

    /// Asks for Face ID and returns the key ready to sign this login without asking again.
    /// Nil when the picked kind is ed25519 or there is no key. Throws `LoginGate.Failure` when Face ID
    /// is canceled or fails, and `.enclaveKeyLocked` when the key no longer signs.
    ///
    /// Face ID runs here and not inside the signature, because NIOSSH signs on its event loop and
    /// the Face ID sheet would block that thread while it is on screen.
    ///
    /// `appContext` is the context of the app unlock (item 132). When it opens the key with no prompt,
    /// this login shows none; when it does not (a passcode unlock), the key asks for Face ID itself.
    static func unlock(for host: Host, appContext: LAContext? = nil,
                       access: KeySignAccess = KeySignAccess()) async throws -> SecureEnclave.P256.Signing.PrivateKey? {
        guard LoginKeyKind.current == .secureEnclave, isAvailable, let data = keychain.data(for: account) else { return nil }
        let reason = "Log in to \(host.hostname)"
        guard let control = try? accessControl() else { throw LoginGate.Failure.failed }
        // The check reads a new access control, so it passes even after a reset of Face ID has locked
        // the key. One signature here finds that out before the login, off NIOSSH's event loop. When
        // the app context passed the check but the key does not sign with it, `run` asks for the key
        // with its own prompt, once.
        return try await access.run(for: control, app: appContext, reason: reason) { context in
            try signingKey(data, context: context)
        }
    }

    private static func signingKey(_ data: Data, context: LAContext) throws -> SecureEnclave.P256.Signing.PrivateKey {
        guard let key = try? SecureEnclave.P256.Signing.PrivateKey(dataRepresentation: data, authenticationContext: context),
              (try? key.signature(for: Data("kessik".utf8))) != nil else { throw LoginGate.Failure.enclaveKeyLocked }
        return key
    }

    private static func accessControl() throws -> SecAccessControl {
        var error: Unmanaged<CFError>?
        guard let access = SecAccessControlCreateWithFlags(
            nil, kSecAttrAccessibleWhenUnlockedThisDeviceOnly, [.privateKeyUsage, .biometryCurrentSet], &error
        ) else {
            throw error.map { $0.takeRetainedValue() as Error } ?? Failure(errorDescription: "Could not set up the key's Face ID check.")
        }
        return access
    }
}
