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

    /// Item 199: when the card names an effort, the job must carry the same one, so a level the owner saw (or chose)
    /// is never dropped for the default between the card and the signed start. A level the owner chose on the card
    /// and the home agent confirmed wins over the chat's older copy of the card.
    static func reviewed(_ job: Assistant.JobSpec, card: Assistant.Card, edits: [String: Any]?) -> Bool {
        let tier = edits?["tier"] as? String ?? card.tier
        let text = edits?["task"] as? String ?? card.task
        let effort = edits?["effort"] as? String ?? JobEffortChoice.confirmed(card.id) ?? card.effort
        return card.status == "proposed" && card.archivedAt == nil && job.id == card.id &&
            job.repo == card.repo && job.path == card.path && job.session == "job-\(card.id)" &&
            job.task.utf8.elementsEqual(text.trimmingCharacters(in: .whitespacesAndNewlines).utf8) &&
            job.tier == tier && Assistant.tiers.contains { $0.name == tier && $0.model == job.model } &&
            (effort == nil || job.effort == effort)
    }

    /// The hook every job runs. scripts/16-assistant.sh installs it; it writes an event file with no content.
    static let hook = "/Users/Shared/home-agent/bin/job-event"

    /// The arguments after `claude --remote-control <session>`: model, hooks, permission mode, then the task as the first prompt.
    /// `auto` is the owner's direction on item 123 (it reverses the mode half of item 111). A Bash command that runs in
    /// the sandbox is approved by the sandbox (`autoAllowBashIfSandboxed`), not by the classifier; the classifier decides
    /// the other tool calls that no rule matches. No classifier approves past a deny rule, and the sandbox in
    /// `settings(for:home:)` bounds what an approved Bash command can read, write and reach. `--setting-sources project,local`
    /// leaves out the user settings, so the user allow rules (push, release) do not apply in the job. That also drops the
    /// user hooks, rules text, plugins and connectors; item 121 brings the needed hooks back. `--` ends the options,
    /// so the task can never be read as a flag such as a second `--settings`. `--append-system-prompt` tells the job
    /// what its sandbox allows (item 134), so it does not spend its turns on a build that cannot run.
    static func claudeArguments(for job: Assistant.JobSpec, home: String, testDigest: String? = nil) throws -> [String] {
        try jobOptions(for: job, home: home, testDigest: testDigest) + ["--", job.task]
    }

    /// The options every job session runs with, on a start and on a restore (item 142): the one builder, so a restored
    /// job can never run with fewer rules than a new one. It checks the job first, as a start does. `--settings` in
    /// them is also what makes `Tmux.startDetachedScript` run the repository check before tmux starts the session.
    /// `--strict-mcp-config` with no `--mcp-config` loads no MCP server (item 142 proof): `--setting-sources` does not
    /// stop the owner's claude.ai connectors (mail, drive, calendar), which a job then reached past its closed network
    /// with 352 more tools. With the flag a job has the 11 built-in tools.
    static func jobOptions(for job: Assistant.JobSpec, home: String, testDigest: String? = nil) throws -> [String] {
        try check(job, home: home)
        let tools = testDigest == nil ? [] : ["--tools", "Read,Edit"]
        return tools + ["--model", job.model, "--settings", try settings(for: job, home: home, testDigest: testDigest), "--permission-mode", "auto",
                "--setting-sources", "project,local", "--strict-mcp-config", "--append-system-prompt", instructions]
    }

    /// The arguments that restore an archived job (item 142, from finding N1 of the item 134 Deep review). Before this a
    /// restore ran `claude --resume <id>` with nothing else, so the job went on with the owner's settings: the owner's
    /// allow list, no sandbox, no deny rules and the wide tool list. Now it gets the start options with `--resume <id>`
    /// in place of the task (the task was the first prompt and is in the transcript already). The settings are built
    /// again here, as a start builds them; they go inline, so there is no settings file on the Mac that could be gone.
    /// Refused, never bare: a saved session that is not this job's (other name or folder), a session id that is not a
    /// plain id, or a job that fails `check` (such as a folder that is no longer in the Mac's repo list).
    static func restoreArguments(for job: Assistant.Job, saved: ArchivedSession, home: String) throws -> [String] {
        guard saved.name == job.session else { throw Rejected(reason: "the saved session is not \(job.session)") }
        guard saved.path == job.path else { throw Rejected(reason: "the saved session is in another folder than the job") }
        let id = saved.sessionId
        guard id.isEmpty || id.range(of: #"^[0-9A-Za-z][0-9A-Za-z_-]{0,127}$"#, options: .regularExpression) != nil else {
            throw Rejected(reason: "the saved conversation id is not a plain id")
        }
        let spec = Assistant.JobSpec(id: job.id, session: job.session, repo: job.repo, path: job.path, tier: job.tier,
                                     model: job.model, task: job.task)
        return try jobOptions(for: spec, home: home) + (id.isEmpty ? [] : ["--resume", id])
    }

    /// What a job is told about its sandbox (item 134). Build output stays in the repo (`-derivedDataPath`), package
    /// caches go to `$TMPDIR`, and the simulator gates stay outside the job. The proof of item 134 showed that
    /// `xcodebuild` and `swift build` still fail in the sandbox (they write to the per-user folder in
    /// `/private/var/folders`), so the job reports a refused build instead of trying other ways around it. pip checks
    /// certificates with the macOS trust store, which the sandbox closes; its legacy certificate bundle works (proof).
    static let instructions = "This job runs in a sandbox. It can write only inside this repo and $TMPDIR. The network "
        + "is closed except the npm and PyPI registries (registry.npmjs.org, pypi.org, files.pythonhosted.org). "
        + "Keep build output in the repo: xcodebuild -derivedDataPath .build/DerivedData. Keep package caches in "
        + "$TMPDIR: npm --cache \"$TMPDIR/npm\", PIP_CACHE_DIR=\"$TMPDIR/pip\". pip needs "
        + "--use-deprecated=legacy-certs here. Do not run simulator tests; the owner runs them. If the sandbox "
        + "refuses a build or a command, say so in your reply and do not look for a way around it. "
        + "Preserve existing edits. If another worker owns the same files, stop and report the conflict. "
        + "Check the current board, prerequisites and model assignment before starting a board row. "
        + "For long work, give brief updates after meaningful milestones. Start each with Progress: and state "
        + "what changed, which checks passed and what is next. Start the final line with Result: or Blocked: "
        + "and state the evidence or what you need. Keep private data out of updates."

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
        // The folder becomes the sandbox `allowRead` entry, and `allowRead` wins over `denyRead` and the Read deny
        // rules (second Deep review, probes H and I). So it must be one project folder and nothing wider: no glob
        // character, only the shapes `reposCommand` lists, never the library folder, and one of the repos that
        // `parseRepos` last listed for this home folder.
        guard path.rangeOfCharacter(from: CharacterSet(charactersIn: "*?[]{}\\")) == nil else {
            throw Rejected(reason: "the folder name holds a glob character")
        }
        // `path == job.path` above means the path is in standard form, so no part is empty (item 134, N9).
        let parts = path.dropFirst(home.count + 1).split(separator: "/", omittingEmptySubsequences: false)
        let shaped = (parts.first == "Developer" && (2...3).contains(parts.count)) || (parts.first == "Projects" && parts.count == 2)
        guard shaped, parts.last?.lowercased() != "library" else {
            throw Rejected(reason: "the folder is not a project folder in ~/Developer or ~/Projects")
        }
        guard knownRepos(home: home).contains(path) else {
            throw Rejected(reason: "the folder is not in the Mac's repo list; open the chat drawer to refresh it")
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

    /// Tools a direct job never gets (item 123, fix round 1): the network stays closed, for the model tools too.
    /// Item 134 adds the tools that the home-server bridge jobs deny by name (items 217 and 229): they message or list
    /// other agents, schedule work that runs after the job, start remote or multi-agent runs, push to the owner's
    /// devices, or run a command next to the job (`Monitor`). A direct job needs none of them.
    static let toolDenyRules = ["WebFetch", "WebSearch",
                                "SendMessage", "ListAgents", "RemoteTrigger", "Workflow", "Monitor", "DesignSync",
                                "CronCreate", "CronDelete", "CronList", "ScheduleWakeup", "PushNotification"]

    /// Reads and edits a job never needs (item 123), as in the bridge job template. The reads keep keys, app data and
    /// the owner's library folder (`~/Developer/<org>/library`, written with `*` so no folder name is in this public
    /// file) out of a job; `blockReadsOutsideWorkingDirectories` and the sandbox close the rest of the home folder.
    /// The edits keep a job from changing a file that runs code or sets rules later, outside the sandbox or as the
    /// owner: its settings, hooks, skills, agents and commands, `.mcp.json`, `.envrc`, husky and git hooks, git config,
    /// and `.personal-config.json` (the owner's completion gate runs its `gateCommand`). Not `.claude/**`: worktrees
    /// live under `.claude/worktrees`. Not `.git/**`: that also stops `git add` and `git commit` (the index lock).
    /// Read and Edit rules also bind sandboxed Bash (proof of item 123: a Bash write to `.git/hooks` was refused).
    /// The `**/.git` forms (item 134, from home-server item 217) cover a nested repo or a submodule: a plain `git status`
    /// in the job folder runs a nested repo's `core.fsmonitor` and hooks. Not `**/.claude/**` (home-server item 229):
    /// it matches the root `.claude/worktrees` too.
    /// Item 141: `**/*/.git` stops a job from making a file or folder named `.git` below the job folder (a gitfile
    /// can point git at a config with any name, and `git add` then records a gitlink that the owner's `git status`
    /// enters). In the sandbox it closes that path and all under it; the root `.git` has no folder before it, so
    /// commit and branch still work (proof of item 141). `commondir` makes a repo read its config from another
    /// folder, so it is closed in the root repo and in submodule repos. Not `**/.git`: it closes the root `.git` too
    /// and stops `git commit`. `git worktree add` already fails in the sandbox (`.git/worktrees`), with or without this.
    static let fileDenyRules = ["Read(~/.ssh/**)", "Read(~/Library/**)", "Read(~/Developer/*/library/**)",
                                "Edit(.claude/settings.json)", "Edit(.claude/settings.local.json)",
                                "Edit(.claude/hooks/**)", "Edit(.claude/skills/**)", "Edit(.claude/agents/**)",
                                "Edit(.claude/commands/**)", "Edit(.mcp.json)", "Edit(.envrc)", "Edit(.husky/**)",
                                "Edit(.git/hooks/**)", "Edit(.git/config)", "Edit(**/.personal-config.json)",
                                "Edit(**/.git/hooks/**)", "Edit(**/.git/config)", "Edit(**/.git/modules/**/config)",
                                "Edit(**/.git/modules/**/hooks/**)",
                                "Edit(**/*/.git)", "Edit(.git/commondir)", "Edit(**/.git/modules/**/commondir)"]

    /// The Claude Code sandbox for a job's Bash commands (item 123), a second boundary next to auto mode. Writes go only
    /// to the working folder and the temporary folder (the sandbox default, so no write path is needed), no network
    /// but the package registries (item 134), and a sandboxed command runs without a prompt. Without the sandbox the job does not start (`failIfUnavailable`),
    /// and a blocked command is never run again outside it (`allowUnsandboxedCommands: false`). `strictAllowlist` refuses
    /// every other host, and it also stops auto mode from opening a host for one command.
    /// Reads: the whole home folder is closed (`~/`), then `allowRead` opens the job folder and the git config files
    /// only. Git stops on every command when it cannot read `~/.gitconfig` (proof of fix round 1); those files hold
    /// the name, email and credential helper names, no secret. `~/Library`, `~/.ssh` and the library folder stay in
    /// `denyRead` as pins. The job folder is written `~/<path under home>`, so no home folder name is in the settings.
    /// The git config files are named one by one, not the `~/.config/git` folder, so a later plain-text
    /// `~/.config/git/credentials` stays closed (fix round 2).
    /// Temporary folders: the sandbox gives the job `/tmp/claude-<uid>` as `$TMPDIR`, and under it are other sessions'
    /// scratch folders (`s/...`) and task output (`-<project>/...`), which run or are read outside the sandbox later.
    /// Both are closed to reads and writes; `$TMPDIR` itself stays open (second Deep review, probe G; fix round 2).
    static let otherSessionFolders = ["/private/tmp/claude-*/s", "/private/tmp/claude-*/-*"]
    /// The package registries a job may reach (item 134, a board decision on item 123): npm and PyPI, so a job can
    /// install its dependencies. They take no credential the job can read (`~/.npmrc` and `~/.pypirc` are in the
    /// closed home folder). Not `github.com`: git credentials are not closed yet, and the starter fetches before a job.
    static let registryDomains = ["registry.npmjs.org", "pypi.org", "files.pythonhosted.org"]
    /// The per-user folders in `/private/var/folders` hold other apps' temporary files and caches; the sandbox left
    /// them readable (item 123, N4). The job's own temporary folder is `$TMPDIR` under `/private/tmp`, so closing them
    /// costs nothing that works today (proof of item 134).
    static let systemTempFolders = ["/private/var/folders"]

    static func sandbox(for job: Assistant.JobSpec, home: String) -> [String: Any] {
        let folder = "~/" + job.path.dropFirst(home.count + 1)
        return [
            "enabled": true,
            "failIfUnavailable": true,
            "allowUnsandboxedCommands": false,
            "autoAllowBashIfSandboxed": true,
            "network": ["allowedDomains": registryDomains, "strictAllowlist": true],
            "filesystem": ["denyRead": ["~/", "~/Library", "~/.ssh", "~/Developer/*/library"] + otherSessionFolders
                               + systemTempFolders,
                           "denyWrite": otherSessionFolders,
                           "allowRead": [folder, "~/.gitconfig", "~/.config/git/config", "~/.config/git/ignore",
                                         "~/.config/git/attributes"]],
        ]
    }

    /// The owner hooks that a job keeps, because `--setting-sources project,local` stops the user hooks (item 121).
    /// They are the PreToolUse guards and the PostToolUse writing checks, copied with their
    /// matchers from the owner's user settings file. Not the banner, hours or terminal agent hooks: they serve the
    /// owner's own sessions. Not the Stop completion gate (item 123, fix round 1): it runs the `gateCommand` of the
    /// job's `.personal-config.json` outside the sandbox, and a job could write that file. A job runs its gate itself
    /// with Bash, inside the sandbox. The `~` form keeps the home folder name out of this public file; the shell that runs a
    /// hook command expands it. A missing script makes that one hook fail without a block (non-blocking error exit
    /// code), so the job still starts.
    static let ownerHooks: [(event: String, matcher: String?, command: String, timeout: Int)] = [
        ("PreToolUse", "Edit|Write", "~/.claude/hooks/ratchet-guard.sh", 10),
        ("PreToolUse", "Edit|Write|NotebookEdit", "~/.claude/hooks/freeze-guard.sh", 10),
        ("PreToolUse", "Edit|Write", "~/.claude/hooks/test-guard.sh", 10),
        ("PostToolUse", "Write|Edit", "~/.claude/hooks/no-em-dash.sh post", 10),
        ("PostToolUse", "Bash", "~/.claude/hooks/no-em-dash.sh bash", 15),
    ]

    /// Claude Code settings for one job: the hooks that report its state to the assistant, the owner hooks, deny rules
    /// the read and write blocks outside the working folder, and the sandbox. No `disableAutoMode`: the job runs in
    /// auto mode (item 123). Call it only after `check`, which proves the folder is under `home`.
    /// `Notification` with `permission_prompt` reports that the job waits for a permission answer. A tool that ran
    /// reports working again (`PostToolUse`, no matcher, item 122): after the answer the tool runs, so the card goes
    /// back to working. Without it a job stayed waiting until its next prompt.
    static func settings(for job: Assistant.JobSpec, home: String, testDigest: String? = nil) throws -> String {
        let jobID = job.id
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
        if let testDigest {
            let command = "/usr/bin/python3 -I -S -c " + Tmux.quote(ReadmeTest.blockOnFailure)
                + " " + Tmux.quote(job.path) + " " + Tmux.quote(testDigest)
            hooks["PreToolUse"] = [["matcher": ".*", "hooks": [["type": "command", "command": command, "timeout": 5]]]]
        }
        for owner in ownerHooks {
            var entry: [String: Any] = ["hooks": [["type": "command", "command": owner.command, "timeout": owner.timeout]]]
            if let matcher = owner.matcher { entry["matcher"] = matcher }
            hooks[owner.event] = (hooks[owner.event] as? [[String: Any]] ?? []) + [entry]
        }
        let permissions: [String: Any] = ["deny": denyRules + toolDenyRules + fileDenyRules,
                                          "blockReadsOutsideWorkingDirectories": true,
                                          "blockWritesOutsideWorkingDirectories": true]
        let settings: [String: Any] = ["hooks": hooks, "permissions": permissions, "sandbox": sandbox(for: job, home: home)]
        let data = try JSONSerialization.data(withJSONObject: settings, options: [.sortedKeys, .withoutEscapingSlashes])
        return String(decoding: data, as: UTF8.self)
    }

    /// The git repos the assistant may hand work to: folders in ~/Developer/<org>/, ~/Developer and ~/Projects
    /// that hold `.git`. First line is $HOME. `/bin/sh` runs it, because zsh stops the whole loop at a glob
    /// that matches nothing, such as ~/Projects/*/.git on a Mac with no ~/Projects.
    /// A symlinked repo folder or org folder is skipped (item 134, N8): the job folder would be the link target,
    /// which can be any folder on the Mac. `parseRepos` drops a repo that sits inside another listed repo.
    static let reposCommand = "/bin/sh -c " + Tmux.quote(#"echo "$HOME"; for d in "$HOME"/Developer/*/*/.git "$HOME"/Developer/*/.git "$HOME"/Projects/*/.git; do p="${d%/.git}"; [ -e "$d" ] && [ ! -L "$p" ] && [ ! -L "${p%/*}" ] && echo "$p"; done; true"#)

    static func parseRepos(_ output: String) -> (home: String, repos: [[String: String]])? {
        var lines = output.split(separator: "\n").map(String.init)
        guard !lines.isEmpty else { return nil }
        let home = lines.removeFirst()
        var seen = Set<String>()
        // A repo inside another listed repo (a nested clone or a repo that is also an org folder) is the outer repo's
        // content, so it is not a job folder of its own (item 134, N8).
        let nested = { (path: String) in lines.contains { $0 != path && path.hasPrefix($0 + "/") } }
        let repos = lines.compactMap { path -> [String: String]? in
            let name = (path as NSString).lastPathComponent
            guard path.hasPrefix(home + "/"), !nested(path), name.range(of: #"^[\w.-]+$"#, options: .regularExpression) != nil,
                  seen.insert(name.lowercased()).inserted else { return nil }
            return ["name": name, "path": path]
        }
        remember(repos: Set(repos.compactMap { $0["path"] }), home: home)
        return (home, repos)
    }

    /// The repo folders `parseRepos` last listed, per home folder, for the check that a job folder is one of them
    /// (fix round 2). Every place that learns the Mac's home folder learns it from `parseRepos`, so the list is there
    /// before a job starts. An empty list refuses every job, which fails closed.
    nonisolated(unsafe) private static var repoLists: [String: Set<String>] = [:]
    private static let repoListsLock = NSLock()

    static func remember(repos: Set<String>, home: String) {
        repoListsLock.lock(); defer { repoListsLock.unlock() }
        repoLists[home] = repos
    }

    static func knownRepos(home: String) -> Set<String> {
        repoListsLock.lock(); defer { repoListsLock.unlock() }
        return repoLists[home] ?? []
    }
}


// MARK: - The start of an approved job (item 195)

/// The calls one start makes on the admin login. `ChatView` passes the open link and the approval key
/// (`LinkStartCalls`); tests pass a recorder, so the calls of each path are pinned.
@MainActor
protocol JobStartCalls {
    func connect() async throws
    func run(_ command: String) async throws -> String
    /// The approval for a bridge start: the target signed with the Face ID key (the app unlock context, item 144).
    func sign(target: String, level: Int, job: Int) async throws -> [String: Any]
}

extension JobStart {
    /// What a start left: the session, the folder the job works in, whether Claude Code asks to trust the folder
    /// (only a person answers that), and the Mac's clock after the start (item 191).
    struct Launched: Equatable {
        var session: String
        /// The main checkout for a start in tmux; the clone the bridge returned for a bridge start.
        var folder: String
        var clone: String?
        var needsTrust: Bool
        var clock: String?
    }

    /// The one choice of path for an approved job: the bridge when the owner's setting is on, else tmux. Either path's
    /// failure is the start's failure; nothing here retries on the other path. `checks` hears the start time and, for a
    /// bridge job, its clone (items 191 and 195), also when the start fails after the bridge may have started it.
    @MainActor static func launch(_ job: Assistant.JobSpec, throughBridge: Bool, home: String?, testDigest: String?,
                                  calls: JobStartCalls, checks: JobGitCheck?, current: () -> Bool,
                                  learned: (String) -> Void) async throws -> Launched {
        if throughBridge {
            return try await startThroughBridge(job, home: home, calls: calls, checks: checks, current: current, learned: learned)
        }
        return try await startDirect(job, home: home, testDigest: testDigest, calls: calls, checks: checks,
                                     current: current, learned: learned)
    }

    /// The start in tmux, as Kessik did it before item 195, call for call: the repo list when the home folder is
    /// not known yet, the tmux command, then the clock. `current` is the caller's active-Mac check; `learned` hears
    /// the home folder as soon as it is read.
    @MainActor static func startDirect(_ job: Assistant.JobSpec, home: String?, testDigest: String?, calls: JobStartCalls,
                                       checks: JobGitCheck? = nil, current: () -> Bool,
                                       learned: (String) -> Void) async throws -> Launched {
        try await calls.connect()
        let home = await knownHome(home, calls: calls, learned: learned)
        guard current() else { throw Rejected(reason: "the active Mac changed") }
        let arguments = try claudeArguments(for: job, home: home ?? "", testDigest: testDigest)
        // Item 191: the job's start time for the git check comes from the Mac's clock, never the phone's.
        // It is read after the start, so a slow read cannot hold the start up; the 120 s margin covers the gap.
        let output = try await calls.run(Tmux.startDetachedCommand(name: job.session, path: job.path, claudeArguments: arguments))
        let parsed = Tmux.parseStart(output)
        var clock: String?
        if parsed == .started || parsed == .needsTrust {
            clock = try? await calls.run(JobGitCheck.clockCommand)
            checks?.noteStart(job: job.id, path: job.path, clock: clock)
        }
        switch parsed {
        case .started, .alreadyRunning, .needsTrust: break
        case .exitedAtOnce: throw Rejected(reason: "Claude Code ended as soon as it started")
        case .noTmux: throw Rejected(reason: "tmux is not installed on the Mac")
        case nil: throw Rejected(reason: "the Mac did not say whether it started")
        }
        return Launched(session: job.session, folder: job.path, clone: nil, needsTrust: parsed == .needsTrust, clock: clock)
    }

    /// The start through the bridge (item 195, design 2.8): `start-preview`, the app's own target check, the
    /// signature, then `start`, and the clock after a start the bridge reports. Kessik's `check` runs first, as a
    /// second layer. A refusal, a bad reply or any other failure throws: this never falls back to `startDirect`.
    @MainActor static func startThroughBridge(_ job: Assistant.JobSpec, home: String?, calls: JobStartCalls,
                                              checks: JobGitCheck? = nil, current: () -> Bool,
                                              learned: (String) -> Void) async throws -> Launched {
        try await calls.connect()
        let home = await knownHome(home, calls: calls, learned: learned)
        guard current() else { throw Rejected(reason: "the active Mac changed") }
        try check(job, home: home ?? "")
        let fields = Bridge.StartFields(card: job.id, repo: job.repo, path: job.path, model: job.model,
                                        effort: Bridge.jobEffort(for: job), task: job.task)
        let start: String
        do {
            let ask = try Bridge.line("start-preview", payload: try Bridge.startPreviewPayload(fields, scope: .job))
            let preview = try Bridge.decode(Bridge.StartPreview.self, from: try await calls.run(Bridge.command(ask)))
            guard current() else { throw Rejected(reason: "the active Mac changed. Nothing was signed") }
            let payload = try await Bridge.signedStartPayload(fields, preview: preview, scope: .job) { target, level in
                try await calls.sign(target: target, level: level, job: job.id)
            }
            guard current() else { throw Rejected(reason: "the active Mac changed. Nothing was started") }
            start = Bridge.command(try Bridge.line("start", payload: payload))
        } catch let refused as Bridge.Refused {
            throw Rejected(reason: refusal(refused, home: home))
        }
        // From here the job may run whatever the phone hears: a timeout, a reply it cannot read, or one for another
        // job leaves the card failed, so the git check is pointed at the clone the bridge makes (bridge/worktree.py
        // `names`) and the note says to look (review N1). Only the bridge's own refusal means nothing runs.
        let expected = (home ?? "") + "/Developer/sandbox/jobs/job-\(job.id)"
        let reply: Bridge.JobStarted
        do {
            reply = try Bridge.decode(Bridge.JobStarted.self, from: try await calls.run(start))
        } catch let refused as Bridge.Refused {
            throw Rejected(reason: refusal(refused, home: home))
        } catch {
            checks?.noteStart(job: job.id, path: job.path, clock: nil, clone: expected)
            throw Rejected(reason: mayRun(job.id, "the bridge did not answer in time"))
        }
        guard let clone = try? Bridge.checkedJobStarted(reply, job: job.id, session: job.session) else {
            checks?.noteStart(job: job.id, path: job.path, clock: nil, clone: expected)
            throw Rejected(reason: mayRun(job.id, "the bridge's reply did not name job \(job.id)"))
        }
        switch reply.state {
        case "started", "needs-trust": break
        case "exited":
            checks?.noteStart(job: job.id, path: job.path, clock: nil, clone: clone)
            throw Rejected(reason: "Claude Code ended as soon as it started")
        default:
            checks?.noteStart(job: job.id, path: job.path, clock: nil, clone: clone)
            throw Rejected(reason: mayRun(job.id, "the bridge did not say whether it started"))
        }
        let clock = try? await calls.run(JobGitCheck.clockCommand)
        checks?.noteStart(job: job.id, path: job.path, clock: clock, clone: clone)
        return Launched(session: reply.session, folder: clone, clone: clone, needsTrust: reply.state == "needs-trust", clock: clock)
    }

    /// A failure after `start` was sent: the job may be running, so the owner looks first.
    static func mayRun(_ job: Int, _ lead: String) -> String {
        "\(lead); job \(job) may be running on the Mac in session job-\(job). Look before you do anything else"
    }

    /// The bridge's own reason, short enough that the card's note (200 characters) keeps all of it.
    static func refusal(_ refused: Bridge.Refused, home: String?) -> String {
        let line = Bridge.startRefusalLine(refused.detail, home: home)
        return line.isEmpty ? "the bridge refused the start" : "the bridge refused: " + String(line.prefix(140))
    }

    @MainActor private static func knownHome(_ home: String?, calls: JobStartCalls, learned: (String) -> Void) async -> String? {
        guard home == nil else { return home }
        guard let output = try? await calls.run(reposCommand), let found = parseRepos(output)?.home else { return nil }
        learned(found)
        return found
    }
}

/// Rules apply to explicit requests from this phone. No timer, model reply or
/// restored chat can authorize a start. The mini resolves the configured model.
struct TaskRules {
    enum Start: String, CaseIterable { case inherit, ask, tests }
    enum Review: String, CaseIterable { case inherit, always, exceptions }
    let defaults: UserDefaults
    let scope: String
    /// The Mac and login, for the git check's hold (item 193).
    private let host: Host
    private let login: String

    init(mac: Host, user: String, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        host = mac
        login = user
        let parts = [mac.id.uuidString, mac.address, mac.jump?.address ?? "", user]
        scope = "taskRules." + parts.map { Data($0.utf8).base64EncodedString() }.joined(separator: ".")
    }

    var pins: Set<String> { Set(defaults.stringArray(forKey: scope + ".pins") ?? []) }

    func togglePin(_ repo: String) {
        var current = pins
        if !current.insert(repo).inserted { current.remove(repo) }
        defaults.set(current.sorted(), forKey: scope + ".pins")
    }

    func key(_ path: String?) -> String {
        scope + "." + (path.map { Data($0.utf8).base64EncodedString() } ?? "global")
    }

    func start(_ path: String?) -> Start {
        let raw = defaults.string(forKey: key(path) + ".start") ?? ""
        return Start(rawValue: raw) ?? (path == nil ? .ask : .inherit)
    }

    func permitsTest(_ path: String) -> Bool {
        (start(path) == .inherit ? start(nil) : start(path)) == .tests
    }

    func review(_ path: String?) -> Review {
        let raw = defaults.string(forKey: key(path) + ".review") ?? ""
        return Review(rawValue: raw) ?? (path == nil ? .exceptions : .inherit)
    }

    func requiresReview(_ path: String, verified: Bool) -> Bool {
        !verified || (review(path) == .inherit ? review(nil) : review(path)) != .exceptions
    }
}

/// A fresh read on the admin connection. No chat text or task fields go to this command.
struct WeeklyUsage: Decodable, Equatable {
    let weeklyAll: Int
    let weeklyFable: Int
    let readAt: TimeInterval
    static let command = #"/usr/bin/python3 -I -B "$HOME/Services/kessik-usage/weekly_usage.py" 2>/dev/null || echo '{}'"#
    static let unavailable = JobStart.Rejected(reason: "the Mac could not confirm both weekly limits. Check Claude Code /usage on the Mac and try again")

    var summary: String { "All models \(weeklyAll)% · Fable \(weeklyFable)%" }

    static func checked(_ output: String, now: TimeInterval) throws -> Self {
        guard let value = try? Assistant.decoder().decode(Self.self, from: Data(output.utf8)),
              (0...100).contains(value.weeklyAll), (0...100).contains(value.weeklyFable),
              (-5...60).contains(now - value.readAt) else { throw unavailable }
        guard max(value.weeklyAll, value.weeklyFable) < 95 else {
            throw JobStart.Rejected(reason: "\(value.summary). The weekly stop limit is 95%")
        }
        return value
    }

    @MainActor
    static func refresh(on mac: Host, link: MacLink) async throws -> Self {
        func sameLogin() -> Bool {
            !Task.isCancelled && link.host.id == mac.id && link.host.sameLogin(as: mac) && link.host.jump == mac.jump
        }
        guard sameLogin() else { throw JobStart.Rejected(reason: "the active Mac changed") }
        _ = try await link.ensureConnected()
        guard sameLogin() else { throw JobStart.Rejected(reason: "the active Mac changed") }
        let result = try await link.run(command)
        guard sameLogin() else { throw JobStart.Rejected(reason: "the active Mac changed") }
        return try checked(result, now: Date.now.timeIntervalSince1970)
    }
}

enum ReadmeTest {
    static let kind = "readme-test"

    static func requested(_ body: String, project: String) -> Bool {
        let text = body.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let name = project.lowercased().split { !$0.isLetter && !$0.isNumber }
            .map { NSRegularExpression.escapedPattern(for: String($0)) }.joined(separator: "[ ._-]+")
        guard !name.isEmpty else { return false }
        let pattern = #"^(?:please )?run (?:a |the )?(?:test task|readme test) (?:in|on|for) (?:the )?"# + name + #"(?: repo)?[.!]?$"#
        return text.range(of: pattern, options: .regularExpression) != nil
    }

    static func line(_ message: Int) -> String { "<!-- Task check \(message) -->" }
    static func task(_ message: Int) -> String {
        "Append exactly one line to README.md and change nothing else. The line is: " + line(message)
    }

    static func matches(_ card: Assistant.Card, message: Int, path: String) -> Bool {
        card.writer == kind && card.messageId == message && message > 0 && card.id > 0 &&
        card.path == path && card.repo == (path as NSString).lastPathComponent &&
        card.status == "proposed" && card.archivedAt == nil && card.warnings.isEmpty &&
        card.tier == "Light" && card.task == task(message)
    }

    static func matches(_ job: Assistant.JobSpec, card: Assistant.Card) -> Bool {
        job.id == card.id && job.repo == card.repo && job.path == card.path && job.task == card.task &&
        job.tier == card.tier && job.session == "job-\(card.id)" && JobStart.models.contains(job.model)
    }

    /// Compare the expected bytes with the actual file. No file text returns
    /// from this command. Refuse links, unusual files and duplicate test lines.
    private static let readFile = #"""
import os, sys, hashlib, stat
root = os.path.expanduser("~")
path, argument = sys.argv[1:]
parts = path.removeprefix(root + "/").split("/")
assert path.startswith(root + "/") and all(p not in ("", ".", "..") for p in parts)
assert (parts[0] == "Developer" and len(parts) in (2, 3)) or (parts[0] == "Projects" and len(parts) == 2)
flags = os.O_DIRECTORY | os.O_RDONLY | os.O_NOFOLLOW
folder = os.open(root, flags)
for part in parts:
    folder = os.open(part, flags, dir_fd=folder)
fd = os.open("README.md", os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=folder)
s = os.fstat(fd)
assert stat.S_ISREG(s.st_mode) and s.st_nlink == 1 and 0 < s.st_size <= 262144
data = os.read(fd, s.st_size + 1)
assert len(data) == s.st_size and b"\0" not in data
"""#

    static let probe = readFile + "\n" + #"""
marker = argument
if marker:
    assert data.endswith(b"\n") and marker.encode() not in data
    data += marker.encode() + b"\n"
print(hashlib.sha256(data).hexdigest())
"""#

    /// The checked recipe grants only a read or the one edit that produces
    /// the precomputed README. A second edit and every other tool are denied.
    private static let editCheck = readFile + "\n" + #"""
expected = argument
import json
event = json.load(sys.stdin)
tool = event["tool_name"]
args = event["tool_input"]
assert args["file_path"] in ("README.md", path + "/README.md")
if tool == "Read":
    sys.exit(0)
assert tool == "Edit" and not args.get("replace_all")
old, new = args["old_string"].encode(), args["new_string"].encode()
assert old and data.count(old) == 1 and hashlib.sha256(data.replace(old, new, 1)).hexdigest() == expected
"""#

    static let blockOnFailure = "try:\n" + editCheck.split(separator: "\n").map { "    " + $0 }
        .joined(separator: "\n") + "\nexcept Exception:\n    raise SystemExit(2)"

    @MainActor static func digest(_ path: String, append: String = "", link: MacLink) async -> String? {
        let command = "/usr/bin/python3 -I -S -c " + Tmux.quote(probe) + " " + Tmux.quote(path) + " " + Tmux.quote(append)
        guard let value = try? await link.run(command).trimmingCharacters(in: .whitespacesAndNewlines),
              value.range(of: "^[a-f0-9]{64}$", options: .regularExpression) != nil else { return nil }
        return value
    }
}


extension TaskRules {
    struct Check: Codable {
        let message: Int
        let expected: String
        var verifiedVersion: String?
    }

    private func checkKey(_ id: Int, _ path: String) -> String { key(path) + ".test.\(id)" }

    func track(job: Int, path: String, message: Int?, digest: String) {
        guard let message else { return }
        let check = Check(message: message, expected: digest)
        defaults.set(try? JSONEncoder().encode(check), forKey: checkKey(job, path))
    }

    func check(_ job: Assistant.Job) -> Check? {
        guard job.archivedAt == nil, job.session == "job-\(job.id)", job.tier == "Light",
              job.repo == (job.path as NSString).lastPathComponent,
              let data = defaults.data(forKey: checkKey(job.id, job.path)),
              let check = try? JSONDecoder().decode(Check.self, from: data),
              job.task == ReadmeTest.task(check.message) else { return nil }
        return check
    }

    static func canVerify(_ job: Assistant.Job) -> Bool {
        job.status == "finished" || (job.status == "waiting" && job.lastEvent == "stop")
    }

    @discardableResult
    func verify(_ job: Assistant.Job, actual: String) -> Bool {
        guard var check = check(job), Self.canVerify(job), check.expected == actual else { return false }
        check.verifiedVersion = job.updatedAt
        defaults.set(try? JSONEncoder().encode(check), forKey: checkKey(job.id, job.path))
        return true
    }

    func visibleInJobsCard(_ job: Assistant.Job, waiting: WaitingQuestions, account: AssistantListAccount) -> Bool {
        guard job.archivedAt == nil, let item = TaskItem(job: job) else { return false }
        let live = waiting.applying(item, account: account)
        return live.question != nil || reporting(live, job: job).look.state != .done
    }

    func reporting(_ item: TaskItem, job: Assistant.Job) -> TaskItem {
        guard item.jobID == job.id, item.request == job.task, let check = check(job) else { return item }
        var copy = item
        copy.title = "README test"
        if Self.canVerify(job), check.verifiedVersion == job.updatedAt {
            copy.verified = true
            // Item 193: a job whose git check holds its review is never closed as done here.
            if !requiresReview(job.path, verified: true), !gitHolds(job) {
                copy.look = TaskLook(state: .done)
            } else if copy.look.state != .done {
                copy.look = TaskLook(state: .ready)
            }
        }
        return copy
    }
}

extension TaskRules {
    /// The stored git checks for this Mac and login (item 191).
    var gitChecks: JobGitCheck { JobGitCheck(mac: host, user: login, defaults: defaults) }

    /// Item 193: true while the job's git check holds its review (`GitHold.of`).
    func gitHolds(_ job: Assistant.Job) -> Bool { GitHold.of(job, checks: gitChecks) != nil }
}

// MARK: Item 193, the git check's hold outside the chat

/// The one gate every screen outside the chat asks before it marks a job done, closes it as done, opens its review or
/// draws it as ready: the Tasks tab's rows, swipe and digest, Home, the task page's Mark done and "Open task" in a
/// discussion. It reuses `JobGitCheck.heldJob`, the chat's gate, and shows the chat's words.
struct GitHold: Equatable {
    let job: Int
    /// The chat's words for this job: the check's warning, or while it runs, the line saying so and
    /// `JobGitCheck.lookedNote`.
    let words: String

    /// The word a held line shows instead of Ready for review, Finished or Done.
    static let word = "Look at the git check"

    static func refused(_ job: Int) -> String {
        "Look at the git check for task #\(job) first. Nothing was opened or marked done."
    }

    static func refusedArchive(_ job: Int) -> String {
        "Look at the git check for task #\(job) first. Nothing was archived."
    }

    /// Nil when the job is free: not held, warn only, "I have looked" for this end, or no job or checks. Also nil
    /// before the check's first run on this phone for this Mac (no snapshot yet): that run puts every job already
    /// ended into the snapshot, which is never checked or held, so holding them until then would only flicker.
    static func of(_ job: Assistant.Job?, checks: JobGitCheck?, reach: JobGitCheck.Reach = .ready) -> GitHold? {
        guard let checks, checks.snapshot != nil, let id = JobGitCheck.heldJob(job, checks: checks), let job else {
            return nil
        }
        switch checks.shown(job, reach: reach) {
        case .pending(let text): return GitHold(job: id, words: text + "\n" + JobGitCheck.lookedNote)
        case .warning(let text): return GitHold(job: id, words: text)
        case .quiet, nil: return GitHold(job: id, words: JobGitGuard.summary(nil, folder: JobGitGuard.plain(job.path)) ?? "")
        }
    }

    /// The line a screen draws. A held result is never Done, Ready for review or Finished: it waits for the owner,
    /// so it sorts first and has no Done. Other states keep their own words.
    static func line(_ item: TaskItem, hold: GitHold?) -> TaskItem {
        guard let hold, item.jobID == hold.job, [.ready, .finished, .done].contains(item.look.state) else { return item }
        var copy = item
        copy.look = TaskLook(state: .needsInput)
        return copy
    }

    /// The state word of a line: the held word while held.
    static func word(_ item: TaskItem, hold: GitHold?) -> String? {
        hold.map { $0.job == item.jobID } == true ? word : item.stateWord
    }

    static func canMarkDone(_ item: TaskItem, hold: GitHold?) -> Bool {
        hold == nil && item.look.canMarkDone
    }

    /// Every Mark done outside the chat: marks the job seen at `updatedAt` only when it is free. False when held.
    @discardableResult
    static func markDone(_ item: TaskItem, hold: GitHold?, mac: UUID?, defaults: UserDefaults = .standard) -> Bool {
        guard hold == nil, let job = item.jobID, item.updatedAt != nil else { return false }
        TaskSeenStore.markSeen(mac: mac, job: job, updatedAt: item.updatedAt, defaults: defaults)
        return true
    }

    /// Every open of a job's review outside the chat: the task page from a row, Home or a discussion.
    static func opens(_ item: TaskItem, hold: GitHold?) -> Bool { hold.map { $0.job != item.jobID } ?? true }

    /// Every archive outside the chat (the Tasks swipe and menu, the Jobs list): a held job is not archived, so it
    /// cannot leave the lists that show its warning.
    static func archives(_ job: Int, hold: GitHold?) -> Bool { hold.map { $0.job != job } ?? true }
}

/// The newest job list read for each account (Mac and login, `TaskRules.scope`), for the screens that draw a task
/// without its job (Home and the task page). Another login's job with the same number never stands in. In memory
/// only; filled from Shell's job poll (`TideFocus.pick`), the Tasks tab and a discussion's "Open task".
enum GitHoldJobs {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var lists: [String: [Int: Assistant.Job]] = [:]

    static func note(_ jobs: [Assistant.Job], rules: TaskRules?) {
        guard let key = rules?.scope else { return }
        lock.lock()
        defer { lock.unlock() }
        var list = lists[key] ?? [:]
        for job in jobs {
            if let known = list[job.id], let a = TaskItem.parse(known.updatedAt), let b = TaskItem.parse(job.updatedAt),
               b < a { continue }
            list[job.id] = job
        }
        lists[key] = list
    }

    static func job(_ id: Int?, rules: TaskRules?) -> Assistant.Job? {
        guard let id, let key = rules?.scope else { return nil }
        lock.lock()
        defer { lock.unlock() }
        return lists[key]?[id]
    }
}
