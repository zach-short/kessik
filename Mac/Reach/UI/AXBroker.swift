import Foundation
import Darwin

// Launches the bundled ax_helper from Reach.app itself, so macOS attributes the
// Accessibility calls to Reach.app and its grant, not to the Python operator.
// The Python operator connects to a private unix socket and speaks the helper's
// JSON lines. This class only copies bytes in both directions.
final class AXBroker: @unchecked Sendable {
    private let dir: String
    let socketPath: String
    private let helper: String
    private var listener: Int32 = -1
    private let lock = NSLock()
    private var current: Process?

    init?() {
        guard let res = Bundle.main.resourceURL?.appendingPathComponent("General/ax_helper").path,
              FileManager.default.isExecutableFile(atPath: res) else { return nil }
        helper = res
        dir = NSTemporaryDirectory() + "reach-ax-\(getpid())"
        socketPath = dir + "/ax.sock"
        guard (try? FileManager.default.createDirectory(
            atPath: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])) != nil
        else { return nil }
        unlink(socketPath)
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }
        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(socketPath.utf8CString)
        guard bytes.count <= MemoryLayout.size(ofValue: addr.sun_path) else { close(fd); return nil }
        withUnsafeMutableBytes(of: &addr.sun_path) { raw in
            for (i, b) in bytes.enumerated() { raw[i] = UInt8(bitPattern: b) }
        }
        let bound = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard bound == 0, listen(fd, 1) == 0 else { close(fd); return nil }
        chmod(socketPath, 0o600)
        listener = fd
        Thread.detachNewThread { [self] in acceptLoop() }
    }

    private func acceptLoop() {
        while true {
            let client = accept(listener, nil, nil)
            if client < 0 { return }
            serve(client)
        }
    }

    // One client at a time. A fresh helper serves each connection.
    private func serve(_ client: Int32) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: helper)
        let toHelper = Pipe(), fromHelper = Pipe()
        p.standardInput = toHelper
        p.standardOutput = fromHelper
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { close(client); return }
        lock.lock(); current = p; lock.unlock()
        let out = Thread { [fromHelper] in
            let h = fromHelper.fileHandleForReading
            while true {
                let d = h.availableData
                if d.isEmpty { break }
                var off = 0
                d.withUnsafeBytes { raw in
                    while off < d.count {
                        let n = write(client, raw.baseAddress! + off, d.count - off)
                        if n <= 0 { break }
                        off += n
                    }
                }
                if off < d.count { break }
            }
            shutdown(client, SHUT_RDWR)
        }
        out.start()
        var buf = [UInt8](repeating: 0, count: 65536)
        let w = toHelper.fileHandleForWriting
        while true {
            let n = read(client, &buf, buf.count)
            if n <= 0 { break }
            do { try w.write(contentsOf: Data(buf[0..<n])) } catch { break }
        }
        try? w.close()
        if p.isRunning { p.terminate() }
        p.waitUntilExit()
        close(client)
    }

    func stop() {
        lock.lock(); current?.terminate(); lock.unlock()
        if listener >= 0 { close(listener); listener = -1 }
        try? FileManager.default.removeItem(atPath: dir)
    }

    deinit { stop() }
}
