import Foundation

/// Inspect only a project explicitly named in the owner's message. The command takes a
/// verified project path, never a model argument. Only checked categories and counts cross to the assistant.
enum ProjectInspection {
    static func resolve(_ text: String, names: [String]) -> String? {
        match(text, names: names).name
    }

    private static func match(_ text: String, names: [String]) -> (name: String?, ambiguous: Bool) {
        func words(_ s: String) -> String {
            s.lowercased().split { !$0.isLetter && !$0.isNumber }.joined(separator: " ")
        }
        let message = " " + words(text) + " "
        let matches = names.filter { message.contains(" " + words($0) + " ") }
        guard let name = matches.max(by: { words($0).count < words($1).count }),
              !words(name).isEmpty else { return (nil, false) }
        let rest = message.replacingOccurrences(of: " " + words(name) + " ", with: " ")
        guard !matches.contains(where: {
            $0 != name && (words($0) == words(name) || rest.contains(" " + words($0) + " "))
        }) else { return (nil, true) }
        return (name, false)
    }

    private static func followUp(_ body: String) -> Bool {
        body.range(of: #"\b(the repo|same (repo|project)|you (pick|choose|decide)|just (do|complete)|i (said|don.t care)|go ahead|what do you recommend|continue where we (stopped|left off)|show (me )?(options|choices))\b|^\d{1,9}$"#,
                                  options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// A project memory command that the mini always answers from its saved decisions
    /// (home-server agent/assistant/project_memory.py), so a project check would not be used.
    /// Keep it narrow: a message that the mini can pass on to the project path must still be checked.
    /// The same messages are in the mini's eval/project_memory_selftest.py, step "phone".
    static func memoryCommand(_ body: String) -> Bool {
        let text = body.replacingOccurrences(of: "\u{2019}", with: "'").trimmingCharacters(in: .whitespacesAndNewlines)
        func has(_ pattern: String) -> Bool {
            text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
        }
        let lead = #"^(?:(?:ok|okay|hey|so|and|also|now)[,\s]+)?(?:please\s+)?"#
        let recall = #"(?:what (?:do|did) you (?:remember|know|have saved|have)|what (?:have|did) i (?:told|tell|said|say|saved?|decided?)(?: you)?|what are (?:my|the) (?:[\w-]+ ){0,3}?(?:priorities|decisions|limits)|what(?:'s| is| have you) saved|do you remember what i (?:said|told you|decided)|(?:show|tell) me what you (?:remember|know|have saved)|(?:show|list|tell) (?:me )?(?:my |the |your )?(?:priorities|project memory|decisions|memory))\b"#
        let memoryWords = #"\b(?:first|then|priority|priorities|before|alone|rule out|top|order|limit|limits|constraint)\b"#
        let decisionWords = #"\b(?:priority|priorities|limit|limits|constraint|constraints|rule|rules|order|decision|decisions|memory|everything you (?:know|remember))\b"#
        return has(lead + recall)
            || (has(lead + #"(?:remember|keep in mind)\b"#) && has(memoryWords))
            || (has(lead + #"(?:forget|stop remembering)\b"#) && has(decisionWords))
    }

    /// Earlier owner messages arrive newest first. Do not cross an unrelated request.
    static func project(_ body: String, previous: [String], names: [String]) -> String? {
        let current = match(body, names: names)
        if current.ambiguous || current.name != nil { return current.name }
        for message in previous {
            let prior = match(message, names: names)
            if prior.ambiguous || prior.name != nil { return prior.name }
            if !followUp(message) { break }
        }
        return nil
    }

    @MainActor static func inspect(_ body: String, history: [Assistant.Message], known: [String], on mac: Host, link: MacLink) async -> [String: Any]? {
        // A project picked from a clarification needs the same inspection as a typed name.
        // A task choice already has evidence and must never be treated as a second request.
        guard link.host.id == mac.id, link.host.sameLogin(as: mac), link.host.jump == mac.jump,
              history.last?.replies.contains(body) != true || known.contains(body) else { return nil }
        // The mini answers a memory command that names its project from memory, before any project check.
        if memoryCommand(body), match(body, names: known).name != nil { return nil }
        let previous: [String]
        if followUp(body), let topic = history.last?.topicId, history.last?.tainted == false {
            let recent = history.suffix(12).reversed().prefix { $0.topicId == topic && $0.tainted == false && $0.role != "card" }
            previous = recent.filter(\.isUser).map(\.text)
        } else {
            previous = []
        }
        let asksForProject = body.range(of: #"\b(read[ -]?me|repository|project|repo|tasks?|suggest|improve|work on)\b"#,
                                        options: [.regularExpression, .caseInsensitive]) != nil
        let expected = project(body, previous: previous, names: known)
        guard expected != nil || (known.isEmpty && asksForProject),
              (try? await link.ensureConnected()) != nil, link.host.id == mac.id, link.host.sameLogin(as: mac),
              let output = try? await link.run(JobStart.reposCommand),
              link.host.id == mac.id, link.host.sameLogin(as: mac),
              let parsed = JobStart.parseRepos(output) else { return nil }
        let selected = project(body, previous: previous, names: parsed.repos.compactMap { $0["name"] })
        guard let name = selected, expected == nil || expected == name,
              let path = parsed.repos.first(where: { $0["name"] == name })?["path"],
              !path.contains("\n") else { return nil }
        let command = "/usr/bin/python3 -I -S -c " + Tmux.quote(probe) + " " + Tmux.quote(path)
        guard let result = try? await link.run(command), link.host.id == mac.id, link.host.sameLogin(as: mac) else { return nil }
        return snapshot(result, name: name)
    }

    static func snapshot(_ result: String, name: String) -> [String: Any]? {
        guard result.utf8.count <= 4096,
              let data = try? JSONSerialization.jsonObject(with: Data(result.utf8)) as? [String: Any],
              let flags = data["flags"] as? [String], flags.count <= signals.count,
              flags.allSatisfy(signals.contains),
              let evidence = data["evidence"] as? [[Any]], evidence.count <= 22 else { return nil }
        var checked = [[Any]]()
        for item in evidence {
            guard item.count == 4, let source = item[0] as? String, let value = item[1] as? Int,
                  let area = item[2] as? String, areas.contains(area),
                  let platform = item[3] as? String,
                  (source == "board" && (0...999999).contains(value) && ["all", "windows", "both"].contains(platform))
                  || (source == "commit" && (1...12).contains(value) && platform == "all") else { return nil }
            checked.append([source, value, area, platform])
        }
        return ["name": name, "flags": flags, "evidence": checked]
    }

    private static let areas: Set<String> = [
        "frames", "sync", "audio", "startup", "crash", "recovery", "chat", "tests",
        "navigation", "build", "accessibility", "minigames", "lobby_audio", "shaders"
    ]

    private static let signals: Set<String> = [
        "readme", "greeting", "notes", "notes_link", "setup", "example", "testing", "tests",
        "swift", "node", "python", "ci", "short", "board", "purpose", "xcode", "contributing",
        "contributing_link", "missing_link", "todo", "test_script", "build_script", "build", "changes"
    ]

    private static let probe = #"""
import json, os, re, stat, sys
root = os.path.expanduser("~")
path = sys.argv[1]
parts = path.removeprefix(root + "/").split("/")
assert path.startswith(root + "/") and all(p not in ("", ".", "..") for p in parts)
assert (parts[0] == "Developer" and len(parts) in (2, 3)) or (parts[0] == "Projects" and len(parts) == 2)
folder = os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW
fd = os.open(root, folder)
for part in parts:
    fd = os.open(part, folder, dir_fd=fd)
def mode(name):
    try:
        return os.stat(name, dir_fd=fd, follow_symlinks=False).st_mode
    except OSError:
        return 0
assert stat.S_ISDIR(mode(".git")) or stat.S_ISREG(mode(".git"))
def read(name):
    f = os.open(name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=fd)
    try:
        if not stat.S_ISREG(os.fstat(f).st_mode): sys.exit(1)
        data = os.read(f, 65537)
        if len(data) > 65536: sys.exit(1)
        return data.decode("utf-8")
    finally:
        os.close(f)
tags = set()
for name, flag in (("NOTES.md","notes"),("PASSOFF.md","board"),("Package.swift","swift"),
                   ("project.yml","xcode"),("package.json","node"),("pyproject.toml","python")):
    if stat.S_ISREG(mode(name)): tags.add(flag)
if any(stat.S_ISDIR(mode(d)) for d in ("tests","Tests","test",parts[-1]+"Tests")): tags.add("tests")
if stat.S_ISREG(mode("CONTRIBUTING.md")): tags.add("contributing")
if stat.S_ISDIR(mode(".github")):
    gh = os.open(".github", folder, dir_fd=fd)
    try:
        if stat.S_ISDIR(os.stat("workflows", dir_fd=gh, follow_symlinks=False).st_mode): tags.add("ci")
    except OSError: pass
if "node" in tags:
    try:
        scripts = json.loads(read("package.json")).get("scripts", {})
        for key in ("test", "build"):
            if isinstance(scripts, dict) and scripts.get(key): tags.add(key + "_script")
    except (OSError, ValueError, AttributeError): pass
if stat.S_ISREG(mode("CHANGELOG.md")): tags.add("changes")
if stat.S_ISREG(mode("README.md")):
    raw = read("README.md")
    text = raw.lower()
    tags.add("readme")
    # A project title such as "Example" is not a usage section.
    sections = re.sub(r"\A\s*# [^\n]*(?:\n|$)", "", text)
    if len(text.split()) < 65: tags.add("short")
    if re.search(r"(?m)^#{1,4} (purpose|overview)\s*$",text): tags.add("purpose")
    if re.search(r"\]\((?:\./)?contributing\.md\)",text): tags.add("contributing_link")
    if re.search(r"(?m)^(?:#+ .*build|.*(?:npm run|yarn|pnpm) build\b)",text): tags.add("build")
    if re.search(r"(?m)^.*(?:npm(?: run)?|yarn|pnpm) test\b",text): tags.add("testing")
    if re.search(r"(?im)^\s*(?:todo|fixme)\b",text): tags.add("todo")
    for target in re.findall(r"\]\((?:\./)?([A-Za-z0-9_][A-Za-z0-9_.-]{0,90}\.md)\)",raw):
        if not mode(target): tags.add("missing_link")
    if re.search(r"(?m)^hello from \S+[ \t]*$",text): tags.add("greeting")
    if re.search(r"\]\((?:\./)?notes\.md\)",text): tags.add("notes_link")
    for flag, words in (("setup","install|setup|getting started|quick start|build and run"), ("example","example|usage"), ("testing","test|verif")):
        if re.search(r"(?m)^#+ .*(" + words + ")",sections): tags.add(flag)
elif mode("README.md"): sys.exit(1)
# Only report categories, numbered open rows and recent commit counts.
# Do not run Git or follow a worktree pointer into another directory.
areas = [
    ("frames", r"frame (?:times?|rates?|drops?)|fps|stutter|run smoothly|rendering performance"),
    ("sync", r"multiplayer|netcode|desync|synchronization|matchmaking"),
    ("audio", r"music|audio|soundtrack|sound effects?"),
    ("startup", r"startup|launch time|shader (?:preparation|compilation)"),
    ("crash", r"crash(?:es|ing)?|hangs?|freezes?"),
    ("recovery", r"reconnect(?:ion|ing)?|resume|recovery|restore"),
    ("chat", r"chat|conversations?|composer"),
    ("tests", r"flaky|failing tests?|test failures?"),
    ("navigation", r"sidebar|navigation|tabs?|drawer"),
    ("build", r"build time|build speed|incremental builds?"),
    ("accessibility", r"accessibility|voiceover|dynamic type"),
]
def area(title):
    for key, pattern in areas:
        if re.search(r"\b(?:" + pattern + r")\b", title, re.I):
            if key == "frames" and re.search(r"\bminigames?\b", title, re.I): return "minigames"
            if key == "audio" and re.search(r"\blobby\b", title, re.I): return "lobby_audio"
            if key == "startup" and re.search(r"\bshader\b", title, re.I): return "shaders"
            return key
evidence = []
def board_items(file):
    if not stat.S_ISREG(mode(file)): return
    doc = os.open(file, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=fd)
    with os.fdopen(doc, "rb") as f:
        s = os.fstat(doc)
        if not stat.S_ISREG(s.st_mode) or s.st_nlink != 1 or s.st_size > 262144: return
        body = f.read(262145)
        if len(body) > 262144: return
    fence = None
    for line in body.decode().splitlines():
        line = line.strip()
        if line.startswith(("~~~", chr(96)*3)):
            if not fence: fence = line[:3]
            elif line.startswith(fence): fence = None
            continue
        if fence or len(line) > 2048: continue
        if file == "TODO.md":
            m = re.fullmatch(r"[-*] \[ \] (.+)", line)
            if not m: continue
            number, title = 0, m[1]
        else:
            row = [c.strip().strip(chr(96)) for c in line.strip("|").split("|")]
            if len(row) < 6 or row[2] != "OPEN" or row[5] not in ("", "-"): continue
            if not re.fullmatch(r"[1-9][0-9]{0,5}", row[0]): continue
            number, title = int(row[0]), row[1]
        if re.search(r"blocked|on hold|depends on|waiting for|\bheld\b", title, re.I): continue
        key = area(title)
        if not key: continue
        platform = "all"
        if re.search(r"\bwindows\b", title, re.I):
            platform = "both" if re.search(r"\bmac(?:os)?\b", title, re.I) else "windows"
        item = ("board", number, key, platform)
        if not any(e[2] == key for e in evidence): evidence.append(item)
        if len(evidence) == 8: return
for file in ("PASSOFF.md", "TODO.md"):
    if len(evidence) == 8: break
    try: board_items(file)
    except (OSError, UnicodeError): pass

def recent():
    import time
    git = os.open(".git", folder, dir_fd=fd)
    try: logs = os.open("logs", folder, dir_fd=git)
    finally: os.close(git)
    try: doc = os.open("HEAD", os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=logs)
    finally: os.close(logs)
    with os.fdopen(doc, "rb") as f:
        s = os.fstat(doc)
        if not stat.S_ISREG(s.st_mode) or s.st_nlink != 1: return
        f.seek(max(0, s.st_size-32768))
        lines = f.read(32768).splitlines()
    counts = {}
    for line in reversed(lines[-12:]):
        stamp, _, message = line.partition(b"\t")
        m = re.search(rb" ([0-9]{10}) [+-][0-9]{4}$", stamp)
        if not m or not 0 <= time.time() - int(m[1]) <= 14*86400: continue
        if not message.startswith((b"commit: ", b"commit (initial): ", b"commit (amend): ")): continue
        key = area(message.decode("utf8", errors="replace"))
        if key: counts[key] = counts.get(key, 0) + 1
    for key, n in counts.items():
        evidence.append(("commit", n, key, "all"))
try: recent()
except OSError: pass
print(json.dumps(dict(flags=sorted(tags), evidence=evidence)))
"""#
}


extension ProjectInspection {
    struct OpenItem: Decodable, Equatable {
        let repo: String
        let title: String
        let source: String
        let modified: TimeInterval
    }

    /// Display-only suggestions on the phone. Read small local boards, never
    /// execute project code or use repository text as a command.
    @MainActor static func openItems(names: [String], mac: Host, link: MacLink) async -> [OpenItem] {
        func current() -> Bool {
            !Task.isCancelled && link.state == .connected && link.host.id == mac.id &&
                link.host.sameLogin(as: mac) && link.host.jump == mac.jump
        }
        // Bound each SSH response without dropping projects at the end of the list.
        var items = [OpenItem]()
        var remaining = names[...]
        while !remaining.isEmpty {
            let batch = Array(remaining.prefix(60))
            remaining = remaining.dropFirst(batch.count)
            guard current(), let encoded = try? JSONEncoder().encode(batch) else { return [] }
            let command = "/usr/bin/python3 -I -S -c " + Tmux.quote(boardProbe) + " " + Tmux.quote(String(decoding: encoded, as: UTF8.self))
            guard let output = try? await link.run(command), current() else { return [] }
            guard output.utf8.count < 65536,
                  let rows = try? JSONDecoder().decode([OpenItem].self, from: Data(output.utf8)) else { continue }
            items += rows.filter { batch.contains($0.repo) && $0.title.count <= 140 && !$0.title.isEmpty }
        }
        return items
    }

    static let boardProbe = #"""
import json, os, stat, sys, re
wanted = set(json.loads(sys.argv[1]))
root = os.path.expanduser("~")
dirs = os.O_DIRECTORY | os.O_RDONLY | os.O_NOFOLLOW
matches = {}
def discover(path, depth):
    try:
        if os.path.islink(path): return
        if os.path.exists(path + "/.git"):
            name = os.path.basename(path)
            if name in wanted: matches.setdefault(name, []).append(path)
        elif depth:
            for e in os.scandir(path):
                if not e.name.startswith(".") and e.is_dir(follow_symlinks=False):
                    discover(e.path, depth - 1)
    except OSError: pass
for part, levels in [("Developer", 2), ("Projects", 1)]:
    discover(os.path.join(root, part), levels)
def board(path, name):
    fd = os.open(path, dirs)
    try:
        doc = os.open(name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=fd)
    finally:
        os.close(fd)
    with os.fdopen(doc, "rb") as f:
        s = os.fstat(doc)
        if not stat.S_ISREG(s.st_mode) or s.st_size > 262144 or s.st_nlink != 1: return
        lines = f.read(262144).decode().splitlines()
    code = False
    for raw in lines:
        line = raw.strip()
        if line.startswith(("~~~",chr(96)*3)): code = not code
        if code: continue
        if name == "TODO.md":
            m = re.fullmatch(r"[-*] \[ \] (.+)",line)
            if not m: continue
            title = m[1]
        else:
            row = [c.strip().strip(chr(96)) for c in line.strip("|").split("|")]
            if len(row) < 6 or not row[0].isdigit() or row[2] != "OPEN" or row[5] not in ("", "-"): continue
            title = row[1]
        if len(title) <= 140 and not re.search(r"(?i)https?://|@|/Users/|secret|password|token|blocked|on hold|depends on", title):
            return dict(title=title,source="Open in "+name,modified=s.st_mtime)
out = []
for repo, paths in matches.items():
    if len(paths) != 1: continue
    for file in ("TODO.md","PASSOFF.md"):
        try:
            item = board(paths[0],file)
            if item:
                out.append(dict(repo=repo, **item))
                break
        except (OSError, UnicodeError): pass
print(json.dumps(out, ensure_ascii=False))
"""#
}
