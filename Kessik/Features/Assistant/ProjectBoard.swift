import SwiftUI

/// Board text stays on the Mac connection. Only a reviewed worker reads its own prompt.
struct BoardRequest: Identifiable, Hashable {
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
        parse(text, unnamed: "") { phrase, canPick in
            func key(_ value: String) -> String {
                value.lowercased().split { !$0.isLetter && !$0.isNumber }.joined(separator: " ")
            }
            let project = key(phrase)
            guard !project.isEmpty else { return nil }
            let matches = names.filter { key($0) == project }
            if matches.count == 1 { return matches[0] }
            // Before the first sync a simple, explicit project can still open the picker.
            return canPick && phrase.range(of: #"^[a-z0-9][a-z0-9._-]*$"#, options: .regularExpression) != nil ? "" : nil
        }
    }

    /// Share the board grammar without applying chat spelling corrections to start requests.
    static func parse(_ text: String, unnamed: String, match: (String, Bool) -> String?) -> Self? {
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
            return Self(project: unnamed, number: number, openOnly: !query.contains("all "))
        }
        let patterns = [lead + subject + #" (?:for|in|from|on|of) (?:the )?(.+?)"# + end,
                        lead + #"(.+?)(?:['\x{2019}]s)? "# + subject + end]
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let hit = regex.firstMatch(in: query, range: NSRange(query.startIndex..., in: query)),
                  let range = Range(hit.range(at: 1), in: query) else { continue }
            let request = query.replacingCharacters(in: range, with: "")
            let number = request.range(of: #"[0-9]+"#, options: .regularExpression).flatMap { Int(request[$0]) }
            let canPick = range.lowerBound != query.startIndex &&
                (request.contains("board") || request.contains("row") || request.contains("passoff"))
            guard let project = match(String(query[range]), canPick) else { continue }
            return Self(project: project, number: number, openOnly: !request.contains("all "))
        }
        return nil
    }

    struct Row: Identifiable, Decodable, Equatable {
        let id: Int
        let title, status, model, lane, waits, files: String
        let prompt: String?
        var tier, stamp, blocker, summary: String?
        var unlocks, recent: Int?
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

    @MainActor func read(mac: Host, link: MacLink, expectedPath: String? = nil, jobs: [Assistant.Job] = []) async throws -> Board {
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
              expectedPath == nil || expectedPath == path,
              let repos = JobStart.parseRepos(list)?.repos,
              repos.contains(where: { $0["name"] == project && $0["path"] == path }) else { throw unavailable }
        let active = jobs.compactMap { Self.activeRow($0, project: project) }.map(String.init).joined(separator: ",")
        let command = "/usr/bin/python3 -I -S -c " + Tmux.quote(Self.probe) + " " + Tmux.quote(path)
            + " \(number ?? 0) " + Tmux.quote(active)
        let output = try await link.run(command)
        guard current(), let board = decode(output) else { throw unavailable }
        return board
    }

    static func activeRow(_ job: Assistant.Job, project: String) -> Int? {
        guard job.repo == project, ["approved", "started", "waiting"].contains(job.status),
              job.task.hasPrefix("Implement board row "),
              let end = job.task.firstIndex(of: "."),
              let number = Int(job.task[..<end].dropFirst("Implement board row ".count)),
              (1...999999).contains(number) else { return nil }
        return number
    }

    static let probe = #"""
import collections, fnmatch, hashlib, json, os, re, stat, sys, time
path, requested = sys.argv[1], int(sys.argv[2])
active = {int(n) for n in sys.argv[3].split(",") if n} if len(sys.argv)>3 else set()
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
def parse(board):
    rows = {}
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
        if n in rows or len(rows) >= 3000: raise ValueError()
        rows[n] = dict(id=n, title=cells[1], status=cells[2], model=cells[3], lane=cells[4],
                       waits=cells[5], files=" | ".join(cells[6:]))
    return rows

source = "PASSOFF.md"
try:
    board = read(fd, source, 786432)
except FileNotFoundError:
    source = "passoff/README.md"
    board = read(os.open("passoff", dirs, dir_fd=fd), "README.md", 786432)
local = parse(board)
# Only the two known companion boards can satisfy a cross-project dependency.
# Never use a file path supplied in a row.
peer, prefix, other = {}, None, None
if parts == ["Developer", "zach-short", "kessik"]:
    other = "Developer/home-server/passoff/README.md"
elif parts == ["Developer", "home-server"]:
    other = "Developer/zach-short/kessik/PASSOFF.md"
if other:
    prefix = root + "/" + other + " item "
    try:
        parent = os.open(root, dirs)
        for part in other.split("/")[:-1]:
            parent = os.open(part, dirs, dir_fd=parent)
        peer = parse(read(parent, other.split("/")[-1], 786432))
    except (ValueError, OSError): pass

def dependencies(row):
    if row["waits"] in ("", "-"): return []
    pending = []
    for raw in row["waits"].split(","):
        ref = raw.strip()
        remote = prefix and ref.startswith(prefix)
        token = ref[len(prefix):] if remote else ref
        if not re.fullmatch(r"[1-9][0-9]{0,5}", token):
            pending.append("unconfirmed prerequisite")
            continue
        dep = (peer if remote else local).get(int(token))
        if not dep or dep["status"].split(",")[0] not in ("DONE", "COMMITTED"):
            pending.append(("other board " if remote else "") + "#" + token)
    return pending

def files(row):
    return {s.strip().strip(chr(96)).rstrip("/") for s in row["files"].split(",") if s.strip() not in ("", "-")}

def conflict(row):
    own = files(row)
    for busy in working:
        if row["lane"] not in ("", "-") and busy["lane"] == row["lane"]: return busy["id"]
        for a in own:
            for b in files(busy):
                if a == b or a.startswith(b+"/") or b.startswith(a+"/") or fnmatch.fnmatchcase(a,b) or fnmatch.fnmatchcase(b,a):
                    return busy["id"]

def eligibility(row, text):
    if row["status"] != "OPEN": return "This row is not open."
    if row["id"] in active: return "A worker already has this row."
    waits = pending[row["id"]]
    if waits: return "Waiting on " + ", ".join(waits[:4]) + "."
    busy = conflict(row)
    if busy: return "Shares a lane or files with active row #" + str(busy) + "."
    if not text or not text.strip(): return "No unique, readable row prompt."
    if re.search(r"(?i)a full prompt (?:is|will be) written before the build", text):
        return "The board still needs the full instructions for this row."
    tier = re.match(r"^(Light|Mechanical|Default|Deep)\b", row["model"])
    if not tier or re.search(r"\b(?:Codex|GPT|Astra)\b",row["model"],re.I):
        return "This assignment needs a different worker."
    assignment = re.search(r"(?im)^\**Model:\s*([a-zA-Z0-9]+)", text)
    if assignment and assignment[1].lower() != tier[1].lower():
        return "The prompt and board assign different workers."
    heading = re.search(r"(?m)^#\s+([0-9]+)\b",text)
    if heading and int(heading[1]) != row["id"]: return "The prompt names another row."
    row["tier"] = tier[1]
    return None

def terms(value):
    ignore = {"with","from","that","this","when","into","make","each","only","work","test","tests",
              "file","files","code","item","board","before","after","check","have","does","read","using"}
    return set(re.findall(r"[a-z]{4,}",value.lower())) - ignore

def recent_commits():
    # Inspect a bounded local reflog without following a gitfile or executing Git.
    git = os.open(".git", dirs, dir_fd=fd)
    logs = os.open("logs", dirs, dir_fd=git)
    doc = os.open("HEAD", os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=logs)
    with os.fdopen(doc, "rb") as f:
        info = os.fstat(doc)
        if not stat.S_ISREG(info.st_mode) or info.st_nlink != 1: return
        f.seek(max(0, info.st_size-32768))
        for line in f.read(32768).splitlines()[-12:]:
            stamp, _, message = line.partition(b"\t")
            t = re.search(rb" ([0-9]{10}) [+-][0-9]{4}$", stamp)
            if t and message.startswith(b"commit: ") and 0 <= time.time()-int(t[1]) <= 14*86400:
                yield terms(message[8:].decode("utf8", errors="replace"))
try: commits = list(recent_commits())
except OSError: commits = []
working = [r for r in local.values() if r["status"].startswith("IN FLIGHT") or r["id"] in active]
pending = {n:dependencies(r) for n,r in local.items() if r["status"] == "OPEN"}
unlocks = collections.Counter(p[0] for p in pending.values() if len(p)==1)
try:
    folder = os.open("passoff", dirs, dir_fd=fd)
    names = collections.defaultdict(list)
    for name in os.listdir(folder):
        m = re.fullmatch(r"([1-9][0-9]{0,5})-[a-zA-Z0-9_.-]+\.md", name)
        if m: names[int(m[1])].append(name)
except OSError: names = {}
rows = []
budget = 8388608
for n, row in local.items():
    if requested and requested != n: continue
    text = None
    candidates = names.get(n, [])
    if len(candidates) == 1 and (requested or row["status"] == "OPEN") and budget > 0:
        try:
            text = read(folder, candidates[0], 131072)
            budget -= len(text.encode())
        except (OSError, ValueError): pass
    if text:
        row["stamp"] = hashlib.sha256(json.dumps([path, source, row, candidates[0], text],sort_keys=True).encode()).hexdigest()
        why = re.search(r"(?im)^## (?:why[^\n]*|goal|outcome|what to build|the problem|what a friend should experience)\s*\n([^#\n][^\n]*(?:\n[^#\n][^\n]*)*)", text)
        if why: row["summary"] = " ".join(why[1].split())[:240]
    row["blocker"] = eligibility(row, text)
    topic = terms(row["title"] + " " + row.get("summary",""))
    row["recent"] = sum(len(topic & words) >= 2 for words in commits)
    row["unlocks"] = unlocks["#"+str(n)]
    row["prompt"] = text if requested else None
    rows.append(row)
output = json.dumps(dict(source=source, rows=rows), ensure_ascii=False)
if len(output.encode()) <= 1048575: print(output)
"""#
}

struct ProjectBoardSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(ChatList.self) private var chats
    @State private var filter = ""
    let request: BoardRequest
    @Binding var project: String?
    let prepare: (String, BoardRequest.Row) -> Void
    let compose: (String, String) -> Void

    private func page(_ repo: String) -> some View {
        BoardPage(request: BoardRequest(project: repo, number: request.number, openOnly: request.openOnly),
                  prepare: { prepare(repo, $0) }) {
            compose(repo, $0)
        }
        .onAppear { project = repo }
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
    @Environment(AssistantLink.self) private var assistant
    @AppStorage(SettingsKey.assistantUser) private var user = "agent"
    let request: BoardRequest
    let prepare: (BoardRequest.Row) -> Void
    let compose: (String) -> Void
    @State private var selected: BoardRequest?
    @State private var board: BoardRequest.Board?
    @State private var failure = false
    @State private var query = ""
    @State private var openOnly: Bool
    @State private var attempt = 0
    @State private var loadedFor: AssistantListAccount?

    init(request: BoardRequest, prepare: @escaping (BoardRequest.Row) -> Void, compose: @escaping (String) -> Void) {
        self.request = request
        self.prepare = prepare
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
        .navigationDestination(item: $selected) { choice in
            BoardPage(request: choice, prepare: prepare, compose: compose)
        }
        .task(id: account) { await load() }
        .onChange(of: attempt) { Task { await load() } }
    }

    private func load() async {
        let original = account
        board = nil
        failure = false
        #if DEBUG && targetEnvironment(simulator) && KESSIK_HOME
        if let fixture = BoardChatFixture.active {
            board = fixture.board(for: request)
            loadedFor = original
            failure = board == nil
            return
        }
        #endif
        guard let mac = store.activeMac else { failure = true; return }
        let jobs = try? await assistant.call(AssistantReply.Jobs.self, to: mac, user: user, "jobs").jobs
        guard !Task.isCancelled, original == account else { return }
        let result = try? await request.read(mac: mac, link: link, jobs: jobs ?? [])
        guard !Task.isCancelled, original == account else { return }
        board = result
        loadedFor = original
        failure = result == nil
    }

    private func listing(_ board: BoardRequest.Board) -> some View {
        let advice = BoardAdvice(project: request.project, question: "", board: board)
        let rows = board.rows.filter { row in
            (!openOnly || row.status == "OPEN") && (query.isEmpty ||
                "#\(row.id) \(row.title) \(row.status) \(row.files)".localizedCaseInsensitiveContains(query))
        }
        return List {
            if query.isEmpty && openOnly {
                Section {
                    BoardSuggestions(advice: advice) { selected = $0 }
                }
            }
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
                        BoardPage(request: BoardRequest(project: request.project, number: row.id), prepare: prepare, compose: compose)
                    } label: {
                        VStack(alignment: .leading, spacing: Theme.Space.xs) {
                            Text(verbatim: "#\(row.id) · \(row.status)").font(.appCaption).foregroundStyle(.secondary)
                            Text(verbatim: row.title).font(.appBody)
                            if row.status == "OPEN" {
                                Text(verbatim: row.blocker ?? "Available · \(row.model)").font(.appCaption).foregroundStyle(.secondary)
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
                if row.reference != nil, row.prompt != nil {
                    Button("Prepare row \(row.id) in Chat") { prepare(row) }
                } else if let blocker = row.blocker {
                    Text(verbatim: blocker).font(.appSubheadline).foregroundStyle(.secondary)
                }
                Button("Draft a review of row \(row.id)") {
                    compose("Task in \(request.project): Review row \(row.id) in \(source). Check its status, dependencies and file conflicts. Report what is ready and what is blocked. Do not edit files or start the row.")
                }
            } footer: {
                Text("Preparing a row creates an approval card. A review draft requests a report without edits.")
            }
            Section("Row instructions") {
                Text(verbatim: row.prompt ?? "No readable prompt file for this row.").textSelection(.enabled)
            }
        }
        .refreshable { await load() }
    }
}
