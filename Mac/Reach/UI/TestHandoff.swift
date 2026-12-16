import Foundation

final class TestHandoff {
    let helper = Process()
    private let control = Pipe()

    func start(previewOnly: Bool = false, finished: @escaping @Sendable (Bool) -> Void) throws {
        guard let folder = Bundle.main.resourceURL?.appendingPathComponent("Handoff") else {
            throw CocoaError(.fileNoSuchFile)
        }
        let home = FileManager.default.homeDirectoryForCurrentUser
        let python = home.appendingPathComponent("Services/kessik-local/vision/env/bin/python")
        let temp = Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("tmp")
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        helper.executableURL = URL(fileURLWithPath: "/usr/bin/sandbox-exec")
        helper.currentDirectoryURL = folder
        helper.arguments = ["-p", "(version 1)(allow default)(deny network*)(allow network* (local unix-socket))",
                            python.path, "-IBu", folder.appendingPathComponent("handoff.py").path]
                            + (previewOnly ? ["--preview"] : [])
        helper.environment = ["TMPDIR": temp.path, "HOME": home.path, "PATH": "/usr/bin:/bin"]
        helper.standardInput = control
        helper.terminationHandler = { process in finished(process.terminationStatus == 0) }
        try helper.run()
    }

    func stop() {
        guard helper.isRunning else { return }
        try? control.fileHandleForWriting.write(contentsOf: Data([1]))
    }

    func close() {
        try? control.fileHandleForWriting.close()
    }
}
