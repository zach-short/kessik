import Foundation

@MainActor
final class TestHandoff {
    let helper = Process()
    private let control = Pipe()
    private let output = Pipe()
    private var onReady: (() -> Void)?
    private var onFinish: ((Bool) -> Void)?
    private var standby = false

    func prepare() throws {
        try launch(["--standby"])
        standby = true
    }

    func start(previewOnly: Bool = false, topic: Diagnosis? = nil, destination: Product? = nil,
               brief: Bool = false, ready: @escaping () -> Void = {}, finished: @escaping (Bool) -> Void) throws {
        var args = previewOnly ? ["--preview"] : []
        if let topic {
            guard Diagnosis.topics.contains(topic), destination == nil || destination?.chat == true else {
                throw CocoaError(.fileReadCorruptFile)
            }
            // A standby receives nothing until an explicit click. Never pass the source or request.
            let fields = [topic.code, destination?.rawValue ?? "guide", brief ? "brief" : "full"]
            onReady = ready
            if standby {
                standby = false
                try control.fileHandleForWriting.write(contentsOf: Data((fields.joined(separator: "\t") + "\n").utf8))
            } else {
                args += ["--reference"] + fields
                try launch(args)
            }
        } else {
            try launch(args)
        }
        onFinish = finished
    }

    private func launch(_ args: [String]) throws {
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
                            python.path, "-IBu", folder.appendingPathComponent("handoff.py").path] + args
        if args.first == "--reference" || args.first == "--standby" {
            helper.standardOutput = output
            output.fileHandleForReading.readabilityHandler = { [weak self] stream in
                let data = stream.availableData
                stream.readabilityHandler = nil
                if data == Data([1]) { Task { @MainActor in self?.onReady?() } }
            }
        }
        helper.standardError = FileHandle.nullDevice
        helper.environment = ["TMPDIR": temp.path, "HOME": home.path, "PATH": "/usr/bin:/bin"]
        helper.standardInput = control
        guard fcntl(control.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1) != -1 else {
            throw CocoaError(.fileWriteUnknown)
        }
        helper.terminationHandler = { [weak self] process in
            let success = process.terminationStatus == 0
            Task { @MainActor in self?.onFinish?(success) }
        }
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
