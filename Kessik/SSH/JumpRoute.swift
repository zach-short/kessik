import Foundation
import CryptoKit
import Citadel
import NIOCore
import NIOSSH

struct LoginHop {
    enum Role: Equatable {
        case jumpHost
        case mac
    }

    var role: Role
    var target: Host
    let validator: TOFUHostKeyValidator

    func settings(key: DeviceKey.Key?, password: String?,
                  enclaveKey: SecureEnclave.P256.Signing.PrivateKey? = nil) -> SSHClientSettings {
        let username = target.username
        var settings = SSHClientSettings(
            host: target.hostname,
            port: target.port,
            authenticationMethod: { .custom(LoginMethods(username: username, key: key, password: password, enclaveKey: enclaveKey)) },
            hostKeyValidator: .custom(validator)
        )
        settings.connectTimeout = .seconds(10)
        return settings
    }
}

enum LoginRoute {
    static func hops(to host: Host, defaults: UserDefaults = .standard) -> [LoginHop] {
        var hops: [LoginHop] = []
        if let jump = host.jump?.login {
            hops.append(LoginHop(role: .jumpHost, target: jump,
                                 validator: TOFUHostKeyValidator(host: jump.hostname, port: jump.port, defaults: defaults)))
        }
        hops.append(LoginHop(role: .mac, target: host,
                             validator: TOFUHostKeyValidator(host: host.hostname, port: host.port,
                                                             via: host.jump?.login, defaults: defaults)))
        return hops
    }

    static func connect(to host: Host, secrets: LoginSecrets) async throws -> SSHClient {
        let hops = hops(to: host)
        let mac = hops[hops.count - 1]
        guard hops.count == 2, let jumpName = host.jump?.hostname else {
            return try await SSHClient.open(mac.settings(key: secrets.key, password: secrets.password, enclaveKey: secrets.enclaveKey))
        }
        let jumpHop = hops[0]

        let jump: SSHClient
        do {
            jump = try await SSHClient.open(jumpHop.settings(key: secrets.key, password: secrets.jumpPassword, enclaveKey: secrets.enclaveKey))
        } catch {
            throw HopFailure.wrap(error, role: .jumpHost, target: jumpHop.target, jumpName: jumpName)
        }
        do {
            let settings = mac.settings(key: secrets.key, password: secrets.password, enclaveKey: secrets.enclaveKey)
            let client = try await withTimeout(15) { try await jump.jump(to: settings) }
            JumpConnections.attach(jump, to: client)
            return client
        } catch {
            try? await jump.close()
            throw HopFailure.wrap(error, role: .mac, target: mac.target, jumpName: jumpName)
        }
    }
}

struct HopFailure: Error {
    var role: LoginHop.Role
    var target: Host
    var jumpName: String
    var underlying: Error

    static func wrap(_ error: Error, role: LoginHop.Role, target: Host, jumpName: String) -> Error {
        if error is CancellationError { return error }
        return HopFailure(role: role, target: target, jumpName: jumpName, underlying: error)
    }

    func text(_ describe: (Error, Host) -> String) -> String {
        switch role {
        case .jumpHost:
            if let error = underlying as? SSHClientError, case .allAuthenticationOptionsFailed = error {
                return "Jump host: \(jumpName) refused the login. Check the jump host username. Save its password in the Mac's settings, or add this phone's key to the jump host."
            }
            if underlying is LoginMethods.PasswordsOff {
                return "Jump host: \(jumpName) does not take passwords over SSH. Add this phone's key to the jump host."
            }
            return "Jump host: " + describe(underlying, target)
        case .mac:
            if let error = underlying as? NIOSSHError, error.type == .channelSetupRejected {
                return "Mac, through \(jumpName): the jump host could not open a connection to \(target.hostname). Check the Mac's hostname as the jump host sees it, and check that the jump host allows TCP forwarding."
            }
            return "Mac, through \(jumpName): " + describe(underlying, target)
        }
    }
}

/// Citadel keeps one disconnect handler per client, and MacLink sets its own. The jump host
/// connection under a Mac connection is kept here, so either handler closes it.
enum JumpConnections {
    private struct Entry {
        weak var mac: SSHClient?
        let jump: SSHClient
    }

    private static let lock = NSLock()
    private static var entries: [ObjectIdentifier: Entry] = [:]

    static func attach(_ jump: SSHClient, to mac: SSHClient) {
        lock.lock()
        // A Mac client freed without a close never calls its handler. Its jump host connection closes here.
        let orphans = entries.filter { $0.value.mac == nil }
        for id in orphans.keys { entries[id] = nil }
        entries[ObjectIdentifier(mac)] = Entry(mac: mac, jump: jump)
        lock.unlock()
        for orphan in orphans.values { Task { try? await orphan.jump.close() } }
        mac.whenDisconnected {}
    }

    static func close(under mac: SSHClient) {
        lock.lock()
        let id = ObjectIdentifier(mac)
        let entry = entries[id]
        if entry?.mac === mac { entries[id] = nil }
        lock.unlock()
        guard let entry, entry.mac === mac else { return }
        Task { try? await entry.jump.close() }
    }
}

extension SSHClient {
    func whenDisconnected(_ perform: @escaping @Sendable () -> Void) {
        onDisconnect { [weak self] in
            if let self { JumpConnections.close(under: self) }
            perform()
        }
    }
}
