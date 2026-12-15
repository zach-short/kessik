import Foundation

/// Shell commands the app sends to the Mac, and parsers for their output.
enum Tmux {
    /// Non-login exec shells do not load Homebrew's PATH, so tmux would be missing.
    static let pathPrefix = #"export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"; "#
    static let noTmuxMarker = "__SSHTERM_NO_TMUX__"

    /// First line is $HOME, then one line per session. tmux escapes tabs in its output, so the
    /// separator is `:`, which session names cannot hold. The path goes last because it can.
    static let listCommand = pathPrefix
        + #"echo "$HOME"; "#
        + "command -v tmux >/dev/null 2>&1 || { echo \(noTmuxMarker); exit 0; }; "
        + "tmux ls -F '#{session_windows}:#{session_attached}:#{session_created}:#{session_name}:#{session_path}' 2>/dev/null; "
        + "true"

    /// First line is $HOME, then the full path of each folder a session can start in, most recently
    /// changed first: each folder in ~/Developer/<owner>/, a repo at ~/Developer/<name> itself, and each
    /// folder in ~/Projects. `/bin/sh` runs it, because zsh, the Mac's usual login shell, stops the whole
    /// command at a glob that matches nothing, such as ~/Projects/*/ on a Mac with no ~/Projects.
    static let projectsScript = #"""
        echo "$HOME"
        for d in "$HOME"/Developer/*/ "$HOME"/Projects/*/; do
          d=${d%/}; [ -d "$d" ] || continue
          case "$d" in
            "$HOME"/Developer/*)
              if [ -e "$d/.git" ]; then echo "$d"
              else for s in "$d"/*/; do [ -d "$s" ] && echo "${s%/}"; done; fi ;;
            *) echo "$d" ;;
          esac
        done | while IFS= read -r p; do stat -f '%m %N' "$p"; done | sort -rn | cut -d ' ' -f 2-
        true
        """#
    static let projectsCommand = "/bin/sh -c " + quote(projectsScript)

    static func killCommand(_ name: String) -> String {
        pathPrefix + "tmux kill-session -t \(quote("=" + name))"
    }

    // MARK: Archive
    //
    // Archiving a session saves what it needs to come back, then ends it. The record goes to
    // ~/.kessik/archived-sessions.jsonl on the Mac, one JSON object per line, so every phone sees the
    // same list. Claude Code writes ~/.claude/sessions/<pid>.json for each running session, with its
    // sessionId; tmux runs `claude` as the pane's own process, so the pane pid finds that file.
    // A restore starts `claude --resume <sessionId>` in the same folder under the same name.

    static let archivedMarker = "__KESSIK_ARCHIVED__"
    static let archiveFile = #""$HOME/.kessik/archived-sessions.jsonl""#

    /// Who started a session. The assistant names its jobs `job-<n>`; any other name is Zach's.
    static func origin(of name: String) -> String {
        name.range(of: #"^job-[0-9]+$"#, options: .regularExpression) != nil ? "assistant" : "you"
    }

    static func archiveCommand(_ name: String, expectedPath: String? = nil) -> String {
        let pane = quote("=" + name + ":")
        // When Chat closes a live task, reject a missing session or a different working folder.
        let verify = expectedPath.map { "[ -n \"$dir\" ] && [ \"$dir\" = \(quote($0)) ] || exit 1" } ?? ""
        let script = #"""
        f=\#(archiveFile); mkdir -p "$HOME/.kessik"
        esc() { printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g'; }
        pid=$(tmux list-panes -t \#(pane) -F '#{pane_pid}' 2>/dev/null | head -1)
        dir=$(tmux display-message -p -t \#(pane) '#{session_path}' 2>/dev/null)
        \#(verify)
        sid=""
        if [ -n "$pid" ] && [ -f "$HOME/.claude/sessions/$pid.json" ]; then
        sid=$(tr -d '\n' < "$HOME/.claude/sessions/$pid.json" | sed -n 's/.*"sessionId"[[:space:]]*:[[:space:]]*"\([0-9A-Za-z-]*\)".*/\1/p')
        fi
        if [ -n "$dir" ]; then
        printf '{"name":"%s","path":"%s","session_id":"%s","origin":"%s","archived_at":%s}\n'           "$(esc \#(quote(name)))" "$(esc "$dir")" "$sid" \#(quote(origin(of: name))) "$(date +%s)" >> "$f" || exit 1
        fi
        tmux kill-session -t \#(quote("=" + name)) 2>/dev/null || exit 1
        echo \#(archivedMarker)
        """#
        return pathPrefix + "/bin/sh -c " + quote(script)
    }

    static let listArchivedCommand = "cat " + archiveFile + " 2>/dev/null; true"

    /// Takes one record out of the archive file. The Claude transcript stays where Claude Code keeps it.
    static func forgetArchivedCommand(_ session: ArchivedSession) -> String {
        let script = #"""
        f=\#(archiveFile); [ -f "$f" ] || exit 0
        awk -v n=\#(quote("\"name\":\"" + session.name + "\"")) -v t=\#(quote("\"archived_at\":\(session.archivedAt)}")) \
          'index($0, n) && index($0, t) { next } { print }' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
        """#
        return "/bin/sh -c " + quote(script)
    }

    /// Reads the archive file. A line that does not decode is skipped. Newest first.
    static func parseArchived(_ output: String) -> [ArchivedSession] {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return output.split(separator: "\n").compactMap { line in
            try? decoder.decode(ArchivedSession.self, from: Data(line.utf8))
        }.sorted { $0.archivedAt > $1.archivedAt }
    }

    /// Typed into an interactive shell. `exec` ends the shell when tmux detaches, so the terminal closes too.
    static func attachCommand(_ name: String) -> String {
        "exec tmux attach -t \(quote("=" + name))" + mouseOn(name)
    }

    /// `--remote-control` starts Claude Code with Remote Control on, named after the session, so the
    /// Claude app and claude.ai/code list it. tmux only runs `claude` when it creates the session;
    /// with `-A` on an existing session the flag is ignored and Remote Control stays as it was.
    /// A Mac's own start command goes to tmux as one quoted string, and tmux runs it with the shell.
    static func newClaudeCommand(name: String, path: String, startCommand: String? = nil) -> String {
        let run = startCommand.map(quote) ?? "claude --remote-control \(quote(name))"
        return "exec tmux new -A -s \(quote(name)) -c \(quote(path)) \(run)" + mouseOn(name)
    }

    static let startedMarker = "__KESSIK_STARTED__"
    static let runningMarker = "__KESSIK_RUNNING__"
    static let exitedMarker = "__KESSIK_EXITED__"
    static let trustMarker = "__KESSIK_TRUST__"
    static let noRepoMarker = "__KESSIK_NO_REPO__"

    /// Starts a Claude session with Remote Control on, in the background, so the phone does not attach to it.
    /// A session with this name that exists is left as it is. The Mac's own login shell runs it with `-i`,
    /// because a plain SSH command has no `~/.local/bin` or other `PATH` entries from `.zshrc`, and the
    /// tmux server it may start would keep that short `PATH` for every later session. The login shell
    /// then hands the script to `sh`, so the script reads the same whatever the login shell is.
    static func startDetachedCommand(name: String, path: String, claudeArguments: [String] = []) -> String {
        let script = startDetachedScript(name: name, path: path, claudeArguments: claudeArguments)
        return #""${SHELL:-/bin/sh}" -ilc "# + quote("exec /bin/sh -c " + quote(script))
    }

    /// What `sh` runs. It prints one marker for `parseStart`. After it starts a session it reads the
    /// session's screen for up to eight seconds, because tmux reports success for a session whose
    /// command ends at once, such as a missing `claude`, and because Claude Code asks first-time
    /// visitors to a folder whether they trust it. That question needs a person, so the marker says so.
    /// Claude Code v2.1.301 draws "Yes, I trust this folder" for that question and a "Claude Code v"
    /// banner once it is ready. A screen with neither after eight seconds counts as started.
    /// `claudeArguments` go after `--remote-control <name>`, each quoted, such as an assistant job's
    /// model, hooks and first prompt.
    /// An assistant job (its arguments carry `--settings`, which only `JobStart.claudeArguments` builds) starts only
    /// in a git repo that is not a symlink (item 134, N7 and N8). `tmux new-session -c` with a missing folder runs the
    /// command in the home folder, so the check comes before it, and a refused start prints `noRepoMarker`, which
    /// `parseStart` reads as no answer: the job does not start.
    static func startDetachedScript(name: String, path: String, claudeArguments: [String] = []) -> String {
        let extra = claudeArguments.map { " " + quote($0) }.joined()
        let parent = (path as NSString).deletingLastPathComponent
        let repoCheck = claudeArguments.contains("--settings")
            ? "[ -e \(quote(path + "/.git")) ] && [ ! -L \(quote(path)) ] && [ ! -L \(quote(parent)) ] || { echo \(noRepoMarker); exit 0; }\n"
            : ""
        let session = quote(name)
        let target = quote("=" + name)
        // capture-pane needs the trailing colon, or tmux reads `=name` as a pane and finds no session.
        let pane = quote("=" + name + ":")
        return #"""
        command -v tmux >/dev/null 2>&1 || { echo \#(noTmuxMarker); exit 0; }
        asks() { case "$(tmux capture-pane -p -t \#(pane) 2>/dev/null)" in *"I trust this folder"*|*"trust the files in this folder"*) return 0;; esac; return 1; }
        if tmux has-session -t \#(target) 2>/dev/null; then
        if asks; then echo \#(trustMarker); else echo \#(runningMarker); fi; exit 0; fi
        \#(repoCheck)tmux new-session -d -s \#(session) -c \#(quote(path)) claude --remote-control \#(session)\#(extra)
        i=0
        while [ $i -lt 16 ]; do
        sleep 0.5
        tmux has-session -t \#(target) 2>/dev/null || { echo \#(exitedMarker); exit 0; }
        if asks; then echo \#(trustMarker); exit 0; fi
        case "$(tmux capture-pane -p -t \#(pane) 2>/dev/null)" in *"Claude Code v"*|*"Welcome to Claude Code"*) echo \#(startedMarker); exit 0;; esac
        i=$((i+1))
        done
        echo \#(startedMarker)
        """#
    }

    enum StartResult: Equatable {
        /// The session is running and Claude Code is showing its prompt, or it has not drawn anything yet.
        case started
        case alreadyRunning
        /// Claude Code is asking whether to trust the folder, and only a person can answer.
        case needsTrust
        /// tmux made the session and its command ended at once, so `claude` is probably not installed.
        case exitedAtOnce
        case noTmux
    }

    /// Reads the output of `startDetachedCommand`. An interactive shell may print other lines first, so
    /// this looks for the markers. Nil when none is there.
    static func parseStart(_ output: String) -> StartResult? {
        if output.contains(noTmuxMarker) { return .noTmux }
        if output.contains(trustMarker) { return .needsTrust }
        if output.contains(runningMarker) { return .alreadyRunning }
        if output.contains(startedMarker) { return .started }
        if output.contains(exitedMarker) { return .exitedAtOnce }
        return nil
    }

    /// Runs after the attach. With `mouse on`, a swipe on the phone scrolls tmux's history. It is a
    /// session option, so a Mac terminal on the same session gets it too; other sessions keep theirs.
    /// The target needs the trailing `:`, or tmux reads `=name` as a pane and finds no session.
    private static func mouseOn(_ name: String) -> String {
        #" \; set -t "# + quote("=" + name + ":") + " mouse on"
    }

    /// tmux does not allow `.` or `:` in session names. Keep it short and readable.
    static func sessionName(for path: String) -> String {
        let folder = (path as NSString).lastPathComponent.lowercased()
        let name = folder.map { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" ? String($0) : "-" }.joined()
        return name.isEmpty ? "claude" : name
    }

    static func quote(_ text: String) -> String {
        "'" + text.replacingOccurrences(of: "'", with: #"'\''"#) + "'"
    }

    enum ListResult {
        case noTmux
        case sessions([TmuxSession])
    }

    static func parseList(_ output: String) -> (home: String?, result: ListResult) {
        var lines = output.split(separator: "\n")
        let home = lines.isEmpty ? nil : String(lines.removeFirst())
        if output.contains(noTmuxMarker) { return (home, .noTmux) }
        let sessions = lines.compactMap { session(fromListLine: $0, home: home) }
        return (home, .sessions(sessions.sorted { $0.created > $1.created }))
    }

    /// One line of `tmux ls` in the `listCommand` format, or nil.
    static func session(fromListLine line: Substring, home: String?) -> TmuxSession? {
        let f = line.split(separator: ":", maxSplits: 4, omittingEmptySubsequences: false).map(String.init)
        guard f.count == 5, let windows = Int(f[0]), let attached = Int(f[1]), let created = TimeInterval(f[2]) else {
            return nil
        }
        return TmuxSession(name: f[3], path: tilde(f[4], home: home), windows: windows,
                           attached: attached > 0, created: Date(timeIntervalSince1970: created))
    }

    // MARK: Session state
    //
    // Design 5.6 of docs/design/duet-gap-2026-12-10.md. Two commands, read by `SessionStateReader`.
    // The first lists the sessions, their panes, the Claude session id of each pane, and the
    // agent-status files. The second, sent only to a Mac with no agent-status folder, reads the
    // screen of each session's active pane. Every line from the Mac is hostile text: names are
    // checked here and again in the app, file contents travel as base64 and are capped twice, and
    // nothing read from a file becomes a command or a path. The scripts hold no interpolation, so
    // each reads the same on every Mac.

    static let agentStatusMarker = "__KESSIK_AGENT_STATUS__"
    static let noAgentStatusMarker = "__KESSIK_NO_AGENT_STATUS__"

    /// Line 1 is $HOME, or the no-tmux marker follows it. Then, by first letter:
    /// `L` a session in the `listCommand` format; `P` a pane, as `<window active><pane active>:
    /// <pane pid>:<session name>:<command>`; `C <pane pid> <session id>` from Claude Code's own
    /// ~/.claude/sessions/<pid>.json; one of the two agent-status markers; and `F <session id>
    /// <base64>` for each live agent-status file. agent-status removes a file only when a session
    /// ends cleanly, so a crash leaves one behind with old pids in it: a file is sent only when its
    /// `agent` pid (a number, checked by `case`) still runs (`kill -0`, which sends no signal). The
    /// stale files are dropped before the count, so the cap of 200 counts live files only. Each
    /// file is cut at 16 KB plus one byte so the
    /// app can tell an oversized file. A link or anything but a plain file is skipped.
    static let sessionStateScript = #"""
        echo "$HOME"
        command -v tmux >/dev/null 2>&1 || { echo __SSHTERM_NO_TMUX__; exit 0; }
        tmux ls -F 'L #{session_windows}:#{session_attached}:#{session_created}:#{session_name}:#{session_path}' 2>/dev/null
        tmux list-panes -a -F 'P #{window_active}#{pane_active}:#{pane_pid}:#{session_name}:#{pane_current_command}' 2>/dev/null
        for p in $(tmux list-panes -a -F '#{pane_pid}' 2>/dev/null); do
          case "$p" in ''|*[!0-9]*) continue;; esac
          s="$HOME/.claude/sessions/$p.json"
          [ -f "$s" ] && [ ! -L "$s" ] || continue
          sid=$(head -c 16384 "$s" | tr -d '\n' | sed -n 's/.*"sessionId"[[:space:]]*:[[:space:]]*"\([0-9A-Za-z_-]*\)".*/\1/p')
          [ -n "$sid" ] && echo "C $p $sid"
        done
        d="$HOME/.cache/agent-status"
        if [ -d "$d" ] && [ ! -L "$d" ]; then
          echo __KESSIK_AGENT_STATUS__
          n=0
          for f in "$d"/*.json; do
            [ -f "$f" ] && [ ! -L "$f" ] || continue
            b=${f##*/}
            case "$b" in *[!A-Za-z0-9_.-]*) continue;; esac
            a=$(head -c 16385 "$f" | tr -d '\n' | sed -n 's/.*"agent"[[:space:]]*:[[:space:]]*\([0-9][0-9]*\).*/\1/p')
            case "$a" in ''|*[!0-9]*|0|1) continue;; esac
            kill -0 "$a" 2>/dev/null || continue
            n=$((n+1)); [ $n -le 200 ] || break
            echo "F ${b%.json} $(head -c 16385 "$f" | base64 | tr -d '\n')"
          done
        else
          echo __KESSIK_NO_AGENT_STATUS__
        fi
        true
        """#
    static let sessionStateCommand = pathPrefix + "/bin/sh -c " + quote(sessionStateScript)

    /// `K <pane pid> <base64>` for the active pane of each session's active window: the last 32 KB
    /// of its visible screen. Only for a Mac with no agent-status folder.
    static let paneScreenScript = #"""
        command -v tmux >/dev/null 2>&1 || exit 0
        tmux list-panes -a -F '#{window_active}#{pane_active} #{pane_id} #{pane_pid}' 2>/dev/null | while read -r a id p; do
          [ "$a" = 11 ] || continue
          case "$id" in %[0-9]*) ;; *) continue;; esac
          case "$id" in %*[!0-9]*) continue;; esac
          case "$p" in ''|*[!0-9]*) continue;; esac
          echo "K $p $(tmux capture-pane -p -t "$id" 2>/dev/null | tail -c 32768 | base64 | tr -d '\n')"
        done
        true
        """#
    static let paneScreenCommand = pathPrefix + "/bin/sh -c " + quote(paneScreenScript)

    // MARK: Job reply
    //
    // Item 113: the pieces of the checked send to a job's pane. `JobReply.script` runs them on the
    // Mac in one exec, as list arguments, so no shell reads the owner's text.

    /// The pane id, the pid of the pane's process and whether the pane is in copy mode, one line
    /// per pane. A job session must give exactly one line: one window with one pane, not in a mode.
    static let replyPaneFormat = "#{pane_id} #{pane_pid} #{pane_in_mode}"

    /// `capture-pane` with the colours (`-e`), so a dim suggestion in the input box is told from
    /// typed text, and with wrapped lines joined (`-J`).
    static let styledCaptureArguments = ["capture-pane", "-p", "-e", "-J"]

    /// The folder, under the home folder, that holds the installed Claude Code versions. A pane's
    /// process must run a file in it; `#{pane_current_command}` is not trusted.
    static let claudeVersionsFolder = ".local/share/claude/versions/"

    /// The text for `send-keys -l`. tmux reads a trailing `;` as a command separator and drops it,
    /// so it goes as `\;`.
    static func sendLiteral(_ text: String) -> String {
        text.hasSuffix(";") ? String(text.dropLast()) + #"\;"# : text
    }

    /// The first line that `styledPaneCommand` prints: this marker, a space, and the Claude Code
    /// version that the pane's process runs, or nothing when it runs no file in the versions
    /// folder.
    static let paneVersionMarker = "__KESSIK_PANE_VERSION__"

    /// The screen of a job's pane with its colours, read only, for the reply classifier. Its first
    /// line is the version line, so the sheet can tell a Claude Code version that proof P11 has
    /// not checked (fix round 2 of item 113). The version is the file name under the versions
    /// folder of the pane process's executable, read as the send script reads it.
    static func styledPaneCommand(session: String) -> String {
        let target = quote("=" + session + ":")
        let folder = "\"$HOME/" + claudeVersionsFolder + "\""
        return pathPrefix
            + "p=$(tmux display-message -p -t " + target + " '#{pane_pid}' 2>/dev/null); v=''; "
            + "case \"$p\" in ''|*[!0-9]*) ;; *) "
            + "x=$(/usr/sbin/lsof -a -p \"$p\" -d txt -Fn 2>/dev/null | sed -n 's/^n//p' | head -1); "
            + "case \"$x\" in " + folder + "*) v=${x#" + folder + "} ;; esac ;; esac; "
            + "echo \"" + paneVersionMarker + " $v\"; "
            + "tmux " + styledCaptureArguments.joined(separator: " ") + " -t " + target + " 2>/dev/null; true"
    }

    /// A Perl list of quoted words, for the reply script.
    static func perlList(_ words: [String]) -> String {
        words.map { "'" + $0.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "'", with: "\\'") + "'" }
            .joined(separator: ", ")
    }

    struct Projects {
        var home: String
        var folders: [String]
    }

    static func parseProjects(_ output: String) -> Projects? {
        var lines = output.split(separator: "\n").map(String.init)
        guard !lines.isEmpty else { return nil }
        let home = lines.removeFirst()
        let folders = lines.filter { $0.hasPrefix(home + "/") }
        return Projects(home: home, folders: folders)
    }

    /// `/Users/me/x` → `~/x`, for display.
    static func tilde(_ path: String, home: String?) -> String {
        guard let home, path == home || path.hasPrefix(home + "/") else { return path }
        return "~" + path.dropFirst(home.count)
    }

    /// `~/x` → `/Users/me/x`, so the path can be quoted safely.
    static func expand(_ path: String, home: String) -> String {
        if path == "~" { return home }
        if path.hasPrefix("~/") { return home + path.dropFirst(1) }
        return path
    }
}
