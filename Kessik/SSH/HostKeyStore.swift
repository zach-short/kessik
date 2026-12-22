import Foundation
import NIOCore
import NIOSSH

final class TOFUHostKeyValidator: NIOSSHClientServerAuthenticationDelegate {
    struct Mismatch: LocalizedError {
        var host: String
        var errorDescription: String? {
            "The host key for \(host) changed since the last connection. The connection was stopped."
        }
    }

    let storageKey: String
    private let hostLabel: String
    private let defaults: UserDefaults

    init(host: String, port: Int, via jump: Host? = nil, defaults: UserDefaults = .standard) {
        let own = Self.storageKey(host: host, port: port)
        self.storageKey = jump.map { "hostKey.\($0.hostname):\($0.port)/" + own.dropFirst("hostKey.".count) } ?? own
        self.hostLabel = host
        self.defaults = defaults
    }

    private static func storageKey(host: String, port: Int) -> String {
        "hostKey.\(host):\(port)"
    }

    static func copyTrust(from old: Host, to new: Host, defaults: UserDefaults = .standard) {
        guard let key = defaults.string(forKey: storageKey(host: old.hostname, port: old.port)) else { return }
        defaults.set(key, forKey: storageKey(host: new.hostname, port: new.port))
    }

    func validateHostKey(hostKey: NIOSSHPublicKey, validationCompletePromise: EventLoopPromise<Void>) {
        let presented = String(openSSHPublicKey: hostKey)
        switch defaults.string(forKey: storageKey) {
        case nil:
            defaults.set(presented, forKey: storageKey)
            validationCompletePromise.succeed(())
        case presented:
            validationCompletePromise.succeed(())
        default:
            validationCompletePromise.fail(Mismatch(host: hostLabel))
        }
    }
}
