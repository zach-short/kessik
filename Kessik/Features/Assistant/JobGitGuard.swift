import Foundation

/// Item 141: after a job ends, list the git metadata it left in its folder, so the owner hears about it in plain
/// words before running git there. A file named `.git` or a gitlink can point the owner's next `git status` at a
/// config the job wrote, and a config's `core.fsmonitor` or hooks run as the owner, outside the sandbox
/// (item 134 Deep review, finding B1). The job deny rules (`JobStart.fileDenyRules`) stop the writes; this is the
/// second layer, for a rule that misses a case and for bridge jobs (docs/design/job-gitfile-guard-2026-12-16.md).
///
/// Detection only. The script runs on the Mac with the system Python in isolated mode, opens nothing through a
/// symlink, never runs git or any file it finds, and prints the names of what it found, not values (a config value
/// can hold a secret). Only a `.git` file's first line (its `gitdir:` target) is shown.
enum JobGitGuard {
    /// What the job left. `kind` is one of the names in `Finding.Kind`.
    struct Finding: Decodable, Equatable {
        enum Kind: String, Decodable {
            /// A file named `.git` below the job folder (a gitfile: it points git at any folder). The name is compared
            /// without case: on the Mac's volume `.GIT` answers git's lookup of `.git`.
            case gitfile
            /// A folder named `.git` below the job folder: a nested repo with its own config and hooks.
            case gitdir
            /// A symlink named `.git`.
            case gitsymlink
            /// An entry in the job folder's git index with mode 160000: `git status` looks inside it.
            case gitlink
            /// A file outside `.git` with a git config section or key that runs a command or loads another file.
            case config
            /// `.git/commondir` or `.git/gitdir` in the job folder's own repo: git reads its config from there.
            case commondir
            /// The job folder's own `.git/config` changed and holds one of the same sections or keys.
            case rootconfig
            /// A new or changed hook in the job folder's own `.git/hooks`.
            case hook
            /// A file the check could not read (too large, or a damaged index).
            case unreadable
        }
        let kind: Kind
        let path: String
        let detail: String
    }

    struct Report: Decodable, Equatable {
        /// False when the check did not read everything: the time or read limit, more than 200 findings, a file or
        /// folder it could not open, an error, or a job folder whose own `.git` is a file (its git folder is elsewhere
        /// and is not read).
        let complete: Bool
        let checked: Int
        let findings: [Finding]
    }

    /// The options for any git command Kessik or the owner runs in a job folder after the job. They stop the two
    /// settings that run a command on a plain `git status` (`core.fsmonitor`, hooks) and a pager. They do not stop a
    /// gitfile from choosing the repo, or a config's filter drivers, so they come after the check, not instead of it.
    static let safeGitOptions = ["-c", "core.fsmonitor=false", "-c", "core.hooksPath=/dev/null", "--no-pager"]

    /// The command for the admin login. The folder is the job's checked folder (`JobStart.check`); `since` is when
    /// the job started, in seconds since 1970, and 0 checks every file (slower; it may stop at the read limit).
    /// `limits` (bytes to read, seconds) is for tests; the defaults are 256 MB and 12 s, inside the link's 20 s.
    static func command(path: String, since: Date?, limits: (bytes: Int, seconds: Int)? = nil) -> String {
        let seconds = since.map { String(Int($0.timeIntervalSince1970.rounded(.down))) } ?? "0"
        let extra = limits.map { " \($0.bytes) \($0.seconds)" } ?? ""
        return "/usr/bin/python3 -I -S -B -c " + Tmux.quote(script) + " " + Tmux.quote(path) + " " + seconds + extra
    }

    static func parse(_ output: String) -> Report? {
        guard let line = output.split(whereSeparator: \.isNewline).last else { return nil }
        return try? JSONDecoder().decode(Report.self, from: Data(line.utf8))
    }

    @MainActor static func check(path: String, since: Date?, link: MacLink) async -> Report? {
        guard let output = try? await link.run(command(path: path, since: since)) else { return nil }
        return parse(output)
    }

    /// The owner's words, or nil when the check finished and found nothing. A nil report (the check did not run or
    /// its output did not parse) is a warning too: silence must not read as a clean folder.
    static func summary(_ report: Report?, folder: String) -> String? {
        let safe = "git " + safeGitOptions.joined(separator: " ")
        guard let report else {
            return "Kessik could not check \(folder) for git files the job left. Before you run git there, look for "
                + "files named .git below the top folder, or run \(safe) status."
        }
        if report.complete && report.findings.isEmpty { return nil }
        var lines = [String]()
        if !report.findings.isEmpty {
            lines.append("The job left git files in \(folder) that could make your next git command run something. "
                + "Look at them and remove what you did not ask for before you run git there:")
            lines += report.findings.map { "- " + plain($0.path) + ": " + words($0) }
        }
        if !report.complete {
            lines.append("The check stopped before it read every file, so there may be more. Until you have looked, "
                + "run git there only as \(safe).")
        }
        return lines.joined(separator: "\n")
    }

    /// A name or line from the job folder as one visible line: control and direction characters become `?`, and it
    /// is cut to 200 characters from the middle, so the end that names the entry stays. The script does the same;
    /// this holds for any report.
    static func plain(_ text: String) -> String {
        let scalars = text.unicodeScalars.map { scalar -> Character in
            let hidden = scalar.properties.generalCategory == .control || scalar.properties.generalCategory == .format
                || scalar.properties.generalCategory == .lineSeparator || scalar.properties.generalCategory == .paragraphSeparator
            return hidden ? "?" : Character(scalar)
        }
        let line = String(scalars)
        return line.count <= 200 ? line : String(line.prefix(98)) + "..." + String(line.suffix(99))
    }

    static func words(_ finding: Finding) -> String {
        let detail = finding.detail.isEmpty ? "" : " (\(plain(finding.detail)))"
        switch finding.kind {
        case .gitfile: return "a .git file, which points git at another folder\(detail)"
        case .gitdir: return "a nested repo, with its own git settings and hooks"
        case .gitsymlink: return "a .git link, which points git at another folder"
        case .gitlink: return "a nested repo entry in the git index; git status looks inside it"
        case .config: return "a git settings file that can run a command or load another file\(detail)"
        case .commondir: return "a file that makes this repo read its settings from another folder"
        case .rootconfig where finding.detail.isEmpty:
            return "this repo's own settings changed during the job, which a job cannot do through its own tools"
        case .rootconfig: return "this repo's own settings changed and now run a command or load another file\(detail)"
        case .hook: return "a git hook, which runs on your next commit or checkout"
        case .unreadable: return "the check could not read this file"
        }
    }

    /// Reads the folder; runs nothing it finds. Arguments: the folder and the start time in seconds.
    ///
    /// Item 193: a folder moved into the job folder gets a new ctime, but what is inside it keeps its old times, so a
    /// nested repo moved in with its folder passed the start-time filter. A `.git` is now reported, whatever its own
    /// times, when its parent folder changed after the start, or when a folder above it (below the top folder) looks
    /// moved in: a ctime after the start with an mtime before it (`moved`). A folder that only gained entries is not
    /// enough above the parent, so a build folder that changes on every run does not flag each nested checkout.
    /// One `fstat` of each folder the walk already opened; nothing more is read.
    static let script = #"""
import errno, json, os, re, stat, struct, sys, time
root, since = sys.argv[1], float(sys.argv[2])
budget, limit = [int(sys.argv[3]) if len(sys.argv) > 3 else 256 << 20], float(sys.argv[4]) if len(sys.argv) > 4 else 12
start, out, seen, state = time.monotonic(), [], [0], {"complete": True}
SECTIONS = {"core", "include", "includeif", "filter", "pager", "credential"}
KEYS = {"fsmonitor", "hookspath", "pager", "sshcommand", "askpass", "textconv", "include"}
HEAD = re.compile(r'\[\s*([A-Za-z0-9.-]*)(\s+"(?:[^"\\]|\\.)*")?\s*\](.*)$')
KEY = re.compile(r"([A-Za-z][A-Za-z0-9-]*)\s*(=|$)")
UNSEEN = re.compile("[\x00-\x1f\x7f-\x9f\xad\u061c\u180e\u200b-\u200f\u2028-\u202e\u2060-\u2064\u2066-\u206f\ufeff\ufff9-\ufffb]")
def clean(text, cap=200):
    text = UNSEEN.sub("?", text)
    return text if len(text) <= cap else text[:cap // 2 - 2] + "..." + text[-(cap - cap // 2 - 1):]
def stop(): state["complete"] = False
def add(kind, path, detail=""):
    if len(out) < 200: out.append({"kind": kind, "path": clean(path), "detail": clean(detail)})
    else: stop()
def missing(error): return isinstance(error, OSError) and error.errno == errno.ENOENT
def isgit(name): return name.lower() == ".git"
def fresh(st): return max(st.st_ctime, st.st_mtime) >= since
def read(name, dir_fd, cap):
    f = os.open(name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=dir_fd)
    try:
        if not stat.S_ISREG(os.fstat(f).st_mode): return None
        chunks, size = [], 0
        while size < cap:
            b = os.read(f, min(1 << 20, cap - size))
            if not b: break
            chunks.append(b); size += len(b)
        budget[0] -= size
        return b"".join(chunks)
    finally: os.close(f)
def config_names(data):
    names, section = set(), ""
    text = data.decode("latin-1")
    if text.startswith("\xef\xbb\xbf"): text = text[3:]
    for line in text.splitlines():
        line = line.strip()
        while line.startswith("["):
            m = HEAD.match(line)
            if not m: break
            section = m.group(1).lower().split(".")[0]
            if section in SECTIONS: names.add("[" + section + "]")
            line = m.group(3).strip()
        if not line or line[0] in "#;": continue
        m = KEY.match(line)
        if m and section and m.group(1).lower() in KEYS: names.add(m.group(1).lower())
    return sorted(names)
def gitlinks(gfd):
    data = read("index", gfd, 64 << 20)
    if data is None or data[:4] != b"DIRC": raise ValueError("not an index")
    version, count = struct.unpack(">II", data[4:12])
    try: cfg = read("config", gfd, 1 << 20) or b""
    except OSError: cfg = b""
    hashlen = 32 if re.search(rb"(?im)^\s*objectformat\s*=\s*sha256", cfg) else 20
    pos, prev = 12, b""
    for _ in range(count):
        ctime, _n, mtime, _m, _d, _i, mode = struct.unpack(">7I", data[pos:pos + 28])
        flags = struct.unpack(">H", data[pos + 40 + hashlen:pos + 42 + hashlen])[0]
        p = pos + 42 + hashlen + (2 if version >= 3 and flags & 0x4000 else 0)
        if version == 4:
            strip = 0
            while True:
                c = data[p]; p += 1
                strip = (strip << 7) | (c & 0x7F)
                if not c & 0x80: break
                strip += 1
            end = data.index(b"\0", p)
            name = prev[:len(prev) - strip] + data[p:end]
            pos = end + 1
        else:
            end = data.index(b"\0", p)
            name = data[p:end]
            pos += (end - pos + 8) // 8 * 8
        prev = name
        if mode & 0o170000 == 0o160000 and (max(ctime, mtime) >= since or ctime == 0):
            add("gitlink", name.decode("utf-8", "replace"))
def own_repo(gfd):
    for name in ("commondir", "gitdir"):
        try: os.stat(name, dir_fd=gfd, follow_symlinks=False); add("commondir", ".git/" + name)
        except OSError as e:
            if not missing(e): add("unreadable", ".git/" + name); stop()
    try:
        st = os.stat("config", dir_fd=gfd, follow_symlinks=False)
        hit = [n for n in config_names(read("config", gfd, 1 << 20) or b"") if n != "[core]"]
        if fresh(st) and (hit or since > 0): add("rootconfig", ".git/config", " ".join(hit))
    except OSError as e:
        if not missing(e): add("unreadable", ".git/config"); stop()
    try:
        hfd = os.open("hooks", os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=gfd)
        try:
            for e in os.scandir(hfd):
                if not e.name.endswith(".sample") and fresh(e.stat(follow_symlinks=False)):
                    add("hook", ".git/hooks/" + e.name)
        finally: os.close(hfd)
    except OSError as e:
        if not missing(e): add("unreadable", ".git/hooks"); stop()
    try: gitlinks(gfd)
    except Exception as e:
        if not missing(e): add("unreadable", ".git/index"); stop()
def unopened(error):
    add("unreadable", getattr(error, "filename", None) or "a folder"); stop()
def walk():
    top = os.open(root, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    try: rst = os.stat(".git", dir_fd=top, follow_symlinks=False)
    except OSError as e:
        rst = None
        if not missing(e): add("unreadable", ".git"); stop()
    if rst and stat.S_ISDIR(rst.st_mode):
        gfd = os.open(".git", os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=top)
        try: own_repo(gfd)
        finally: os.close(gfd)
    elif rst:
        # The folder's own git folder is elsewhere (a linked worktree or a submodule); it is not read here.
        stop()
        if fresh(rst): add("gitfile", ".git", "the job folder's own .git")
    moved, near = {"": False}, False
    for path, dirs, files, dfd in os.fwalk(".", dir_fd=top, follow_symlinks=False, onerror=unopened):
        rel = path[2:]
        if rel:
            up, dst = moved.get(rel.rpartition("/")[0], False), os.fstat(dfd)
            moved[rel] = up or dst.st_ctime >= since > dst.st_mtime
            near = up or fresh(dst)
        for name in list(dirs) + files:
            if isgit(name) and rel != "":
                st = os.stat(name, dir_fd=dfd, follow_symlinks=False)
                where = rel + "/" + name
                if not (fresh(st) or near): pass
                elif stat.S_ISDIR(st.st_mode): add("gitdir", where)
                elif stat.S_ISLNK(st.st_mode): add("gitsymlink", where)
                else:
                    data = read(name, dfd, 4096) or b""
                    add("gitfile", where, data.decode("utf-8", "replace").strip().split("\n")[0])
        dirs[:] = [d for d in dirs if not isgit(d)]
        for name in files:
            if isgit(name): continue
            seen[0] += 1
            if time.monotonic() - start > limit or budget[0] <= 0: stop(); return
            where = (rel + "/" if rel else "") + name
            try:
                st = os.stat(name, dir_fd=dfd, follow_symlinks=False)
                if not stat.S_ISREG(st.st_mode) or not fresh(st): continue
                if st.st_size > 16 << 20: add("unreadable", where); stop(); continue
                data = read(name, dfd, 16 << 20)
            except OSError as e:
                if not missing(e): add("unreadable", where); stop()
                continue
            if data and b"[" in data:
                hit = config_names(data)
                if hit: add("config", where, " ".join(hit))
    os.close(top)
try: walk()
except Exception: stop()
print(json.dumps({"complete": state["complete"], "checked": seen[0], "findings": out}))
"""#
}
