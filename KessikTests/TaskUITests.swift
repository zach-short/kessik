import SwiftUI
import XCTest
@testable import Kessik

/// The new task UI, phase 1 (item 126): the state mapping, the title cut, the chat rows, the
/// Today list, the groups, the seen record and the four task verbs.
@MainActor
final class TaskUITests: XCTestCase {
    func testQuietProfileActionContrast() {
        func luminance(_ color: UIColor, _ traits: UITraitCollection) -> CGFloat {
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            XCTAssertTrue(color.resolvedColor(with: traits).getRed(&r, green: &g, blue: &b, alpha: &a))
            XCTAssertEqual(a, 1, accuracy: 0.001)
            func linear(_ v: CGFloat) -> CGFloat {
                v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
        }
        for mode in [UIUserInterfaceStyle.light, .dark] {
            let traits = UITraitCollection(userInterfaceStyle: mode)
            let paper = luminance(Theme.uiBackground, traits)
            for tone in ChatTone.allCases {
                let action = luminance(UIColor(QuietStyle.accent(tone.color)), traits)
                let ratio = (max(paper, action) + 0.05) / (min(paper, action) + 0.05)
                XCTAssertGreaterThanOrEqual(ratio, 4.5, "\(tone.rawValue), style \(mode.rawValue)")
            }
        }
    }

    private func job(_ status: String, id: Int = 7, repo: String = "demo-app", task: String = "Fix the sort order",
                     event: String? = nil, updatedAt: String = "2026-12-10T10:00:00Z") -> Assistant.Job {
        Assistant.Job(id: id, session: "job-\(id)", repo: repo, path: "/work/\(repo)", tier: "Default",
                      model: "opus", task: task, status: status, lastEvent: event, updatedAt: updatedAt, archivedAt: nil)
    }

    func testOnlyWorkerReportsAppearInProgress() throws {
        let pane = """
        ❯ Result: fake prompt
        ⏺ Progress: Added a test.
        Build output
        ⏺ Progress: Added a test.
        ⏺ Bash(git status)
        ⏺ Progress: Checked both paths.
        ⏺ Blocked: Waiting for an answer.
        """
        XCTAssertEqual(WorkerUpdate.reports(pane), ["Progress: Added a test.", "Progress: Checked both paths.",
                                                     "Blocked: Waiting for an answer."])
        XCTAssertNil(WorkerUpdate.headline("No worker report", lastEvent: "working"))
        let raw = #"{"ok":true,"card":{"id":5,"repo":"sample","path":"/work/sample","tier":"Light","task":"Check one line","warnings":[],"status":"proposed","writer":"readme-test","message_id":18}}"#
        let card = try XCTUnwrap(AssistantLink.decode(JobFollow.CardReply.self, from: raw).card)
        XCTAssertEqual(card.messageId, 18)
        XCTAssertEqual(card.writer, ReadmeTest.kind)
    }

    func testChatFollowsTheOriginalJobsAndRotatesOneReportAtATime() throws {
        let account = AssistantListAccount(nil, "agent")
        var archived = card("started", id: 6)
        archived.archivedAt = "earlier"
        let inactive = [message(1, card: card("proposed")), message(2, card: card("rejected")),
                        message(3, card: card("finished")), message(4, card: archived)]
        XCTAssertNil(ChatTaskWatch(instance: UUID(), account: account, messages: inactive))
        let messages = inactive + [message(5, card: card("started")), message(6, card: card("started", id: 8)),
                                   message(7, card: card("started", id: 8))]
        let watch = try XCTUnwrap(ChatTaskWatch(instance: UUID(), account: account, messages: messages))
        let live = [job("started", id: 99), job("started"), job("started", id: 8)]
        var read = ChatTaskWatch.Update(watch: watch, jobs: live, attempt: 0)
        XCTAssertEqual(read.active.map(\.id), [8, 7])
        XCTAssertEqual(read.worker?.id, 8)
        XCTAssertEqual(read.delay, 6)
        XCTAssertEqual(ChatTaskWatch.Update(watch: watch, jobs: live, attempt: 1).worker?.id, 7)
        read.failed = true
        XCTAssertNil(read.worker)
        XCTAssertNil(read.delay)
        let waiting = ChatTaskWatch.Update(watch: watch, jobs: [job("waiting", event: "needs")], attempt: 3)
        XCTAssertNil(waiting.worker)
        XCTAssertEqual(waiting.delay, 15)
        for status in ["finished", "failed", "rejected"] {
            XCTAssertNil(ChatTaskWatch.Update(watch: watch, jobs: [job(status)], attempt: 4).delay)
        }
    }

    func testChatReportRequiresTheSameLoginProjectAndWorker() throws {
        var mac = Host(name: "Computer", hostname: "test.invalid", username: "owner")
        let login = AssistantListAccount(mac, "agent")
        let instance = UUID()
        let messages = [message(3, card: card("started"))]
        let watch = try XCTUnwrap(ChatTaskWatch(instance: instance, account: login, messages: messages))
        mac.jump = JumpHost(hostname: "jump.invalid", username: "other")
        for account in [AssistantListAccount(mac, "agent"), AssistantListAccount(mac, "other")] {
            XCTAssertNotEqual(watch, ChatTaskWatch(instance: instance, account: account, messages: messages))
        }
        XCTAssertNotEqual(watch, ChatTaskWatch(instance: UUID(), account: login, messages: messages))
        var archived = job("started")
        archived.archivedAt = "earlier"
        var redirected = job("started")
        redirected.path = "/elsewhere"
        var other = job("started")
        other.session = "job-77"
        for wrong in [archived, redirected, other, job("started", task: "Different"), job("started", repo: "other")] {
            XCTAssertNil(ChatTaskWatch.Update(watch: watch, jobs: [wrong], attempt: 0).worker)
        }
        XCTAssertNil(ChatTaskWatch.command(other))
        XCTAssertNil(ChatTaskWatch.command(archived))
        XCTAssertNil(ChatTaskWatch.command(job("waiting")))
        let command = try XCTUnwrap(ChatTaskWatch.command(job("started")))
        XCTAssertTrue(command.contains("capture-pane"))
        XCTAssertTrue(command.contains("session_path"))
        XCTAssertFalse(command.contains("send-keys"))
    }

    func testLateRefreshCannotUndoAQuestionOrCompletion() throws {
        let early = job("started")
        let asked = job("waiting", event: "needs", updatedAt: "2026-12-10T10:00:00.700Z")
        let done = job("finished", event: "end", updatedAt: asked.updatedAt)
        XCTAssertEqual(ChatTaskWatch.latest([early], after: [asked]), [asked])
        XCTAssertEqual(ChatTaskWatch.latest([asked], after: [done]), [done])
        XCTAssertEqual(ChatTaskWatch.latest([done], after: [asked]), [done])
        let other = job("started", repo: "different-project")
        XCTAssertEqual(ChatTaskWatch.latest([other], after: [done]), [other])
        let watch = try XCTUnwrap(ChatTaskWatch(instance: UUID(), account: .init(nil, "agent"),
                                               messages: [message(1, card: card("started"))]))
        XCTAssertTrue(ChatTaskWatch.Update(watch: watch, jobs: [other], attempt: 0).missing)
        XCTAssertFalse(ChatTaskWatch.Update(watch: watch, jobs: [done], attempt: 0).missing)
    }

    func testWorkerReportIsDisplayOnlyAndNeverProvesCompletion() throws {
        let running = job("started")
        let text = "⏺ Progress: Building\n⏺ Result: Tests passed."
        let report = try XCTUnwrap(ChatTaskWatch.Report(job: running, pane: text))
        XCTAssertEqual(report.text, "Result: Tests passed.")
        XCTAssertEqual(TaskItem(job: report.job)?.look.state, .working)
        XCTAssertFalse(try XCTUnwrap(TaskItem(job: report.job)).verified)
        XCTAssertNil(ChatTaskWatch.Report(job: running, pane: "❯ Result: Typed text"))
        XCTAssertNil(ChatTaskWatch.Report(job: running, pane: "⏺ Result: \u{202E}reversed"))
        XCTAssertNil(ChatTaskWatch.Report(job: job("finished"), pane: text))
        XCTAssertNil(ChatTaskWatch.Report(job: job("waiting"), pane: text))
    }

    func testStoppedTurnShowsTheLatestWrappedReportWithoutVerifyingIt() throws {
        let finishedTurn = job("waiting", event: "stop")
        let pane = """
        ⏺ Result: From an older turn.

        ❯ Check again
          First paragraph.

          Result: Six tests passed. The sandbox blocked
          the reconnect test.

        ✻ Worked for 20s
        ──────
        ❯
        ──────
        """
        let report = try XCTUnwrap(ChatTaskWatch.Report(job: finishedTurn, pane: pane))
        XCTAssertEqual(report.text, "Result: Six tests passed. The sandbox blocked the reconnect test.")
        XCTAssertFalse(try XCTUnwrap(TaskItem(job: report.job)).verified)
        XCTAssertNotNil(ChatTaskWatch.command(finishedTurn))
        XCTAssertNil(ChatTaskWatch.Report(job: job("waiting", event: "needs"), pane: pane))
        XCTAssertNil(ChatTaskWatch.finalReport("❯ Result: Owner text"))
        XCTAssertNil(ChatTaskWatch.finalReport("⏺ Result: Old\n\n❯ New task\n⏺ Progress: Next"))
        XCTAssertNil(ChatTaskWatch.finalReport("  Result: One\n  \u{202E}hidden"))
        XCTAssertEqual(ChatTaskWatch.finalReport("⏺ Blocked: No test server."), "Blocked: No test server.")
        let watch = try XCTUnwrap(ChatTaskWatch(instance: UUID(), account: .init(nil, "agent"),
                                                messages: [message(1, card: card("started"))]))
        let update = ChatTaskWatch.Update(watch: watch, jobs: [finishedTurn], attempt: 0)
        XCTAssertEqual(update.worker, finishedTurn)
        XCTAssertNil(update.nextWorker(reports: [7: report]))
        XCTAssertTrue(JobActivitySheet.versionLine("bundles/2.1.347@build/claude.app").contains("Claude Code 2.1.347."))
        XCTAssertFalse(JobReply.versionChecked("bundles/2.1.347@build/claude.app"))
    }

    func testRulesInheritAcrossProjectsButNeverAcrossAccounts() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let mac = Host(name: "Computer", hostname: "localhost", username: "owner")
        let rules = TaskRules(mac: mac, user: "agent", defaults: defaults)
        let path = "/work/project"
        XCTAssertFalse(rules.permitsTest(path))
        defaults.set("tests", forKey: rules.key(nil) + ".start")
        XCTAssertTrue(rules.permitsTest(path))
        XCTAssertFalse(TaskRules(mac: mac, user: "other", defaults: defaults).permitsTest(path))
        defaults.set("ask", forKey: rules.key(path) + ".start")
        XCTAssertFalse(rules.permitsTest(path))
        XCTAssertTrue(rules.permitsTest("/work/other"))
        XCTAssertTrue(rules.requiresReview(path, verified: false))
        XCTAssertFalse(rules.requiresReview(path, verified: true))
        defaults.set("always", forKey: rules.key(path) + ".review")
        XCTAssertTrue(rules.requiresReview(path, verified: true))
    }

    func testTestGrantCannotAuthorizeAnotherTaskOrClaimAnIdleWorkerPassed() throws {
        XCTAssertTrue(ReadmeTest.requested("Run a test task in sample app", project: "sample-app"))
        XCTAssertFalse(ReadmeTest.requested("Run a test task in sample app and deploy", project: "sample-app"))
        XCTAssertFalse(ReadmeTest.requested("Do not run a test task in sample app", project: "sample-app"))
        var card = card("proposed")
        card.task = ReadmeTest.task(18)
        card.messageId = 18
        card.writer = ReadmeTest.kind
        card.tier = "Light"
        XCTAssertTrue(ReadmeTest.matches(card, message: 18, path: card.path))
        XCTAssertFalse(ReadmeTest.matches(card, message: 19, path: card.path))
        XCTAssertFalse(ReadmeTest.matches(card, message: 18, path: "/other/demo-app"))
        card.warnings = ["Requires review"]
        XCTAssertFalse(ReadmeTest.matches(card, message: 18, path: card.path))
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let mac = Host(name: "Example", hostname: "localhost", username: "owner")
        let rules = TaskRules(mac: mac, user: "agent", defaults: defaults)
        var test = job("waiting", task: card.task, event: "stop")
        test.tier = "Light"
        rules.track(job: test.id, path: test.path, message: 18, digest: "expected")
        let item = try XCTUnwrap(TaskItem(job: test))
        XCTAssertFalse(rules.verify(test, actual: "different"))
        XCTAssertFalse(rules.reporting(item, job: test).verified)
        test.lastEvent = "needs"
        XCTAssertFalse(rules.verify(test, actual: "expected"))
        test.lastEvent = "stop"
        XCTAssertTrue(rules.verify(test, actual: "expected"))
        let account = AssistantListAccount(mac, "agent")
        let chat = TaskDiscussion(account: account, target: JobActivityTarget(job: test), sourceJob: test)
        XCTAssertTrue(try XCTUnwrap(chat.activity(in: [test], account: account, rules: rules)).verified)
        var updated = test
        updated.updatedAt = "2026-12-10T10:01:00Z"
        XCTAssertFalse(try XCTUnwrap(chat.activity(in: [updated], account: account, rules: rules)).verified)
        XCTAssertFalse(rules.visibleInJobsCard(test, waiting: WaitingQuestions(), account: account))
        XCTAssertEqual(rules.reporting(item, job: test).look.state, .done)
        defaults.set("always", forKey: rules.key(test.path) + ".review")
        XCTAssertTrue(rules.visibleInJobsCard(test, waiting: WaitingQuestions(), account: account))
        XCTAssertEqual(rules.reporting(item, job: test).look.state, .ready)
        test.updatedAt = "later"
        defaults.removeObject(forKey: rules.key(test.path) + ".review")
        XCTAssertTrue(rules.visibleInJobsCard(test, waiting: WaitingQuestions(), account: account))
        XCTAssertFalse(rules.reporting(item, job: test).verified)
    }

    func testTaskLookupUsesTheLastTurnAndCurrentJobIdentity() throws {
        let lookup = try XCTUnwrap(ChatTaskLookup("What is it waiting for?"))
        XCTAssertEqual(ChatTaskLookup("Could you show me its progress?"), lookup)
        XCTAssertEqual(ChatTaskLookup("What needs my input?"), .waiting)
        XCTAssertNil(ChatTaskLookup("Do not open this job"))
        XCTAssertNil(ChatTaskLookup("Show this task and stop it"))
        let first = message(1, card: card("started"))
        let second = message(2, card: card("started", id: 8))
        let jobs = [job("waiting", id: 8), job("started"), job("started", id: 90)]
        let group = [first, second, message(3)]
        XCTAssertEqual(lookup.items(messages: group, jobs: jobs, waiting: []).compactMap(\.jobID), [7, 8])
        XCTAssertTrue(lookup.items(messages: group + [message(4, role: "user")], jobs: jobs, waiting: []).isEmpty)
        var other = message(3)
        other.topicId = 100
        XCTAssertTrue(lookup.items(messages: [first, other], jobs: jobs, waiting: []).isEmpty)
        var changed = jobs
        changed[0].path = "/other"
        changed[1].archivedAt = changed[1].updatedAt
        XCTAssertTrue(lookup.items(messages: group, jobs: changed, waiting: []).isEmpty)
        let waiting = try XCTUnwrap(TaskItem(job: jobs[0]))
        XCTAssertEqual(ChatTaskLookup.waiting.items(messages: [], jobs: jobs, waiting: [waiting]), [waiting])
        XCTAssertTrue(ChatTaskLookup.waiting.items(messages: [], jobs: [], waiting: [waiting]).isEmpty)
    }

    func testNamedTaskQuestionsRequireAnOwnerRequestAndOneLiveMatch() throws {
        let worker = job("started", id: 143)
        let unrelated = job("waiting", id: 2)
        for text in ["Does task 143 need me?", "What changed on job #143?", "Is worker 143 done?",
                     "Is TASK number 143 still running", "What is blocking job # 143?",
                     "How\u{2019}s task 143 going?", "What did worker 143 verify?"] {
            let request = try XCTUnwrap(NamedWorkerRequest(text), text)
            XCTAssertFalse(request.closing)
            XCTAssertFalse(ChatTaskClose.requested(text))
            XCTAssertEqual(request.id, 143)
            let owner = PendingSend(text: text, fromComposer: true)
            let question = try XCTUnwrap(request.openingQuestion(owner, root: true))
            XCTAssertEqual(question.id, owner.id)
            XCTAssertEqual(question.text, text)
            XCTAssertNil(request.openingQuestion(owner, root: false))
            XCTAssertNil(request.openingQuestion(PendingSend(text: text), root: true))
            XCTAssertNil(request.openingQuestion(PendingSend(text: "Close task 143", fromComposer: true), root: true))
            XCTAssertEqual(request.resolve([worker, unrelated], messages: [], root: true), worker)
            XCTAssertNil(request.resolve([unrelated], messages: [], root: true))
            XCTAssertNil(request.resolve([worker, worker], messages: [], root: true))
            let conflict = message(1, card: card("started", id: 143))
            XCTAssertNil(request.resolve([job("started", id: 143, task: "Another task")],
                                         messages: [conflict], root: true))
        }
        for text in ["What changed on job #143 and #144?", "Does task 143 need me? Close it.",
                     "If worker 143 is done, stop it", "Is task 0 done?", "Is task 0143 done?",
                     "They asked: Is worker 143 done?", #""Is worker 143 done?""#, "Is it done?",
                     "What changed on row 143?", "What changed on job 143?\nStart job 5"] {
            XCTAssertNil(NamedWorkerRequest(text), text)
        }
        XCTAssertNil(NamedWorkerRequest("Close worker 143")?.question)
        XCTAssertNil(NamedWorkerRequest("Show worker 143")?.question)
    }

    func testOpenTaskRequiresAFreshUniqueWorkerOnTheOriginalAccount() throws {
        let account = AssistantListAccount(nil, "agent")
        let original = job("waiting", id: 42, event: "needs")
        var selected = try XCTUnwrap(JobActivityTarget(item: XCTUnwrap(TaskItem(job: original))))
        selected.preview = TaskQuestion(title: "Should the test cover large text?")
        let chat = TaskDiscussion(account: account, target: selected, sourceJob: original)
        chat.draft = "Unsent question"
        let other = job("started", id: 43)
        let otherAccount = AssistantListAccount(nil, "other")
        XCTAssertNil(chat.activity(in: [original], account: otherAccount, rules: nil))
        XCTAssertNil(chat.activity(in: [other], account: account, rules: nil))
        XCTAssertNil(chat.activity(in: [original, original], account: account, rules: nil))
        var archived = original
        archived.archivedAt = original.updatedAt
        var moved = original
        moved.path += "/another"
        var wrongSession = original
        wrongSession.session = other.session
        var older = original
        older.updatedAt = "2026-12-10T09:59:59Z"
        for invalid in [archived, moved, wrongSession, older, job("started", id: 42, repo: "other"),
                        job("waiting", id: 42, task: "Other work"), job("proposed", id: 42)] {
            XCTAssertNil(chat.activity(in: [invalid], account: account, rules: nil))
        }
        let current = try XCTUnwrap(chat.activity(in: [other, original], account: account, rules: nil))
        XCTAssertEqual(current.question, selected.preview)
        let changed = job("started", id: 42, updatedAt: "2026-12-10T10:01:00Z")
        let fresh = try XCTUnwrap(chat.activity(in: [changed, other], account: account, rules: nil))
        XCTAssertNil(fresh.question)
        XCTAssertEqual(fresh.jobID, 42)
        XCTAssertNil(chat.activity(in: [original], account: account, rules: nil))
        XCTAssertEqual(chat.draft, "Unsent question")
        let fromActivity = TaskDiscussion(account: account, target: selected)
        XCTAssertNil(fromActivity.activity(in: [original], account: account, rules: nil))
    }

    func testMainChatSubmitsOneQuestionThenOnlyReadsOnReopen() async throws {
        let owner = PendingSend(text: "Does task 143 need me?", fromComposer: true)
        let request = try XCTUnwrap(NamedWorkerRequest(owner.text))
        let question = try XCTUnwrap(request.openingQuestion(owner, root: true))
        let selected = JobActivityTarget(job: job("waiting", id: request.id))
        let chat = TaskDiscussion(account: AssistantListAccount(nil, "agent"), target: selected, opening: question)
        var sends = 0
        await chat.run(chat.takeOpening(), isCurrent: { true }) { payload in
            XCTAssertEqual(payload["job"] as? Int, 143)
            XCTAssertEqual(payload["question"] as? String, owner.text)
            XCTAssertEqual(payload["request_id"] as? String, owner.id.uuidString)
            sends += 1
            throw CancellationError()
        }
        XCTAssertEqual(chat.pending?.id, owner.id)
        await chat.run(chat.takeOpening(), isCurrent: { true }) { payload in
            if payload["question"] != nil { sends += 1 }
            XCTAssertEqual(Set(payload.keys), ["job", "repo"])
            let row = TaskDiscussion.Turn(requestId: owner.id, question: owner.text, answer: "The worker asked for input.")
            return .init(job: selected.id, repo: selected.title, turns: [row])
        }
        XCTAssertEqual(sends, 1)
        XCTAssertNil(chat.pending)
        XCTAssertNil(chat.error)
        XCTAssertEqual(chat.turns?.last?.id, owner.id)
    }

    func testNamedWorkerRequiresAnExactLiveMatch() throws {
        let request = try XCTUnwrap(NamedWorkerRequest("Close worker 143"))
        XCTAssertEqual(request.id, 143)
        XCTAssertTrue(request.closing)
        XCTAssertTrue(ChatTaskClose.requested("Could you please stop job #143?"))
        XCTAssertTrue(ChatTaskClose.requested("Close that worker"))
        XCTAssertEqual(NamedWorkerRequest("Show me the status of worker 143")?.closing, false)
        for text in ["Do not close worker 143", "Close worker 143 if done", "Close worker 143 and 12",
                     "Close worker -143", "Close worker 143.2", "Close worker 0", "Close row 143",
                     "Close worker 143 instead of 42", "They said: close worker 143"] {
            XCTAssertNil(NamedWorkerRequest(text), text)
        }
        let target = job("waiting", id: 143)
        let latest = [message(1, card: card("started"))]
        let jobs = [job("started"), target]
        let match = try XCTUnwrap(request.resolve(jobs, messages: latest, root: true))
        XCTAssertEqual(ChatTaskClose(match)?.id, 143)
        XCTAssertEqual(ChatTaskClose(match)?.action, "Stop and archive")
        XCTAssertNil(request.resolve(jobs, messages: latest, root: false))
        XCTAssertNil(request.resolve([jobs[0]], messages: latest, root: true))
        XCTAssertNil(request.resolve(jobs + [target], messages: [], root: true))
        var archived = target
        archived.archivedAt = "today"
        XCTAssertNil(request.resolve([archived], messages: [], root: true))
        let conflict = [message(2, card: card("started", id: 143))]
        XCTAssertNil(request.resolve([job("started", id: 143, repo: "other")], messages: conflict, root: true))
    }

    func testChatCloseIsExplicitAndLimitedToTheCurrentThread() throws {
        XCTAssertTrue(ChatTaskClose.requested("Close this task it\u{2019}s no longer relevant"))
        XCTAssertTrue(ChatTaskClose.requested("Can you cancel that job?"))
        XCTAssertFalse(ChatTaskClose.requested("Do not close this task"))
        XCTAssertFalse(ChatTaskClose.requested("Close this task if all tests pass"))
        XCTAssertFalse(ChatTaskClose.requested("Close every task"))
        let rows = [message(1, card: card("started")), message(2, card: card("proposed", id: 8))]
        let choices = ChatTaskClose.choices(messages: rows, jobs: [job("waiting"), job("started", id: 90)])
        XCTAssertEqual(choices.map(\.id), [8, 7])
        XCTAssertEqual(choices.map(\.action), ["Decline task", "Stop and archive"])
        let differentTurns = [rows[0], message(3, role: "user"), rows[1]]
        XCTAssertEqual(ChatTaskClose.choices(messages: differentTurns, jobs: [job("waiting")]).map(\.id), [8])
        XCTAssertFalse(choices[0].matches(card("started", id: 8)))
        XCTAssertTrue(choices[0].matches(card("proposed", id: 8)))
        XCTAssertNotEqual(choices[1], ChatTaskClose(job("waiting", updatedAt: "later")))
        var changed = job("waiting")
        changed.session = "job-90"
        XCTAssertNil(ChatTaskClose(changed))
        changed = job("finished")
        XCTAssertEqual(ChatTaskClose(changed)?.action, "Archive task")
        changed.archivedAt = "yesterday"
        XCTAssertNil(ChatTaskClose(changed))
        var archived = card("waiting")
        archived.archivedAt = "yesterday"
        XCTAssertNil(TaskItem(card: archived))
        XCTAssertNotNil(TaskItem(card: archived, job: job("waiting")))
    }

    func testHomeRanksLiveEvidenceInsteadOfTheLastChatLine() throws {
        let now = try XCTUnwrap(TaskItem.parse("2026-12-11T12:00:00Z"))
        var archived = job("waiting", repo: "old-test")
        archived.archivedAt = archived.updatedAt
        let idle = job("waiting", id: 8, repo: "yesterday", event: "stop")
        XCTAssertNil(TideFocus.pick([archived, idle], mac: nil, now: now))
        let jobs = [archived, idle, job("waiting", id: 9, repo: "waiting"),
                    job("started", id: 10, repo: "current"), job("started", id: 11, repo: "working")]
        let notes = [note(1, due: "2026-12-10", repo: "due"), note(2, done: true, repo: "closed")]
        let boards = [ProjectInspection.OpenItem(repo: "board", title: "Test search", source: "Open in TODO.md", modified: 1)]
        let ranked = HomeSuggestion.ranked(jobs: jobs, notes: notes, projects: ["board"], pinned: ["working"],
                                           boards: boards, excluding: "current", now: now)
        XCTAssertEqual(ranked.map(\.repo), ["waiting", "due", "working"])
        XCTAssertEqual(ranked[1].reason, "Overdue")
        let rest = HomeSuggestion.ranked(jobs: [archived], notes: [], projects: ["board", "tools"],
                                         pinned: ["tools"], boards: boards, excluding: nil, now: now)
        XCTAssertEqual(Set(rest.map(\.repo)), ["board", "tools"])
        XCTAssertTrue(rest.contains { $0.title == "Test search" && $0.destination == .board })
        XCTAssertTrue(HomeSuggestion.ranked(jobs: [archived], notes: [], projects: [], pinned: [],
                                             boards: boards, excluding: nil).isEmpty)
    }

    func testHomeOnlyRecommendsCurrentWorkAndPrefersAnAnswer() {
        var archived = job("waiting", id: 1)
        archived.archivedAt = archived.updatedAt
        let hidden = [archived, job("proposed"), job("rejected")]
        XCTAssertNil(TideFocus.pick(hidden, mac: UUID()))
        let active = [job("started", id: 2), job("waiting", id: 3),
                      job("waiting", id: 4, updatedAt: "2026-12-11T10:00:00Z")]
        XCTAssertEqual(TideFocus.pick(hidden + active, mac: UUID())?.jobID, 4)
    }

    private func card(_ status: String, id: Int = 7) -> Assistant.Card {
        Assistant.Card(id: id, repo: "demo-app", path: "/work/demo-app", tier: "Default",
                       task: "Fix the sort order", warnings: [], status: status, lastEvent: nil)
    }

    private func message(_ id: Int, card: Assistant.Card? = nil, role: String = "assistant") -> Assistant.Message {
        Assistant.Message(id: id, role: role, text: card == nil ? "Hello" : "", cardId: card?.id,
                          createdAt: "2026-12-10T10:00:00Z", card: card)
    }

    private func note(_ id: Int, done: Bool = false, due: String? = nil, repo: String? = nil,
                      created: String = "2026-12-10T09:00:00Z", finished: String? = nil) -> Assistant.Task {
        Assistant.Task(id: id, title: "Note \(id)", repo: repo, due: due, done: done, createdAt: created, finishedAt: finished)
    }

    /// Item 139: the thread card says the same word as the task list and the pill, for each state,
    /// and a failed job that was opened says Done.
    func testTheCardSaysTheWordOfTheTaskList() throws {
        let cases: [(String, String?, String)] = [
            ("approved", nil, "Working"), ("started", nil, "Working"), ("waiting", "needs", "Needs input"),
            ("waiting", nil, "Needs input"), ("waiting", "stop", "Your turn"),
            ("finished", nil, "Ready for review"), ("failed", nil, "Could not finish")]
        for (status, event, word) in cases {
            let state = CardState(status: status, lastEvent: event, opened: false)
            XCTAssertEqual(state.word, word, status)
            XCTAssertEqual(state.word, TaskItem(job: job(status, event: event))?.look.word, status)
            XCTAssertEqual(state.color, TaskLook(jobStatus: status, lastEvent: event)?.color, status)
        }
        for status in ["finished", "failed"] {
            let item = try XCTUnwrap(TaskItem(job: job(status)))
            XCTAssertEqual(CardState(status: status, lastEvent: nil, opened: true).word, item.seen(item.updatedAt).look.word, status)
            XCTAssertEqual(CardState(status: status, lastEvent: nil, opened: true).word, "Done", status)
        }
        // A job still running is not Done whatever was opened.
        XCTAssertEqual(CardState(status: "started", lastEvent: nil, opened: true).word, "Working")
        // Proposed and rejected are not tasks and keep the card's own words.
        XCTAssertEqual(CardState(status: "proposed", lastEvent: nil, opened: false).word, "Ready to start")
        XCTAssertEqual(CardState(status: "rejected", lastEvent: nil, opened: false).word, "Declined")
    }

    // MARK: TaskLook

    func testEveryJobStatusMapsToItsState() {
        XCTAssertEqual(TaskLook(jobStatus: "approved")?.state, .working)
        XCTAssertEqual(TaskLook(jobStatus: "started")?.state, .working)
        XCTAssertEqual(TaskLook(jobStatus: "waiting")?.state, .needsInput)
        XCTAssertEqual(TaskLook(jobStatus: "finished")?.state, .ready)
        XCTAssertEqual(TaskLook(jobStatus: "failed")?.state, .failed)
        XCTAssertEqual(TaskLook(jobStatus: "waiting")?.word, "Needs input")
        XCTAssertEqual(TaskLook(jobStatus: "finished")?.word, "Ready for review")
        XCTAssertEqual(TaskLook(jobStatus: "failed")?.word, "Could not finish")
        XCTAssertEqual(TaskLook(jobStatus: "started")?.word, "Working")
    }

    /// A waiting job asks something only when its last event is `needs`. After `stop` it finished its
    /// turn: "Your turn", no warning color, no chat line, and the step "Finished its turn" in place of
    /// "Waiting for your answer in the terminal".
    func testAWaitingJobThatFinishedItsTurnIsYourTurn() {
        XCTAssertEqual(TaskLook(jobStatus: "waiting", lastEvent: "needs")?.state, .needsInput)
        XCTAssertEqual(TaskLook(jobStatus: "waiting", lastEvent: "stop")?.state, .yourTurn)
        XCTAssertEqual(TaskLook(jobStatus: "waiting", lastEvent: "stop")?.word, "Your turn")
        XCTAssertEqual(TaskLook(jobStatus: "waiting", lastEvent: "stop")?.showsInChat, false)
        // A missing or other event never hides a question.
        XCTAssertEqual(TaskLook(jobStatus: "waiting", lastEvent: nil)?.state, .needsInput)
        XCTAssertEqual(TaskLook(jobStatus: "waiting", lastEvent: "working")?.state, .needsInput)
        // Only a waiting job can be "your turn".
        XCTAssertEqual(TaskLook(jobStatus: "started", lastEvent: "stop")?.state, .working)

        let finished = TaskItem(job: job("waiting", event: "stop"))
        XCTAssertEqual(finished?.look.state, .yourTurn)
        XCTAssertEqual(finished?.activity.look.stage, .yourTurn)
        XCTAssertEqual(finished?.activity.look.word, "Your turn")
        XCTAssertEqual(finished?.activity.step, "Finished its turn")
        XCTAssertEqual(finished?.session, "job-7")
        XCTAssertTrue(TaskScope.today.includes(finished!, now: Date()))

        let asks = TaskItem(job: job("waiting", event: "needs"))
        XCTAssertEqual(asks?.look.state, .needsInput)
        XCTAssertEqual(asks?.activity.look.stage, .waiting)
        XCTAssertEqual(asks?.activity.step, AgentActivity.waitingLine)
    }

    #if KESSIK_HOME
    func testTheTasksBadgeCountsOnlyJobsThatAsk() {
        let jobs = [job("waiting", id: 1, event: "needs"), job("waiting", id: 2, event: "stop"), job("started", id: 3)]
        XCTAssertEqual(ShellTaskBadge.waiting(jobs), 1)
    }
    #endif

    func testTheJobCardLookUsesTheLastEvent() {
        XCTAssertEqual(JobLook(status: "waiting").stage, .waiting)
        XCTAssertEqual(JobLook(status: "waiting", lastEvent: "needs").stage, .waiting)
        XCTAssertEqual(JobLook(status: "waiting", lastEvent: "stop").stage, .yourTurn)
        XCTAssertEqual(JobLook(status: "waiting", lastEvent: "stop").word, "Your turn")
        XCTAssertEqual(JobLook(status: "finished", lastEvent: "stop").stage, .done)
        // A question read from the pane wins over a stop event.
        let asked = AgentActivity(status: "waiting", currentStep: "stop", question: "Job 7 asks: Run the tests?")
        XCTAssertEqual(asked.look.stage, .waiting)
        XCTAssertEqual(AgentActivity(status: "waiting", currentStep: "stop").look.stage, .yourTurn)
        XCTAssertTrue(JobFollow.follows(status: "waiting"))
    }

    func testProposedAndRejectedAreNotTasks() {
        XCTAssertNil(TaskLook(jobStatus: "proposed"))
        XCTAssertNil(TaskLook(jobStatus: "rejected"))
        XCTAssertNil(TaskLook(jobStatus: "something-new"))
        XCTAssertNil(TaskItem(job: job("proposed")))
        XCTAssertNil(TaskItem(job: job("rejected")))
        XCTAssertNil(TaskItem(card: card("proposed")))
        XCTAssertNil(TaskItem(card: card("rejected")))
    }

    func testANoteIsThePlainCheckCircle() {
        XCTAssertEqual(TaskLook(noteDone: false).state, .note)
        XCTAssertNil(TaskLook(noteDone: false).word)
        XCTAssertEqual(TaskLook(noteDone: true).word, "Done")
    }

    func testOnlyNeedsInputAndCouldNotFinishShowTheirWordInTheChat() {
        let shown = ["approved", "started", "waiting", "finished", "failed"].filter { TaskLook(jobStatus: $0)!.showsInChat }
        XCTAssertEqual(shown, ["waiting", "failed"])
    }

    func testTheTitleIsTheFirstLineCutAt80Characters() {
        XCTAssertEqual(TaskLook.title("\n  Fix the list  \nThen the tests"), "Fix the list")
        let long = String(repeating: "a", count: 120)
        XCTAssertEqual(TaskLook.title(long).count, 80)
        XCTAssertEqual(TaskLook.title(String(repeating: "b", count: 80)).count, 80)
        XCTAssertEqual(TaskLook.title(""), "")
    }

    func testTheAgeIsShort() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertEqual(TaskLook.age(now.addingTimeInterval(-20), now: now), "now")
        XCTAssertEqual(TaskLook.age(now.addingTimeInterval(-60), now: now), "1m")
        XCTAssertEqual(TaskLook.age(now.addingTimeInterval(-5 * 3600), now: now), "5h")
        XCTAssertEqual(TaskLook.age(now.addingTimeInterval(-3 * 86_400), now: now), "3d")
        XCTAssertEqual(TaskLook.age(now.addingTimeInterval(60), now: now), "now")
    }

    func testTheEventLineNamesTheHookKinds() {
        XCTAssertEqual(TaskLook.eventLine("needs"), "Waits for your answer")
        XCTAssertEqual(TaskLook.eventLine("stop"), "Finished its turn")
        XCTAssertEqual(TaskLook.eventLine("start failed: tmux"), "Could not start")
        XCTAssertEqual(TaskLook.eventLine("Ran the tests"), "Ran the tests")
        XCTAssertNil(TaskLook.eventLine("  "))
        XCTAssertNil(TaskLook.eventLine(nil))
    }

    // MARK: TaskItem

    func testTheJobOfACardWinsOverTheCard() {
        let item = TaskItem(card: card("started"), job: job("waiting"))
        XCTAssertEqual(item?.look.state, .needsInput)
        XCTAssertEqual(item?.session, "job-7")
        // Another job's data never changes the card.
        XCTAssertEqual(TaskItem(card: card("started"), job: job("waiting", id: 8))?.look.state, .working)
    }

    func testASessionOnlyWhileTheJobRunsOrWaits() {
        XCTAssertEqual(TaskItem(job: job("started"))?.session, "job-7")
        XCTAssertEqual(TaskItem(job: job("waiting"))?.session, "job-7")
        XCTAssertNil(TaskItem(job: job("finished"))?.session)
        XCTAssertNil(TaskItem(job: job("failed"))?.session)
        XCTAssertEqual(TaskItem(card: card("started"))?.session, "job-7")
        XCTAssertNil(TaskItem(card: card("finished"))?.session)
    }

    // MARK: Chat rows

    func testQuietChatKeepsQuestionsOnTheirTurnAndShowsMissingLinks() throws {
        let inline = try XCTUnwrap(TaskItem(job: job("waiting")))
        let elsewhere = try XCTUnwrap(TaskItem(job: job("waiting", id: 8)))
        let conversation = [message(1, card: card("started")), message(2, role: "user"), message(3)]
        let waiting = [inline, elsewhere]
        XCTAssertEqual(TaskChatRow.unrepresented(waiting, in: conversation), [elsewhere])
        XCTAssertEqual(TaskChatRow.unrepresented(waiting, in: []), waiting)
        // A proposal has approval controls but no live link to a waiting question.
        XCTAssertEqual(TaskChatRow.unrepresented(waiting, in: [message(1, card: card("proposed"))]), waiting)
        XCTAssertEqual(ChatTaskLookup.waiting.items(messages: conversation,
            jobs: [job("waiting"), job("waiting", id: 8)], waiting: waiting), waiting)
    }

    func testQuietChatUsesCurrentArchiveAndRestoreState() {
        var oldCard = card("started")
        var archived = job("waiting")
        archived.archivedAt = archived.updatedAt
        XCTAssertTrue(TaskChatRow.isArchived(oldCard, job: archived))
        oldCard.archivedAt = archived.archivedAt
        XCTAssertTrue(TaskChatRow.isArchived(oldCard, job: nil))
        XCTAssertTrue(TaskChatRow.isArchived(oldCard, job: job("started", id: 8)))
        XCTAssertFalse(TaskChatRow.isArchived(oldCard, job: job("started")))
    }

    func testAProposedCardStillDrawsTheFullCardWithItsButtons() {
        let proposed = message(3, card: card("proposed"))
        XCTAssertFalse(TaskChatRow.isTaskLine(proposed))
        XCTAssertEqual(TaskChatRow.rows([proposed]), [.message(proposed)])
        // The full card of a proposed job is the stage with the approve buttons.
        XCTAssertEqual(JobLook(status: "proposed").stage, .needsOK)
        XCTAssertFalse(JobActivityTarget.opensSheet(forCardStatus: "proposed"))
    }

    func testARejectedCardKeepsItsLook() {
        let rejected = message(3, card: card("rejected"))
        XCTAssertEqual(TaskChatRow.rows([rejected]), [.message(rejected)])
    }

    func testAStartedCardDrawsALine() {
        for status in ["approved", "started", "waiting", "finished", "failed"] {
            let m = message(3, card: card(status))
            XCTAssertEqual(TaskChatRow.rows([m]), [.tasks([m])], status)
        }
    }

    func testConsecutiveTaskLinesMakeOneList() {
        let a = message(1, role: "user")
        let b = message(2, card: card("started", id: 10))
        let c = message(3, card: card("waiting", id: 11))
        let d = message(4, card: card("proposed", id: 12))
        let e = message(5, card: card("finished", id: 13))
        let rows = TaskChatRow.rows([a, b, c, d, e])
        XCTAssertEqual(rows, [.message(a), .tasks([b, c]), .message(d), .tasks([e])])
        // A row's id is its last message, so the scroll to the newest message finds it.
        XCTAssertEqual(rows.map(\.id), [1, 3, 4, 5])
    }

    // MARK: Today, groups

    func testTodayHasRunningJobsChangedJobsAndOpenNotesDueNow() {
        let now = TaskItem.parse("2026-12-10T15:00:00Z")!
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        func today(_ item: TaskItem?) -> Bool { TaskScope.today.includes(item!, now: now, calendar: calendar) }

        XCTAssertTrue(today(TaskItem(job: job("started", updatedAt: "2026-12-01T10:00:00Z"))))
        XCTAssertTrue(today(TaskItem(job: job("waiting", updatedAt: "2026-12-01T10:00:00Z"))))
        XCTAssertTrue(today(TaskItem(job: job("finished", updatedAt: "2026-12-10T08:00:00Z"))))
        // Item 137: Ready for review needs the owner, so it is in Today on any day.
        XCTAssertTrue(today(TaskItem(job: job("finished", updatedAt: "2026-12-09T08:00:00Z"))))
        XCTAssertTrue(today(TaskItem(note: note(1))))
        XCTAssertTrue(today(TaskItem(note: note(2, due: "2026-12-10"))))
        XCTAssertTrue(today(TaskItem(note: note(3, due: "2026-12-01"))))
        XCTAssertFalse(today(TaskItem(note: note(4, due: "2026-12-11"))))
        XCTAssertTrue(today(TaskItem(note: note(5, done: true, finished: "2026-12-10T09:00:00Z"))))
        XCTAssertFalse(today(TaskItem(note: note(6, done: true, finished: "2026-12-08T09:00:00Z"))))
        XCTAssertTrue(TaskScope.all.includes(TaskItem(note: note(4, due: "2026-12-11")), now: now, calendar: calendar))
    }

    func testGroupsAreByRepoWithYourTasksLastAndNeedsInputFirst() {
        let items = [
            TaskItem(job: job("started", id: 1, repo: "alpha", updatedAt: "2026-12-10T10:00:00Z"))!,
            TaskItem(job: job("waiting", id: 2, repo: "alpha", updatedAt: "2026-12-10T09:00:00Z"))!,
            TaskItem(job: job("finished", id: 3, repo: "beta", updatedAt: "2026-12-10T11:00:00Z"))!,
            TaskItem(note: note(4)),
            TaskItem(note: note(5, repo: "alpha")),
        ]
        let groups = TaskGroup.make(items)
        XCTAssertEqual(groups.map(\.name), ["beta", "alpha", TaskGroup.ownName])
        XCTAssertEqual(groups[1].items.map(\.kind), [.job(2), .job(1), .note(5)])
        XCTAssertEqual(groups[2].items.map(\.kind), [.note(4)])
    }

    // MARK: Seen record

    func testTheNewCountComesOnlyFromTheSeenRecord() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "TaskUITests"))
        defaults.removePersistentDomain(forName: "TaskUITests")
        let mac = UUID()
        // No record: nothing to count, and a jobs list makes none.
        TaskSeenStore.observe([job("started", updatedAt: "t1")], mac: mac, defaults: defaults)
        XCTAssertNil(TaskSeenStore.record(mac: mac, job: 7, defaults: defaults))
        XCTAssertEqual(TaskSeenStore.open(mac: mac, job: 7, updatedAt: "t1", defaults: defaults), 0)
        // Two changes seen since the open count two; a repeat counts once.
        TaskSeenStore.observe([job("waiting", updatedAt: "t2")], mac: mac, defaults: defaults)
        TaskSeenStore.observe([job("waiting", updatedAt: "t2")], mac: mac, defaults: defaults)
        TaskSeenStore.observe([job("finished", updatedAt: "t3")], mac: mac, defaults: defaults)
        XCTAssertEqual(TaskSeenStore.record(mac: mac, job: 7, defaults: defaults)?.newCount, 2)
        XCTAssertEqual(TaskSeenStore.open(mac: mac, job: 7, updatedAt: "t3", defaults: defaults), 2)
        // Open again with no change: nothing new.
        XCTAssertEqual(TaskSeenStore.open(mac: mac, job: 7, updatedAt: "t3", defaults: defaults), 0)
        // Another Mac keeps its own record.
        XCTAssertNil(TaskSeenStore.record(mac: UUID(), job: 7, defaults: defaults))
        defaults.removePersistentDomain(forName: "TaskUITests")
    }

    // MARK: Done rules (item 137)

    private func freshDefaults() throws -> UserDefaults {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "TaskUITests137"))
        defaults.removePersistentDomain(forName: "TaskUITests137")
        return defaults
    }

    /// Rule 1: an ended job the owner has not opened since it ended is Ready for review.
    func testAFinishedJobIsReadyForReviewUntilSeen() throws {
        let item = try XCTUnwrap(TaskItem(job: job("finished", updatedAt: "2026-12-10T10:00:00Z")))
        XCTAssertEqual(item.seen(nil).look.state, .ready)
        XCTAssertEqual(item.seen(nil).look.word, "Ready for review")
        // Opened while it still ran: the open was before it ended.
        XCTAssertEqual(item.seen("2026-12-10T09:00:00Z").look.state, .ready)
    }

    /// Rule 2: seen at or after it ended, or marked, is Done. A failed job is Done once opened.
    func testASeenJobIsDoneAndAFailedJobToo() throws {
        let finished = try XCTUnwrap(TaskItem(job: job("finished", updatedAt: "2026-12-10T10:00:00Z")))
        XCTAssertEqual(finished.seen("2026-12-10T10:00:00Z").look.state, .done)
        XCTAssertEqual(finished.seen("2026-12-10T11:00:00Z").look.word, "Done")
        let failed = try XCTUnwrap(TaskItem(job: job("failed", updatedAt: "2026-12-10T10:00:00Z")))
        XCTAssertEqual(failed.seen(nil).look.state, .failed)
        XCTAssertEqual(failed.seen("2026-12-10T10:00:00Z").look.state, .done)
        // A job that has not ended never turns Done, whatever was seen.
        for status in ["started", "waiting"] {
            let open = try XCTUnwrap(TaskItem(job: job(status, updatedAt: "2026-12-10T10:00:00Z")))
            XCTAssertNotEqual(open.seen("2026-12-10T10:00:00Z").look.state, .done, status)
        }
        // Done says nothing in the chat.
        XCTAssertFalse(TaskLook(state: .done).showsInChat)
    }

    func testOpeningAResultLeavesItForReviewUntilMarked() throws {
        let defaults = try freshDefaults()
        let mac = UUID()
        for (status, state) in [("finished", TaskLook.State.ready), ("failed", .failed)] {
            let item = try XCTUnwrap(TaskItem(job: job(status)))
            let target = TaskThreadTarget.open(item, mac: mac, defaults: defaults)
            XCTAssertEqual(target.item.look.state, state)
            XCTAssertEqual(item.seen(mac: mac, defaults: defaults).look.state, state)
            XCTAssertNil(TaskSeenStore.seenAt(mac: mac, job: 7, defaults: defaults))
        }
        let item = try XCTUnwrap(TaskItem(job: job("finished")))
        TaskSeenStore.markSeen(mac: mac, job: 7, updatedAt: item.updatedAt, defaults: defaults)
        XCTAssertEqual(TaskThreadTarget.open(item, mac: mac, defaults: defaults).item.look.state, .done)
        let newer = try XCTUnwrap(TaskItem(job: job("finished", updatedAt: "2026-12-10T12:00:00Z")))
        XCTAssertEqual(newer.seen(mac: mac, defaults: defaults).look.state, .ready)
        defaults.removePersistentDomain(forName: "TaskUITests137")
    }

    /// Rule 3: Today has every state that needs the owner, on any day, and never Done.
    func testTodayKeepsWhatNeedsTheOwnerAndDropsDone() throws {
        let now = try XCTUnwrap(TaskItem.parse("2026-12-20T15:00:00Z"))
        let old = "2026-12-01T10:00:00Z"
        for (status, event) in [("started", "started"), ("waiting", "needs"), ("waiting", "stop"), ("finished", "stop"),
                                ("failed", "end")] {
            let item = try XCTUnwrap(TaskItem(job: job(status, event: event, updatedAt: old)))
            XCTAssertTrue(TaskScope.today.includes(item, now: now), "\(status) \(event)")
        }
        let done = try XCTUnwrap(TaskItem(job: job("finished", updatedAt: old))).seen(old)
        XCTAssertFalse(TaskScope.today.includes(done, now: now))
        let doneToday = try XCTUnwrap(TaskItem(job: job("finished", updatedAt: "2026-12-20T14:00:00Z")))
            .seen("2026-12-20T14:00:00Z")
        XCTAssertFalse(TaskScope.today.includes(doneToday, now: now))
        XCTAssertTrue(TaskScope.all.includes(done, now: now))
    }

    /// Rule 4: All has the Done jobs last, in one Done group; notes keep their own groups.
    func testAllPutsDoneJobsLastInOneGroup() throws {
        let items = [
            try XCTUnwrap(TaskItem(job: job("finished", id: 1, repo: "alpha", updatedAt: "2026-12-10T12:00:00Z")))
                .seen("2026-12-10T12:00:00Z"),
            try XCTUnwrap(TaskItem(job: job("started", id: 2, repo: "alpha", updatedAt: "2026-12-10T09:00:00Z"))),
            try XCTUnwrap(TaskItem(job: job("failed", id: 3, repo: "beta", updatedAt: "2026-12-10T08:00:00Z")))
                .seen("2026-12-10T08:00:00Z"),
            try XCTUnwrap(TaskItem(job: job("finished", id: 4, repo: "beta", updatedAt: "2026-12-10T11:00:00Z"))),
            TaskItem(note: note(5, done: true, finished: "2026-12-10T10:00:00Z")),
        ]
        let groups = TaskGroup.make(items)
        XCTAssertEqual(groups.map(\.name), ["beta", "alpha", TaskGroup.ownName, TaskGroup.doneName])
        XCTAssertEqual(groups.filter(\.done).count, 1)
        XCTAssertEqual(groups.last?.items.map(\.kind), [.job(1), .job(3)])
        XCTAssertEqual(groups.last?.id, TaskGroup.doneID)
        XCTAssertEqual(groups[0].items.map(\.kind), [.job(4)])
        // No Done jobs, no Done group.
        XCTAssertFalse(TaskGroup.make(Array(items.dropFirst())).contains { $0.done && $0.items.contains { $0.kind == .job(1) } })
        XCTAssertFalse(TaskGroup.make([items[1]]).contains(where: \.done))
    }

    /// Rule 5: a Done job is archived 7 days after it was seen; one seen before the clock existed
    /// starts its 7 days at the first look.
    func testADoneJobIsArchivedSevenDaysAfterItWasSeen() throws {
        let defaults = try freshDefaults()
        let mac = UUID()
        let seenDay = try XCTUnwrap(TaskItem.parse("2026-12-01T10:00:00Z"))
        TaskSeenStore.markSeen(mac: mac, job: 1, updatedAt: "2026-12-01T09:00:00Z", now: seenDay, defaults: defaults)
        let done = try XCTUnwrap(TaskItem(job: job("finished", id: 1, updatedAt: "2026-12-01T09:00:00Z")))
            .seen(mac: mac, defaults: defaults)
        let ready = try XCTUnwrap(TaskItem(job: job("finished", id: 2, updatedAt: "2026-12-01T09:00:00Z")))
        XCTAssertEqual(done.look.state, .done)
        let sixDays = seenDay.addingTimeInterval(6 * 86_400)
        XCTAssertEqual(TaskSeenStore.archiveDue([done, ready], mac: mac, now: sixDays, defaults: defaults), [])
        let sevenDays = seenDay.addingTimeInterval(7 * 86_400)
        XCTAssertEqual(TaskSeenStore.archiveDue([done, ready], mac: mac, now: sevenDays, defaults: defaults), [1])
        // Done with no seen time: the clock starts now, nothing is archived yet.
        let early = try XCTUnwrap(TaskItem(job: job("finished", id: 3, updatedAt: "2026-12-01T09:00:00Z")))
            .seen("2026-12-01T09:00:00Z")
        XCTAssertEqual(TaskSeenStore.archiveDue([early], mac: mac, now: sevenDays, defaults: defaults), [])
        XCTAssertEqual(TaskSeenStore.seenAt(mac: mac, job: 3, defaults: defaults), sevenDays)
        XCTAssertEqual(TaskSeenStore.archiveDue([early], mac: mac, now: sevenDays.addingTimeInterval(7 * 86_400),
                                                defaults: defaults), [3])
        // After the archive the phone forgets the job.
        TaskSeenStore.forget(mac: mac, jobs: [1, 3], defaults: defaults)
        XCTAssertNil(TaskSeenStore.record(mac: mac, job: 1, defaults: defaults))
        XCTAssertNil(TaskSeenStore.seenAt(mac: mac, job: 3, defaults: defaults))
        XCTAssertTrue(AssistantRequest.verbs.contains("job-archive"))
        defaults.removePersistentDomain(forName: "TaskUITests137")
    }

    /// Rule 7: the swipe marks a Ready for review job Done without opening it, and starts the clock.
    func testTheSwipeMarksAReadyJobDone() throws {
        let defaults = try freshDefaults()
        let mac = UUID()
        let item = try XCTUnwrap(TaskItem(job: job("finished", updatedAt: "2026-12-10T10:00:00Z")))
        let now = try XCTUnwrap(TaskItem.parse("2026-12-10T12:00:00Z"))
        TaskSeenStore.markSeen(mac: mac, job: 7, updatedAt: item.updatedAt, now: now, defaults: defaults)
        XCTAssertEqual(item.seen(mac: mac, defaults: defaults).look.state, .done)
        XCTAssertEqual(TaskSeenStore.seenAt(mac: mac, job: 7, defaults: defaults), now)
        // The swipe has no count to show: the next open counts nothing new.
        XCTAssertEqual(TaskSeenStore.open(mac: mac, job: 7, updatedAt: item.updatedAt, defaults: defaults), 0)
        defaults.removePersistentDomain(forName: "TaskUITests137")
    }

    #if DEBUG
    /// The sample jobs show every rule: Ready for review, Could not finish, and two Done jobs.
    func testTheSampleJobsCoverTheDoneRules() {
        let items = TaskSamples.jobs.compactMap { job in
            TaskItem(job: job)?.seen(TaskSamples.seenJobs.contains(job.id) ? job.updatedAt : nil)
        }
        let states = Set(items.map(\.look.state))
        XCTAssertTrue(states.isSuperset(of: [.ready, .failed, .done, .working, .needsInput, .yourTurn]))
        XCTAssertEqual(items.filter { TaskScope.today.includes($0, now: .now) }.count, items.count - 2)
        XCTAssertEqual(TaskGroup.make(items).last?.items.compactMap(\.jobID), [47, 48])
    }
    #endif

    // MARK: Verbs and decoding

    func testTheFourTaskVerbsAreAllowed() throws {
        for verb in ["tasks", "task-add", "task-finish", "task-del"] {
            XCTAssertTrue(AssistantRequest.verbs.contains(verb), verb)
        }
        XCTAssertEqual(try AssistantRequest.line("task-finish", [4]), "task-finish 4")
        XCTAssertTrue(try AssistantRequest.line("task-add", payload: ["title": "Buy milk"]).hasPrefix("task-add "))
        XCTAssertFalse(AssistantRequest.verbs.contains("task-edit"), "Phase 1 does not rename or move a task")
    }

    func testATaskDecodesFromTheMini() throws {
        let json = """
        {"tasks": [{"id": 3, "title": "Renew the registration", "repo": null, "repo_listed": null,
                    "due": "2026-12-31", "done": false, "channel": null,
                    "created_at": "2026-12-10T09:00:00-05:00", "finished_at": null}]}
        """
        let reply = try Assistant.decoder().decode(AssistantReply.Tasks.self, from: Data(json.utf8))
        XCTAssertEqual(reply.tasks.first?.title, "Renew the registration")
        XCTAssertEqual(reply.tasks.first?.due, "2026-12-31")
        XCTAssertEqual(reply.tasks.first?.done, false)
        let item = TaskItem(note: reply.tasks[0])
        XCTAssertEqual(item.kind, .note(3))
        XCTAssertNil(item.repo)
        XCTAssertNotNil(item.detail)
    }
}
