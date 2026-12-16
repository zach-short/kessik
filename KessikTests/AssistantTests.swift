import XCTest
@testable import Kessik

final class AssistantTests: XCTestCase {
    private let job = Assistant.JobSpec(id: 12, session: "job-12", repo: "kessik", path: "/Users/me/Developer/zach-short/kessik",
                                        tier: "Default", model: "opus", task: "Simplify the settings screen.")

    override func setUp() {
        super.setUp()
        // The job folder must be in the repo list that `parseRepos` last gave for this home folder (item 123, fix round 2).
        JobStart.remember(repos: [job.path], home: "/Users/me")
    }

    func testRequestLineIsVerbNumbersThenBase64url() throws {
        let line = try AssistantRequest.line("conv", [3, 40])
        XCTAssertEqual(line, "conv 3 40")
        let send = try AssistantRequest.line("send", payload: ["text": "hi; rm -rf ~ && echo $HOME"])
        let parts = send.split(separator: " ")
        XCTAssertEqual(parts.count, 2)
        XCTAssertEqual(parts[0], "send")
        XCTAssertNil(parts[1].rangeOfCharacter(from: CharacterSet(charactersIn: "+/=;&$ ")))
        var b64 = String(parts[1]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        b64 += String(repeating: "=", count: (4 - b64.count % 4) % 4)
        let back = try JSONSerialization.jsonObject(with: Data(base64Encoded: b64)!) as? [String: String]
        XCTAssertEqual(back?["text"], "hi; rm -rf ~ && echo $HOME")
    }

    func testRequestLineRejectsUnknownVerbsAndNegativeNumbers() {
        XCTAssertThrowsError(try AssistantRequest.line("shell"))
        XCTAssertThrowsError(try AssistantRequest.line("conv", [-1]))
    }

    func testArchivedSessionsParseNewestFirstAndKeepTheirOrigin() {
        let out = """
        {"name":"kessik","path":"/Users/me/Developer/kessik","session_id":"abc-123","origin":"you","archived_at":100}
        not json
        {"name":"job-7","path":"/Users/me/Developer/sandbox/t","session_id":"","origin":"assistant","archived_at":200}
        """
        let list = Tmux.parseArchived(out)
        XCTAssertEqual(list.map(\.name), ["job-7", "kessik"])
        XCTAssertTrue(list[0].fromAssistant)
        XCTAssertEqual(list[1].sessionId, "abc-123")
        XCTAssertEqual(Tmux.origin(of: "job-12"), "assistant")
        XCTAssertEqual(Tmux.origin(of: "job-12x"), "you")
        XCTAssertTrue(Tmux.archiveCommand("it's").contains(Tmux.archivedMarker))
    }

    func testChatDeleteVerbsTakeSeveralIdsAndDecodeTheDeletedTime() throws {
        XCTAssertEqual(try AssistantRequest.line("delete-conv", [4, 9]), "delete-conv 4 9")
        XCTAssertEqual(try AssistantRequest.line("restore-conv", [4]), "restore-conv 4")
        XCTAssertEqual(try AssistantRequest.line("purge-conv", [9]), "purge-conv 9")
        XCTAssertEqual(try AssistantRequest.line("deleted-convs"), "deleted-convs")
        XCTAssertEqual(try AssistantRequest.line("job-archive", [2, 3, 4, 5]), "job-archive 2 3 4 5")
        XCTAssertEqual(try AssistantRequest.line("job-restore", [5]), "job-restore 5")
        XCTAssertEqual(try AssistantRequest.line("archived-jobs"), "archived-jobs")
        XCTAssertEqual(try AssistantRequest.line("sender-notes"), "sender-notes")
        XCTAssertEqual(try AssistantRequest.line("sender-note-del", [3]), "sender-note-del 3")
        XCTAssertEqual(try AssistantRequest.line("accounts"), "accounts")
        let learned = try AssistantLink.decode(AssistantReply.Learned.self, from:
            #"{"ok": true, "learned": {"id": 1, "sender": "dad@example.com", "text": "This is my dad. Start with Hey Dad", "wrong_class": null, "shadow_id": 4, "created_at": "2026-12-10T13:00:00-05:00"}}"#)
        XCTAssertEqual(learned.learned?.sender, "dad@example.com")
        XCTAssertTrue(DraftsView.learnedText(learned.learned!).contains("Hey Dad"))
        let none = try AssistantLink.decode(AssistantReply.Learned.self, from: #"{"ok": true, "learned": null}"#)
        XCTAssertNil(none.learned)
        let reply = try AssistantLink.decode(AssistantReply.Convs.self, from:
            #"{"ok": true, "convs": [{"id": 4, "title": "Mail", "updated_at": "2026-12-10T10:00:00-05:00", "deleted_at": "2026-12-10T12:00:00-05:00", "last": null}]}"#)
        XCTAssertEqual(reply.convs.first?.deletedAt, "2026-12-10T12:00:00-05:00")
    }

    func testDecodeReadsTheLastJSONLineAndRaisesRefusals() throws {
        let ok = try AssistantLink.decode(AssistantReply.Ping.self, from: "motd line\n{\"ok\": true, \"version\": 1, \"facts\": 2, \"repos\": 3}\n")
        XCTAssertEqual(ok.repos, 3)
        XCTAssertThrowsError(try AssistantLink.decode(AssistantReply.Ping.self, from: #"{"ok": false, "error": "ValueError: no"}"#)) { error in
            XCTAssertEqual((error as? AssistantLink.Refused)?.message, "ValueError: no")
        }
        XCTAssertThrowsError(try AssistantLink.decode(AssistantReply.Ping.self, from: "Permission denied"))
    }

    func testSnakeCaseRepliesDecode() throws {
        let json = #"{"ok": true, "messages": [{"id": 5, "role": "card", "text": "", "card_id": 9, "created_at": "2026-11-07T10:00:00-05:00", "card": {"id": 9, "conv_id": 1, "repo": "kessik", "path": "/Users/me/k", "tier": "Light", "task": "x", "warnings": ["The task holds an email address."], "status": "proposed", "last_event": null, "created_at": "a", "updated_at": "b"}}], "turn": {"id": 2, "conv_id": 1, "status": "running", "error": null, "created_at": "a", "finished_at": null}}"#
        let r = try AssistantLink.decode(AssistantReply.Conv.self, from: json)
        XCTAssertEqual(r.messages.first?.card?.warnings.count, 1)
        XCTAssertEqual(r.messages.first?.cardId, 9)
        XCTAssertTrue(r.turn?.isRunning == true)
    }

    func testJobArgumentsAreModelHooksThenTask() throws {
        let args = try JobStart.claudeArguments(for: job, home: "/Users/me")
        XCTAssertEqual(args[0], "--model")
        XCTAssertEqual(args[1], "opus")
        XCTAssertEqual(args[2], "--settings")
        XCTAssertEqual(args[4], "--permission-mode")
        XCTAssertEqual(args[5], "auto")
        XCTAssertEqual(args[6], "--setting-sources")
        XCTAssertEqual(args[7], "project,local")
        XCTAssertEqual(args[8], "--strict-mcp-config", "no MCP server, not even the owner's claude.ai connectors (item 142)")
        XCTAssertEqual(args[9], "--append-system-prompt")
        XCTAssertEqual(args[10], JobStart.instructions)
        XCTAssertEqual(Array(args.suffix(2)), ["--", job.task])
        XCTAssertEqual(args.count, 13)
        XCTAssertFalse(args.contains("--mcp-config"))
        let settings = try JSONSerialization.jsonObject(with: Data(args[3].utf8)) as? [String: Any]
        let hooks = settings?["hooks"] as? [String: Any]
        XCTAssertEqual(Set(hooks.map { Array($0.keys) } ?? []), ["UserPromptSubmit", "Stop", "Notification", "SessionEnd", "PreToolUse", "PostToolUse"])
        let stop = hooks?["Stop"] as? [[String: Any]] ?? []
        XCTAssertEqual(stop.count, 1, "only the job stop hook (item 123, fix round 1)")
        XCTAssertFalse(args[3].contains("completion-gate"), "the gate hook runs a job-written command outside the sandbox")
        XCTAssertFalse(JobStart.ownerHooks.contains { $0.event == "Stop" })
        let pre = hooks?["PreToolUse"] as? [[String: Any]] ?? []
        XCTAssertEqual(pre.compactMap { $0["matcher"] as? String }, ["Edit|Write", "Edit|Write|NotebookEdit", "Edit|Write"])
        let post = hooks?["PostToolUse"] as? [[String: Any]] ?? []
        XCTAssertEqual(post.compactMap { $0["matcher"] as? String }, ["Write|Edit", "Bash"])
        XCTAssertTrue(JobStart.ownerHooks.allSatisfy { !$0.command.contains("/Users/") }, "no home folder name in a public file")
        XCTAssertTrue(args[3].contains("/Users/Shared/home-agent/bin/job-event 12 stop"))
        let permissions = settings?["permissions"] as? [String: Any]
        XCTAssertNil(permissions?["disableAutoMode"], "jobs run in auto mode (item 123)")
        let deny = permissions?["deny"] as? [String] ?? []
        for rule in ["Bash(git push *)", "Bash(gh release *)", "Bash(sudo *)"] { XCTAssertTrue(deny.contains(rule), rule) }
    }

    private var archivedJob: Assistant.Job {
        Assistant.Job(id: job.id, session: job.session, repo: job.repo, path: job.path, tier: job.tier, model: job.model,
                      task: job.task, status: "done", lastEvent: nil, updatedAt: "a", archivedAt: "b")
    }

    private func saved(name: String = "job-12", path: String = "/Users/me/Developer/zach-short/kessik",
                       id: String = "0b6f3c1e-1d2a-4f5b-9c7d-2e8a6b4c1f00") -> ArchivedSession {
        ArchivedSession(name: name, path: path, sessionId: id, origin: "assistant", archivedAt: 100)
    }

    /// Item 142: a restored job runs with the same options as a new one, with `--resume <id>` in place of the task.
    func testJobRestoreArgumentsAreTheStartArgumentsWithResume() throws {
        let start = try JobStart.claudeArguments(for: job, home: "/Users/me")
        let restore = try JobStart.restoreArguments(for: archivedJob, saved: saved(), home: "/Users/me")
        XCTAssertEqual(restore, Array(start.dropLast(2)) + ["--resume", "0b6f3c1e-1d2a-4f5b-9c7d-2e8a6b4c1f00"])
        XCTAssertEqual(restore.count, 13)
        for flag in ["--settings", "--permission-mode", "--setting-sources", "--strict-mcp-config", "--append-system-prompt"] {
            XCTAssertTrue(restore.contains(flag), flag)
        }
        XCTAssertFalse(restore.contains(job.task), "the task is in the transcript; it is not sent again")
        let noID = try JobStart.restoreArguments(for: archivedJob, saved: saved(id: ""), home: "/Users/me")
        XCTAssertEqual(noID, Array(start.dropLast(2)))
        // `--settings` is what turns on the repository check of item 134 before tmux starts the session.
        let script = Tmux.startDetachedScript(name: "job-12", path: job.path, claudeArguments: restore)
        XCTAssertTrue(script.contains(Tmux.noRepoMarker))
        let plain = Tmux.startDetachedScript(name: "kessik", path: job.path, claudeArguments: ["--resume", "abc"])
        XCTAssertFalse(plain.contains(Tmux.noRepoMarker), "a plain session restores as before")
    }

    /// The reason `restoreArguments` refuses with, or nil when it does not refuse (item 143: the tests assert the reason).
    private func refusal(_ saved: ArchivedSession, home: String = "/Users/me") -> String? {
        do {
            _ = try JobStart.restoreArguments(for: archivedJob, saved: saved, home: home)
            return nil
        } catch {
            return (error as? JobStart.Rejected)?.reason ?? "not a Rejected: \(error)"
        }
    }

    /// Item 142: a restore that cannot carry the job settings is refused, never run bare.
    func testJobRestoreRefusesRatherThanRunningBare() {
        XCTAssertEqual(refusal(saved(name: "job-13")), "the saved session is not job-12")
        XCTAssertEqual(refusal(saved(path: "/Users/me/Developer/other")), "the saved session is in another folder than the job")
        for id in ["--settings", "-x", "a b", "a;b", String(repeating: "a", count: 129)] {
            XCTAssertEqual(refusal(saved(id: id)), "the saved conversation id is not a plain id", id)
        }
        XCTAssertEqual(refusal(saved(), home: ""), "the folder is not inside your home folder", "no home folder read yet")
        JobStart.remember(repos: [], home: "/Users/me")
        XCTAssertEqual(refusal(saved()), "the folder is not in the Mac's repo list; open the chat drawer to refresh it")
    }

    /// Item 143: the Sessions page restores a `job-N` session with the job options, or refuses with a line
    /// that points to the Jobs page. It never plans a bare `--resume` for a job name.
    func testSessionsPageJobRestoreBuildsTheJobArgumentsOrRefuses() throws {
        let built = try JobStart.restoreArguments(for: archivedJob, saved: saved(), home: "/Users/me")
        XCTAssertEqual(SessionRestore.plan(for: saved(), jobs: [archivedJob], home: "/Users/me"), .run(built))
        XCTAssertTrue(built.contains("--settings") && built.contains("--strict-mcp-config"))
        let jobsPage = "Restore it from Jobs, Archived jobs, so it keeps its job rules."
        let cases: [(SessionRestore.Plan, String)] = [
            (SessionRestore.plan(for: saved()), "this app cannot read the job"),
            (SessionRestore.plan(for: saved(), jobs: nil, home: "/Users/me"), "the assistant's job list could not be read"),
            (SessionRestore.plan(for: saved(), jobs: [archivedJob], home: nil), "the Mac's repo list could not be read"),
            (SessionRestore.plan(for: saved(), jobs: [archivedJob], home: ""), "the Mac's repo list could not be read"),
            (SessionRestore.plan(for: saved(), jobs: [], home: "/Users/me"), "the assistant has no job with this session"),
            (SessionRestore.plan(for: saved(path: "/Users/me/Developer/other"), jobs: [archivedJob], home: "/Users/me"),
             "the saved session is in another folder than the job"),
            (SessionRestore.plan(for: saved(id: "--settings"), jobs: [archivedJob], home: "/Users/me"),
             "the saved conversation id is not a plain id"),
        ]
        for (plan, reason) in cases {
            XCTAssertEqual(plan, .refuse("Could not restore job-12 here: \(reason). " + jobsPage), reason)
        }
        JobStart.remember(repos: [], home: "/Users/me")
        XCTAssertEqual(SessionRestore.plan(for: saved(), jobs: [archivedJob], home: "/Users/me"),
                       .refuse("Could not restore job-12 here: the folder is not in the Mac's repo list; open the chat drawer to refresh it. "
                               + jobsPage))
    }

    /// Item 143: a session that is not a job's restores as before, with a bare `--resume` or nothing.
    func testSessionsPagePlainRestoreIsAsBefore() {
        for name in ["kessik", "job-", "job-12a", "my-job-12", "job-x"] {
            XCTAssertFalse(SessionRestore.isJob(name), name)
            XCTAssertEqual(SessionRestore.plan(for: saved(name: name)), .run(["--resume", "0b6f3c1e-1d2a-4f5b-9c7d-2e8a6b4c1f00"]), name)
            XCTAssertEqual(SessionRestore.plan(for: saved(name: name), jobs: nil, home: nil),
                           .run(["--resume", "0b6f3c1e-1d2a-4f5b-9c7d-2e8a6b4c1f00"]), name)
        }
        XCTAssertEqual(SessionRestore.plan(for: saved(name: "kessik", id: "")), .run([]))
        XCTAssertTrue(SessionRestore.isJob("job-12"))
        XCTAssertTrue(SessionRestore.isJob("job-7"))
    }

    /// Item 143: a job restore forgets the archive entry only when the session started; every other
    /// result keeps it and says what happened.
    func testJobRestoreOutcomeKeepsTheArchiveEntryUnlessStarted() {
        XCTAssertEqual(JobRestoreOutcome(.started, session: "job-12"), JobRestoreOutcome(started: true, problem: nil))
        XCTAssertEqual(JobRestoreOutcome(.needsTrust, session: "job-12"), JobRestoreOutcome(started: true, problem: nil))
        XCTAssertEqual(JobRestoreOutcome(.alreadyRunning, session: "job-12"),
                       JobRestoreOutcome(started: false, problem: "job-12: a session with this name is running already, so it stays archived"))
        XCTAssertEqual(JobRestoreOutcome(.exitedAtOnce, session: "job-12"),
                       JobRestoreOutcome(started: false, problem: "job-12: Claude Code ended as soon as it started; the folder may be gone"))
        XCTAssertEqual(JobRestoreOutcome(.noTmux, session: "job-12"),
                       JobRestoreOutcome(started: false, problem: "job-12: tmux was not found on the Mac"))
        XCTAssertEqual(JobRestoreOutcome(nil, session: "job-12"),
                       JobRestoreOutcome(started: false, problem: "job-12: the Mac did not start it; the folder may not be a git repo any more"))
    }

    /// Item 143: the restore toast shows only for jobs whose session started.
    func testJobRestoreToastOnlyOnARealStart() {
        XCTAssertNil(JobRestoreOutcome.toast(archived: false, ids: [12], started: []))
        XCTAssertNil(JobRestoreOutcome.toast(archived: false, ids: [12, 13], started: []))
        XCTAssertEqual(JobRestoreOutcome.toast(archived: false, ids: [12, 13], started: [13]), "Job restored")
        XCTAssertEqual(JobRestoreOutcome.toast(archived: false, ids: [12, 13], started: [12, 13]), "2 jobs restored")
        XCTAssertEqual(JobRestoreOutcome.toast(archived: true, ids: [12, 13], started: []), "2 jobs archived")
        XCTAssertEqual(JobRestoreOutcome.toast(archived: true, ids: [12], started: []), "Job archived")
    }

    func testJobSettingsHoldTheSandbox() throws {
        let args = try JobStart.claudeArguments(for: job, home: "/Users/me")
        let settings = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(args[3].utf8)) as? [String: Any])
        XCTAssertEqual(Set(settings.keys), ["hooks", "permissions", "sandbox"])
        let sandbox = try XCTUnwrap(settings["sandbox"] as? [String: Any])
        XCTAssertEqual(Set(sandbox.keys), ["enabled", "failIfUnavailable", "allowUnsandboxedCommands", "autoAllowBashIfSandboxed",
                                           "network", "filesystem"], "no excludedCommands or other widening key")
        XCTAssertEqual(sandbox["enabled"] as? Bool, true)
        XCTAssertEqual(sandbox["failIfUnavailable"] as? Bool, true)
        XCTAssertEqual(sandbox["allowUnsandboxedCommands"] as? Bool, false)
        XCTAssertEqual(sandbox["autoAllowBashIfSandboxed"] as? Bool, true)
        let network = try XCTUnwrap(sandbox["network"] as? [String: Any])
        XCTAssertEqual(Set(network.keys), ["allowedDomains", "strictAllowlist"])
        XCTAssertEqual(network["allowedDomains"] as? [String], ["registry.npmjs.org", "pypi.org", "files.pythonhosted.org"],
                       "the package registries only (item 134)")
        XCTAssertEqual(network["strictAllowlist"] as? Bool, true)
        let filesystem = try XCTUnwrap(sandbox["filesystem"] as? [String: Any])
        XCTAssertEqual(Set(filesystem.keys), ["denyRead", "denyWrite", "allowRead"],
                       "no allowWrite: writes stay in the working and temporary folders")
        XCTAssertEqual(filesystem["denyRead"] as? [String], ["~/", "~/Library", "~/.ssh", "~/Developer/*/library",
                                                             "/private/tmp/claude-*/s", "/private/tmp/claude-*/-*",
                                                             "/private/var/folders"])
        XCTAssertEqual(filesystem["denyWrite"] as? [String], ["/private/tmp/claude-*/s", "/private/tmp/claude-*/-*"],
                       "other sessions' scratch folders and task output")
        // The job folder as `~/<path under home>`, then the git config files that git needs on every command.
        let folder = "~/" + job.path.dropFirst("/Users/me/".count)
        XCTAssertTrue(folder.hasPrefix("~/Developer/") && !folder.contains("/Users/"))
        XCTAssertEqual(filesystem["allowRead"] as? [String], [folder, "~/.gitconfig", "~/.config/git/config",
                                                              "~/.config/git/ignore", "~/.config/git/attributes"],
                       "the git config files one by one, not the ~/.config/git folder")
        let permissions = try XCTUnwrap(settings["permissions"] as? [String: Any])
        XCTAssertEqual(Set(permissions.keys), ["deny", "blockReadsOutsideWorkingDirectories", "blockWritesOutsideWorkingDirectories"])
        XCTAssertEqual(permissions["blockReadsOutsideWorkingDirectories"] as? Bool, true)
        XCTAssertEqual(permissions["blockWritesOutsideWorkingDirectories"] as? Bool, true)
        XCTAssertEqual(permissions["deny"] as? [String], [
            "Bash(git push)", "Bash(git push *)", "Bash(gh release *)", "Bash(sudo)", "Bash(sudo *)",
            "WebFetch", "WebSearch",
            "SendMessage", "ListAgents", "RemoteTrigger", "Workflow", "Monitor", "DesignSync",
            "CronCreate", "CronDelete", "CronList", "ScheduleWakeup", "PushNotification",
            "Read(~/.ssh/**)", "Read(~/Library/**)", "Read(~/Developer/*/library/**)",
            "Edit(.claude/settings.json)", "Edit(.claude/settings.local.json)",
            "Edit(.claude/hooks/**)", "Edit(.claude/skills/**)", "Edit(.claude/agents/**)", "Edit(.claude/commands/**)",
            "Edit(.mcp.json)", "Edit(.envrc)", "Edit(.husky/**)", "Edit(.git/hooks/**)", "Edit(.git/config)",
            "Edit(**/.personal-config.json)",
            "Edit(**/.git/hooks/**)", "Edit(**/.git/config)", "Edit(**/.git/modules/**/config)",
            "Edit(**/.git/modules/**/hooks/**)",
            "Edit(**/*/.git)", "Edit(.git/commondir)", "Edit(**/.git/modules/**/commondir)",
        ], "not Edit(.git/**), which stops git commit; not Edit(.claude/**), which holds the worktrees")
        XCTAssertFalse(args[3].contains("/Users/me"), "no home folder name in the settings")
    }

    /// Item 134: the tools that the home-server bridge jobs deny by name (items 217 and 229), one assertion each.
    func testJobDeniesTheAgentScheduleAndPushTools() throws {
        let args = try JobStart.claudeArguments(for: job, home: "/Users/me")
        let settings = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(args[3].utf8)) as? [String: Any])
        let deny = try XCTUnwrap((settings["permissions"] as? [String: Any])?["deny"] as? [String])
        XCTAssertTrue(deny.contains("SendMessage"), "no messages to other agents")
        XCTAssertTrue(deny.contains("ListAgents"), "no list of other agents")
        XCTAssertTrue(deny.contains("RemoteTrigger"), "no remote agent runs")
        XCTAssertTrue(deny.contains("Workflow"), "no multi-agent workflows")
        XCTAssertTrue(deny.contains("Monitor"), "no command run next to the job")
        XCTAssertTrue(deny.contains("DesignSync"), "no design sync")
        XCTAssertTrue(deny.contains("CronCreate"), "no scheduled work after the job")
        XCTAssertTrue(deny.contains("CronDelete"), "no change to scheduled work")
        XCTAssertTrue(deny.contains("CronList"), "no list of scheduled work")
        XCTAssertTrue(deny.contains("ScheduleWakeup"), "no wakeup after the job")
        XCTAssertTrue(deny.contains("PushNotification"), "no push to the owner's devices")
        XCTAssertFalse(deny.contains("Edit(**/.claude/**)"), "it would match the root .claude/worktrees too")
    }

    /// Item 134 (from home-server item 217): a nested repo's or a submodule's config and hooks, next to the root forms.
    func testJobDeniesNestedGitConfigAndHooks() throws {
        let args = try JobStart.claudeArguments(for: job, home: "/Users/me")
        let settings = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(args[3].utf8)) as? [String: Any])
        let deny = try XCTUnwrap((settings["permissions"] as? [String: Any])?["deny"] as? [String])
        for rule in ["Edit(.git/hooks/**)", "Edit(.git/config)", "Edit(**/.git/hooks/**)", "Edit(**/.git/config)",
                     "Edit(**/.git/modules/**/config)", "Edit(**/.git/modules/**/hooks/**)"] {
            XCTAssertTrue(deny.contains(rule), rule)
        }
        XCTAssertFalse(deny.contains("Edit(**/.git/**)"), "it would stop git add and git commit")
        XCTAssertFalse(deny.contains("Edit(.git/**)"))
    }

    /// Item 141: a file or folder named `.git` below the job folder, and `commondir`, are closed to writes; the root
    /// `.git` is not, or `git commit` stops (proof of item 141 in the sandbox).
    func testJobDeniesNestedGitfilesAndCommondir() throws {
        let args = try JobStart.claudeArguments(for: job, home: "/Users/me")
        let settings = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(args[3].utf8)) as? [String: Any])
        let deny = try XCTUnwrap((settings["permissions"] as? [String: Any])?["deny"] as? [String])
        XCTAssertTrue(deny.contains("Edit(**/*/.git)"), "a gitfile or nested repo below the job folder")
        XCTAssertTrue(deny.contains("Edit(.git/commondir)"), "the root repo reading its config from another folder")
        XCTAssertTrue(deny.contains("Edit(**/.git/modules/**/commondir)"), "a submodule repo doing the same")
        XCTAssertFalse(deny.contains("Edit(**/.git)"), "it closes the root .git and stops git commit")
        XCTAssertFalse(deny.contains("Edit(.git)"), "it closes the root .git and stops git commit")
    }

    /// A folder for one guard test, removed afterwards.
    private func guardFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("gitguard-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        return folder
    }

    private func put(_ text: String, _ name: String, in folder: URL) throws {
        let url = folder.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    /// A version 2 git index, written by hand (no git runs in the tests): each entry is a path and its mode, with a
    /// zero hash and zero times.
    private func putIndex(_ entries: [(path: String, mode: UInt32)], in folder: URL) throws {
        func word(_ value: UInt32, _ data: inout Data) { withUnsafeBytes(of: value.bigEndian) { data.append(contentsOf: $0) } }
        var data = Data("DIRC".utf8)
        word(2, &data)
        word(UInt32(entries.count), &data)
        for entry in entries {
            let start = data.count
            for field in [0, 0, 0, 0, 0, 0, entry.mode, 0, 0, 0] as [UInt32] { word(field, &data) }
            data.append(Data(repeating: 0, count: 20))
            withUnsafeBytes(of: UInt16(entry.path.utf8.count).bigEndian) { data.append(contentsOf: $0) }
            data.append(contentsOf: Array(entry.path.utf8))
            let length = (data.count - start + 8) & ~7
            data.append(Data(repeating: 0, count: start + length - data.count))
        }
        data.append(Data(repeating: 0, count: 20))
        try data.write(to: folder.appendingPathComponent(".git/index"))
    }

    /// An ordinary repo: the root `.git` folder with its usual files, and files that look like settings but are not
    /// git's.
    private func ordinaryRepo() throws -> URL {
        let folder = try guardFolder()
        try put("ref: refs/heads/main\n", ".git/HEAD", in: folder)
        try put("[core]\n\trepositoryformatversion = 0\n\tbare = false\n[remote \"origin\"]\n\turl = git@example.com:a/b.git\n"
            + "[branch \"main\"]\n\tremote = origin\n", ".git/config", in: folder)
        try put("#!/bin/sh\n", ".git/hooks/pre-commit.sample", in: folder)
        try putIndex([("README.md", 0o100644), ("src/main.swift", 0o100644)], in: folder)
        try put("# Sample\n\nRun `make`.\n", "README.md", in: folder)
        try put("[tool.black]\nline-length = 100\n[project]\nname = \"sample\"\n", "pyproject.toml", in: folder)
        try put("[metadata]\nname = sample\n[options]\npackages = find:\n", "setup.cfg", in: folder)
        try put("[submodule \"lib\"]\n\tpath = lib\n\turl = https://example.com/lib.git\n", ".gitmodules", in: folder)
        try put("root = true\n[*]\nindent_style = space\n", ".editorconfig", in: folder)
        try put("node_modules/\n", ".gitignore", in: folder)
        try put("let core = 1\nlet list = [core]\nprint(list[core])\n", "src/main.swift", in: folder)
        try put("name: ci\n", ".github/workflows/ci.yml", in: folder)
        try put("x\n", "notes/x.git", in: folder)
        return folder
    }

    /// Runs the guard's own command on this machine's Python, as the admin login would.
    private func runGuard(_ folder: URL, since: Date? = nil) throws -> (output: String, report: JobGitGuard.Report?) {
        let text = try runCommand(JobGitGuard.command(path: folder.path, since: since))
        return (text, JobGitGuard.parse(text))
    }

    private func runCommand(_ command: String) throws -> String {
        var fds: [Int32] = [0, 0]
        XCTAssertEqual(pipe(&fds), 0)
        var actions: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&actions)
        defer { posix_spawn_file_actions_destroy(&actions) }
        posix_spawn_file_actions_adddup2(&actions, fds[1], 1)
        posix_spawn_file_actions_addclose(&actions, fds[0])
        let argv = ["/bin/sh", "-c", command].map { strdup($0) } + [nil]
        let envp = ["PATH=/usr/bin:/bin", "HOME=" + NSTemporaryDirectory()].map { strdup($0) } + [nil]
        defer { (argv + envp).forEach { free($0) } }
        var pid: pid_t = 0
        let spawned = posix_spawn(&pid, "/bin/sh", &actions, nil, argv, envp)
        close(fds[1])
        XCTAssertEqual(spawned, 0, "the test could not start /bin/sh")
        var output = Data()
        var buffer = [UInt8](repeating: 0, count: 65536)
        while true {
            let count = read(fds[0], &buffer, buffer.count)
            if count <= 0 { break }
            output.append(contentsOf: buffer[0..<count])
        }
        close(fds[0])
        var status: Int32 = 0
        waitpid(pid, &status, 0)
        return String(decoding: output, as: UTF8.self)
    }

    // MARK: Item 191, the git check when a job ends

    private func gitChecks() throws -> JobGitCheck {
        let suite = "gitcheck-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { defaults.removePersistentDomain(forName: suite) }
        let checks = JobGitCheck(mac: Host(name: "Fixture", hostname: "example.invalid", username: "owner"),
                                 user: "agent", defaults: defaults)
        // A phone whose first job list held no ended job, so every end in these tests is new (N5 has its own test).
        checks.takeSnapshot([])
        return checks
    }

    private func endedJob(_ id: Int, path: String, status: String = "finished", event: String? = "stop",
                          updatedAt: String = "2026-12-16 10:00:00", archived: Bool = false) -> Assistant.Job {
        Assistant.Job(id: id, session: "job-\(id)", repo: (path as NSString).lastPathComponent, path: path,
                      tier: "Default", model: "opus", task: "Fix the sync test", status: status, lastEvent: event,
                      updatedAt: updatedAt, archivedAt: archived ? updatedAt : nil)
    }

    /// Runs the store's checks with `check` and waits for them, counting the calls and the start times passed.
    @MainActor
    private func runChecks(_ checks: JobGitCheck, _ jobs: [Assistant.Job], reach: JobGitCheck.Reach = .ready,
                           check: @escaping (String, Date?) throws -> JobGitGuard.Report?) async
        -> (calls: [Date?], posted: Int, task: Bool) {
        var calls = [Date?]()
        var posted = 0
        let task = checks.run(jobs, reach: reach, check: { path, since in
            calls.append(since)
            return try? check(path, since)
        }, posted: { posted += 1 })
        await task?.value
        return (calls, posted, task != nil)
    }

    @MainActor
    func testGitCheckWarnsOnceAndHoldsReviewWhenAJobPlantedMetadata() async throws {
        XCTAssertTrue(JobGitCheck.holdsReview, "the coordinator's recommendation until the owner decides")
        let folder = try ordinaryRepo()
        let checks = try gitChecks()
        let job = endedJob(91_001, path: folder.path)
        checks.noteStart(job: job.id, path: job.path, clock: String(Int(Date().timeIntervalSince1970)) + "\n")
        try put("gitdir: ../x\n", "sub/.git", in: folder)
        try put("[core]\n\tfsmonitor = true\n", "x/config", in: folder)
        XCTAssertTrue(checks.holds(job), "the review waits while the check has not come back")
        XCTAssertEqual(checks.shown(job).map { if case .pending = $0 { true } else { false } }, true)

        let first = await runChecks(checks, [job]) { try self.runGuard(URL(fileURLWithPath: $0), since: $1).report }
        XCTAssertEqual(first.calls.count, 1)
        XCTAssertEqual(first.calls.first ?? nil, checks.start(job), "the Mac start time goes to the check")
        XCTAssertNotNil(checks.start(job))
        XCTAssertEqual(first.posted, 1)
        guard case .warning(let text)? = checks.shown(job) else { return XCTFail("no warning in the chat") }
        XCTAssertTrue(text.contains("- sub/.git: a .git file"), text)
        XCTAssertTrue(text.contains("- x/config: a git settings file"), text)
        XCTAssertTrue(checks.holds(job))

        // A second view, a refresh and a second refresh of the same end reuse the stored words.
        for _ in 0..<2 {
            let again = await runChecks(checks, [job]) { try self.runGuard(URL(fileURLWithPath: $0), since: $1).report }
            XCTAssertEqual(again.calls.count, 0, "one check for each job end, not one for each refresh")
            XCTAssertFalse(again.task)
        }
        XCTAssertEqual(checks.shown(job), .warning(text))

        checks.look(job)
        XCTAssertFalse(checks.holds(job), "the owner has looked")
        XCTAssertEqual(checks.shown(job), .warning(text), "the words stay in the chat after the owner looked")

        // The job ran again and stopped again: a new end gets a new check, and a new hold.
        var later = job
        later.updatedAt = "2026-12-16 10:20:00"
        XCTAssertTrue(checks.holds(later))
        let second = await runChecks(checks, [later]) { try self.runGuard(URL(fileURLWithPath: $0), since: $1).report }
        XCTAssertEqual(second.calls.count, 1)
        XCTAssertTrue(checks.holds(later))
    }

    @MainActor
    func testGitCheckPostsNothingForACleanJobAndWaitsForTheEnd() async throws {
        let folder = try ordinaryRepo()
        let checks = try gitChecks()
        let running = endedJob(91_002, path: folder.path, status: "started", event: "tool")
        let clean = endedJob(91_003, path: folder.path)
        // The Mac's clock read when the job started, after the repo's own files were written.
        checks.noteStart(job: clean.id, path: clean.path, clock: String(Int(Date().timeIntervalSince1970) + 300))
        let run = await runChecks(checks, [running, clean]) {
            try self.runGuard(URL(fileURLWithPath: $0), since: $1).report
        }
        XCTAssertEqual(run.calls.count, 1, "a job still working is not checked")
        XCTAssertNil(checks.shown(clean), "a clean folder posts nothing")
        XCTAssertFalse(checks.holds(clean))
        XCTAssertNil(checks.shown(running))
        XCTAssertFalse(checks.holds(running))
    }

    @MainActor
    func testGitCheckThatDidNotRunOrFinishPostsItsOwnWarning() async throws {
        let checks = try gitChecks()
        let job = endedJob(91_004, path: "/work/sample\u{202E}\ncat")
        let run = await runChecks(checks, [job]) { _, _ in nil }
        XCTAssertEqual(run.calls.count, 1)
        XCTAssertEqual(run.posted, 1)
        guard case .warning(let text)? = checks.shown(job) else { return XCTFail("a check that did not run said nothing") }
        XCTAssertTrue(text.hasPrefix("Kessik could not check /work/sample??cat for git files"), text)
        XCTAssertFalse(text.unicodeScalars.contains { $0 == "\u{202E}" }, "the folder shows as plain, cleaned text")
        XCTAssertTrue(checks.holds(job))

        let unfinished = endedJob(91_005, path: "/work/sample", status: "failed", event: nil)
        _ = await runChecks(checks, [unfinished]) { _, _ in JobGitGuard.Report(complete: false, checked: 9, findings: []) }
        guard case .warning(let stopped)? = checks.shown(unfinished) else { return XCTFail("an unfinished check said nothing") }
        XCTAssertTrue(stopped.contains("The check stopped before it read every file"), stopped)
        XCTAssertTrue(checks.holds(unfinished), "a failed job ended too")
    }

    @MainActor
    func testGitCheckWithoutAStartTimeReadsEveryFile() async throws {
        let folder = try ordinaryRepo()
        try put("gitdir: ../x\n", "old/.git", in: folder)
        let checks = try gitChecks()
        let job = endedJob(91_006, path: folder.path, status: "waiting", event: "stop")
        checks.noteStart(job: job.id, path: job.path, clock: "not a time")
        XCTAssertNil(checks.start(job))
        let run = await runChecks(checks, [job]) { try self.runGuard(URL(fileURLWithPath: $0), since: $1).report }
        XCTAssertEqual(run.calls.count, 1)
        XCTAssertNil(run.calls.first ?? Date(), "no start time: the full read")
        guard case .warning(let text)? = checks.shown(job) else { return XCTFail("the full read missed the old gitfile") }
        XCTAssertTrue(text.contains("- old/.git: a .git file"), text)
    }

    func testGitCheckStartTimeIsTheMacClockLessTwoMinutes() throws {
        XCTAssertEqual(JobGitCheck.macStart("1700000000\n"), Date(timeIntervalSince1970: 1_699_999_880))
        for bad in [nil, "", "-5", "17e8", "1700000000 1", "Thu Dec 16"] as [String?] {
            XCTAssertNil(JobGitCheck.macStart(bad), String(describing: bad))
        }
        let checks = try gitChecks()
        let job = endedJob(91_007, path: "/work/sample")
        checks.noteStart(job: job.id, path: job.path, clock: "1700000000")
        XCTAssertEqual(checks.start(job), Date(timeIntervalSince1970: 1_699_999_880), "the Mac's time, not the phone's")
        checks.noteStart(job: job.id, path: job.path, clock: "1700000900")
        XCTAssertEqual(checks.start(job), Date(timeIntervalSince1970: 1_699_999_880), "a second start keeps the first")
    }

    func testGitCheckIsDueOncePerJobEnd() throws {
        let checks = try gitChecks()
        let path = "/work/sample"
        XCTAssertTrue(checks.due(endedJob(91_010, path: path)))
        XCTAssertTrue(checks.due(endedJob(91_011, path: path, status: "waiting", event: "stop")))
        XCTAssertTrue(checks.due(endedJob(91_012, path: path, status: "failed", event: nil)))
        XCTAssertFalse(checks.due(endedJob(91_013, path: path, status: "waiting", event: "notification")))
        XCTAssertFalse(checks.due(endedJob(91_014, path: path, status: "started", event: nil)))
        XCTAssertTrue(checks.due(endedJob(91_015, path: path, archived: true)), "fix round 1, N1: archived jobs too")
        let job = endedJob(91_010, path: path)
        checks.finish(job, report: JobGitGuard.Report(complete: true, checked: 3, findings: []))
        XCTAssertFalse(checks.due(job))
        var again = job
        again.updatedAt = "2026-12-16 11:00:00"
        XCTAssertTrue(checks.due(again))
    }

    // MARK: Item 191, fix round 1

    private let fixtureMac = Host(name: "Fixture", hostname: "example.invalid", username: "owner")

    func testGitCheckRunsOnlyFromTheSameMacAndLoginWhenConnected() throws {
        let mac = fixtureMac
        var otherLogin = mac
        otherLogin.username = "someone"
        let otherMac = Host(name: "Other", hostname: "other.invalid", username: "owner")
        XCTAssertEqual(JobGitCheck.reach(mac: mac, chatMac: mac.id, linkHost: mac, connected: true), .ready)
        XCTAssertEqual(JobGitCheck.reach(mac: mac, chatMac: nil, linkHost: mac, connected: true), .ready)
        XCTAssertEqual(JobGitCheck.reach(mac: mac, chatMac: mac.id, linkHost: mac, connected: false), .offline)
        XCTAssertEqual(JobGitCheck.reach(mac: mac, chatMac: mac.id, linkHost: otherLogin, connected: true), .otherLogin)
        XCTAssertEqual(JobGitCheck.reach(mac: mac, chatMac: mac.id, linkHost: otherMac, connected: true), .otherLogin)
        XCTAssertEqual(JobGitCheck.reach(mac: mac, chatMac: otherMac.id, linkHost: mac, connected: true), .otherLogin)
        XCTAssertEqual(JobGitCheck.reach(mac: nil, chatMac: nil, linkHost: mac, connected: true), .otherLogin)
        let checks = try gitChecks()
        let job = endedJob(91_020, path: "/work/sample")
        XCTAssertEqual(checks.toCheck([job], reach: .ready), [job])
        XCTAssertEqual(checks.toCheck([job], reach: .offline), [], "N4: never connects; the end waits")
        XCTAssertEqual(checks.toCheck([job], reach: .otherLogin), [])
    }

    @MainActor
    func testGitCheckThatCannotRunSaysSoAndKeepsTheHold() async throws {
        let checks = try gitChecks()
        let job = endedJob(91_021, path: "/work/sample")
        for (reach, words) in [(JobGitCheck.Reach.offline, "Kessik will check /work/sample"),
                               (.otherLogin, "Kessik cannot check this job from this login")] {
            let run = await runChecks(checks, [job], reach: reach) { _, _ in nil }
            XCTAssertEqual(run.calls.count, 0)
            guard case .pending(let text)? = checks.shown(job, reach: reach) else { return XCTFail("\(reach) said nothing") }
            XCTAssertTrue(text.hasPrefix(words), text)
            XCTAssertTrue(checks.holds(job))
            XCTAssertFalse(checks.opens(job))
        }
        // N2: "I have looked" while the check is pending frees it; a later warning holds it again.
        checks.look(job)
        XCTAssertFalse(checks.holds(job))
        XCTAssertTrue(checks.opens(job))
        let run = await runChecks(checks, [job]) { _, _ in
            JobGitGuard.Report(complete: true, checked: 4, findings: [.init(kind: .gitfile, path: "sub/.git", detail: "")])
        }
        XCTAssertEqual(run.calls.count, 1, "checked once the link is back")
        XCTAssertTrue(checks.holds(job))
        XCTAssertFalse(checks.opens(job))
        XCTAssertTrue(checks.opens(nil), "a job the phone has not read is not held")
    }

    func testGitCheckHoldKeepsADoneLineReadyForReview() throws {
        let checks = try gitChecks()
        let job = endedJob(91_022, path: "/work/sample")
        var item = try XCTUnwrap(TaskItem(job: job))
        item.look = TaskLook(state: .done)
        XCTAssertEqual(checks.reporting(item, job: job).look.state, .ready, "held while the check is pending")
        checks.finish(job, report: JobGitGuard.Report(complete: true, checked: 3, findings: []))
        XCTAssertEqual(checks.reporting(item, job: job).look.state, .done, "a clean check does not hold")
    }

    @MainActor
    func testGitCheckSkipsOnlyEndsInTheFirstRunSnapshotWithOneQuietLine() async throws {
        let suite = "gitcheck-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { defaults.removePersistentDomain(forName: suite) }
        let mac = fixtureMac
        let checks = JobGitCheck(mac: mac, user: "agent", defaults: defaults)
        // Ends with old and new times: no clock decides, only the first job list.
        let old = endedJob(91_030, path: "/work/sample", updatedAt: "2020-01-01T07:00:00Z")
        let working = endedJob(91_031, path: "/work/sample", status: "started", event: nil, updatedAt: "2020-01-01T07:00:00Z")
        XCTAssertNil(checks.snapshot)
        let first = await runChecks(checks, [old, working]) { _, _ in nil }
        XCTAssertEqual(first.calls.count, 0, "an end in the first job list is not checked")
        XCTAssertEqual(checks.snapshot, ["91030|2020-01-01T07:00:00Z"])
        XCTAssertFalse(checks.due(old))
        XCTAssertEqual(checks.shown(old), .quiet("Not checked: task #91030 ended before Kessik checked jobs for git files."))
        XCTAssertFalse(checks.holds(old))
        XCTAssertTrue(checks.opens(old))
        checks.sawQuiet(old)
        XCTAssertNil(checks.shown(old), "the quiet line shows once")

        // The job that was working ends later, with a time older than this test: it is checked and held.
        var ended = working
        ended.status = "finished"
        XCTAssertTrue(checks.due(ended), "not in the snapshot, whatever its time")
        XCTAssertTrue(checks.holds(ended))
        var resumed = old
        resumed.updatedAt = "2020-01-01T08:00:00Z"
        XCTAssertTrue(checks.due(resumed), "a later end of a snapshot job is checked")

        // A scope edit (another user or address for the same Mac) keeps the snapshot: a later end is still checked.
        var edited = mac
        edited.username = "renamed"
        edited.hostname = "renamed.invalid"
        let after = JobGitCheck(mac: edited, user: "other", defaults: defaults)
        XCTAssertNotEqual(after.rules.scope, checks.rules.scope)
        let later = endedJob(91_032, path: "/work/sample", updatedAt: "2020-01-01T09:00:00Z")
        let run = await runChecks(after, [old, ended, later]) { _, _ in
            JobGitGuard.Report(complete: true, checked: 1, findings: [.init(kind: .gitfile, path: "sub/.git", detail: "")])
        }
        XCTAssertEqual(run.calls.count, 2, "the two ends after the snapshot, not the snapshot's end")
        guard case .warning? = after.shown(later) else { return XCTFail("a later end turned into Not checked") }
        XCTAssertTrue(after.holds(later))
        XCTAssertEqual(after.shown(old), .quiet(JobGitCheck.notChecked(91_030)))
    }

    func testGitCheckGateOpensNothingForAHeldJob() throws {
        let checks = try gitChecks()
        let job = endedJob(91_033, path: "/work/sample")
        XCTAssertEqual(JobGitCheck.heldJob(job, checks: checks), job.id, "pending: held")
        checks.finish(job, report: JobGitGuard.Report(complete: true, checked: 1,
                                                      findings: [.init(kind: .hook, path: ".git/hooks/pre-commit", detail: "")]))
        XCTAssertEqual(JobGitCheck.heldJob(job, checks: checks), job.id, "a warning: held")
        checks.look(job)
        XCTAssertNil(JobGitCheck.heldJob(job, checks: checks), "looked: opens")
        XCTAssertNil(JobGitCheck.heldJob(nil, checks: checks))
        XCTAssertNil(JobGitCheck.heldJob(job, checks: nil), "another Mac's chat holds nothing")
        let clean = endedJob(91_034, path: "/work/sample")
        checks.finish(clean, report: JobGitGuard.Report(complete: true, checked: 1, findings: []))
        XCTAssertNil(JobGitCheck.heldJob(clean, checks: checks))
    }

    @MainActor
    func testGitCheckThatDidNotRunIsTriedOnceMore() async throws {
        let checks = try gitChecks()
        let job = endedJob(91_025, path: "/work/sample")
        _ = await runChecks(checks, [job]) { _, _ in nil }
        guard case .warning(let missed)? = checks.shown(job) else { return XCTFail("no warning") }
        XCTAssertTrue(missed.hasPrefix("Kessik could not check"), missed)
        XCTAssertTrue(checks.due(job), "N6: tried again on the next poll")
        let retry = await runChecks(checks, [job]) { _, _ in JobGitGuard.Report(complete: true, checked: 3, findings: []) }
        XCTAssertEqual(retry.calls.count, 1)
        XCTAssertNil(checks.shown(job), "the retry came back clean")
        XCTAssertFalse(checks.due(job))

        let twice = endedJob(91_026, path: "/work/sample")
        _ = await runChecks(checks, [twice]) { _, _ in nil }
        _ = await runChecks(checks, [twice]) { _, _ in nil }
        XCTAssertFalse(checks.due(twice), "one retry, not one for each refresh")
        let third = await runChecks(checks, [twice]) { _, _ in nil }
        XCTAssertEqual(third.calls.count, 0)
        XCTAssertTrue(checks.holds(twice))
    }

    /// Source with comments removed, from the repo.
    private func appSource(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let text = try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
        return text.components(separatedBy: "\n").map { line in
            line.range(of: "//").map { String(line[..<$0.lowerBound]) } ?? line
        }.joined(separator: "\n")
    }

    /// From the start of the member that holds `index` to `index`.
    private func memberPrefix(_ text: String, before index: String.Index) -> String {
        let head = text[..<index]
        let start = ["\n    private func ", "\n    func ", "\n    @ViewBuilder private func "]
            .compactMap { head.range(of: $0, options: .backwards)?.lowerBound }.max() ?? head.startIndex
        return String(text[start..<index])
    }

    private func memberBody(_ signature: String, in text: String) throws -> String {
        let start = try XCTUnwrap(text.range(of: signature), "\(signature) not found")
        let end = try XCTUnwrap(text.range(of: "\n    }\n", range: start.upperBound..<text.endIndex))
        return String(text[start.lowerBound..<end.upperBound])
    }

    /// B2: the pollers call the check, and every chat entry that opens a job's thread, discussion or activity
    /// passes the one hold gate first.
    func testGitCheckCallSitesAndEveryChatEntryPassTheGate() throws {
        let shell = try appSource("Kessik/App/Shell.swift")
        let chat = try appSource("Kessik/Features/Assistant/ChatView.swift")
        XCTAssertTrue(try memberBody("private func loadTaskBadge()", in: shell).contains("checkGit(jobs, mac: mac)"))
        XCTAssertTrue(try memberBody("private func checkGit(_ jobs: [Assistant.Job], mac: Host)", in: shell)
            .contains("JobGitCheck.poll("))
        XCTAssertTrue(try memberBody("private func receiveJobs(", in: chat).contains("checkGit(fresh)"))
        XCTAssertTrue(try memberBody("private func checkGit(_ fresh: [Assistant.Job])", in: chat).contains("JobGitCheck.poll("))
        let gate = try memberBody("private func reviewOpens(", in: chat)
        XCTAssertTrue(gate.contains("guard let held = JobGitCheck.heldJob(job, checks: gitChecks()) else { return true }"), gate)
        XCTAssertTrue(gate.contains("gitHeld = held") && gate.contains("return false"), gate)
        XCTAssertTrue(chat.contains("JobGitCheck(mac: mac, user: user).reporting(TaskRules(mac: mac, user: user).reporting("),
                      "a held line is not drawn done")
        var opens = 0
        for pattern in ["thread = TaskThreadTarget.open(", "taskDiscussion = TaskDiscussion(", "activity = JobActivityTarget("] {
            var from = chat.startIndex
            while let hit = chat.range(of: pattern, range: from..<chat.endIndex) {
                opens += 1
                XCTAssertTrue(memberPrefix(chat, before: hit.lowerBound).contains("reviewOpens("),
                              "\(pattern) opens without the git check gate")
                from = hit.upperBound
            }
        }
        XCTAssertEqual(opens, 4, "openThread, openDiscussion, openJob and openActivity")
    }

    func testGitGuardPassesAnOrdinaryRepo() throws {
        let run = try runGuard(try ordinaryRepo())
        let report = try XCTUnwrap(run.report, run.output)
        XCTAssertTrue(report.complete)
        XCTAssertEqual(report.findings, [], "the root .git, its usual config, .gitmodules and INI or TOML files are not flagged")
        XCTAssertGreaterThanOrEqual(report.checked, 9)
        XCTAssertNil(JobGitGuard.summary(report, folder: "~/Developer/sample"))
    }

    /// Each kind of git metadata a job could leave, planted as inert text in the test's folder, is flagged at its path.
    func testGitGuardFlagsEachKindOfPlantedMetadata() throws {
        let folder = try ordinaryRepo()
        try put("gitdir: ../x\n", "sub/.git", in: folder)
        try put("[core]\n\tfsmonitor = true\n", "x/config", in: folder)
        try put("ref: refs/heads/main\n", "nested/.git/HEAD", in: folder)
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("linked"), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: folder.appendingPathComponent("linked/.git").path, withDestinationPath: "../x")
        try putIndex([("README.md", 0o100644), ("sub", 0o160000), ("src/main.swift", 0o100644)], in: folder)
        try put("\u{FEFF}[Core]hooksPath = hooks\n", "docs/a.cfg", in: folder)
        try put("[includeIf \"gitdir:/\"]\n\tpath = ../x/config\n", "docs/b.cfg", in: folder)
        try put("[include]\n\tpath = x\n", "docs/c.cfg", in: folder)
        try put("[alias]\n\tpager = less\n", "docs/d.cfg", in: folder)
        try put("[section]\n\tfsmonitor = x\n", "docs/e.cfg", in: folder)
        try put("[core]\n\trepositoryformatversion = 0\n\tfsmonitor = true\n", ".git/config", in: folder)
        try put("../x\n", ".git/commondir", in: folder)
        try put("#!/bin/sh\n", ".git/hooks/pre-commit", in: folder)

        let run = try runGuard(folder)
        let report = try XCTUnwrap(run.report, run.output)
        XCTAssertTrue(report.complete)
        let found = Dictionary(report.findings.map { ($0.path, $0) }, uniquingKeysWith: { first, _ in first })
        func expect(_ path: String, _ kind: JobGitGuard.Finding.Kind, _ detail: String? = nil, line: UInt = #line) {
            XCTAssertEqual(found[path]?.kind, kind, path, line: line)
            if let detail { XCTAssertEqual(found[path]?.detail, detail, path, line: line) }
        }
        expect("sub/.git", .gitfile, "gitdir: ../x")
        expect("x/config", .config, "[core] fsmonitor")
        expect("nested/.git", .gitdir)
        expect("linked/.git", .gitsymlink)
        expect("sub", .gitlink)
        expect("docs/a.cfg", .config, "[core] hookspath")
        expect("docs/b.cfg", .config, "[includeif]")
        expect("docs/c.cfg", .config, "[include]")
        expect("docs/d.cfg", .config, "pager")
        expect("docs/e.cfg", .config, "fsmonitor")
        expect(".git/config", .rootconfig, "fsmonitor")
        expect(".git/commondir", .commondir)
        expect(".git/hooks/pre-commit", .hook)
        XCTAssertEqual(report.findings.count, 13, "nothing else: \(report.findings.map(\.path))")
        XCTAssertNil(found["nested/.git/HEAD"], "a nested repo is one finding, not one per file")

        let summary = try XCTUnwrap(JobGitGuard.summary(report, folder: "~/Developer/sample"))
        XCTAssertTrue(summary.hasPrefix("The job left git files in ~/Developer/sample"), summary)
        XCTAssertTrue(summary.contains("- sub/.git: a .git file, which points git at another folder (gitdir: ../x)"), summary)
        XCTAssertTrue(summary.contains("- x/config: a git settings file that can run a command or load another file ([core] fsmonitor)"), summary)
        XCTAssertFalse(summary.contains("true"), "values are not shown")
    }

    /// With the job's start time, a file the job did not touch is not reported; a gitlink with no times still is.
    func testGitGuardSkipsFilesOlderThanTheJob() throws {
        let folder = try ordinaryRepo()
        try put("gitdir: ../x\n", "sub/.git", in: folder)
        try put("[core]\n\tfsmonitor = true\n", "x/config", in: folder)
        try putIndex([("sub", 0o160000)], in: folder)
        let run = try runGuard(folder, since: Date().addingTimeInterval(3600))
        let report = try XCTUnwrap(run.report, run.output)
        XCTAssertEqual(report.findings.map(\.path), ["sub"])
    }

    /// Fix round 1, B-1: the Mac's volume ignores case, so `.GIT` or `.Git` answers git's lookup of `.git`.
    func testGitGuardFlagsCaseFormsOfDotGit() throws {
        let folder = try ordinaryRepo()
        try put("gitdir: ../x\n", "sub/.GIT", in: folder)
        try put("ref: refs/heads/main\n", "sub2/.Git/HEAD", in: folder)
        let run = try runGuard(folder)
        let report = try XCTUnwrap(run.report, run.output)
        XCTAssertTrue(report.complete)
        XCTAssertEqual(Set(report.findings.map { "\($0.kind.rawValue) \($0.path)" }), ["gitfile sub/.GIT", "gitdir sub2/.Git"])
    }

    /// Fix round 1, N1: a job folder whose own `.git` is a file has its git folder elsewhere, which is not read.
    func testGitGuardReportsALinkedWorktreeAsUncheckedOnce() throws {
        let folder = try guardFolder()
        try put("gitdir: /elsewhere/.git/worktrees/a\n", ".git", in: folder)
        try put("x\n", "README.md", in: folder)
        let run = try runGuard(folder)
        let report = try XCTUnwrap(run.report, run.output)
        XCTAssertFalse(report.complete)
        XCTAssertEqual(report.findings.map(\.path), [".git"], "reported once")
    }

    /// Fix round 1, N3: every way the check can stop short reads as incomplete, never as clean.
    func testGitGuardIsIncompleteWhenItStopsShort() throws {
        let missing = try XCTUnwrap(try runGuard(URL(fileURLWithPath: "/nonexistent-\(UUID().uuidString)")).report)
        XCTAssertFalse(missing.complete, "an error")
        let folder = try ordinaryRepo()
        let bytes = try XCTUnwrap(JobGitGuard.parse(try runCommand(JobGitGuard.command(path: folder.path, since: nil, limits: (1, 60)))))
        XCTAssertFalse(bytes.complete, "the read limit")
        let time = try XCTUnwrap(JobGitGuard.parse(try runCommand(JobGitGuard.command(path: folder.path, since: nil, limits: (1 << 28, 0)))))
        XCTAssertFalse(time.complete, "the time limit")
        let full = try XCTUnwrap(JobGitGuard.parse(try runCommand(JobGitGuard.command(path: folder.path, since: nil, limits: (1 << 28, 60)))))
        XCTAssertTrue(full.complete, "the same folder with room")

        let many = try guardFolder()
        for index in 0..<201 { try put("[core]\n\tpager = less\n", "c/\(index).cfg", in: many) }
        let capped = try XCTUnwrap(try runGuard(many).report)
        XCTAssertEqual(capped.findings.count, 200)
        XCTAssertFalse(capped.complete, "more than 200 findings")
    }

    func testGitGuardIsIncompleteWhenAFileOrFolderCannotBeRead() throws {
        let manager = FileManager.default
        for closed in ["secret.cfg", "closed"] {
            let folder = try ordinaryRepo()
            if closed == "closed" { try put("[core]\n", "closed/a.cfg", in: folder) } else { try put("[core]\n", closed, in: folder) }
            let url = folder.appendingPathComponent(closed)
            try manager.setAttributes([.posixPermissions: 0], ofItemAtPath: url.path)
            addTeardownBlock { try? manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path) }
            let report = try XCTUnwrap(try runGuard(folder).report)
            XCTAssertFalse(report.complete, closed)
            XCTAssertEqual(report.findings.map(\.kind), [.unreadable], closed)
        }
    }

    /// Fix round 1, N2: with a start time, any change to the root config is reported (a job's own tools cannot make one).
    func testGitGuardReportsAChangedRootConfig() throws {
        let report = try XCTUnwrap(try runGuard(try ordinaryRepo(), since: Date().addingTimeInterval(-3600)).report)
        XCTAssertTrue(report.complete)
        XCTAssertEqual(report.findings, [JobGitGuard.Finding(kind: .rootconfig, path: ".git/config", detail: "")])
        XCTAssertTrue(JobGitGuard.words(try XCTUnwrap(report.findings.first)).contains("changed during the job"))
    }

    /// Fix round 1, N5: names and the gitfile line reach the owner as one visible line of at most 200 characters.
    func testGitGuardShowsNamesAsOneVisibleLine() throws {
        let folder = try ordinaryRepo()
        try put("gitdir: ../x\u{1B}[2J\u{202E}" + String(repeating: "y", count: 300) + "\n", "we\nird/.git", in: folder)
        let report = try XCTUnwrap(try runGuard(folder).report)
        let finding = try XCTUnwrap(report.findings.first)
        XCTAssertEqual(finding.path, "we?ird/.git")
        XCTAssertTrue(finding.detail.hasPrefix("gitdir: ../x?[2J?yyy"), finding.detail)
        XCTAssertLessThanOrEqual(finding.detail.count, 200)
        XCTAssertTrue(finding.detail.hasSuffix("yyy"), "cut from the middle, so the end stays")
        try put("gitdir: a\u{061C}b\u{2060}c\u{00AD}d\u{2064}e\n", "soft/.git", in: folder)
        let soft = try XCTUnwrap(try runGuard(folder).report?.findings.first { $0.path == "soft/.git" })
        XCTAssertEqual(soft.detail, "gitdir: a?b?c?d?e", "the script hides what Swift hides")
        XCTAssertEqual(JobGitGuard.plain("a\u{061C}b\u{2060}c\u{00AD}d"), "a?b?c?d")
        XCTAssertTrue(JobGitGuard.plain(String(repeating: "a", count: 300) + "/end/.git").hasSuffix("/end/.git"))
        let raw = JobGitGuard.Report(complete: true, checked: 1, findings: [
            JobGitGuard.Finding(kind: .gitfile, path: "a\nb\u{1B}/.git", detail: "x\u{0}\u{2066}" + String(repeating: "z", count: 300))])
        let summary = try XCTUnwrap(JobGitGuard.summary(raw, folder: "~/Developer/sample"))
        let line = try XCTUnwrap(summary.split(separator: "\n").last)
        XCTAssertTrue(line.hasPrefix("- a?b?/.git: "), String(line))
        XCTAssertFalse(summary.unicodeScalars.contains { $0.value == 0x1B || $0.value == 0 || $0.value == 0x2066 })
        XCTAssertEqual(summary.split(separator: "\n").count, 2)
    }

    func testGitGuardCommandQuotesThePathAndReadsOnly() {
        let command = JobGitGuard.command(path: "/Users/me/Developer/it's here", since: Date(timeIntervalSince1970: 1_765_000_000.9))
        XCTAssertTrue(command.hasPrefix("/usr/bin/python3 -I -S -B -c '"))
        XCTAssertTrue(command.hasSuffix(" '/Users/me/Developer/it'\\''s here' 1765000000"), command)
        XCTAssertTrue(JobGitGuard.command(path: "/a", since: nil).hasSuffix(" '/a' 0"))
        for word in ["subprocess", "os.system", "popen", "exec", "spawn", "unlink", "remove", "O_WRONLY", "O_RDWR"] {
            XCTAssertFalse(JobGitGuard.script.contains(word), "the check only reads: \(word)")
        }
        XCTAssertTrue(JobGitGuard.script.contains("O_NOFOLLOW"))
        XCTAssertTrue(JobGitGuard.script.contains("follow_symlinks=False"))
    }

    func testGitGuardSummaryNeverReadsAsCleanWhenItDidNotFinish() throws {
        let missing = try XCTUnwrap(JobGitGuard.summary(nil, folder: "~/Developer/sample"))
        XCTAssertTrue(missing.contains("could not check"), missing)
        XCTAssertTrue(missing.contains("git -c core.fsmonitor=false -c core.hooksPath=/dev/null --no-pager status"), missing)
        XCTAssertNil(JobGitGuard.parse("Traceback (most recent call last):"))
        let partial = try XCTUnwrap(JobGitGuard.parse(#"{"complete": false, "checked": 9940, "findings": []}"#))
        let words = try XCTUnwrap(JobGitGuard.summary(partial, folder: "~/Developer/sample"))
        XCTAssertTrue(words.contains("stopped before it read every file"), words)
        XCTAssertFalse(words.contains("The job left"), "no findings, so no list")
    }

    /// Item 134: the registries are the only hosts, the job is told to keep build output in the repo, and the
    /// per-user temporary folders are closed to reads.
    func testJobSandboxOpensOnlyTheRegistriesAndKeepsBuildsInTheRepo() throws {
        let sandbox = JobStart.sandbox(for: job, home: "/Users/me")
        let network = try XCTUnwrap(sandbox["network"] as? [String: Any])
        let domains = try XCTUnwrap(network["allowedDomains"] as? [String])
        XCTAssertEqual(Set(domains), ["registry.npmjs.org", "pypi.org", "files.pythonhosted.org"])
        XCTAssertFalse(domains.contains { $0.contains("github") || $0.contains("*") }, "no github.com, no wildcard")
        XCTAssertEqual(network["strictAllowlist"] as? Bool, true)
        let filesystem = try XCTUnwrap(sandbox["filesystem"] as? [String: Any])
        XCTAssertTrue((filesystem["denyRead"] as? [String] ?? []).contains("/private/var/folders"))
        XCTAssertFalse((filesystem["allowRead"] as? [String] ?? []).contains { $0.hasPrefix("~/Library") },
                       "no toolchain folder under ~/Library is reopened")
        XCTAssertNil(filesystem["allowWrite"])
        let text = JobStart.instructions
        XCTAssertTrue(text.contains("xcodebuild -derivedDataPath .build/DerivedData"))
        XCTAssertTrue(text.contains("Do not run simulator tests"))
        XCTAssertTrue(text.contains("--use-deprecated=legacy-certs"))
        XCTAssertFalse(text.contains("github") || text.contains("/Users/"))
    }

    func testJobSandboxOpensOnlyTheJobFolder() throws {
        var other = job; other.path = "/Users/me/Projects/my app"
        let sandbox = JobStart.sandbox(for: other, home: "/Users/me")
        let allow = (sandbox["filesystem"] as? [String: Any])?["allowRead"] as? [String]
        XCTAssertEqual(allow?.first, "~/Projects/my app")
        for path in ["/Users/me/Developer/*", "/Users/me/Developer/a?b", "/Users/me/Developer/[ab]", "/Users/me/Developer/{a,b}",
                     "/Users/me/Developer/a]b", "/Users/me/Developer/a}b", #"/Users/me/Developer/a\b"#] {
            var bad = job; bad.path = path
            JobStart.remember(repos: [path], home: "/Users/me")   // refused even when listed
            XCTAssertThrowsError(try JobStart.claudeArguments(for: bad, home: "/Users/me"), path)
        }
    }

    func testJobFolderMustBeOneListedProjectFolder() throws {
        // Folders that would open far more than one project as `allowRead` (second Deep review, B3). Each is refused
        // even when the repo list names it, so the shape check stands alone.
        for path in ["/Users/me/Library", "/Users/me/Library/Messages", "/Users/me/Documents", "/Users/me/Developer",
                     "/Users/me/Developer/org/library", "/Users/me/Developer/org/Library",
                     "/Users/me/Developer/library", "/Users/me/Projects", "/Users/me/Projects/a/b", "/Users/me/Developer/a/b/c"] {
            var bad = job; bad.path = path
            JobStart.remember(repos: [path], home: "/Users/me")
            XCTAssertThrowsError(try JobStart.claudeArguments(for: bad, home: "/Users/me"), path)
        }
        // `~/Developer/<org>` has the shape of `~/Developer/<repo>`, so the repo list refuses it: it lists the org's repos, not the org.
        var org = job; org.path = "/Users/me/Developer/org"
        JobStart.remember(repos: ["/Users/me/Developer/org/app", "/Users/me/Developer/org/library"], home: "/Users/me")
        XCTAssertThrowsError(try JobStart.claudeArguments(for: org, home: "/Users/me"))
        // Real project shapes are accepted when the repo list names them, and refused when it does not.
        for path in ["/Users/me/Developer/org/app", "/Users/me/Developer/app", "/Users/me/Projects/app"] {
            var good = job; good.path = path
            JobStart.remember(repos: [path], home: "/Users/me")
            XCTAssertNoThrow(try JobStart.claudeArguments(for: good, home: "/Users/me"), path)
            JobStart.remember(repos: [], home: "/Users/me")
            XCTAssertThrowsError(try JobStart.claudeArguments(for: good, home: "/Users/me"), "not listed: \(path)")
        }
        // `parseRepos` fills the list.
        _ = JobStart.parseRepos("/Users/me\n/Users/me/Developer/org/app\n")
        XCTAssertEqual(JobStart.knownRepos(home: "/Users/me"), ["/Users/me/Developer/org/app"])
    }

    /// MC (item 134): the repo list is kept per home folder, so one Mac's list never admits a folder on another.
    func testRepoListsAreKeptPerHomeFolder() throws {
        JobStart.remember(repos: ["/Users/me/Developer/org/app"], home: "/Users/me")
        JobStart.remember(repos: ["/Users/other/Developer/org/tool"], home: "/Users/other")
        var mine = job; mine.path = "/Users/me/Developer/org/app"
        var theirs = job; theirs.path = "/Users/other/Developer/org/tool"
        XCTAssertNoThrow(try JobStart.claudeArguments(for: mine, home: "/Users/me"))
        XCTAssertNoThrow(try JobStart.claudeArguments(for: theirs, home: "/Users/other"))
        var crossed = job; crossed.path = "/Users/other/Developer/org/app"
        XCTAssertThrowsError(try JobStart.claudeArguments(for: crossed, home: "/Users/other"), "listed for the other home only")
        crossed.path = "/Users/me/Developer/org/tool"
        XCTAssertThrowsError(try JobStart.claudeArguments(for: crossed, home: "/Users/me"), "listed for the other home only")
        // A new list for one home leaves the other as it was.
        _ = JobStart.parseRepos("/Users/other\n/Users/other/Developer/org/new\n")
        XCTAssertEqual(JobStart.knownRepos(home: "/Users/me"), ["/Users/me/Developer/org/app"])
        XCTAssertEqual(JobStart.knownRepos(home: "/Users/other"), ["/Users/other/Developer/org/new"])
        XCTAssertThrowsError(try JobStart.claudeArguments(for: theirs, home: "/Users/other"))
    }

    /// N9 (item 134): the empty-part check was dead, because a path with an empty part is not in standard form.
    func testAJobFolderWithAnEmptyPartIsRefused() {
        for path in ["/Users/me/Developer//app", "/Users/me/Developer/app/", "/Users/me/Projects//app"] {
            var bad = job; bad.path = path
            JobStart.remember(repos: [path], home: "/Users/me")
            XCTAssertThrowsError(try JobStart.claudeArguments(for: bad, home: "/Users/me"), path)
        }
    }

    /// N8 (item 134): a symlinked repo or org folder is not listed, and a repo inside a listed repo is dropped.
    func testReposSkipLinksAndNestedRepos() {
        XCTAssertTrue(JobStart.reposCommand.contains(#"[ ! -L "$p" ] && [ ! -L "${p%/*}" ] && echo "$p""#))
        let out = "/Users/me\n/Users/me/Developer/org/app\n/Users/me/Developer/outer\n/Users/me/Developer/outer/inner\n"
            + "/Users/me/Developer/outer-two\n"
        let parsed = JobStart.parseRepos(out)
        XCTAssertEqual(parsed?.repos.compactMap { $0["path"] },
                       ["/Users/me/Developer/org/app", "/Users/me/Developer/outer", "/Users/me/Developer/outer-two"],
                       "outer/inner sits inside outer; outer-two only shares the prefix")
    }

    /// N7 (item 134): a job starts only when its folder holds `.git` and is not a symlink, checked before
    /// `tmux new-session`, which would run the job in the home folder for a missing folder.
    func testAJobStartsOnlyInARepoThatIsThere() throws {
        let args = try JobStart.claudeArguments(for: job, home: "/Users/me")
        let script = Tmux.startDetachedScript(name: job.session, path: job.path, claudeArguments: args)
        let parent = (job.path as NSString).deletingLastPathComponent
        let check = try XCTUnwrap(script.range(of: "[ -e '\(job.path)/.git' ] && [ ! -L '\(job.path)' ] && [ ! -L '\(parent)' ] || "
            + "{ echo \(Tmux.noRepoMarker); exit 0; }\ntmux new-session"))
        let existing = try XCTUnwrap(script.range(of: "if tmux has-session"))
        XCTAssertLessThan(existing.lowerBound, check.lowerBound, "a running job is left as it is")
        XCTAssertNil(Tmux.parseStart(Tmux.noRepoMarker + "\n"), "no answer, so the job is not started")
        // Plain sessions and resumes keep their start as it was.
        XCTAssertFalse(Tmux.startDetachedScript(name: "app", path: "/Users/me/app").contains(Tmux.noRepoMarker))
        XCTAssertFalse(Tmux.startDetachedScript(name: "app", path: "/Users/me/app", claudeArguments: ["--resume", "x"])
            .contains(Tmux.noRepoMarker))
    }

    func testJobChecksRejectBadFields() {
        var bad = job; bad.model = "gpt"
        XCTAssertThrowsError(try JobStart.claudeArguments(for: bad, home: "/Users/me"))
        bad = job; bad.session = "job-13"
        XCTAssertThrowsError(try JobStart.claudeArguments(for: bad, home: "/Users/me"))
        bad = job; bad.path = "/Users/me/../other/repo"
        XCTAssertThrowsError(try JobStart.claudeArguments(for: bad, home: "/Users/me"))
        bad = job; bad.path = "/etc"
        XCTAssertThrowsError(try JobStart.claudeArguments(for: bad, home: "/Users/me"))
        XCTAssertThrowsError(try JobStart.claudeArguments(for: job, home: ""))
        for start in ["--settings={}", "  /delegate", "!rm -rf ~", "-p hi"] {
            bad = job; bad.task = start
            XCTAssertThrowsError(try JobStart.claudeArguments(for: bad, home: "/Users/me"), start)
        }
    }

    func testJobStartQuotesTheTask() {
        var risky = job; risky.task = "Fix it'; rm -rf ~; echo '"
        let args = try! JobStart.claudeArguments(for: risky, home: "/Users/me")
        let script = Tmux.startDetachedScript(name: risky.session, path: risky.path, claudeArguments: args)
        XCTAssertTrue(script.contains(#"claude --remote-control 'job-12' '--model' 'opus' '--settings'"#))
        XCTAssertTrue(script.contains(#"'--' 'Fix it'"#))
        XCTAssertTrue(script.contains(#"'Fix it'\''; rm -rf ~; echo '\'''"#))
    }

    func testDefaultStartIsUnchanged() {
        XCTAssertTrue(Tmux.startDetachedScript(name: "app", path: "/Users/me/app").contains("claude --remote-control 'app'\n"))
    }

    func testReposParseKeepsHomeAndDropsDuplicates() {
        let out = "/Users/me\n/Users/me/Developer/zach-short/kessik\n/Users/me/Developer/old/kessik\n/Users/me/Developer/x/bad name\n/tmp/evil\n"
        let parsed = JobStart.parseRepos(out)
        XCTAssertEqual(parsed?.home, "/Users/me")
        XCTAssertEqual(parsed?.repos.map { $0["name"] }, ["kessik"])
    }

    func testAssistantTabIsHiddenUntilTurnedOn() {
        XCTAssertFalse(AppTab.visible(assistant: false).contains(.assistant))
        XCTAssertEqual(AppTab.visible(assistant: true), [.sessions, .assistant, .settings])
    }

    func testJobLookMapsEveryStatusTheMacSends() {
        let cases: [(String, JobLook.Stage, String)] = [
            ("proposed", .needsOK, "Ready to start"), ("approved", .starting, "Starting"), ("started", .working, "Working"),
            ("waiting", .waiting, "Needs you"), ("finished", .done, "Done"), ("failed", .failed, "Could not start"),
            ("rejected", .declined, "Declined"),
        ]
        for (status, stage, word) in cases {
            let look = JobLook(status: status)
            XCTAssertEqual(look.stage, stage, status)
            XCTAssertEqual(look.word, word, status)
        }
    }

    func testJobBarShowsOnlyWhatTheAppKnows() {
        XCTAssertEqual(JobLook(status: "approved").current, 0)
        XCTAssertEqual(JobLook(status: "started").current, 1)
        XCTAssertEqual(JobLook(status: "waiting").current, 1)
        XCTAssertNil(JobLook(status: "finished").current)
        let working = JobLook(status: "started")
        XCTAssertEqual(working.partColor(0), JobLook.passed)
        XCTAssertEqual(working.partColor(1), JobLook.working)
        XCTAssertEqual(working.partColor(2), JobLook.track)
        let done = JobLook(status: "finished")
        XCTAssertTrue((0..<JobLook.parts).allSatisfy { done.partColor($0) == JobLook.passed })
    }

    func testRepoLookIsStableAndPicksAFittingIcon() {
        XCTAssertEqual(RepoLook(repo: "kessik"), RepoLook(repo: "kessik"))
        XCTAssertEqual(RepoLook(repo: "kessik").symbol, "iphone")
        XCTAssertEqual(RepoLook(repo: "home-server").symbol, "server.rack")
        XCTAssertEqual(RepoLook(repo: "kessik-test").symbol, "flask")
        XCTAssertEqual(RepoLook(repo: "notes").symbol, "folder")
        XCTAssertTrue(RepoLook.palette.contains(RepoLook(repo: "anything").color))
    }

    func testCapabilitiesReplyDecodesAndKeepsTheLinesAsReceived() throws {
        let json = """
        {"ok": true, "line": "Fixed sentence.", "tier": "own", "policy": "missing", "drift": 0,
         "proactive": {"brief": true, "suggestions": false, "profile": true},
         "capabilities": [
          {"id": "mail", "title": "Mail", "line": "Reads your mail.", "state": "available",
           "accounts": [{"id": "a", "name": "Work"}],
           "actions": [{"action": "draft", "kind": null, "floor": null, "level": "shadow", "note": "n"},
                       {"action": "release", "kind": "release", "floor": 3, "level": 3, "note": ""},
                       {"action": "read", "kind": null, "floor": null, "level": null, "note": "no approval needed"}],
           "source": ["x.py:1"], "drift": []},
          {"id": "payments", "title": "Payments", "line": "Cannot spend money.", "state": "not built yet",
           "accounts": [], "actions": [], "source": [], "drift": []}]}
        """
        let table = try Assistant.decoder().decode(Assistant.Capabilities.self, from: Data(json.utf8))
        XCTAssertEqual(table.capabilities.count, 2)
        XCTAssertEqual(table.capabilities[0].actions[0].level, .word("shadow"))
        XCTAssertEqual(table.capabilities[0].actions[1].level, .number(3))
        XCTAssertNil(table.capabilities[0].actions[2].level)
        XCTAssertFalse(table.capabilities[1].isBuilt)
        XCTAssertEqual(table.proactive["suggestions"], false)
        let line = try AssistantRequest.line("proactive-set", payload: ["kind": "brief", "on": false])
        XCTAssertTrue(line.hasPrefix("proactive-set "))
        XCTAssertNoThrow(try AssistantRequest.line("capabilities"))
    }

    func testCapabilitiesPageAlwaysShowsTheConnectionSentence() {
        XCTAssertEqual(CapabilitiesView.connectionText(.connected), "The Mac answers.")
        XCTAssertEqual(CapabilitiesView.connectionText(.needsLogin), ConnectionStatus.needsLogin.sentence)
        XCTAssertEqual(CapabilitiesView.connectionText(.macNotAnswering), ConnectionStatus.macNotAnswering.sentence)
    }

    func testOneOddLevelShowsUnknownAndDoesNotFailThePage() throws {
        let json = """
        {"action": "a", "kind": null, "floor": null, "level": 2.5, "note": ""}
        """
        let odd = try Assistant.decoder().decode(Assistant.Capability.Action.self, from: Data(json.utf8))
        XCTAssertEqual(odd.level, .unknown)
        let flag = try Assistant.decoder().decode(Assistant.Capability.Action.self,
            from: Data(#"{"action": "b", "kind": null, "floor": null, "level": true, "note": "n"}"#.utf8))
        XCTAssertEqual(flag.level, .unknown)
    }

    // MARK: A job that waits for a permission answer (item 122)

    /// The pane of a job at a Bash permission prompt, as Claude Code 2.1 draws it on a narrow
    /// screen: the hint is lower case and the command wraps inside its box.
    static let waitingPane = """
     ▝▝   ▝▝   ~/Developer/sandbox/kessik-test

    ❯ In the kessik-test repo, append the line "hello
      from a job" to the end of README.md.

    ────────────────────────────────────────────────────
     Bash command
     Append line to README.md and show result
    ╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌
     │ printf 'hello from a job\\n' >> README.md && tail
     │  -n 3 README.md && git status --short
    ╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌
     Do you want to proceed?
     ❯ 1. Yes
       2. Yes, and always allow access to /Users/me/Dev
          eloper/sandbox/kessik-test from this project
       3. No

     tab to amend · esc to cancel
    """

    func testAWaitingPaneGivesWhatTheJobAsks() throws {
        let ask = try XCTUnwrap(JobAsk(screen: Self.waitingPane))
        XCTAssertEqual(ask.command, #"printf 'hello from a job\n' >> README.md && tail -n 3 README.md && git status --short"#)
        XCTAssertEqual(ask.question, "Do you want to proceed?")
        XCTAssertEqual(ask.lines, ["Bash command", "Append line to README.md and show result", ask.command!, "Do you want to proceed?"])
        XCTAssertEqual(ask.summary, "run \(ask.command!)?")
        // A pane with no menu asks nothing; a working pane with "esc to interrupt" is no menu either.
        XCTAssertNil(JobAsk(screen: "❯ 1. one\n  2. two\n\n esc to interrupt"))
        XCTAssertNil(JobAsk(screen: ""))
        XCTAssertTrue(JobFollow.paneCommand(session: "job-6").contains("capture-pane -p -J -t '=job-6:'"))
    }

    @MainActor
    func testANeedsEventShowsTheWaitingState() {
        // The Mac turns a `needs` event into status "waiting", and leaves "needs" as the last event.
        let started = Assistant.Card(id: 6, repo: "kessik-test", path: "/tmp/repo", tier: "Light", task: "Append a line",
                                     warnings: [], status: "started", lastEvent: "working")
        var waiting = started
        waiting.status = "waiting"
        waiting.lastEvent = "needs"
        // The follow loop's read replaces the card the chat holds, and only for the same job.
        XCTAssertEqual(JobFollow.current(started, read: waiting).status, "waiting")
        XCTAssertEqual(JobFollow.current(started, read: nil).status, "started")
        var other = waiting
        other.id = 7
        XCTAssertEqual(JobFollow.current(started, read: other).status, "started")
        XCTAssertEqual(JobLook(status: JobFollow.current(started, read: waiting).status).word, "Needs you")
        // The loop runs while the job can change, and stops when it ends.
        XCTAssertTrue(["approved", "started", "waiting"].allSatisfy { JobFollow.follows(status: $0) })
        XCTAssertFalse(["proposed", "finished", "failed", "rejected"].contains { JobFollow.follows(status: $0) })
        // A pane that shows a question makes a working job waiting before the event lands.
        XCTAssertEqual(JobFollow.status("started", asks: true), "waiting")
        XCTAssertEqual(JobFollow.status("started", asks: false), "started")
        XCTAssertEqual(JobFollow.status("finished", asks: true), "finished")

        // The sheet: the state word, never the raw event word, and what the job asks.
        let target = JobActivityTarget(card: started)
        let unknown = JobActivitySheet.activity(target.activity, read: waiting, ask: nil)
        XCTAssertEqual(unknown.look.word, "Needs you")
        XCTAssertEqual(unknown.step, AgentActivity.waitingLine)
        XCTAssertEqual(unknown.session, "job-6")
        let ask = JobAsk(screen: Self.waitingPane)
        let known = JobActivitySheet.activity(target.activity, read: nil, ask: ask)
        XCTAssertEqual(known.look.stage, .waiting)
        XCTAssertEqual(known.step, ask?.lines.joined(separator: "\n"))
        // A working job shows no "working" line; the job goes back to working after the answer.
        let back = JobActivitySheet.activity(target.activity, read: started, ask: nil)
        XCTAssertEqual(back.look.word, "Working")
        XCTAssertNil(back.step)
        for word in AgentActivity.eventWords {
            XCTAssertNil(AgentActivity(status: "started", currentStep: word).step, word)
        }
    }

    func testTheFollowLoopBacksOffAndStopsAfterThreeMisses() {
        let start = Date(timeIntervalSince1970: 1_000_000)
        var schedule = JobFollow.Schedule(now: start)
        XCTAssertEqual(schedule.next(after: .read(changed: false), now: start), 3)
        XCTAssertEqual(schedule.next(after: .failed, now: start), 6)
        XCTAssertEqual(schedule.next(after: .failed, now: start), 12)
        // A good read resets the count of misses.
        XCTAssertEqual(schedule.next(after: .read(changed: false), now: start), 3)
        XCTAssertEqual(schedule.next(after: .failed, now: start), 6)
        XCTAssertEqual(schedule.next(after: .failed, now: start), 12)
        XCTAssertNil(schedule.next(after: .failed, now: start), "the third miss in a row stops the loop")
        // A timeout stops the loop at once, so the shared login is not dropped on every pass.
        var timed = JobFollow.Schedule(now: start)
        XCTAssertNil(timed.next(after: .timedOut, now: start))
        XCTAssertEqual(JobFollow.outcome(of: TimedOut()), .timedOut)
        XCTAssertEqual(JobFollow.outcome(of: ConnectionLost()), .failed)
    }

    func testTheFollowLoopStopsAfterThirtyQuietMinutes() {
        let start = Date(timeIntervalSince1970: 1_000_000)
        var schedule = JobFollow.Schedule(now: start)
        XCTAssertEqual(schedule.next(after: .read(changed: false), now: start.addingTimeInterval(29 * 60)), 3)
        // A change of status starts the 30 minutes again.
        XCTAssertEqual(schedule.next(after: .read(changed: true), now: start.addingTimeInterval(29 * 60)), 3)
        XCTAssertEqual(schedule.next(after: .read(changed: false), now: start.addingTimeInterval(58 * 60)), 3)
        XCTAssertNil(schedule.next(after: .read(changed: false), now: start.addingTimeInterval(59 * 60)))
    }

    @MainActor
    func testOneFollowLoopPerJob() {
        let followers = JobFollowers()
        XCTAssertTrue(followers.cardFollows(6))
        followers.sheetOpened(6)
        XCTAssertFalse(followers.cardFollows(6), "the card pauses while the sheet of its job follows it")
        XCTAssertTrue(followers.cardFollows(7), "another job's card goes on")
        followers.sheetClosed(6)
        XCTAssertTrue(followers.cardFollows(6))
    }

    func testTheAskTextIsCappedAtThreeHundredCharacters() throws {
        XCTAssertEqual(JobFollow.capped("short"), "short")
        let exact = String(repeating: "a", count: 300)
        XCTAssertEqual(JobFollow.capped(exact), exact)
        let long = JobFollow.capped(String(repeating: "b", count: 900))
        XCTAssertEqual(long.count, 300)
        XCTAssertTrue(long.hasSuffix("…"))
        let pane = Self.waitingPane.replacingOccurrences(of: "git status --short",
                                                         with: String(repeating: "x ", count: 400))
        let ask = try XCTUnwrap(JobAsk(screen: pane))
        XCTAssertLessThanOrEqual(ask.summary.count, 300)
        XCTAssertLessThanOrEqual(ask.text.count, 300)
        XCTAssertTrue(ask.summary.hasSuffix("…"))
        let step = AgentActivity(status: "waiting", question: String(repeating: "c", count: 500)).step
        XCTAssertEqual(step?.count, 300)
    }

    func testJobHooksReportWaitingAndWorkingAgain() throws {
        let args = try JobStart.claudeArguments(for: job, home: "/Users/me")
        let settings = try JSONSerialization.jsonObject(with: Data(args[3].utf8)) as? [String: Any]
        let hooks = settings?["hooks"] as? [String: Any]
        let notification = hooks?["Notification"] as? [[String: Any]] ?? []
        XCTAssertEqual(notification.first?["matcher"] as? String, "permission_prompt")
        XCTAssertTrue(args[3].contains("job-event 12 needs"))
        // After the answer the tool runs, and a tool that ran reports working.
        let post = hooks?["PostToolUse"] as? [[String: Any]] ?? []
        let working = post.filter { $0["matcher"] == nil }
        XCTAssertEqual(working.count, 1)
        let command = (working.first?["hooks"] as? [[String: Any]])?.first?["command"] as? String
        XCTAssertEqual(command, "/Users/Shared/home-agent/bin/job-event 12 working")
    }
}

/// Item 110: the Chat tab is one chat, and the drawer lists the chats.
@MainActor
final class ChatTabTests: XCTestCase {
    private let macA = UUID()
    private let macB = UUID()

    private func conv(_ id: Int, _ title: String, _ updated: String) -> Assistant.Conversation {
        Assistant.Conversation(id: id, title: title, updatedAt: updated)
    }

    func testTheRootIsAChatAndTheFirstLoadOpensTheNewest() {
        var state = ChatTabState(mac: macA)
        XCTAssertNil(state.shown.convID)
        XCTAssertTrue(state.path.isEmpty)
        state.openNewest([conv(1, "Old", "2026-12-01T10:00:00Z"), conv(2, "New", "2026-12-09T10:00:00Z")], mac: macA)
        XCTAssertEqual(state.shown.convID, 2)
        // A later load never swaps the chat on screen.
        let instance = state.shown.instance
        state.openNewest([conv(3, "Newer", "2026-12-10T10:00:00Z")], mac: macA)
        XCTAssertEqual(state.shown.instance, instance)
    }

    func testNoChatsKeepsTheEmptyChat() {
        var state = ChatTabState(mac: nil)
        state.openNewest([], mac: nil)
        XCTAssertNil(state.shown.convID)
    }

    func testAChoiceOrASendBeforeTheFirstLoadIsKept() {
        var state = ChatTabState(mac: macA)
        let instance = state.aimSend(activeMac: macA)
        state.openNewest([conv(2, "New", "2026-12-09T10:00:00Z")], mac: macA)
        XCTAssertEqual(state.shown.instance, instance)
        XCTAssertNil(state.shown.convID)
    }

    /// A send from the Tasks or Work tab lands in the chat on screen, and a page pushed over the
    /// chat closes, so the chat that takes it is the chat the person sees.
    func testASendFromAnotherTabLandsInTheShownChat() {
        let outbox = ChatOutbox()
        var state = ChatTabState(mac: macA)
        state.open(conv: 5, mac: macA)
        state.path = [.deleted]
        let shown = state.shown.instance
        outbox.submit("hello")
        outbox.route(to: state.aimSend(activeMac: macA))
        XCTAssertTrue(state.path.isEmpty)
        XCTAssertEqual(state.shown.instance, shown)
        XCTAssertNil(outbox.take(for: UUID()))
        XCTAssertEqual(outbox.take(for: shown), "hello")
    }

    func testASendAfterAMacChangeGoesToANewChatOnScreen() {
        var state = ChatTabState(mac: macA)
        state.open(conv: 5, mac: macA)
        let instance = state.aimSend(activeMac: macB)
        XCTAssertEqual(state.shown.instance, instance)
        XCTAssertNil(state.shown.convID)
        XCTAssertEqual(state.shown.mac, macB)
    }

    func testDeletingTheShownChatShowsANewChat() {
        var state = ChatTabState(mac: macA)
        state.open(conv: 5, mac: macA)
        let old = state.shown.instance
        state.removed([4], mac: macA)
        XCTAssertEqual(state.shown.instance, old)
        state.removed([4, 5], mac: macA)
        XCTAssertNil(state.shown.convID)
        XCTAssertNotEqual(state.shown.instance, old)
        // The next send goes to the new chat on screen.
        XCTAssertEqual(state.aimSend(activeMac: macA), state.shown.instance)
    }

    func testANewChatKeepsItsScreenWhenItGetsAnID() {
        var state = ChatTabState(mac: macA)
        let instance = state.shown.instance
        state.adopt(conv: 9, for: UUID())
        XCTAssertNil(state.shown.convID)
        state.adopt(conv: 9, for: instance)
        XCTAssertEqual(state.shown.convID, 9)
        XCTAssertEqual(state.shown.instance, instance)
        // Opening the chat on screen from the drawer keeps its screen.
        state.open(conv: 9, mac: macA)
        XCTAssertEqual(state.shown.instance, instance)
    }

    func testTheDrawerListsTheChatsNewestFirstAndSearchesTitles() {
        let convs = [conv(1, "Oil change", "2026-12-01T10:00:00Z"), conv(2, "Calendar", "2026-12-09T10:00:00Z"),
                     conv(3, "", "2026-12-05T10:00:00Z")]
        XCTAssertEqual(ChatList.recents(convs, query: "").map(\.id), [2, 3, 1])
        XCTAssertEqual(ChatList.recents(convs, query: " oil ").map(\.id), [1])
        XCTAssertEqual(ChatList.recents(convs, query: "chat").map(\.id), [3])
        XCTAssertTrue(ChatList.recents(convs, query: "nothing").isEmpty)
    }

    func testTheDrawerMarksWritingAndUnreadChats() {
        let c = conv(1, "A", "2026-12-09T10:00:00Z")
        let before = Assistant.date("2026-12-01T10:00:00Z")!
        let after = Assistant.date("2026-12-09T10:00:05Z")!
        XCTAssertEqual(ChatList.mark(for: c, writing: [1], seen: [:], shown: 1), .writing)
        // A first install has no record, so no dots.
        XCTAssertEqual(ChatList.mark(for: c, writing: [], seen: [:], shown: nil), .none)
        // Seen after its last change (as after a send or a reply on screen): no dot.
        XCTAssertEqual(ChatList.mark(for: c, writing: [], seen: [1: after], shown: nil), .none)
        XCTAssertEqual(ChatList.mark(for: c, writing: [], seen: [1: before], shown: nil), .unread)
        XCTAssertEqual(ChatList.mark(for: c, writing: [], seen: [2: before], shown: nil), .unread)
        // The chat on screen is never unread.
        XCTAssertEqual(ChatList.mark(for: c, writing: [], seen: [1: before], shown: 1), .none)
    }

    /// Audit fix: a delete moves the screen before the Mac answers, so no send can aim at a chat
    /// being deleted, and the drawer cannot open it again in that time.
    func testNoSendCanAimAtAChatBeingDeleted() {
        var state = ChatTabState(mac: macA)
        state.open(conv: 5, mac: macA)
        let old = state.shown.instance
        state.beginDelete([5], mac: macA)
        XCTAssertNotEqual(state.shown.instance, old)
        XCTAssertNil(state.shown.convID)
        let aimed = state.aimSend(activeMac: macA)
        XCTAssertNotEqual(aimed, old)
        XCTAssertEqual(aimed, state.shown.instance)
        state.open(conv: 5, mac: macA)
        XCTAssertNil(state.shown.convID)
        state.openNewest([conv(5, "Being deleted", "2026-12-10T10:00:00Z")], mac: macA)
        XCTAssertNil(state.shown.convID)
        // Once the Mac answered, the chat can be opened again (after an Undo, say).
        state.endDelete([5])
        state.open(conv: 5, mac: macA)
        XCTAssertEqual(state.shown.convID, 5)
    }

    /// Audit fix: seen is kept per Mac, and a chat noted on screen shows no dot for its own change.
    func testSeenIsKeptPerMac() throws {
        let suite = "row110-seen-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let list = ChatList(defaults: defaults)
        let seenTime = Assistant.date("2026-12-09T10:00:05Z")!
        list.noteSeen(conv: 1, mac: macA, at: seenTime)
        XCTAssertEqual(list.seen(for: macA), [1: seenTime])
        XCTAssertTrue(list.seen(for: macB).isEmpty)
        // A new list reads the same record back.
        XCTAssertEqual(ChatList(defaults: defaults).seen(for: macA), [1: seenTime])
    }

    /// The mini answers these from project memory, so the phone runs no project check for them.
    /// Keep this list the same as step "phone" in the mini's eval/project_memory_selftest.py.
    func testAProjectMemoryCommandSkipsTheProjectCheck() {
        for text in ["Remember this for Arcade. Multiplayer comes first, then audio.",
                     "Keep in mind for Arcade: leave the art direction alone.",
                     "Remember for arcade: the shaders don\u{2019}t matter, leave them alone.",
                     "Forget the priorities for Arcade.",
                     "Please forget the art direction limit for arcade.",
                     "What do you remember about Arcade?",
                     "What are my Arcade priorities?",
                     "What\u{2019}s saved for arcade?",
                     "Show me what you remember for Arcade."] {
            XCTAssertTrue(ProjectInspection.memoryCommand(text), text)
        }
        // These can reach the project path on the mini, so the phone still checks the project.
        for text in ["What should we work on in Arcade?",
                     "Remember the Arcade demo is on Friday.",
                     "Forget about the multiplayer bug in Arcade, it is fixed.",
                     "Actually, put audio first for Arcade.",
                     "Remove the greeting from the Arcade README.",
                     "Fix the first crash in Arcade."] {
            XCTAssertFalse(ProjectInspection.memoryCommand(text), text)
        }
    }
}

/// Item 163: what Home recommends first. The expected answers live only here, written from the
/// settled order (HANDOFF 2026-12-15): a waiting question, a due note, live work, an open project
/// item, then a pinned project with nothing found. A pin only breaks ties. Archived, closed and
/// already read work is never a recommendation. Titles are alike on purpose, so a title cannot decide.
final class HomeLeadTests: XCTestCase {
    enum Place: Equatable { case thread, tasks, question, board, empty }
    struct Pick: Equatable { let repo: String; let place: Place }
    struct Scenario {
        let name: String
        var jobs: [Assistant.Job] = []
        var notes: [Assistant.Task] = []
        var boards: [ProjectInspection.OpenItem] = []
        var projects: [String] = []
        var pins: [String] = []
        /// Jobs the owner already opened at their current update.
        var seen: [Int] = []
        let expected: Pick
    }
    struct Score { var irrelevant = 0; var taps = 0; var count = 0 }

    static let now = TaskItem.parse("2026-12-15T18:00:00Z")!
    static func stamp(minutes: Double) -> String {
        ISO8601DateFormatter().string(from: now.addingTimeInterval(-minutes * 60))
    }
    static func day(_ offset: Int) -> String {
        let date = Calendar.current.date(byAdding: .day, value: offset, to: now)!
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
    static func job(_ id: Int, _ repo: String, _ status: String, event: String? = nil, minutes: Double,
                    archived: Bool = false, title: String = "Fix the sync test") -> Assistant.Job {
        let time = stamp(minutes: minutes)
        return Assistant.Job(id: id, session: "job-\(id)", repo: repo, path: "/work/\(repo)", tier: "Default",
                             model: "opus", task: title, status: status, lastEvent: event, updatedAt: time,
                             archivedAt: archived ? time : nil)
    }
    static func note(_ id: Int, _ repo: String, due: String? = nil, done: Bool = false, minutes: Double = 600) -> Assistant.Task {
        Assistant.Task(id: id, title: "Fix the sync tests", repo: repo, due: due, done: done,
                       createdAt: stamp(minutes: minutes), finishedAt: done ? stamp(minutes: 5) : nil)
    }
    static func board(_ repo: String, minutes: Double = 300) -> ProjectInspection.OpenItem {
        .init(repo: repo, title: "Fix the sync test", source: "Open in TODO.md",
              modified: now.addingTimeInterval(-minutes * 60).timeIntervalSince1970)
    }

    /// The same calls Shell makes for Home: the live task, then the other projects without it.
    static func home(_ s: Scenario) throws -> (lead: HomeLead, shown: [Pick]) {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let mac = Host(name: "Fixture", hostname: "example.invalid", username: "owner")
        let rules = TaskRules(mac: mac, user: "agent", defaults: defaults)
        s.pins.forEach(rules.togglePin)
        for id in s.seen {
            let job = try XCTUnwrap(s.jobs.first { $0.id == id })
            TaskSeenStore.markSeen(mac: mac.id, job: id, updatedAt: job.updatedAt, now: now)
        }
        let picked = TideFocus.pick(s.jobs, mac: mac.id, rules: rules, now: now)
        let pins = rules.pins
        let projects = s.projects.sorted { pins.contains($0) && !pins.contains($1) }
        let ranked = HomeSuggestion.ranked(jobs: s.jobs, notes: s.notes, projects: projects, pinned: pins,
                                           boards: s.boards, excluding: picked?.repo, now: now)
        // The live task never comes back in the list; only a due note from its project may.
        if let repo = picked?.repo {
            for row in ranked where row.repo == repo {
                XCTAssertTrue(row.reason.hasSuffix("Due today") || row.reason.hasSuffix("Overdue"),
                              "\(s.name): live task listed again as \(row.reason)")
            }
        }
        let lead = HomeLead.choose(item: picked, suggestions: ranked)
        let shown = (picked.map { [Pick(repo: $0.repo ?? "", place: .thread)] } ?? []) + ranked.map(pick)
        return (lead, shown)
    }

    static func pick(_ s: HomeSuggestion) -> Pick {
        Pick(repo: s.repo, place: s.destination == .tasks ? .tasks : s.destination == .board ? .board : .question)
    }

    static func pick(_ lead: HomeLead) -> Pick {
        switch lead {
        case .task(let item): Pick(repo: item.repo ?? "", place: .thread)
        case .suggestion(let s): pick(s)
        case .none: Pick(repo: "", place: .empty)
        }
    }

    /// One tap when the first choice is right, two when the owner must look past it on Home,
    /// three when Home does not show it (All tasks, the project, the item).
    static func score(_ first: Pick, shown: [Pick], expected: [Pick], into total: inout Score) {
        total.count += 1
        if expected.contains(first) { total.taps += 1; return }
        total.irrelevant += 1
        total.taps += shown.contains(where: expected.contains) ? 2 : 3
    }

    /// A plausible failure: the newest record wins, whatever it asks of the owner.
    static func newest(_ s: Scenario) -> Pick {
        var options = [(Date, Pick)]()
        for job in s.jobs where job.archivedAt == nil && TaskItem(job: job) != nil {
            options.append((TaskItem.parse(job.updatedAt)!, Pick(repo: job.repo, place: .thread)))
        }
        for note in s.notes where !note.done {
            options.append((TaskItem.parse(note.createdAt)!, Pick(repo: note.repo ?? "", place: .tasks)))
        }
        for board in s.boards { options.append((Date(timeIntervalSince1970: board.modified), Pick(repo: board.repo, place: .board))) }
        return options.max { $0.0 < $1.0 }?.1 ?? Pick(repo: "", place: .empty)
    }

    static var frozen: [Scenario] {
        [
            Scenario(name: "success, older waiting question, archived newest",
                     jobs: [job(1, "alpha", "finished", minutes: 10), job(2, "beta", "waiting", minutes: 4320),
                            job(3, "gamma", "waiting", minutes: 1, archived: true)],
                     expected: Pick(repo: "beta", place: .thread)),
            Scenario(name: "success, older overdue note, archived newest",
                     jobs: [job(1, "alpha", "finished", minutes: 10), job(3, "gamma", "waiting", minutes: 1, archived: true)],
                     notes: [note(1, "beta", due: day(-3), minutes: 7000)],
                     expected: Pick(repo: "beta", place: .tasks)),
            Scenario(name: "fresh work in progress, note due today",
                     jobs: [job(1, "alpha", "started", minutes: 5)], notes: [note(1, "beta", due: day(0))],
                     expected: Pick(repo: "beta", place: .tasks)),
            Scenario(name: "pinned work in progress, overdue note",
                     jobs: [job(1, "alpha", "started", minutes: 5)], notes: [note(1, "beta", due: day(-1))],
                     projects: ["alpha", "beta"], pins: ["alpha"], expected: Pick(repo: "beta", place: .tasks)),
            Scenario(name: "read success, open board item",
                     jobs: [job(1, "alpha", "finished", minutes: 30)], boards: [board("beta")],
                     projects: ["alpha", "beta"], seen: [1], expected: Pick(repo: "beta", place: .board)),
            Scenario(name: "recent failure, newer work in progress",
                     jobs: [job(1, "alpha", "failed", minutes: 120), job(2, "beta", "started", minutes: 1)],
                     expected: Pick(repo: "alpha", place: .thread)),
            Scenario(name: "closed overdue note, open board item",
                     notes: [note(1, "alpha", due: day(-1), done: true)], boards: [board("beta")],
                     projects: ["alpha", "beta"], expected: Pick(repo: "beta", place: .board)),
            Scenario(name: "pinned empty project, open note",
                     notes: [note(1, "beta")], projects: ["alpha", "beta"], pins: ["alpha"],
                     expected: Pick(repo: "beta", place: .tasks)),
            Scenario(name: "two open board items, one pinned",
                     boards: [board("alpha", minutes: 1), board("beta", minutes: 900)], projects: ["alpha", "beta"],
                     pins: ["beta"], expected: Pick(repo: "beta", place: .board)),
            Scenario(name: "no work", expected: Pick(repo: "", place: .empty)),
            Scenario(name: "only a pinned project", projects: ["alpha"], pins: ["alpha"],
                     expected: Pick(repo: "alpha", place: .question)),
            Scenario(name: "note due tomorrow, recent worker reply",
                     jobs: [job(1, "beta", "waiting", event: "stop", minutes: 60)], notes: [note(1, "alpha", due: day(1))],
                     expected: Pick(repo: "beta", place: .thread)),
            Scenario(name: "work in progress and an overdue note in the same project",
                     jobs: [job(1, "alpha", "started", minutes: 2)], notes: [note(1, "alpha", due: day(-2))],
                     expected: Pick(repo: "alpha", place: .tasks)),
            Scenario(name: "read failure, open board item",
                     jobs: [job(1, "alpha", "failed", minutes: 180)], boards: [board("beta")],
                     projects: ["alpha", "beta"], seen: [1], expected: Pick(repo: "beta", place: .board)),
            Scenario(name: "old waiting question, newer pinned success",
                     jobs: [job(1, "alpha", "waiting", event: "needs", minutes: 2880), job(2, "beta", "finished", minutes: 3)],
                     projects: ["alpha", "beta"], pins: ["beta"], expected: Pick(repo: "alpha", place: .thread)),
            Scenario(name: "stale failure aged out, open note",
                     jobs: [job(1, "alpha", "failed", minutes: 3000)], notes: [note(1, "beta")],
                     expected: Pick(repo: "beta", place: .tasks)),
        ]
    }

    func testFrozenHomeScenarios() throws {
        let started = Date()
        var home = Score(), recency = Score()
        for s in Self.frozen {
            let result = try Self.home(s)
            let first = Self.pick(result.lead)
            Self.score(first, shown: result.shown, expected: [s.expected], into: &home)
            Self.score(Self.newest(s), shown: result.shown, expected: [s.expected], into: &recency)
            print("HOMESCORE scenario \(first == s.expected ? "hit " : "MISS") \(s.name): got \(first.repo)/\(first.place)")
        }
        print("HOMESCORE frozen home irrelevant=\(home.irrelevant)/\(home.count) taps=\(home.taps) recency irrelevant=\(recency.irrelevant)/\(recency.count) taps=\(recency.taps) ms=\(Int(Date().timeIntervalSince(started) * 1000))")
        // Baseline before item 163: 5 of 16 first choices irrelevant, 22 taps. The one left is the
        // read failure, which needs Shell to pass the Mac to `ranked` (see the next test).
        XCTAssertLessThanOrEqual(home.irrelevant, 1)
        XCTAssertLessThanOrEqual(home.taps, 17)
        XCTAssertGreaterThan(recency.irrelevant, home.irrelevant)
        XCTAssertGreaterThan(recency.taps, home.taps)
    }

    func testAReadResultIsNotSuggestedWhenTheMacIsKnown() throws {
        let failed = Self.job(91, "alpha", "failed", minutes: 180)
        let mac = UUID()
        TaskSeenStore.markSeen(mac: mac, job: failed.id, updatedAt: failed.updatedAt, now: Self.now)
        let boards = [Self.board("beta")]
        let without = HomeSuggestion.ranked(jobs: [failed], notes: [], projects: ["alpha", "beta"], pinned: [],
                                            boards: boards, excluding: nil, now: Self.now)
        XCTAssertEqual(without.first?.repo, "alpha")
        let with = HomeSuggestion.ranked(jobs: [failed], notes: [], projects: ["alpha", "beta"], pinned: [],
                                         boards: boards, excluding: nil, mac: mac, now: Self.now)
        XCTAssertEqual(with.map(\.repo), ["beta"])
    }

    func testTheLiveTaskNeverAppearsInTheList() throws {
        let waiting = Self.job(1, "alpha", "waiting", minutes: 30)
        let jobs = [waiting, Self.job(2, "alpha", "started", minutes: 3), Self.job(3, "alpha", "failed", minutes: 60)]
        let notes = [Self.note(4, "alpha"), Self.note(5, "alpha", due: Self.day(-1))]
        let picked = try XCTUnwrap(TideFocus.pick(jobs, mac: UUID(), now: Self.now))
        XCTAssertEqual(picked.jobID, 1)
        let ranked = HomeSuggestion.ranked(jobs: jobs, notes: notes, projects: ["alpha"], pinned: ["alpha"],
                                           boards: [Self.board("alpha")], excluding: "alpha", now: Self.now)
        XCTAssertEqual(ranked.map(\.reason), ["Pinned · Overdue"])
        XCTAssertEqual(HomeLead.choose(item: picked, suggestions: ranked), .task(picked))
        XCTAssertTrue(HomeSuggestion.ranked(jobs: [waiting], notes: [], projects: [], pinned: [], boards: [],
                                            excluding: "alpha", now: Self.now).isEmpty)
    }

    func testAFailedTaskReadIsNotShownAsAnEmptyList() {
        let failed = HomeLead.missing(connected: true, macError: false, taskReadFailed: true)
        XCTAssertEqual(failed.title, "Your tasks did not load")
        XCTAssertTrue(failed.body.contains("cannot recommend"))
        let empty = HomeLead.missing(connected: true, macError: false, taskReadFailed: false)
        XCTAssertEqual(empty.title, "What is on your mind?")
        XCTAssertNotEqual(failed.title, empty.title)
        XCTAssertEqual(HomeLead.missing(connected: false, macError: false, taskReadFailed: true).title, "Connect your Mac")
    }

    func testHomeSaysWhatIsMissingAndNeverDisplacesAWaitingQuestion() throws {
        let pinnedOnly = HomeSuggestion.ranked(jobs: [], notes: [], projects: ["alpha"], pinned: ["alpha"],
                                               boards: [], excluding: nil, now: Self.now)
        XCTAssertEqual(pinnedOnly.first?.reason, "Pinned · Nothing open found")
        XCTAssertEqual(pinnedOnly.first?.destination, .question)
        XCTAssertEqual(HomeLead.choose(item: nil, suggestions: []), .none)
        let waiting = try XCTUnwrap(TaskItem(job: Self.job(1, "alpha", "waiting", minutes: 9000)))
        let overdue = HomeSuggestion.ranked(jobs: [], notes: [Self.note(2, "beta", due: Self.day(-4))], projects: [],
                                            pinned: [], boards: [], excluding: "alpha", now: Self.now)
        XCTAssertEqual(overdue.first?.reason, "Overdue")
        XCTAssertEqual(HomeLead.choose(item: waiting, suggestions: overdue), .task(waiting))
        let working = try XCTUnwrap(TaskItem(job: Self.job(3, "alpha", "started", minutes: 1)))
        XCTAssertEqual(HomeLead.choose(item: working, suggestions: overdue), .suggestion(overdue[0]))
    }

    // MARK: The stretch: a long mixed history across many projects.

    struct Seeded {
        var state: UInt64
        mutating func next(_ n: Int) -> Int {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Int((state >> 33) % UInt64(n))
        }
    }

    /// The independent answer for a generated history: the set of acceptable first choices.
    static func oracle(_ s: Scenario) -> [Pick] {
        var tiers = [Int: [(Pick, Bool)]]()
        let pins = Set(s.pins)
        func add(_ tier: Int, _ repo: String, _ place: Place) { tiers[tier, default: []].append((Pick(repo: repo, place: place), pins.contains(repo))) }
        for job in s.jobs where job.archivedAt == nil {
            let age = now.timeIntervalSince(TaskItem.parse(job.updatedAt)!)
            let read = s.seen.contains(job.id)
            switch job.status {
            case "waiting" where job.lastEvent != "stop": add(0, job.repo, .thread)
            case "failed" where age < 86400 && !read: add(20, job.repo, .thread)
            case "started", "approved": add(21, job.repo, .thread)
            case "waiting" where age < 86400: add(22, job.repo, .thread)
            case "finished" where !read: add(23, job.repo, .thread)
            default: break
            }
        }
        let today = Calendar.current.startOfDay(for: now)
        for note in s.notes where !note.done {
            let due = note.due.flatMap(TaskItem.day)
            add(due.map { $0 <= today } == true ? 1 : 30, note.repo!, .tasks)
        }
        for board in s.boards where s.projects.contains(board.repo) { add(30, board.repo, .board) }
        for repo in s.projects where pins.contains(repo) { add(40, repo, .question) }
        guard let top = tiers.keys.min(), let options = tiers[top] else { return [Pick(repo: "", place: .empty)] }
        let pinned = options.filter(\.1)
        return (pinned.isEmpty ? options : pinned).map(\.0)
    }

    static func history(seed: UInt64) -> Scenario {
        var r = Seeded(state: seed)
        let repos = (0..<30).map { String(format: "p%02d", $0) }
        var s = Scenario(name: "seed \(seed)", projects: repos, expected: Pick(repo: "", place: .empty))
        let statuses = ["waiting", "waiting", "started", "finished", "failed", "proposed", "rejected"]
        for id in 1...(6 + r.next(40)) {
            let repo = repos[r.next(repos.count)]
            let minutes = Double(1 + r.next(14 * 1440))
            switch r.next(10) {
            case 0...5:
                let status = statuses[r.next(statuses.count)]
                let event = status == "waiting" ? (r.next(2) == 0 ? "stop" : "needs") : nil
                // Most old questions were answered or archived; keep live questions rare.
                let archived = r.next(10) < (status == "waiting" && event == "needs" ? 9 : 3)
                s.jobs.append(job(id, repo, status, event: event, minutes: minutes, archived: archived))
                if (status == "finished" || status == "failed"), r.next(3) == 0 { s.seen.append(id) }
            case 6...8:
                let due: String? = [nil, nil, day(-3), day(0), day(1), day(7)][r.next(6)]
                s.notes.append(note(id, repo, due: due, done: r.next(3) == 0, minutes: minutes))
            default:
                if !s.boards.contains(where: { $0.repo == repo }) { s.boards.append(board(repo, minutes: minutes)) }
            }
        }
        s.pins = [repos[r.next(repos.count)], repos[r.next(repos.count)]]
        return s
    }

    func testLongMixedHistories() throws {
        let started = Date()
        var home = Score(), recency = Score()
        for seed in UInt64(1)...300 {
            let s = Self.history(seed: seed)
            let expected = Self.oracle(s)
            let result = try Self.home(s)
            let before = home.irrelevant
            Self.score(Self.pick(result.lead), shown: result.shown, expected: expected, into: &home)
            if home.irrelevant > before, home.irrelevant <= 6 {
                print("HOMESCORE miss seed \(seed): got \(Self.pick(result.lead)) expected \(expected)")
            }
            Self.score(Self.newest(s), shown: result.shown, expected: expected, into: &recency)
        }
        print("HOMESCORE history home irrelevant=\(home.irrelevant)/\(home.count) taps=\(home.taps) recency irrelevant=\(recency.irrelevant)/\(recency.count) taps=\(recency.taps) ms=\(Int(Date().timeIntervalSince(started) * 1000))")
        // Baseline before item 163: 180 of 300 irrelevant, 484 taps. Stretch target was at most 15;
        // the observed result is 0, so the bound is tightened to catch a regression.
        XCTAssertLessThanOrEqual(home.irrelevant, 2)
        XCTAssertGreaterThan(recency.irrelevant, home.irrelevant)
    }

    /// Seeds not used while the change was made.
    func testUnseenMixedHistories() throws {
        var home = Score(), recency = Score()
        for seed in UInt64(1001)...1300 {
            let s = Self.history(seed: seed)
            let expected = Self.oracle(s)
            let result = try Self.home(s)
            Self.score(Self.pick(result.lead), shown: result.shown, expected: expected, into: &home)
            Self.score(Self.newest(s), shown: result.shown, expected: expected, into: &recency)
        }
        print("HOMESCORE unseen home irrelevant=\(home.irrelevant)/\(home.count) taps=\(home.taps) recency irrelevant=\(recency.irrelevant)/\(recency.count) taps=\(recency.taps)")
        XCTAssertLessThanOrEqual(home.irrelevant, 2)
        XCTAssertGreaterThan(recency.irrelevant, home.irrelevant)
    }
}
