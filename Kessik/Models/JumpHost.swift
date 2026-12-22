import Foundation

struct JumpHost: Codable, Hashable {
    var hostname: String
    var port: Int = 22
    var username: String

    var address: String { port == 22 ? "\(username)@\(hostname)" : "\(username)@\(hostname):\(port)" }

    var login: Host { Host(name: hostname, hostname: hostname, port: port, username: username) }
}

extension MacList {
    func sharesJumpLogin(with host: Host) -> Bool {
        guard let jump = host.jump?.login else { return false }
        return macs.contains { $0.id != host.id && ($0.jump?.login.sameLogin(as: jump) == true || $0.sameLogin(as: jump)) }
    }

    func jumpsThrough(_ host: Host) -> Bool {
        macs.contains { $0.id != host.id && $0.jump?.login.sameLogin(as: host) == true }
    }
}

struct JumpHostDraft: Equatable {
    enum Result: Equatable {
        case none
        case jump(JumpHost)
        case problem(String)
    }

    var hostname = ""
    var port = ""
    var username = ""
    var password = ""

    init() {}

    init(_ jump: JumpHost?) {
        guard let jump else { return }
        hostname = jump.hostname
        port = jump.port == 22 ? "" : String(jump.port)
        username = jump.username
    }

    var result: Result {
        let host = hostname.trimmingCharacters(in: .whitespaces)
        let user = username.trimmingCharacters(in: .whitespaces)
        let portText = port.trimmingCharacters(in: .whitespaces)
        if host.isEmpty {
            return user.isEmpty && portText.isEmpty ? .none : .problem("Enter the jump host's hostname, or clear its fields.")
        }
        if host.contains(where: \.isWhitespace) { return .problem("The jump host's hostname cannot have spaces.") }
        if host.contains("@") { return .problem("Put the jump host's username in its own field.") }
        if user.isEmpty { return .problem("Enter the username for the jump host.") }
        if user.contains(where: \.isWhitespace) { return .problem("The jump host's username cannot have spaces.") }
        var number = 22
        if !portText.isEmpty {
            guard let typed = Int(portText), (1...65535).contains(typed) else {
                return .problem("The jump host's port is a number from 1 to 65535.")
            }
            number = typed
        }
        return .jump(JumpHost(hostname: host, port: number, username: user))
    }

    var problem: String? {
        if case .problem(let text) = result { return text }
        return nil
    }

    var jump: JumpHost? {
        if case .jump(let jump) = result { return jump }
        return nil
    }
}
