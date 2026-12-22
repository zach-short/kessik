import Foundation
import Observation
import Citadel
import NIOCore
import NIOSSH
import NIOPosix

@MainActor
@Observable
final class SSHSession {
    enum State: Equatable {
        case needsPassword
        case connecting
        case connected
        case disconnected
        case dropped(String)
        case failed(String)
    }

    private(set) var state: State = .needsPassword
    let host: Host

    @ObservationIgnored var onOutput: ((ArraySlice<UInt8>) -> Void)?

    private enum Outbound {
        case data([UInt8])
        case resize(cols: Int, rows: Int)
    }

    @ObservationIgnored private var outbound: AsyncStream<Outbound>.Continuation?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var client: SSHClient?
    @ObservationIgnored private let link: MacLink?
    @ObservationIgnored private var startCommand: String?
    @ObservationIgnored private let tmuxName: String?
    @ObservationIgnored private var probing = false
    @ObservationIgnored private var size = (cols: 80, rows: 24)
    @ObservationIgnored private var generation = 0

    init(host: Host) {
        self.host = host
        self.link = nil
        self.startCommand = nil
        self.tmuxName = nil
    }

    init(link: MacLink, startCommand: String, tmuxName: String?) {
        self.host = link.host
        self.link = link
        self.startCommand = startCommand
        self.tmuxName = tmuxName
        state = .connecting
    }

    var ownsClient: Bool { link == nil }

    var sshClient: SSHClient? { state == .connected ? client : nil }

    func connect(password: String?, remember: Bool = true) {
        let host = host
        let typed = password
        open {
            let client = try await SSHClient.connect(to: host, typed: typed)
            if let typed {
                if remember { SavedPassword.save(typed, for: host) } else { SavedPassword.remove(for: host) }
            }
            return client
        }
    }

    func start() {
        guard let link else { return }
        state = .needsPassword
        open { try await link.ensureConnected() }
    }

    func reconnect() {
        disconnect()
        generation += 1
        state = .needsPassword
        if let link {
            startCommand = tmuxName.map(Tmux.attachCommand)
            open { try await link.ensureConnected(verify: true) }
        } else if Credentials.available(for: host) {
            connect(password: nil)
        }
    }

    /// Checks that the Mac still answers, and ends the shell if it does not. The Sessions tab's
    func checkAlive() {
        guard ownsClient, state == .connected, !probing, let client else { return }
        probing = true
        let gen = generation
        Task { [weak self] in
            let alive = await client.isAlive()
            guard let self else { return }
            probing = false
            if !alive, gen == generation { Task { try? await client.close() } }
        }
    }

    private func open(_ makeClient: @escaping @MainActor () async throws -> SSHClient) {
        guard state != .connecting, state != .connected else { return }
        state = .connecting
        generation += 1
        let gen = generation

        let (stream, continuation) = AsyncStream<Outbound>.makeStream()
        outbound = continuation
        if let startCommand {
            continuation.yield(.data(Array((startCommand + "\n").utf8)))
        }
        let size = size
        let ownsClient = ownsClient

        task = Task { [weak self] in
            do {
                let client = try await makeClient()
                self?.didConnect(client, gen: gen)

                let request = SSHChannelRequestEvent.PseudoTerminalRequest(
                    wantReply: true,
                    term: "xterm-256color",
                    terminalCharacterWidth: size.cols,
                    terminalRowHeight: size.rows,
                    terminalPixelWidth: 0,
                    terminalPixelHeight: 0,
                    terminalModes: .init([:])
                )
                try await client.withPTY(request) { inbound, writer in
                    try await withThrowingTaskGroup(of: Void.self) { group in
                        group.addTask {
                            for await item in stream {
                                switch item {
                                case .data(let bytes):
                                    try await writer.write(ByteBuffer(bytes: bytes))
                                case .resize(let cols, let rows):
                                    try await writer.changeSize(cols: cols, rows: rows, pixelWidth: 0, pixelHeight: 0)
                                }
                            }
                        }
                        group.addTask {
                            for try await chunk in inbound {
                                let buffer: ByteBuffer
                                switch chunk {
                                case .stdout(let b), .stderr(let b): buffer = b
                                }
                                let bytes = Array(buffer.readableBytesView)
                                await self?.receive(bytes, gen: gen)
                            }
                        }
                        try await group.next()
                        group.cancelAll()
                    }
                }
                let alive = client.isConnected
                if ownsClient { try? await client.close() }
                self?.didEnd(error: alive ? nil : ConnectionLost(), gen: gen)
            } catch is CancellationError {
                self?.didEnd(error: nil, gen: gen)
            } catch {
                self?.didEnd(error: error, gen: gen)
            }
        }
    }

    func send(_ bytes: [UInt8]) {
        outbound?.yield(.data(bytes))
    }

    func send(_ text: String) {
        send(Array(text.utf8))
    }

    func resize(cols: Int, rows: Int) {
        guard cols > 0, rows > 0, (cols, rows) != size else { return }
        size = (cols, rows)
        outbound?.yield(.resize(cols: cols, rows: rows))
    }

    func disconnect() {
        outbound?.finish()
        task?.cancel()
        guard ownsClient else { return }
        let client = client
        Task { try? await client?.close() }
    }

    func reset() {
        disconnect()
        generation += 1
        state = .needsPassword
    }

    private func didConnect(_ client: SSHClient, gen: Int) {
        guard gen == generation else {
            if ownsClient { Task { try? await client.close() } }
            return
        }
        self.client = client
        state = .connected
    }

    private func receive(_ bytes: [UInt8], gen: Int) {
        guard gen == generation else { return }
        onOutput?(bytes[...])
    }

    private func didEnd(error: Error?, gen: Int) {
        guard gen == generation else { return }
        outbound?.finish()
        outbound = nil
        client = nil
        if let error {
            if state == .connected {
                state = .dropped(Self.message(for: ConnectionLost(), host: host))
            } else {
                state = .failed(Self.message(for: error, host: host))
            }
        } else if state != .needsPassword {
            state = .disconnected
        }
    }

    static func message(for error: Error, host: Host) -> String {
        let name = host.hostname
        if !NetworkMonitor.shared.isOnline {
            return "This phone is offline. Connect to Wi-Fi or cellular data, then try again."
        }
        if let hop = error as? HopFailure {
            return hop.text { message(for: $0, host: $1) }
        }
        if let error = error as? LocalizedError, let text = error.errorDescription {
            return text
        }
        switch error {
        case SSHClientError.allAuthenticationOptionsFailed:
            return "The Mac refused the login. Check the username and password, or add this phone's key to the Mac in Settings."
        case is LoginMethods.PasswordsOff:
            return "The Mac does not take passwords over SSH. Add this phone's key to the Mac: in Settings > Security > SSH key, tap Manage key, then Share public key."
        case is TimedOut:
            return "\(name) stopped answering. The Mac can be asleep, or the network changed."
        case is ConnectionLost:
            return "The connection to \(name) was lost. The Mac can be asleep, or the network changed."
        default:
            break
        }
        if let error = error as? NIOConnectionError {
            if let first = error.connectionErrors.first {
                return message(for: first.error, host: host)
            }
            if error.dnsAError != nil || error.dnsAAAAError != nil {
                return notFound(host)
            }
        }
        if let error = error as? ChannelError {
            switch error {
            case .connectTimeout:
                return "\(name) did not answer. " + reachHint(host, else: "The Mac can be asleep, offline, or off Tailscale.")
            case .ioOnClosedChannel, .alreadyClosed, .eof, .outputClosed, .inputClosed:
                return "The connection to \(name) closed."
            default:
                break
            }
        }
        if let error = error as? IOError {
            switch error.errnoCode {
            case ECONNREFUSED:
                return "\(name) refused the connection. Turn on Remote Login in System Settings > General > Sharing."
            case ETIMEDOUT, EHOSTUNREACH, EHOSTDOWN:
                return "\(name) did not answer. " + reachHint(host, else: "The Mac can be asleep, offline, or off Tailscale.")
            case ENETUNREACH, ENETDOWN:
                return "This phone has no route to \(name). " + reachHint(host, else: "Check that Tailscale is running on this phone.")
            case ECONNRESET, EPIPE:
                return "The connection to \(name) was lost. The Mac can be asleep, or the network changed."
            default:
                break
            }
        }
        let text = String(describing: error)
        if text.contains("connectionRefused") || text.contains("Connection refused") {
            return "\(name) refused the connection. Turn on Remote Login in System Settings > General > Sharing."
        }
        if text.contains("NXDOMAIN") || text.contains("nodename nor servname") || text.contains("unknownHost") {
            return notFound(host)
        }
        return "Connection failed: \(text)"
    }

    static func calm(_ text: String, host: Host) -> String {
        var result = text
        if let tail = result.range(of: "Connection failed:") {
            let prefix = String(result[..<tail.lowerBound])
            let target = prefix.hasPrefix("Jump host") ? "the jump host" : "Mac"
            result = prefix + "Could not connect to \(target)."
        }
        var names: [(String, String)] = []
        for name in [host.address, host.hostname] where !name.isEmpty {
            names.append(("`\(name)`", "Mac"))
            names.append((name, "Mac"))
        }
        if let jump = host.jump, !jump.hostname.isEmpty {
            let forms = [jump.address, "\(jump.username)@\(jump.hostname)", "\(jump.username)@\(jump.hostname):\(jump.port)",
                         "\(jump.hostname):\(jump.port)", jump.hostname]
            for name in forms where !name.isEmpty {
                names.append(("`\(name)`", "the jump host"))
                names.append((name, "the jump host"))
            }
        }
        let ordered = names.sorted { $0.0.count > $1.0.count }
        for (index, entry) in ordered.enumerated() {
            result = result.replacingOccurrences(of: entry.0, with: placeholder(index))
        }
        for (index, entry) in ordered.enumerated() {
            result = result.replacingOccurrences(of: placeholder(index), with: entry.1)
        }
        return result
    }

    private static func placeholder(_ index: Int) -> String {
        "\u{E000}" + String(repeating: "\u{0}", count: index + 1) + "\u{E000}"
    }

    private static func notFound(_ host: Host) -> String {
        "\(host.hostname) was not found. " + reachHint(host, else: "Check the hostname, and check that Tailscale is running on this phone.")
    }

    private static func reachHint(_ host: Host, else hint: String) -> String {
        guard host.jump == nil, TailscaleAddress.isLanOnly(host.hostname) else { return hint }
        return "This address works only on the Mac's own network. Away from it, use the Mac's Tailscale address, which the Tailscale app lists."
    }
}
