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
            /// A file named `.git` below the job folder (a gitfile: it points git at any folder).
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
        /// False when the check stopped early (time or read limit, 200 findings, or an error).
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
    static func command(path: String, since: Date?) -> String {
        let seconds = since.map { String(Int($0.timeIntervalSince1970.rounded(.down))) } ?? "0"
        return "/usr/bin/python3 -I -S -B -c " + Tmux.quote(script) + " " + Tmux.quote(path) + " " + seconds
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
            lines += report.findings.map { "- " + $0.path + ": " + words($0) }
        }
        if !report.complete {
            lines.append("The check stopped before it read every file, so there may be more. Until you have looked, "
                + "run git there only as \(safe).")
        }
        return lines.joined(separator: "\n")
    }

    static func words(_ finding: Finding) -> String {
        let detail = finding.detail.isEmpty ? "" : " (\(finding.detail))"
        switch finding.kind {
        case .gitfile: return "a .git file, which points git at another folder\(detail)"
        case .gitdir: return "a nested repo, with its own git settings and hooks"
        case .gitsymlink: return "a .git link, which points git at another folder"
        case .gitlink: return "a nested repo entry in the git index; git status looks inside it"
        case .config: return "a git settings file that can run a command or load another file\(detail)"
        case .commondir: return "a file that makes this repo read its settings from another folder"
        case .rootconfig: return "this repo's own settings changed and now run a command or load another file\(detail)"
        case .hook: return "a git hook, which runs on your next commit or checkout"
        case .unreadable: return "the check could not read this file"
        }
    }

    /// Reads the folder; runs nothing it finds. Arguments: the folder and the start time in seconds.
    static let script = #"""
import json, os, re, stat, struct, sys, time
root, since = sys.argv[1], float(sys.argv[2])
start, budget, out, seen, complete = time.monotonic(), [256 << 20], [], [0], True
SECTIONS = {"core", "include", "includeif", "filter", "pager", "credential"}
KEYS = {"fsmonitor", "hookspath", "pager", "sshcommand", "askpass", "textconv", "include"}
HEAD = re.compile(r'\[\s*([A-Za-z0-9.-]*)(\s+"(?:[^"\\]|\\.)*")?\s*\](.*)$')
KEY = re.compile(r"([A-Za-z][A-Za-z0-9-]*)\s*(=|$)")
def add(kind, path, detail=""):
    if len(out) < 200: out.append({"kind": kind, "path": path, "detail": detail[:200]})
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
    if data is None or data[:4] != b"DIRC": return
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
            strip, shift = 0, 0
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
def walk():
    global complete
    top = os.open(root, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    try: rst = os.stat(".git", dir_fd=top, follow_symlinks=False)
    except OSError: rst = None
    if rst and stat.S_ISDIR(rst.st_mode):
        gfd = os.open(".git", os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=top)
        try:
            for name in ("commondir", "gitdir"):
                try: os.stat(name, dir_fd=gfd, follow_symlinks=False); add("commondir", ".git/" + name)
                except OSError: pass
            try:
                st = os.stat("config", dir_fd=gfd, follow_symlinks=False)
                hit = [n for n in config_names(read("config", gfd, 1 << 20) or b"") if n != "[core]"]
                if fresh(st) and hit: add("rootconfig", ".git/config", " ".join(hit))
            except OSError: pass
            try:
                hfd = os.open("hooks", os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=gfd)
                try:
                    for e in os.scandir(hfd):
                        if not e.name.endswith(".sample") and fresh(e.stat(follow_symlinks=False)):
                            add("hook", ".git/hooks/" + e.name)
                finally: os.close(hfd)
            except OSError: pass
            try: gitlinks(gfd)
            except (OSError, struct.error, ValueError, IndexError): add("unreadable", ".git/index")
        finally: os.close(gfd)
    elif rst and fresh(rst): add("gitfile", ".git", "the job folder's own .git")
    for path, dirs, files, dfd in os.fwalk(".", dir_fd=top, follow_symlinks=False):
        rel = path[2:]
        for name in list(dirs) + files:
            if name == ".git" and not (rel == "" and name in dirs):
                st = os.stat(name, dir_fd=dfd, follow_symlinks=False)
                where = (rel + "/" if rel else "") + name
                if not fresh(st): pass
                elif stat.S_ISDIR(st.st_mode): add("gitdir", where)
                elif stat.S_ISLNK(st.st_mode): add("gitsymlink", where)
                else:
                    data = read(name, dfd, 4096) or b""
                    add("gitfile", where, data.decode("utf-8", "replace").strip().split("\n")[0])
        dirs[:] = [d for d in dirs if d != ".git"]
        for name in files:
            if name == ".git": continue
            seen[0] += 1
            if time.monotonic() - start > 12 or budget[0] <= 0: complete = False; return
            try:
                st = os.stat(name, dir_fd=dfd, follow_symlinks=False)
                if not stat.S_ISREG(st.st_mode) or not fresh(st): continue
                if st.st_size > 16 << 20: add("unreadable", (rel + "/" if rel else "") + name); continue
                data = read(name, dfd, 16 << 20)
            except OSError: continue
            if data and b"[" in data:
                hit = config_names(data)
                if hit: add("config", (rel + "/" if rel else "") + name, " ".join(hit))
    os.close(top)
try: walk()
except Exception: complete = False
print(json.dumps({"complete": complete and len(out) < 200, "checked": seen[0], "findings": out}))
"""#
}
