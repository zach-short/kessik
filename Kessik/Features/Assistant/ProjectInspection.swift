import Foundation

/// Inspect only a project explicitly named in the owner's message. The command takes a
/// verified project path, never a model argument. Only fixed flags cross to the assistant.
enum ProjectInspection {
    static func resolve(_ text: String, names: [String]) -> String? {
        func words(_ s: String) -> String {
            s.lowercased().split { !$0.isLetter && !$0.isNumber }.joined(separator: " ")
        }
        let message = " " + words(text) + " "
        let matches = names.filter { message.contains(" " + words($0) + " ") }
        guard let name = matches.max(by: { words($0).count < words($1).count }),
              !words(name).isEmpty else { return nil }
        let rest = message.replacingOccurrences(of: " " + words(name) + " ", with: " ")
        guard !matches.contains(where: {
            $0 != name && (words($0) == words(name) || rest.contains(" " + words($0) + " "))
        }) else { return nil }
        return name
    }

    @MainActor static func inspect(_ body: String, history: [Assistant.Message], known: [String], on mac: Host, link: MacLink) async -> [String: Any]? {
        // A normal chat message or a reply tap never needs another repository listing.
        guard link.host.id == mac.id, link.host.sameLogin(as: mac), link.host.jump == mac.jump,
              history.last?.replies.contains(body) != true else { return nil }
        let followUp = body.range(of: #"\b(the repo|same (repo|project)|you (pick|choose|decide)|just (do|complete)|i (said|don.t care)|go ahead|what do you recommend|show (me )?(options|choices))\b|^\d{1,9}$"#,
                                  options: [.regularExpression, .caseInsensitive]) != nil
        let previous: [String]
        if followUp, let topic = history.last?.topicId, history.last?.tainted == false {
            let recent = history.suffix(12).reversed().prefix { $0.topicId == topic && $0.tainted == false && $0.role != "card" }
            previous = recent.filter(\.isUser).map(\.text)
        } else {
            previous = []
        }
        func project(_ names: [String]) -> String? {
            if let name = resolve(body, names: names) { return name }
            let prior = Set(previous.compactMap { resolve($0, names: names) })
            return prior.count == 1 ? prior.first : nil
        }
        let asksForProject = body.range(of: #"\b(read[ -]?me|repository|project|repo|tasks?|suggest|improve|work on)\b"#,
                                        options: [.regularExpression, .caseInsensitive]) != nil
        guard project(known) != nil || (known.isEmpty && asksForProject),
              (try? await link.ensureConnected()) != nil, link.host.id == mac.id, link.host.sameLogin(as: mac),
              let output = try? await link.run(JobStart.reposCommand),
              link.host.id == mac.id, link.host.sameLogin(as: mac),
              let parsed = JobStart.parseRepos(output) else { return nil }
        let selected = project(parsed.repos.compactMap { $0["name"] })
        guard let name = selected,
              let path = parsed.repos.first(where: { $0["name"] == name })?["path"],
              !path.contains("\n") else { return nil }
        let command = "/usr/bin/python3 -I -S -c " + Tmux.quote(probe) + " " + Tmux.quote(path)
        guard let result = try? await link.run(command), link.host.id == mac.id, link.host.sameLogin(as: mac) else { return nil }
        let flags = result.split(whereSeparator: \.isWhitespace).map(String.init)
        guard flags.count <= signals.count, flags.allSatisfy(signals.contains) else { return nil }
        return ["name": name, "flags": flags]
    }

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
print(" ".join(sorted(tags)))
"""#
}
