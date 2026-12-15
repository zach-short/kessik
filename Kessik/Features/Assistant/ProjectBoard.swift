import SwiftUI

/// Reads stay on the Mac connection. Neither the assistant nor a worker gets board text.
struct BoardRequest: Identifiable, Equatable {
    let project: String
    let number: Int?
    let openOnly: Bool
    var id: String { "\(project):\(number ?? 0):\(openOnly)" }

    init(project: String, number: Int? = nil, openOnly: Bool = true) {
        self.project = project
        self.number = number
        self.openOnly = openOnly
    }

    static func parse(_ text: String, names: [String]) -> Self? {
        // Normalize a pasted list item only for matching. Keep the original message for other intents.
        let query = text.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .replacingOccurrences(of: #"^(?:[-*\x{2022}]|\d+[.)]) +"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #" (?:now|please)[.!?]*$"#, with: "", options: .regularExpression)
        let lead = #"^(?:(?:can|could|would|will) you )?(?:please )?(?:(?:show|see|read|list|open|pull up|access|view|check)(?: me)? |what(?:['\x{2019}]s| is) on |what (?:are )?)?(?:(?:my|the|our) )?"#
        let subject = #"(?:open |all )?(?:boards?(?: (?:rows?|items?))?|passoff(?:\.md)?|rows?|items?)(?: #?[0-9]{1,6})?(?: are open)?"#
        let end = #"[.!?]?$"#
        if query.range(of: lead + subject + end, options: .regularExpression) != nil,
           query.contains("board") || query.contains("passoff") || query.contains("row") {
            let number = query.range(of: #"[0-9]+"#, options: .regularExpression).flatMap { Int(query[$0]) }
            return Self(project: "", number: number, openOnly: !query.contains("all "))
        }
        let patterns = [lead + subject + #" (?:for|in|from|on|of) (?:the )?(.+?)"# + end,
                        lead + #"(.+?)(?:['\x{2019}]s)? "# + subject + end]
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let hit = regex.firstMatch(in: query, range: NSRange(query.startIndex..., in: query)),
                  let range = Range(hit.range(at: 1), in: query) else { continue }
            func key(_ value: String) -> String {
                value.lowercased().split { !$0.isLetter && !$0.isNumber }.joined(separator: " ")
            }
            let project = key(String(query[range]))
            let matches = names.filter { key($0) == project }
            guard !project.isEmpty else { continue }
            let request = query.replacingCharacters(in: range, with: "")
            let number = request.range(of: #"[0-9]+"#, options: .regularExpression).flatMap { Int(request[$0]) }
            if matches.count == 1 {
                return Self(project: matches[0], number: number, openOnly: !request.contains("all "))
            }
            // The user can ask before the first project sync. Offer a picker without guessing.
            if range.lowerBound != query.startIndex,
               query[range].range(of: #"^[a-z0-9][a-z0-9._-]*$"#, options: .regularExpression) != nil,
               request.contains("board") || request.contains("row") || request.contains("passoff") {
                return Self(project: "", number: number, openOnly: !request.contains("all "))
            }
        }
        return nil
    }

    struct Row: Identifiable, Decodable, Equatable {
        let id: Int
        let title, status, model, lane, waits, files: String
        let prompt: String?
    }

    struct Board: Decodable {
        let source: String
        let rows: [Row]
    }

    func decode(_ output: String) -> Board? {
        guard output.utf8.count <= 1_048_576,
              let board = try? JSONDecoder().decode(Board.self, from: Data(output.utf8)),
              ["PASSOFF.md", "passoff/README.md"].contains(board.source),
              Set(board.rows.map(\.id)).count == board.rows.count,
              board.rows.allSatisfy({ (1...999999).contains($0.id) && !$0.title.isEmpty &&
                  (number == nil ? $0.prompt == nil : $0.id == number) }) else { return nil }
        return board
    }

    @MainActor func read(mac: Host, link: MacLink) async throws -> Board {
        func current() -> Bool {
            !Task.isCancelled && link.host.id == mac.id && link.host.sameLogin(as: mac) && link.host.jump == mac.jump
        }
        let unavailable = JobStart.Rejected(reason: "Could not read this project board on the Mac.")
        guard current() else { throw unavailable }
        _ = try await link.ensureConnected()
        guard current() else { throw unavailable }
        let list = try await link.run(JobStart.reposCommand)
        let paths = list.split(separator: "\n").dropFirst().map(String.init)
            .filter { ($0 as NSString).lastPathComponent.lowercased() == project.lowercased() }
        guard current(), paths.count == 1, let path = paths.first, project.lowercased() != "library",
              let repos = JobStart.parseRepos(list)?.repos,
              repos.contains(where: { $0["name"] == project && $0["path"] == path }) else { throw unavailable }
        let command = "/usr/bin/python3 -I -S -c " + Tmux.quote(Self.probe) + " " + Tmux.quote(path) + " \(number ?? 0)"
        let output = try await link.run(command)
        guard current(), let board = decode(output) else { throw unavailable }
        return board
    }

    static let probe = #"""
import json, os, re, stat, sys
path, requested = sys.argv[1], int(sys.argv[2])
root = os.path.expanduser("~")
parts = path.removeprefix(root + "/").split("/")
assert path.startswith(root + "/") and all(p and not p.startswith(".") for p in parts)
assert (parts[0] == "Developer" and len(parts) in (2, 3)) or (parts[0] == "Projects" and len(parts) == 2)
assert parts[-1].lower() != "library"
dirs = os.O_DIRECTORY | os.O_RDONLY | os.O_NOFOLLOW
fd = os.open(root, dirs)
for part in parts:
    fd = os.open(part, dirs, dir_fd=fd)
mode = os.stat(".git", dir_fd=fd, follow_symlinks=False).st_mode
assert stat.S_ISDIR(mode) or stat.S_ISREG(mode)
def read(folder, name, cap):
    doc = os.open(name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=folder)
    with os.fdopen(doc, "rb") as f:
        info = os.fstat(doc)
        if not stat.S_ISREG(info.st_mode) or info.st_nlink != 1 or info.st_size > cap:
            raise ValueError()
        data = f.read(cap+1)
        if len(data) != info.st_size or b"\x00" in data:
            raise ValueError()
        return data.decode("utf8")
def prompt():
    try:
        folder = os.open("passoff", dirs, dir_fd=fd)
        names = [n for n in os.listdir(folder) if re.fullmatch(str(requested)+r"-[a-zA-Z0-9_.-]+\.md", n)]
        if len(names) == 1: return read(folder, names[0], 131072)
    except (OSError, ValueError): pass
source = "PASSOFF.md"
try:
    board = read(fd, source, 786432)
except FileNotFoundError:
    source = "passoff/README.md"
    board = read(os.open("passoff", dirs, dir_fd=fd), "README.md", 786432)
rows = []
fence = None
table = False
for raw in board.splitlines():
    line = raw.strip()
    if line.startswith(("~~~", chr(96)*3)):
        if not fence: fence = line[:3]
        elif line.startswith(fence): fence = None
        table = False
        continue
    if fence or not line.startswith("|"):
        table = False
        continue
    cells = [s.strip().strip(chr(96)) for s in re.split(r"(?<!\\)\|", line.strip("|"))]
    if cells[:3] == ["#", "Task", "Status"]:
        table = True
        continue
    if not table or len(cells) < 6 or not re.fullmatch("[1-9][0-9]{0,5}", cells[0]): continue
    n = int(cells[0])
    if requested and requested != n: continue
    rows.append(dict(id=n, title=cells[1], status=cells[2], model=cells[3], lane=cells[4],
                     waits=cells[5], files=" | ".join(cells[6:]), prompt=prompt() if requested else None))
output = json.dumps(dict(source=source, rows=rows), ensure_ascii=False)
if len(output.encode()) <= 1048575: print(output)
"""#
}

struct ProjectBoardSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(ChatList.self) private var chats
    @State private var filter = ""
    let request: BoardRequest
    let compose: (String, String) -> Void

    private func page(_ repo: String) -> some View {
        BoardPage(request: BoardRequest(project: repo, number: request.number, openOnly: request.openOnly)) {
            compose(repo, $0)
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if request.project.isEmpty {
                    List {
                        if chats.repos.isEmpty { Text("Open the drawer to refresh projects on this Mac.") }
                        ForEach(chats.repos.filter { filter.isEmpty || $0.localizedCaseInsensitiveContains(filter) }, id: \.self) { repo in
                            NavigationLink { page(repo) } label: { Text(verbatim: repo) }
                        }
                    }
                    .navigationTitle("Choose a project")
                    .searchable(text: $filter, prompt: "Project")
                } else {
                    page(request.project)
                }
            }
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Close") { dismiss() }
                    }
                }
        }
    }
}

private struct BoardPage: View {
    @Environment(AppStore.self) private var store
    @Environment(MacLink.self) private var link
    @AppStorage(SettingsKey.assistantUser) private var user = "agent"
    let request: BoardRequest
    let compose: (String) -> Void
    @State private var board: BoardRequest.Board?
    @State private var failure = false
    @State private var query = ""
    @State private var openOnly: Bool
    @State private var attempt = 0
    @State private var loadedFor: AssistantListAccount?

    init(request: BoardRequest, compose: @escaping (String) -> Void) {
        self.request = request
        self.compose = compose
        _openOnly = State(initialValue: request.openOnly)
    }

    private var account: AssistantListAccount { AssistantListAccount(store.activeMac, user) }

    var body: some View {
        Group {
            if let board, loadedFor == account {
                if let number = request.number {
                    if let row = board.rows.first {
                        detail(row, source: board.source)
                    } else {
                        Text("Row \(number) is not on this board.").padding()
                    }
                } else {
                    listing(board)
                }
            } else if failure {
                VStack(spacing: Theme.Space.m) {
                    Text("Could not read PASSOFF.md or passoff/README.md for \(request.project).")
                    Button("Try again") { attempt += 1 }
                }.padding()
            } else {
                ProgressView("Reading board")
            }
        }
        .navigationTitle(request.number.map { "Row \($0)" } ?? request.project)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: account) { await load() }
        .onChange(of: attempt) { Task { await load() } }
    }

    private func load() async {
        let original = account
        board = nil
        failure = false
        guard let mac = store.activeMac else { failure = true; return }
        let result = try? await request.read(mac: mac, link: link)
        guard !Task.isCancelled, original == account else { return }
        board = result
        loadedFor = original
        failure = result == nil
    }

    private func listing(_ board: BoardRequest.Board) -> some View {
        let rows = board.rows.filter { row in
            (!openOnly || row.status == "OPEN") && (query.isEmpty ||
                "#\(row.id) \(row.title) \(row.status) \(row.files)".localizedCaseInsensitiveContains(query))
        }
        return List {
            Section {
                Picker("Rows", selection: $openOnly) {
                    Text("Open").tag(true)
                    Text("All").tag(false)
                }.pickerStyle(.segmented)
                Button("Draft a task in \(request.project)") { compose("Task in \(request.project): ") }
            }
            Section("\(board.source) · \(rows.count) rows") {
                if rows.isEmpty { Text("No matching rows.").foregroundStyle(.secondary) }
                ForEach(rows) { row in
                    NavigationLink {
                        BoardPage(request: BoardRequest(project: request.project, number: row.id), compose: compose)
                    } label: {
                        VStack(alignment: .leading, spacing: Theme.Space.xs) {
                            Text(verbatim: "#\(row.id) · \(row.status)").font(.appCaption).foregroundStyle(.secondary)
                            Text(verbatim: row.title).font(.appBody)
                            if row.waits != "-" && !row.waits.isEmpty {
                                Text(verbatim: "Waits on \(row.waits)").font(.appCaption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .searchable(text: $query, prompt: "Number, task or file")
        .refreshable { await load() }
    }

    private func detail(_ row: BoardRequest.Row, source: String) -> some View {
        List {
            Section("\(request.project) · \(source)") {
                Text(verbatim: row.title).font(.appBody.weight(.semibold))
                LabeledContent("Status", value: row.status)
                LabeledContent("Model", value: row.model)
                LabeledContent("Lane", value: row.lane)
                LabeledContent("Waits on", value: row.waits)
                if !row.files.isEmpty { Text(verbatim: row.files).font(.appFootnote) }
            }
            Section {
                Button("Draft a review of row \(row.id)") {
                    compose("Task in \(request.project): Review row \(row.id) in \(source). Check its status, dependencies and file conflicts. Report what is ready and what is blocked. Do not edit files or start the row.")
                }
            } footer: {
                Text("Only the row number and board name go into the draft. Review it in Chat before sending.")
            }
            Section("Row instructions") {
                Text(verbatim: row.prompt ?? "No readable prompt file for this row.").textSelection(.enabled)
            }
        }
        .refreshable { await load() }
    }
}
