import Foundation
import CryptoKit
import LocalAuthentication

extension SettingsKey {
    static let requireFaceID = "requireFaceID"
}

protocol Authenticator {
    func authenticate(reason: String) async throws
}

struct DeviceOwnerAuthenticator: Authenticator {
    func authenticate(reason: String) async throws {
        let context = LAContext()
        do {
            guard try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) else {
                throw LoginGate.Failure.failed
            }
        } catch {
            throw LoginGate.Failure(error)
        }
    }
}

struct LoginSecrets {
    var key: DeviceKey.Key?
    var password: String?
    var jumpPassword: String?
    var enclaveKey: SecureEnclave.P256.Signing.PrivateKey? = nil
}

struct LoginGate {
    enum Failure: LocalizedError, Equatable {
        case canceled
        case failed
        case noPasscode
        case enclaveKeyLocked

        init(_ error: Error) {
            if let failure = error as? Failure {
                self = failure
                return
            }
            switch (error as? LAError)?.code {
            case .userCancel?, .appCancel?, .systemCancel?: self = .canceled
            case .passcodeNotSet?: self = .noPasscode
            default: self = .failed
            }
        }

        var errorDescription: String? {
            switch self {
            case .canceled:
                return "Login canceled. Face ID or the passcode unlocks the key and saved password."
            case .failed:
                return "Face ID did not unlock the key and saved password. Try again."
            case .noPasscode:
                return "Set a passcode on this iPhone, or turn off Lock Kessik with Face ID in Settings."
            case .enclaveKeyLocked:
                return "Face ID changed after the Secure Enclave key was made, so the key no longer works. Make a new key in Settings > Security > SSH key and add it to the Mac again."
            }
        }
    }

    var isRequired: () -> Bool
    var authenticator: Authenticator
    var readKey: () -> DeviceKey.Key?
    var readSavedPassword: (Host) -> String?
    var usesEnclaveKey: () -> Bool = { false }
    /// check when not, or nil when it is not in use. Throws a `Failure` when Face ID is canceled or
    var unlockEnclaveKey: (Host, LAContext?) async throws -> SecureEnclave.P256.Signing.PrivateKey? = { _, _ in nil }
    var appState: (() async -> (context: LAContext?, required: Bool))? = nil

    static let live = LoginGate(
        isRequired: { AppLock.loginRequired(on: AppLock.isEnabled(), store: AppLock.sharedStore) },
        authenticator: DeviceOwnerAuthenticator(),
        readKey: { LoginKeyKind.current == .ed25519 ? DeviceKey.load() : nil },
        readSavedPassword: SavedPassword.get(for:),
        usesEnclaveKey: { LoginKeyKind.current == .secureEnclave && EnclaveKey.exists },
        unlockEnclaveKey: { host, context in try await EnclaveKey.unlock(for: host, appContext: context) },
        appState: { await AppLock.shared.loginState() }
    )

    func secrets(for host: Host, typed: String?) async throws -> LoginSecrets {
        var state: (context: LAContext?, required: Bool) = (nil, false)
        if let appState {
            state = await appState()
        } else {
            state.required = isRequired()
        }
        let context = state.context
        let required = state.required
        let enclaveIsGate = required && usesEnclaveKey()
        if required && !enclaveIsGate {
            try await authenticator.authenticate(reason: "Log in to \(host.hostname)")
        }
        let enclaveKey: SecureEnclave.P256.Signing.PrivateKey?
        do {
            enclaveKey = try await unlockEnclaveKey(host, context)
        } catch {
            if enclaveIsGate { throw error }
            let secrets = passwords(for: host, typed: typed)
            guard secrets.password != nil, host.jump == nil || secrets.jumpPassword != nil else { throw error }
            return secrets
        }
        if enclaveIsGate && enclaveKey == nil { throw Failure.failed }
        var secrets = passwords(for: host, typed: typed)
        secrets.key = readKey()
        secrets.enclaveKey = enclaveKey
        return secrets
    }

    private func passwords(for host: Host, typed: String?) -> LoginSecrets {
        LoginSecrets(key: nil, password: typed ?? readSavedPassword(host),
                     jumpPassword: host.jump.flatMap { readSavedPassword($0.login) })
    }
}
