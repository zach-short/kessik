import Foundation

/// A single SSH command. No listener, task controls, arbitrary paths or provider credentials.
struct MiniService {
    let file: URL
    let events: URL

    func respond(_ request: MiniRequest) async throws -> MiniResponse {
        switch request {
        case .draft(let prompt):
            do { return .answer(try await WorkflowLocal.ask(prompt)) }
            catch { return .modelUnavailable }
        case .events:
            let names = try FileManager.default.contentsOfDirectory(atPath: events.path)
            return .events(Self.latest(names))
        case .read, .save:
            return try storage(request)
        }
    }

    private func storage(_ request: MiniRequest) throws -> MiniResponse {
        let fm = FileManager.default
        try fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true,
                               attributes: [.posixPermissions: 0o700])
        let fd = open(file.appendingPathExtension("lock").path, O_CREAT | O_RDWR | O_NOFOLLOW, 0o600)
        guard fd >= 0 else { throw PairError.connection }
        defer { close(fd) }
        guard flock(fd, LOCK_EX) == 0 else { throw PairError.connection }
        let existing: WorkflowLibrary
        do { existing = try JSONDecoder().decode(WorkflowLibrary.self, from: Data(contentsOf: file)) }
        catch CocoaError.fileReadNoSuchFile { existing = WorkflowLibrary() }
        guard case let .save(next, previous) = request else { return .library(existing) }
        guard let version = next.revision else { return .failed }
        if existing == next { return .saved(version) }
        guard previous == existing.revision, version != previous else { return .conflict }
        try JSONEncoder().encode(next).write(to: file, options: .atomic)
        return .saved(version)
    }

    // Match the shared job-event filenames and the assistant's ordering for equal timestamps.
    static func latest(_ names: [String]) -> [MiniEvent] {
        var last: [Int: (Int, Int, Int)] = [:]
        let kinds = ["working", "needs", "stop", "end"]
        for name in names {
            guard let match = name.wholeMatch(of: #/job-(\d+)-(\d+)(?:-(\d{1,6}))?-(stop|needs|working|end)(?:-\d+)?\.json/#),
                  let id = Int(match.1), let time = Int(match.2), let rank = kinds.firstIndex(of: String(match.4)) else { continue }
            let stamp = (time, Int(match.3 ?? "0") ?? 0, rank)
            if let prior = last[id], prior >= stamp { continue }
            last[id] = stamp
        }
        return last.map { id, stamp in
            MiniEvent(id: id, date: Date(timeIntervalSince1970: Double(stamp.0) + Double(stamp.1) / 1e6), kind: kinds[stamp.2])
        }.sorted { $0.date > $1.date }
    }
}

#if MINI_SERVICE
@main struct MiniCommand {
    static func main() async {
        umask(0o077)
        let root = URL.applicationSupportDirectory.appending(path: "Kessik Mac")
        #if PAIRED_PROBE
        let service = MiniService(file: root.appending(path: "Checks/synthetic.json"),
                                  events: root.appending(path: "Checks/Events"))
        #else
        let service = MiniService(file: root.appending(path: "paired-workflows.json"),
                                  events: URL(fileURLWithPath: "/Users/Shared/home-agent/events"))
        #endif
        let response: MiniResponse
        do {
            var data = Data()
            while let chunk = try FileHandle.standardInput.read(upToCount: 65536), !chunk.isEmpty {
                guard data.count + chunk.count <= 8 * 1024 * 1024 else { throw PairError.tooLarge }
                data.append(chunk)
            }
            response = try await service.respond(JSONDecoder().decode(MiniRequest.self, from: data))
        } catch { response = .failed }
        if let reply = try? JSONEncoder().encode(response) { FileHandle.standardOutput.write(reply) }
    }
}
#endif
