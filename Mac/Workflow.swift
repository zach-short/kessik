import Foundation

enum WorkflowError: LocalizedError {
    case folder, changed, attachment, stale, unavailable, expired, invalid
    var errorDescription: String? {
        switch self {
        case .folder: "Cannot open this project. Restore the folder or choose a new project."
        case .changed: "The project changed. Check the folder and select it again to start a fresh draft."
        case .attachment: "Choose a UTF-8 text file in this project, up to 12 KB."
        case .stale: "The attached file changed. Remove it or select it again."
        case .unavailable: "Cannot find the selected command. Install it or choose another destination."
        case .expired: "The review expired. Open a new review in Kessik."
        case .invalid: "Check the request and the brief. Use plain text up to 32 KB."
        }
    }
}

struct Project: Codable, Hashable {
    let path: String
    private let volume: UInt64
    private let folder: UInt64
    private let head: String?
    var url: URL { URL(fileURLWithPath: path, isDirectory: true) }
    var name: String { url.lastPathComponent }

    var branch: String? {
        let prefix = "ref: refs/heads/"
        guard let head, head.hasPrefix(prefix) else { return nil }
        return head.dropFirst(prefix.count).split(separator: "\n").first.map(String.init)
    }

    init(_ directory: URL) throws {
        let root = directory.standardizedFileURL.resolvingSymlinksInPath()
        let fm = FileManager.default
        guard let attrs = try? fm.attributesOfItem(atPath: root.path),
              attrs[.type] as? FileAttributeType == .typeDirectory, fm.isReadableFile(atPath: root.path),
              let device = attrs[.systemNumber] as? NSNumber,
              let inode = attrs[.systemFileNumber] as? NSNumber else { throw WorkflowError.folder }
        path = root.path
        volume = device.uint64Value
        folder = inode.uint64Value
        // Read checkout identity only. Never invoke a project's Git config or hooks.
        let git = root.appendingPathComponent(".git")
        if let marker = try? Self.read(git, inside: root) {
            head = marker
        } else if let pointer = try? Self.read(git.appendingPathComponent("HEAD"), inside: root) {
            let ref = pointer.dropFirst(5).trimmingCharacters(in: .whitespacesAndNewlines)
            if pointer.hasPrefix("ref: refs/"), !ref.contains(".."),
               let commit = try? Self.read(git.appendingPathComponent(ref), inside: root) {
                head = pointer + commit
            } else { head = pointer }
        } else { head = nil }
    }

    func check() throws {
        guard try Project(url) == self else { throw WorkflowError.changed }
    }

    fileprivate static func read(_ url: URL, inside root: URL) throws -> String {
        let file = url.standardizedFileURL.resolvingSymlinksInPath()
        guard file.pathComponents.starts(with: root.pathComponents), file.path == url.path,
              let info = try? file.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
              info.isRegularFile == true, let size = info.fileSize, size <= 12 * 1024,
              let handle = try? FileHandle(forReadingFrom: file) else { throw WorkflowError.attachment }
        defer { try? handle.close() }
        guard let data = try handle.read(upToCount: 12 * 1024 + 1), data.count == size,
              let value = String(data: data, encoding: .utf8), !value.contains("\0") else {
            throw WorkflowError.attachment
        }
        return value
    }
}

struct Excerpt: Codable, Equatable {
    let file: String
    let text: String

    init(_ url: URL, project: Project) throws {
        try project.check()
        let resolved = url.standardizedFileURL.resolvingSymlinksInPath()
        text = try Project.read(resolved, inside: project.url)
        file = resolved.pathComponents.dropFirst(project.url.pathComponents.count).joined(separator: "/")
    }

    func check(_ project: Project) throws {
        guard let current = try? Excerpt(project.url.appendingPathComponent(file), project: project),
              current == self else { throw WorkflowError.stale }
    }
}

enum Destination: String, CaseIterable, Codable {
    case local = "This Mac", codex = "Codex", claude = "Claude Code"
    var command: String? {
        switch self {
        case .local: nil
        case .codex: "codex"
        case .claude: "claude"
        }
    }
}

struct Workflow: Identifiable, Codable, Equatable {
    private(set) var id = UUID()
    let project: Project
    var request = ""
    var instructions = ""
    var excerpt: Excerpt?
    var destination: Destination = .local
    var suggestion = ""
    var includeSuggestion = false
    var terminalReview: Date?

    var title: String {
        let trimmed = request.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "New request" : String(trimmed.prefix(90).prefix { !$0.isNewline })
    }
    var reference: String { String(id.uuidString.prefix(6)) }
    func recipient(paired: Bool) -> String {
        destination == .local && paired ? "Mini only" : destination.rawValue
    }
    var localOverride: Bool {
        request.split(maxSplits: 1, whereSeparator: { $0.isWhitespace }).first?.lowercased() == "@agent"
    }
    var ready: Bool {
        !request.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            request.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() != "@agent"
    }
    var state: String {
        if terminalReview != nil { return "Check Terminal" }
        return suggestion.isEmpty ? "Draft" : "Local draft"
    }

    var prompt: String {
        var text = request
        if !instructions.isEmpty { text += "\n\nProject instructions\n" + instructions }
        if let excerpt { text += "\n\nReference only (\(excerpt.file))\n" + excerpt.text }
        return text
    }

    var brief: String {
        var text = "Requested change\n" + prompt
        if includeSuggestion && !suggestion.isEmpty {
            text += "\n\nLocal suggestion (unverified, for reference only)\n" + suggestion
        }
        return text + "\n\nFollow the project rules and existing approvals. Check the result and report the evidence."
    }

    func validate(_ text: String) throws {
        try project.check()
        try excerpt?.check(project)
        guard ready, !text.contains("\0"), text.utf8.count <= 32768 else { throw WorkflowError.invalid }
    }

    func localCopy() -> Self {
        Workflow(project: project, request: request, instructions: instructions, excerpt: excerpt, suggestion: suggestion)
    }

    func fresh() -> Self {
        Workflow(project: project, instructions: instructions, destination: destination)
    }
}
