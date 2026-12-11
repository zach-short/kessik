import Foundation

/// Starting an approved assistant job, over the admin login. The assistant only sends plain fields;
/// this file checks each one and builds the command itself, so the assistant's user can never make
/// the admin login run a command of its choosing.
enum JobStart {
    struct Rejected: LocalizedError {
        var reason: String
        var errorDescription: String? { "The job was not started: \(reason)." }
    }

    static let models: Set<String> = ["haiku", "sonnet", "opus", "fable"]
    /// The hook every job runs. scripts/16-assistant.sh installs it; it writes an event file with no content.
    static let hook = "/Users/Shared/home-agent/bin/job-event"

    /// The arguments after `claude --remote-control <session>`: model, hooks, permission mode, then the task as the first prompt.
    /// `auto` lets the auto mode classifier decide each action that no rule matches (the owner's direction on item 123;
    /// it reverses the mode half of item 111). The deny rules and the sandbox in `settings(jobID:)` still bound the job,
    /// and the classifier cannot approve past a deny rule. `--setting-sources project,local`
    /// leaves out the user settings, so the user allow rules (push, release) do not apply in the job. That also drops the
    /// user hooks, rules text, plugins and connectors; item 121 brings the needed hooks back. `--` ends the options,
    /// so the task can never be read as a flag such as a second `--settings`.
    static func claudeArguments(for job: Assistant.JobSpec, home: String) throws -> [String] {
        try check(job, home: home)
        return ["--model", job.model, "--settings", try settings(jobID: job.id), "--permission-mode", "auto",
                "--setting-sources", "project,local", "--", job.task]
    }

    /// A first prompt that starts with `-` could be read as a flag, `/` runs a slash command and `!` runs
    /// bash. The assistant refuses these too; this is the check on the side that runs the command.
    static func startsUnsafe(_ task: String) -> Bool {
        guard let first = task.trimmingCharacters(in: .whitespacesAndNewlines).first else { return true }
        return first == "-" || first == "/" || first == "!"
    }

    static func check(_ job: Assistant.JobSpec, home: String) throws {
        guard job.session == "job-\(job.id)" else { throw Rejected(reason: "the session name is not job-\(job.id)") }
        guard models.contains(job.model) else { throw Rejected(reason: "unknown model \(job.model)") }
        let path = (job.path as NSString).standardizingPath
        guard !home.isEmpty, path == job.path, path.hasPrefix(home + "/"), !path.contains("/.") else {
            throw Rejected(reason: "the folder is not inside your home folder")
        }
        guard !job.task.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, job.task.count <= 4000 else {
            throw Rejected(reason: "the task is empty or too long")
        }
        guard !startsUnsafe(job.task) else { throw Rejected(reason: "the task starts with -, / or !") }
    }

    /// Rules that refuse push, release and sudo. A second layer only: a Bash deny is not a boundary
    /// (an option before the verb passes a deny on the plain form). The real close is the bridge start
    /// (home-server item 173, then Kessik item 12).
    static let denyRules = ["Bash(git push)", "Bash(git push *)", "Bash(gh release *)", "Bash(sudo)", "Bash(sudo *)"]

    /// Reads and edits a job never needs (item 123), as in the bridge job template. The reads keep keys, app data and
    /// the owner's library folder (`~/Developer/<org>/library`, written with `*` so no folder name is in this public
    /// file) out of a job. The edits keep a job from changing its own settings or a git hook, which would run code as
    /// the owner later. Edit rules also bind sandboxed Bash writes (proof of item 123: a Bash write to `.git/hooks`
    /// was refused by this rule). Not `.git/**`: that also stops `git add` and `git commit` (the index lock).
    static let fileDenyRules = ["Read(~/.ssh/**)", "Read(~/Library/**)", "Read(~/Developer/*/library/**)",
                                "Edit(.claude/settings.json)", "Edit(.claude/settings.local.json)", "Edit(.mcp.json)",
                                "Edit(.git/hooks/**)", "Edit(.git/config)"]

    /// The Claude Code sandbox for a job's Bash commands (item 123), a second boundary next to auto mode. Writes go only
    /// to the working folder and the temporary folder (the sandbox default, so no write path is needed), no network,
    /// and a sandboxed command runs without a prompt. Without the sandbox the job does not start (`failIfUnavailable`),
    /// and a blocked command is never run again outside it (`allowUnsandboxedCommands: false`). `strictAllowlist` with
    /// no domains refuses every host, and it also stops auto mode from opening a host for one command. Sandbox paths
    /// use `~/` for the home folder; the proof showed a `*` in `denyRead` works from inline `--settings` JSON.
    static let sandbox: [String: Any] = [
        "enabled": true,
        "failIfUnavailable": true,
        "allowUnsandboxedCommands": false,
        "autoAllowBashIfSandboxed": true,
        "network": ["allowedDomains": [String](), "strictAllowlist": true],
        "filesystem": ["denyRead": ["~/.ssh", "~/Developer/*/library"]],
    ]

    /// The owner hooks that a job keeps, because `--setting-sources project,local` stops the user hooks (item 121).
    /// They are the Stop completion gate, the PreToolUse guards and the PostToolUse writing checks, copied with their
    /// matchers from the owner's user settings file. Not the banner, hours or terminal agent hooks: they serve the
    /// owner's own sessions. The `~` form keeps the home folder name out of this public file; the shell that runs a
    /// hook command expands it. A missing script makes that one hook fail without a block (non-blocking error exit
    /// code), so the job still starts.
    static let ownerHooks: [(event: String, matcher: String?, command: String, timeout: Int)] = [
        ("Stop", nil, #"bash "$HOME/.claude/hooks/personal-config/completion-gate.sh""#, 600),
        ("PreToolUse", "Edit|Write", "~/.claude/hooks/ratchet-guard.sh", 10),
        ("PreToolUse", "Edit|Write|NotebookEdit", "~/.claude/hooks/freeze-guard.sh", 10),
        ("PreToolUse", "Edit|Write", "~/.claude/hooks/test-guard.sh", 10),
        ("PostToolUse", "Write|Edit", "~/.claude/hooks/no-em-dash.sh post", 10),
        ("PostToolUse", "Bash", "~/.claude/hooks/no-em-dash.sh bash", 15),
    ]

    /// Claude Code settings for one job: the hooks that report its state to the assistant, the owner hooks, deny rules
    /// and the sandbox. No `disableAutoMode`: the job runs in auto mode (item 123).
    /// `Notification` with `permission_prompt` reports that the job waits for a permission answer. A tool that ran
    /// reports working again (`PostToolUse`, no matcher, item 122): after the answer the tool runs, so the card goes
    /// back to working. Without it a job stayed waiting until its next prompt.
    static func settings(jobID: Int) throws -> String {
        func group(_ kind: String, matcher: String? = nil) -> [[String: Any]] {
            var entry: [String: Any] = ["hooks": [["type": "command", "command": "\(hook) \(jobID) \(kind)"]]]
            if let matcher { entry["matcher"] = matcher }
            return [entry]
        }
        var hooks: [String: Any] = [
            "UserPromptSubmit": group("working"),
            "Stop": group("stop"),
            "Notification": group("needs", matcher: "permission_prompt"),
            "SessionEnd": group("end"),
            "PostToolUse": group("working"),
        ]
        for owner in ownerHooks {
            var entry: [String: Any] = ["hooks": [["type": "command", "command": owner.command, "timeout": owner.timeout]]]
            if let matcher = owner.matcher { entry["matcher"] = matcher }
            hooks[owner.event] = (hooks[owner.event] as? [[String: Any]] ?? []) + [entry]
        }
        let settings: [String: Any] = ["hooks": hooks, "permissions": ["deny": denyRules + fileDenyRules], "sandbox": sandbox]
        let data = try JSONSerialization.data(withJSONObject: settings, options: [.sortedKeys, .withoutEscapingSlashes])
        return String(decoding: data, as: UTF8.self)
    }

    /// The git repos the assistant may hand work to: folders in ~/Developer/<org>/, ~/Developer and ~/Projects
    /// that hold `.git`. First line is $HOME. `/bin/sh` runs it, because zsh stops the whole loop at a glob
    /// that matches nothing, such as ~/Projects/*/.git on a Mac with no ~/Projects.
    static let reposCommand = "/bin/sh -c " + Tmux.quote(#"echo "$HOME"; for d in "$HOME"/Developer/*/*/.git "$HOME"/Developer/*/.git "$HOME"/Projects/*/.git; do [ -e "$d" ] && echo "${d%/.git}"; done; true"#)

    static func parseRepos(_ output: String) -> (home: String, repos: [[String: String]])? {
        var lines = output.split(separator: "\n").map(String.init)
        guard !lines.isEmpty else { return nil }
        let home = lines.removeFirst()
        var seen = Set<String>()
        let repos = lines.compactMap { path -> [String: String]? in
            let name = (path as NSString).lastPathComponent
            guard path.hasPrefix(home + "/"), name.range(of: #"^[\w.-]+$"#, options: .regularExpression) != nil,
                  seen.insert(name.lowercased()).inserted else { return nil }
            return ["name": name, "path": path]
        }
        return (home, repos)
    }
}
