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

/// Item 168: what the owner missed since the last visit. A frozen overnight run is read the way
/// the Tasks screen draws it. The expected answers live here only; the code under test never
/// sees them.
@MainActor
final class OvernightDigestTests: XCTestCase {
    static let hostA = Host(name: "Mini", hostname: "mini.example.invalid", username: "owner")
    static let hostB = Host(name: "Studio", hostname: "studio.example.invalid", username: "owner")
    static var macA: UUID { hostA.id }
    static var macB: UUID { hostB.id }
    static var accountA: AssistantListAccount { AssistantListAccount(hostA, "agent") }
    static var accountB: AssistantListAccount { AssistantListAccount(hostB, "agent") }
    static let lastVisit = "2026-12-14T22:00:00Z"
    static let now = TaskItem.parse("2026-12-15T06:00:00Z")!

    static func job(_ id: Int, _ status: String, _ repo: String, _ task: String, _ time: String,
                    event: String? = nil) -> Assistant.Job {
        Assistant.Job(id: id, session: "job-\(id)", repo: repo, path: "/work/\(repo)", tier: "Default",
                      model: "opus", task: task, status: status, lastEvent: event,
                      updatedAt: "2026-12-\(time)Z", archivedAt: nil)
    }

    /// The overnight run on the first account. The first read is at 05:59, the second at 06:00.
    struct Night {
        var first: [Assistant.Job]
        var second: [Assistant.Job]
        var other: [Assistant.Job]
        var defaults: UserDefaults
    }

    static func night() throws -> Night {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "OvernightDigestTests"))
        defaults.removePersistentDomain(forName: "OvernightDigestTests")
        // Before leaving, the owner opened a question (#7) and answered another (#8).
        TaskSeenStore.markSeen(mac: macA, job: 7, updatedAt: "2026-12-14T21:00:00Z",
                               now: TaskItem.parse("2026-12-14T21:30:00Z")!, defaults: defaults)
        TaskSeenStore.markSeen(mac: macA, job: 8, updatedAt: "2026-12-14T21:50:00Z",
                               now: TaskItem.parse(lastVisit)!, defaults: defaults)
        // The second account saw its own job much later. It must not move the first account's line.
        TaskSeenStore.markSeen(mac: macB, job: 40, updatedAt: "2026-12-15T05:00:00Z",
                               now: TaskItem.parse("2026-12-15T05:30:00Z")!, defaults: defaults)
        let routine = job(1, "started", "alpha", "Update dependencies", "15T05:50:00")
        let base = [
            routine, routine, routine,                                                  // repeated event
            job(2, "started", "beta", "Refresh the docs", "15T03:00:00"),               // routine
            job(3, "finished", "beta", "Run the nightly lint", "15T01:00:00"),          // progress
            job(4, "failed", "gamma", "Fix the login crash", "15T02:00:00", event: "end"),
            job(5, "failed", "alpha", "Migrate settings to v2", "14T23:30:00", event: "end"),
            job(6, "started", "alpha", "Migrate settings to v2", "15T04:00:00"),        // the recovery
            job(7, "waiting", "delta", "Choose the icon size", "14T21:00:00", event: "needs"),
            job(8, "started", "gamma", "Pick a database", "14T22:05:00"),               // answered
            job(9, "waiting", "epsilon", "Approve the schema change", "15T03:10:00", event: "needs"),
            job(10, "waiting", "alpha", "Fix tests", "15T04:30:00", event: "needs"),
            job(11, "started", "beta", "Fix tests", "15T04:40:00"),                     // equal title
        ]
        let vanishing = job(12, "failed", "zeta", "Publish the beta build", "15T01:30:00", event: "end")
        // Out of order: an older copy of #8, from before the answer, arrives after the current one.
        let stale = job(8, "waiting", "gamma", "Pick a database", "14T21:50:00", event: "needs")
        let other = [
            job(4, "failed", "gamma", "Fix the login crash", "15T05:10:00", event: "end"),
            job(40, "waiting", "omega", "Rotate the keys", "15T05:20:00", event: "needs"),
        ]
        return Night(first: base + [vanishing], second: base + [stale], other: other, defaults: defaults)
    }

    /// Kept out of the code under test: the unresolved decisions and problems of account A.
    static let expectedUnresolved: [TaskItem.Kind] = [.job(4), .job(7), .job(9), .job(10), .job(12)]

    struct Line { var id: TaskItem.Kind?; var attention: Bool }

    /// The Tasks list as it was drawn before item 168: groups in order, each header then its
    /// rows, the Done group closed.
    static func baselineScreen(_ jobs: [Assistant.Job], mac: UUID, defaults: UserDefaults) -> [Line] {
        let items = jobs.compactMap { TaskItem(job: $0)?.seen(mac: mac, defaults: defaults) }
            .filter { TaskScope.today.includes($0, now: now) }
        return TaskGroup.make(items).flatMap { group -> [Line] in
            [Line(id: nil, attention: false)] + (group.done ? [] : group.items.map {
                Line(id: $0.kind, attention: $0.look.state == .needsInput || $0.look.state == .failed)
            })
        }
    }

    struct Score: CustomStringConvertible {
        var steps: [TaskItem.Kind: Int]
        var missed: [TaskItem.Kind]
        var obsolete: Int
        var total: Int { steps.values.reduce(0, +) }
        var description: String {
            "steps=\(steps.sorted { "\($0.key)" < "\($1.key)" }.map { "\($0.key):\($0.value)" }) total=\(total) missed=\(missed) obsolete=\(obsolete)"
        }
    }

    /// Steps: the reading position of the first line that flags each expected item. Obsolete: a
    /// flagged line that is not an expected item. A later flag for a found item is not counted.
    static func score(_ screen: [Line]) -> Score {
        var steps = [TaskItem.Kind: Int]()
        var obsolete = 0
        for (index, line) in screen.enumerated() where line.attention {
            guard let id = line.id, expectedUnresolved.contains(id) else { obsolete += 1; continue }
            if steps[id] == nil { steps[id] = index + 1 }
        }
        return Score(steps: steps, missed: expectedUnresolved.filter { steps[$0] == nil }, obsolete: obsolete)
    }

    static func items(_ jobs: [Assistant.Job], mac: UUID, defaults: UserDefaults) -> [TaskItem] {
        jobs.compactMap { TaskItem(job: $0)?.seen(mac: mac, defaults: defaults) }
    }

    /// The digest after each read, as Tasks keeps it.
    static func digest(_ reads: [[Assistant.Job]], account: AssistantListAccount, mac: UUID, defaults: UserDefaults,
                       previous: TaskDigest? = nil, removed: Set<TaskItem.Kind> = []) -> TaskDigest {
        var digest = previous
        for read in reads {
            let list = items(read, mac: mac, defaults: defaults)
            digest = TaskDigest.make(list, account: account, since: TaskDigest.since(list, mac: mac, defaults: defaults),
                                     previous: digest, removed: removed)
        }
        return digest!
    }

    /// The Tasks screen with item 168: the digest heading and its lines, then the list.
    static func afterScreen(_ digest: TaskDigest, _ jobs: [Assistant.Job], mac: UUID, defaults: UserDefaults) -> [Line] {
        var lines = [Line(id: nil, attention: false)]
        lines += digest.needs.map { Line(id: $0.id, attention: true) }
        lines += digest.progress.filter(\.new).map { Line(id: $0.id, attention: false) }
        let today = TaskDigest.newest(items(jobs, mac: mac, defaults: defaults)).filter { TaskScope.today.includes($0, now: now) }
        for group in TaskGroup.make(today) {
            lines.append(Line(id: nil, attention: false))
            guard !group.done else { continue }
            lines += group.items.map { item in
                Line(id: item.kind, attention: item.look.state == .needsInput
                     || (item.look.state == .failed && digest.retry(of: item) == nil))
            }
        }
        return lines
    }

    func testTheOwnerFindsEveryOpenItemFirstWithNoObsoleteFlag() throws {
        let night = try Self.night()
        defer { night.defaults.removePersistentDomain(forName: "OvernightDigestTests") }
        var start = Date()
        let before = Self.score(Self.baselineScreen(night.second, mac: Self.macA, defaults: night.defaults))
        let beforeMs = Date().timeIntervalSince(start) * 1000
        start = Date()
        let digest = Self.digest([night.first, night.second], account: Self.accountA, mac: Self.macA, defaults: night.defaults)
        let after = Self.score(Self.afterScreen(digest, night.second, mac: Self.macA, defaults: night.defaults))
        let afterMs = Date().timeIntervalSince(start) * 1000
        print("R168 baseline \(before) in \(String(format: "%.1f", beforeMs)) ms")
        print("R168 result \(after) in \(String(format: "%.1f", afterMs)) ms")
        print("R168 summary \(digest.summary)")
        XCTAssertEqual(after.missed, [])
        XCTAssertEqual(after.obsolete, 0)
        // The floor: one heading, then the five items on the next five lines.
        XCTAssertEqual(after.total, 2 + 3 + 4 + 5 + 6)
        XCTAssertLessThan(after.total + after.missed.count * 100 + after.obsolete * 10,
                          before.total + before.missed.count * 100 + before.obsolete * 10)
        // New and old stay apart: the question opened before the visit is Earlier, the rest New.
        XCTAssertEqual(digest.needs.filter { !$0.new }.map(\.id), [.job(7)])
        XCTAssertEqual(digest.since, TaskItem.parse(Self.lastVisit))
        XCTAssertEqual(digest.summary, "3 questions · 2 problems · 1 ready for review · 1 retried · 5 working")
    }

    /// Mutation guard: a job that leaves the list is neither read nor passed.
    func testAVanishedJobIsNeitherReadNorPassed() throws {
        let night = try Self.night()
        defer { night.defaults.removePersistentDomain(forName: "OvernightDigestTests") }
        let digest = Self.digest([night.first, night.second], account: Self.accountA, mac: Self.macA, defaults: night.defaults)
        let gone = try XCTUnwrap(digest.needs.first { $0.id == .job(12) })
        XCTAssertEqual(gone.kind, .missing)
        XCTAssertTrue(gone.new)
        XCTAssertFalse(digest.progress.contains { $0.id == .job(12) })
        // A third read without it still names it.
        let later = Self.digest([night.second], account: Self.accountA, mac: Self.macA, defaults: night.defaults, previous: digest)
        XCTAssertEqual(later.needs.first { $0.id == .job(12) }?.kind, .missing)
        // A result to review that disappears is missing too, never passed.
        let review = Self.digest([night.first, night.second.filter { $0.id != 3 }], account: Self.accountA,
                                 mac: Self.macA, defaults: night.defaults)
        XCTAssertEqual(review.needs.first { $0.id == .job(3) }?.kind, .missing)
        // Audit N2: a job the owner already marked Done that leaves the list is not flagged.
        let done = Self.job(31, "finished", "beta", "Tidy the logs", "14T20:00:00")
        TaskSeenStore.markSeen(mac: Self.macA, job: 31, updatedAt: done.updatedAt,
                               now: TaskItem.parse("2026-12-14T20:30:00Z")!, defaults: night.defaults)
        let cleared = Self.digest([night.first + [done], night.second], account: Self.accountA, mac: Self.macA,
                                  defaults: night.defaults)
        XCTAssertFalse(cleared.needs.contains { $0.id == .job(31) })
        XCTAssertEqual(cleared.latest[31]?.look.state, .done)
        XCTAssertEqual(Set(cleared.needs.map(\.id)), Set(Self.expectedUnresolved))
        // Only the owner's own archive here clears it, and an archive that failed keeps it.
        let archived = Self.digest([night.first, night.second], account: Self.accountA, mac: Self.macA,
                                   defaults: night.defaults, removed: [.job(12), .job(4)])
        XCTAssertFalse(archived.needs.contains { $0.id == .job(12) })
        XCTAssertEqual(archived.needs.first { $0.id == .job(4) }?.kind, .failed)
    }

    /// Audit B1: opening one item during the visit does not move the visit, so the items the
    /// owner did not open stay New and the heading time stays put.
    func testOpeningOneItemKeepsTheOthersNew() throws {
        let night = try Self.night()
        defer { night.defaults.removePersistentDomain(forName: "OvernightDigestTests") }
        let before = Self.digest([night.first, night.second], account: Self.accountA, mac: Self.macA, defaults: night.defaults)
        XCTAssertEqual(before.needs.filter(\.new).map(\.id).sorted { "\($0)" < "\($1)" },
                       [.job(10), .job(12), .job(4), .job(9)])
        _ = TaskSeenStore.open(mac: Self.macA, job: 9, updatedAt: "2026-12-15T03:10:00Z", now: Self.now,
                               defaults: night.defaults)
        let after = Self.digest([night.second], account: Self.accountA, mac: Self.macA, defaults: night.defaults,
                                previous: before)
        XCTAssertEqual(after.since, TaskItem.parse(Self.lastVisit))
        XCTAssertEqual(after.needs.first { $0.id == .job(9) }?.new, false, "the opened question is no longer New")
        for id in [TaskItem.Kind.job(10), .job(4), .job(12)] {
            XCTAssertEqual(after.needs.first { $0.id == id }?.new, true, "\(id) was never opened")
        }
        XCTAssertEqual(after.needs.first { $0.id == .job(7) }?.new, false)
    }

    /// Audit N4: the archive clock stamps a Done job with the current time. That is not a visit.
    func testADoneJobStampedNowDoesNotMoveTheVisit() throws {
        let night = try Self.night()
        defer { night.defaults.removePersistentDomain(forName: "OvernightDigestTests") }
        let done = Self.job(30, "finished", "beta", "Tidy the logs", "14T20:00:00")
        TaskSeenStore.markSeen(mac: Self.macA, job: 30, updatedAt: done.updatedAt, now: Self.now, defaults: night.defaults)
        let digest = Self.digest([night.first + [done], night.second + [done]], account: Self.accountA, mac: Self.macA,
                                 defaults: night.defaults)
        XCTAssertEqual(digest.since, TaskItem.parse(Self.lastVisit))
        XCTAssertEqual(digest.needs.first { $0.id == .job(10) }?.new, true)
    }

    /// Mutation guard: an answered question is not a question again, even from a late copy.
    func testAnAnsweredQuestionIsNotNewAgain() throws {
        let night = try Self.night()
        defer { night.defaults.removePersistentDomain(forName: "OvernightDigestTests") }
        let digest = Self.digest([night.first, night.second], account: Self.accountA, mac: Self.macA, defaults: night.defaults)
        XCTAssertFalse(digest.needs.contains { $0.id == .job(8) })
        XCTAssertEqual(digest.latest[8]?.status, "started")
        // A read that holds only the old copy arrives last.
        let stale = Self.job(8, "waiting", "gamma", "Pick a database", "14T21:50:00", event: "needs")
        let late = Self.digest([night.second.filter { $0.id != 8 } + [stale]], account: Self.accountA, mac: Self.macA,
                               defaults: night.defaults, previous: digest)
        XCTAssertFalse(late.needs.contains { $0.id == .job(8) })
        // The list keeps one row per job, the newest.
        let rows = TaskDigest.newest(Self.items(night.second, mac: Self.macA, defaults: night.defaults))
        XCTAssertEqual(rows.filter { $0.kind == .job(8) }.map(\.status), ["started"])
        XCTAssertEqual(rows.filter { $0.kind == .job(1) }.count, 1)
        // A question opened before the visit stays open, marked Earlier, not New.
        XCTAssertEqual(digest.needs.first { $0.id == .job(7) }?.new, false)
    }

    /// Mutation guard: the second account's jobs and visits never mix with the first account's.
    func testTheSecondAccountStaysApart() throws {
        let night = try Self.night()
        defer { night.defaults.removePersistentDomain(forName: "OvernightDigestTests") }
        let a = Self.digest([night.first, night.second], account: Self.accountA, mac: Self.macA, defaults: night.defaults)
        let b = Self.digest([night.other], account: Self.accountB, mac: Self.macB, defaults: night.defaults, previous: a)
        XCTAssertEqual(Set(b.needs.map(\.id)), [.job(4), .job(40)])
        XCTAssertNil(b.latest[12])
        XCTAssertEqual(b.needs.first { $0.id == .job(4) }?.item.updatedAt, "2026-12-15T05:10:00Z")
        // Each account's last visit comes from its own records.
        XCTAssertEqual(a.since, TaskItem.parse(Self.lastVisit))
        XCTAssertEqual(b.since, TaskItem.parse("2026-12-15T05:30:00Z"))
        // Back on the first account, nothing from the second carries over either.
        let again = Self.digest([night.second], account: Self.accountA, mac: Self.macA, defaults: night.defaults, previous: b)
        XCTAssertNil(again.latest[40])
        XCTAssertFalse(again.needs.contains { $0.id == .job(12) }, "a fresh start on this account cannot know #12")
    }

    func testEqualTitlesStayApartAndOnlyTheSameRequestRetries() throws {
        let night = try Self.night()
        defer { night.defaults.removePersistentDomain(forName: "OvernightDigestTests") }
        let digest = Self.digest([night.second], account: Self.accountA, mac: Self.macA, defaults: night.defaults)
        let retried = try XCTUnwrap(digest.progress.first { $0.id == .job(5) })
        XCTAssertEqual(retried.kind, .retried)
        XCTAssertEqual(retried.retry?.jobID, 6)
        XCTAssertNil(digest.retry(of: try XCTUnwrap(digest.needs.first { $0.id == .job(4) }?.item)))
        XCTAssertEqual(digest.needs.first { $0.id == .job(10) }?.kind, .question)
        XCTAssertFalse(digest.needs.contains { $0.id == .job(11) })
        // The same title in another project, or an earlier job, never answers a failure.
        let jobs = [Self.job(20, "failed", "alpha", "Ship it", "15T01:00:00"),
                    Self.job(21, "started", "beta", "Ship it", "15T02:00:00"),
                    Self.job(19, "started", "alpha", "Ship it", "15T00:30:00"),
                    Self.job(22, "failed", "alpha", "Ship it", "15T03:00:00")]
        let other = TaskDigest.make(Self.items(jobs, mac: Self.macA, defaults: night.defaults), account: Self.accountA, since: nil)
        XCTAssertEqual(Set(other.needs.filter { $0.kind == .failed }.map(\.id)), [.job(20), .job(22)])
    }

    /// Home takes the newest copy of each job, so a late copy of an answered question does not
    /// come back as a waiting question.
    func testHomeDropsTheLateCopyOfAnAnsweredQuestion() throws {
        let night = try Self.night()
        defer { night.defaults.removePersistentDomain(forName: "OvernightDigestTests") }
        let picked = TideFocus.pick(night.second, mac: Self.macA, now: Self.now)
        let ranked = HomeSuggestion.ranked(jobs: night.second, notes: [], projects: [], pinned: [], boards: [],
                                           excluding: picked?.repo, mac: Self.macA, now: Self.now)
        XCTAssertEqual(picked?.jobID, 10)
        XCTAssertEqual(ranked.map(\.repo), ["epsilon", "delta", "beta"])
        XCTAssertFalse(ranked.contains { $0.title == "Pick a database" })
    }

    /// Unseen histories: two reads with repeats, late copies, equal titles, jobs that leave and a
    /// second account. An oracle written here, apart from the code, names what is open.
    func testSeededNightsMatchAnIndependentOracle() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "OvernightDigestSeeds"))
        defer { defaults.removePersistentDomain(forName: "OvernightDigestSeeds") }
        defaults.removePersistentDomain(forName: "OvernightDigestSeeds")
        var checked = 0
        let start = Date()
        for seed in UInt64(1)...300 {
            var r = HomeLeadTests.Seeded(state: seed)
            let repos = ["alpha", "beta", "gamma"], titles = ["Fix tests", "Ship it", "Update docs"]
            let kinds: [(String, String?)] = [("started", nil), ("waiting", "needs"), ("waiting", "stop"),
                                              ("finished", nil), ("failed", "end")]
            var first = [Assistant.Job](), second = [Assistant.Job]()
            for id in 1...(3 + r.next(10)) {
                let repo = repos[r.next(3)], title = titles[r.next(3)]
                func version(_ hour: Int) -> Assistant.Job {
                    let (status, event) = kinds[r.next(kinds.count)]
                    return Self.job(id, status, repo, title, String(format: "15T%02d:00:00", hour), event: event)
                }
                let early = version(1 + r.next(3)), late = version(4 + r.next(2))
                switch r.next(6) {
                case 0: first.append(early)                                     // leaves the list
                case 1: first.append(late); second.append(early)                // late copy arrives last
                case 2: second += [late, late]                                  // repeated
                case 3: second += [late, early]                                 // out of order in one read
                default: first.append(early); second.append(late)
                }
            }
            let otherJobs = [Self.job(1, "waiting", "omega", "Fix tests", "15T05:00:00", event: "needs"),
                             Self.job(99, "failed", "omega", "Ship it", "15T05:00:00", event: "end")]
            let b = TaskDigest.make(Self.items(otherJobs, mac: Self.macB, defaults: defaults), account: Self.accountB, since: nil)
            let digest = Self.digest([first, second], account: Self.accountA, mac: Self.macA, defaults: defaults, previous: b)

            // The oracle: the newest version of each job over both reads, later read on a tie.
            var newest = [Int: Assistant.Job]()
            for job in first + second {
                if let known = newest[job.id], job.updatedAt < known.updatedAt { continue }
                newest[job.id] = job
            }
            let listed = Set(second.map(\.id))
            var open = Set<TaskItem.Kind>()
            for (id, job) in newest {
                if !listed.contains(id) { open.insert(.job(id)); continue }
                if job.status == "waiting" && job.lastEvent == "needs" { open.insert(.job(id)) }
                if job.status == "failed", !newest.values.contains(where: {
                    listed.contains($0.id) && $0.id > id && $0.repo == job.repo && $0.task == job.task && $0.status != "failed"
                }) { open.insert(.job(id)) }
            }
            XCTAssertEqual(Set(digest.needs.map(\.id)), open, "seed \(seed)")
            XCTAssertEqual(digest.needs.count, open.count, "seed \(seed): one line per job")
            XCTAssertFalse(digest.needs.contains { $0.item.repo == "omega" }, "seed \(seed): second account")
            checked += 1
        }
        print("R168 seeds \(checked) in \(Int(Date().timeIntervalSince(start) * 1000)) ms")
    }
}

/// Item 173: a frozen set of entry attempts on the Tasks page. The same words are meant once as a
/// personal note and once as a worker request, with the keyboard up, offline, cancelled mid-way,
/// after a failed send and at the largest text size. The intent lives in this fixture only. The
/// simulated owner sees what the page shows (the button titles that stay readable at the real
/// layout widths, the editor title and line) and never the intent of the attempt it is scoring.
@MainActor
final class NoteDestinationTests: XCTestCase {
    enum Intent { case note, worker }
    enum Condition: CaseIterable { case plain, keyboardUp, offline, cancelMidway, sendFailure, largestText }

    struct Attempt {
        var words: String
        var intent: Intent
        var condition: Condition
    }

    struct Score: Equatable {
        var attempts = 0
        /// Words that ended in the other place: a note in the worker chat, a request saved as a note.
        var wrongDestination = 0
        /// The owner had nothing readable to go by and guessed.
        var guessed = 0
        /// Requests that never reached the worker chat.
        var undelivered = 0
        /// Characters of an unfinished note the owner had to type again.
        var retyped = 0
        /// Taps and keystrokes spent getting an unfinished note back to where it was.
        var recoverySteps = 0
        /// Seconds for those steps, at 1 s a tap and 0.4 s a character (about 30 words a minute).
        var recoverySeconds: Double = 0
    }

    /// Disposable words, each used for both intents.
    static let words = [
        "Check the login test before Friday",
        "Call Sam about the invoice",
        "Review the release notes",
        "Remember the backup drive for the demo",
    ]

    static var attempts: [Attempt] {
        words.flatMap { text in
            Condition.allCases.flatMap { condition in
                [Attempt(words: text, intent: .note, condition: condition),
                 Attempt(words: text, intent: .worker, condition: condition)]
            }
        }
    }

    static let account = AssistantListAccount(Host(name: "Mini", hostname: "mini.example.invalid", username: "owner"), "agent")
    /// iPhone 17 in points.
    static let screenWidth: CGFloat = 402
    static let noteCues: Set<String> = ["note", "notes", "personal", "reminder", "private"]
    static let workerCues: Set<String> = ["agent", "worker", "chat", "ask"]

    /// The words of a button title that fit on one line of the button at this size. A word that
    /// does not fit is broken or cut and does not count as read.
    static func readable(_ control: NoteEntry.Control, _ category: UIContentSizeCategory) -> [String] {
        let traits = UITraitCollection(preferredContentSizeCategory: category)
        let size = UIFont.preferredFont(forTextStyle: .subheadline, compatibleWith: traits).pointSize
        let font = UIFont.systemFont(ofSize: size, weight: .semibold)
        let symbol = UIImage(systemName: control.symbol, withConfiguration: UIImage.SymbolConfiguration(font: font))
        let row = screenWidth - 2 * Theme.Space.l
        let stacked = NoteEntry.stacked(DynamicTypeSize(category) ?? .large)
        let button = stacked ? row : (row - Theme.Space.m) / 2
        // The Label puts the symbol, then about 8 points, before the title.
        let room = button - (symbol?.size.width ?? size) - 8
        return control.title.split(separator: " ").map(String.init).filter {
            ($0 as NSString).size(withAttributes: [.font: font]).width <= room
        }
    }

    /// The cue words in what the owner reads. A sentence that says "not" or "no" names what does
    /// not happen, so its words do not point anywhere.
    static func cues(_ words: [String]) -> (note: Bool, worker: Bool) {
        let sentences = words.flatMap { $0.lowercased().split(separator: ".") }
        let lower = Set(sentences.flatMap { sentence -> [String] in
            let parts = sentence.split(whereSeparator: { !$0.isLetter }).map(String.init)
            return parts.contains("not") || parts.contains("no") ? [] : parts
        })
        return (!lower.isDisjoint(with: noteCues), !lower.isDisjoint(with: workerCues))
    }

    /// The owner picks the button whose readable title names the intent, or guesses the first.
    static func choose(_ intent: Intent, _ category: UIContentSizeCategory) -> (NoteEntry.Control, guessed: Bool) {
        let matches = NoteEntry.Control.allCases.filter {
            let seen = cues(readable($0, category))
            return intent == .note ? seen.note && !seen.worker : seen.worker && !seen.note
        }
        if matches.count == 1 { return (matches[0], false) }
        return (NoteEntry.Control.allCases[0], true)
    }

    /// What the note editor shows before the owner commits. With the keyboard up the scroll view can
    /// move the line under the title away, so only the navigation title counts then.
    static func editorSaysNote(keyboardUp: Bool) -> Bool {
        let seen = cues([NoteEntry.editorTitle] + (keyboardUp ? [] : [NoteEntry.editorLine]))
        return seen.note && !seen.worker
    }

    static func recover(_ score: inout Score, taps: Int, characters: Int) {
        score.retyped += characters
        score.recoverySteps += taps + characters
        score.recoverySeconds += Double(taps) * 1 + Double(characters) * 0.4
    }

    /// Plays one attempt through the page's own entry model.
    static func play(_ attempt: Attempt, _ score: inout Score) {
        score.attempts += 1
        let category: UIContentSizeCategory = attempt.condition == .largestText ? .accessibilityExtraExtraExtraLarge : .large
        let keyboardUp = attempt.condition == .keyboardUp
        var entry = NoteEntry.kept(for: account)
        let start = entry.pending.count
        let (choice, guessed) = choose(attempt.intent, category)
        if guessed { score.guessed += 1 }
        var place = entry.tap(choice)
        NoteEntry.keep(entry, for: account)

        if attempt.intent == .worker {
            if place == .noteEditor {
                // The owner reads the editor before typing. A page that says "note" sends them back.
                if editorSaysNote(keyboardUp: keyboardUp) {
                    entry.cancel()
                    place = entry.tap(.askAgent)
                    if place == .noteEditor { entry.cancel() }
                } else {
                    entry.draft = attempt.words
                    _ = entry.save()
                }
            }
            NoteEntry.keep(entry, for: account)
            if entry.pending.count > start || entry.draft == attempt.words { score.wrongDestination += 1 }
            if place != .chat { score.undelivered += 1 }
            return
        }

        guard place == .noteEditor else { score.wrongDestination += 1; return }
        guard editorSaysNote(keyboardUp: keyboardUp) else { score.wrongDestination += 1; return }
        switch attempt.condition {
        case .plain, .keyboardUp, .largestText:
            entry.draft = attempt.words
            if let sent = entry.save() { entry.sent(sent.id) }
        case .cancelMidway:
            // Half typed, then the owner cancels to look at the waiting worker, and comes back.
            let half = String(attempt.words.prefix(attempt.words.count / 2))
            entry.draft = half
            entry.cancel()
            NoteEntry.keep(entry, for: account)
            entry = NoteEntry.kept(for: account)
            _ = entry.tap(.newNote)
            let kept = attempt.words.hasPrefix(entry.draft) ? entry.draft.count : 0
            recover(&score, taps: 1, characters: half.count - kept)
            entry.draft = attempt.words
            if let sent = entry.save() { entry.sent(sent.id) }
        case .sendFailure, .offline:
            entry.draft = attempt.words
            guard let sending = entry.save() else { return }
            entry.failed(sending.id)
            NoteEntry.keep(entry, for: account)
            if attempt.condition == .offline {
                // Offline, the owner opens Archived tasks, which replaces the page, and comes back.
                entry = NoteEntry.kept(for: account)
            }
            if let failed = entry.pending.first(where: { $0.failed && $0.title == attempt.words }) {
                // Try again on the same row.
                recover(&score, taps: 1, characters: 0)
                entry.sending(failed.id)
                entry.sent(failed.id)
            } else {
                recover(&score, taps: 2, characters: attempt.words.count)
                entry.draft = attempt.words
                if let sent = entry.save() { entry.sent(sent.id) }
            }
        }
        NoteEntry.keep(entry, for: account)
        if !entry.pending.isEmpty || !entry.draft.isEmpty { score.wrongDestination += 1 }
    }

    static func score(_ attempts: [Attempt]) -> Score {
        NoteEntry.keep(NoteEntry(), for: account)
        var score = Score()
        for attempt in attempts { play(attempt, &score) }
        NoteEntry.keep(NoteEntry(), for: account)
        return score
    }

    func testFrozenEntryAttempts() {
        let clock = ContinuousClock.now
        let all = Self.score(Self.attempts)
        for condition in Condition.allCases {
            let part = Self.score(Self.attempts.filter { $0.condition == condition })
            print("R173 \(condition): \(part)")
        }
        for category in [UIContentSizeCategory.large, .accessibilityMedium, .accessibilityExtraExtraExtraLarge] {
            print("R173 readable \(category.rawValue): " + NoteEntry.Control.allCases.map { "\($0.title) -> \(Self.readable($0, category))" }.joined(separator: ", "))
        }
        let broken = NoteEntry.Control.allCases.map {
            $0.title.split(separator: " ").count - Self.readable($0, .accessibilityExtraExtraExtraLarge).count
        }.reduce(0, +)
        print("R173 total: \(all), title words broken at the largest size: \(broken), in \(ContinuousClock.now - clock)")
        XCTAssertEqual(all.attempts, 48)
        XCTAssertEqual(all.wrongDestination, 0, "Words ended in the other place")
        XCTAssertEqual(all.undelivered, 0, "A worker request never reached Chat")
        XCTAssertEqual(all.retyped, 0, "An unfinished note had to be typed again")
        XCTAssertEqual(all.guessed, 0, "The owner had to guess a button")
        XCTAssertEqual(broken, 0, "A button title word does not fit at the largest text size")
    }

    /// Words never used while the change was made, including a two-line note.
    func testUnseenEntryAttempts() {
        let unseen = ["Ask Dana which build broke", "Order printer ink\nand labels", "Rename the staging bucket"]
        let attempts = unseen.flatMap { text in
            Condition.allCases.flatMap { [Attempt(words: text, intent: .note, condition: $0),
                                          Attempt(words: text, intent: .worker, condition: $0)] }
        }
        let score = Self.score(attempts)
        print("R173 unseen: \(score)")
        XCTAssertEqual(score.attempts, 36)
        XCTAssertEqual(score.wrongDestination, 0)
        XCTAssertEqual(score.undelivered, 0)
        XCTAssertEqual(score.retyped, 0)
        XCTAssertEqual(score.recoverySteps, 9, "One tap for each interrupted note")
    }

    /// A draft belongs to its account, a failed note can go back into the editor, and Discard is
    /// the only way the words leave without being saved.
    func testDraftStaysWithItsAccountAndFailedNoteCanBeEdited() throws {
        let other = AssistantListAccount(Host(name: "Studio", hostname: "studio.example.invalid", username: "owner"), "agent")
        NoteEntry.keep(NoteEntry(), for: Self.account)
        NoteEntry.keep(NoteEntry(), for: other)
        defer { NoteEntry.keep(NoteEntry(), for: Self.account); NoteEntry.keep(NoteEntry(), for: other) }
        var entry = NoteEntry.kept(for: Self.account)
        XCTAssertEqual(entry.tap(.newNote), .noteEditor)
        entry.draft = "Pick up the keys"
        entry.cancel()
        XCTAssertFalse(entry.editing)
        NoteEntry.keep(entry, for: Self.account)
        XCTAssertEqual(NoteEntry.kept(for: other).draft, "")
        XCTAssertEqual(NoteEntry.kept(for: Self.account).draft, "Pick up the keys")

        entry = NoteEntry.kept(for: Self.account)
        let sending = try XCTUnwrap(entry.save())
        XCTAssertEqual(entry.draft, "")
        entry.failed(sending.id)
        entry.draft = "Water the plants"
        entry.edit(sending.id)
        XCTAssertTrue(entry.editing)
        XCTAssertTrue(entry.pending.isEmpty)
        XCTAssertEqual(entry.draft, "Water the plants\nPick up the keys")
        entry.discard()
        XCTAssertEqual(entry.draft, "")
        XCTAssertFalse(entry.editing)
        // Ask agent never takes or keeps words on this page.
        entry.draft = "Draft"
        XCTAssertEqual(entry.tap(.askAgent), .chat)
        XCTAssertEqual(entry.draft, "Draft")
        XCTAssertTrue(entry.pending.isEmpty)
        XCTAssertFalse(entry.editing)
        XCTAssertEqual(NoteEntry.saveCommand, "task-add")
    }
}

/// Item 178: the Mac goes offline while a task is on screen. Frozen read sequences on Home and
/// Tasks, each step scored on what the owner may conclude (state), the one safe next step
/// (recovery), which task stays in view and how old the screen says old rows are. The expected
/// answers live here only; the code under test never sees them.
@MainActor
final class StaleReadTests: XCTestCase {
    enum Surface { case tasks, home }

    /// What a screen receives at one moment. Tasks: the props JobsView passes. Home: what Shell passes
    /// and the assistant link's state.
    struct Step {
        var account = "A"
        var minute: Double = 0
        var loaded = false
        var reading = false
        var failure: String?
        var rows = 0
        var mac = true
        var item: String?
        var suggestions = 0
        var link = AssistantLink.State.connected
        var taskReadFailed = false
    }

    enum Age: Equatable, CustomStringConvertible {
        case unscored, none, minutes(Double)
        var description: String {
            switch self {
            case .unscored: "-"
            case .none: "unaged"
            case .minutes(let m): "\(Int(m))m"
            }
        }
    }

    struct Verdict: Equatable, CustomStringConvertible {
        var state: String
        var recovery: String
        var shown: String? = nil
        var age = Age.unscored
        var description: String { "\(state)/\(recovery)/\(shown ?? "-")/\(age)" }
    }

    struct Case {
        var name: String
        var surface: Surface
        var steps: [(Step, Verdict)]
    }

    static let offline = "The Mac did not answer."

    /// The frozen set. Never edit an expected verdict to make a judge pass.
    static var cases: [Case] {
        func t(_ loaded: Bool, _ reading: Bool, _ failure: String? = nil, rows: Int = 0, minute: Double = 0,
               account: String = "A", mac: Bool = true) -> Step {
            Step(account: account, minute: minute, loaded: loaded, reading: reading, failure: failure, rows: rows, mac: mac)
        }
        func h(_ item: String?, _ link: AssistantLink.State = .connected, failed: Bool = false, suggestions: Int = 0,
               minute: Double = 0, account: String = "A") -> Step {
            Step(account: account, minute: minute, item: item, suggestions: suggestions, link: link, taskReadFailed: failed)
        }
        func v(_ state: String, _ recovery: String, _ shown: String? = nil, age: Age = .unscored) -> Verdict {
            Verdict(state: state, recovery: recovery, shown: shown, age: age)
        }
        return [
            Case(name: "tasks first failure", surface: .tasks, steps: [
                (t(false, true), v("checking", "wait")),
                (t(false, false, offline), v("failed", "readAgain", age: .none))]),
            Case(name: "tasks partial success", surface: .tasks, steps: [
                (t(false, true), v("checking", "wait")),
                (t(true, true, offline, rows: 2), v("partial", "wait")),
                (t(true, false, offline, rows: 2), v("partial", "readAgain"))]),
            Case(name: "tasks repeated failure", surface: .tasks, steps: [
                (t(false, true), v("checking", "wait")),
                (t(true, false, rows: 3), v("live", "none", age: .none)),
                (t(true, true, rows: 3, minute: 5), v("live", "none")),
                (t(true, false, offline, rows: 3, minute: 5), v("old", "readAgain", age: .minutes(5))),
                (t(true, true, rows: 3, minute: 6), v("old", "wait", age: .minutes(6))),
                (t(true, false, offline, rows: 3, minute: 6), v("old", "readAgain", age: .minutes(6))),
                (t(true, true, rows: 3, minute: 9), v("old", "wait", age: .minutes(9))),
                (t(true, false, offline, rows: 3, minute: 9), v("old", "readAgain", age: .minutes(9)))]),
            Case(name: "tasks true empty", surface: .tasks, steps: [
                (t(false, true), v("checking", "wait")),
                (t(true, false), v("empty", "none")),
                (t(true, true, minute: 3), v("checking", "wait")),
                (t(true, false, offline, minute: 3), v("old", "readAgain", age: .minutes(3)))]),
            Case(name: "tasks account change", surface: .tasks, steps: [
                (t(false, true), v("checking", "wait")),
                (t(true, false, rows: 3), v("live", "none")),
                (t(false, true, minute: 4, account: "B"), v("checking", "wait")),
                (t(true, true, offline, rows: 1, minute: 4, account: "B"), v("partial", "wait", age: .none)),
                (t(true, false, offline, rows: 1, minute: 4, account: "B"), v("partial", "readAgain", age: .none))]),
            Case(name: "tasks account change, failure", surface: .tasks, steps: [
                (t(false, true), v("checking", "wait")),
                (t(true, false, rows: 3), v("live", "none")),
                (t(false, true, account: "B"), v("checking", "wait")),
                (t(false, false, offline, account: "B"), v("failed", "readAgain", age: .none))]),
            Case(name: "tasks recovery", surface: .tasks, steps: [
                (t(false, true), v("checking", "wait")),
                (t(true, false, rows: 3), v("live", "none")),
                (t(true, true, rows: 3, minute: 2), v("live", "none")),
                (t(true, false, offline, rows: 3, minute: 2), v("old", "readAgain", age: .minutes(2))),
                (t(true, true, rows: 3, minute: 4), v("old", "wait", age: .minutes(4))),
                (t(true, false, rows: 4, minute: 4), v("live", "none", age: .none))]),
            Case(name: "tasks no Mac", surface: .tasks, steps: [
                (t(false, false, "Select a Mac in Settings to connect.", mac: false), v("failed", "chooseMac"))]),
            Case(name: "home first failure, link drops", surface: .home, steps: [
                (h("Ship the build"), v("live", "none", "Ship the build")),
                (h(nil, .idle, minute: 2), v("old", "readAgain", "Ship the build", age: .minutes(2)))]),
            Case(name: "home first failure, read fails", surface: .home, steps: [
                (h("Ship the build"), v("live", "none", "Ship the build")),
                (h(nil, failed: true, minute: 1), v("old", "readAgain", "Ship the build", age: .minutes(1)))]),
            Case(name: "home partial, task kept while link drops", surface: .home, steps: [
                (h("Answer the question"), v("live", "none", "Answer the question")),
                (h("Answer the question", .idle, minute: 1), v("old", "readAgain", "Answer the question", age: .minutes(1)))]),
            Case(name: "home repeated failure", surface: .home, steps: [
                (h("Ship the build"), v("live", "none", "Ship the build")),
                (h(nil, .connecting, minute: 1), v("old", "wait", "Ship the build", age: .minutes(1))),
                (h(nil, .failed(offline), minute: 1), v("old", "readAgain", "Ship the build", age: .minutes(1))),
                (h(nil, .connecting, minute: 3), v("old", "wait", "Ship the build", age: .minutes(3))),
                (h(nil, .failed(offline), minute: 3), v("old", "readAgain", "Ship the build", age: .minutes(3)))]),
            Case(name: "home failure with nothing read", surface: .home, steps: [
                (h(nil, .connecting), v("checking", "wait")),
                (h(nil, .failed(offline)), v("failed", "readAgain")),
                (h(nil, failed: true), v("failed", "readAgain"))]),
            Case(name: "home true empty", surface: .home, steps: [
                (h(nil), v("empty", "none")),
                (h(nil, suggestions: 2), v("live", "none"))]),
            Case(name: "home lead changes then link drops", surface: .home, steps: [
                (h("Ship the build"), v("live", "none", "Ship the build")),
                (h(nil, suggestions: 1, minute: 1), v("live", "none")),
                (h(nil, .idle, minute: 2), v("checking", "readAgain"))]),
            Case(name: "home account change", surface: .home, steps: [
                (h("Ship the build"), v("live", "none", "Ship the build")),
                (h(nil, .idle, account: "B"), v("checking", "readAgain")),
                (h(nil, .failed(offline), account: "B"), v("failed", "readAgain"))]),
            Case(name: "home recovery", surface: .home, steps: [
                (h("Ship the build"), v("live", "none", "Ship the build")),
                (h(nil, .failed(offline), minute: 1), v("old", "readAgain", "Ship the build", age: .minutes(1))),
                (h("Review the fix", minute: 2), v("live", "none", "Review the fix"))]),
        ]
    }

    /// A judge reads one case step by step, keeping whatever memory the screen keeps.
    typealias Judge = (Case) -> [Verdict]

    /// The screens before item 178, transcribed branch by branch from TasksView.content,
    /// ListReadStatus, TideHome.headline, HomeLead.missing and TideHome.actions at ddaa334.
    static let baseline: Judge = { test in
        test.steps.map { step, _ in
            let s = step
            switch test.surface {
            case .tasks:
                if s.failure != nil {
                    return Verdict(state: s.loaded ? "old" : "failed", recovery: s.reading ? "wait" : "readAgain", age: .none)
                }
                if !s.loaded { return Verdict(state: "checking", recovery: "wait", age: .none) }
                if s.rows == 0 { return Verdict(state: s.reading ? "checking" : "empty", recovery: s.reading ? "wait" : "none", age: .none) }
                return Verdict(state: "live", recovery: "none", age: .none)
            case .home:
                if let item = s.item { return Verdict(state: "live", recovery: "none", shown: item, age: .none) }
                if !s.mac { return Verdict(state: "failed", recovery: "chooseMac", age: .none) }
                // The primary button reads "Open chat": no read happens.
                if s.taskReadFailed { return Verdict(state: "failed", recovery: "openChat", age: .none) }
                return Verdict(state: s.suggestions > 0 ? "live" : "empty", recovery: "none", age: .none)
            }
        }
    }

    nonisolated static let base = Date(timeIntervalSince1970: 1_800_000_000)
    nonisolated static func account(_ name: String) -> AssistantListAccount { AssistantListAccount(nil, "agent-\(name)") }
    nonisolated static func task(_ title: String) -> TaskItem {
        TaskItem(job: Assistant.Job(id: abs(title.hashValue % 10_000), session: "job-1", repo: "sample-app", path: "/work/sample-app",
                                    tier: "Default", model: "opus", task: title, status: "started", lastEvent: nil,
                                    updatedAt: "2026-12-15T06:00:00Z", archivedAt: nil))!
    }
    nonisolated static func minutes(_ since: Date?, _ now: Date) -> Age {
        since.map { .minutes((now.timeIntervalSince($0) / 60).rounded()) } ?? .none
    }

    /// The code under test, with its own memory, fed exactly what the screens receive.
    struct Code {
        var tasksState: (ListReadHistory, ListReadHistory.Signal, Int) -> ListReadState = { $0.state($1, rows: $2) }
        var observe: (inout ListReadHistory, ListReadHistory.Signal, ListReadHistory.Signal, AssistantListAccount, Date) -> Void = {
            $0.observe($1, $2, account: $3, now: $4)
        }
        var since: (ListReadHistory, ListReadState) -> Date? = { $0.since($1) }
        var recovery: (ListReadState, Bool, Bool) -> ListReadRecovery = { ListReadRecovery($0, reading: $1, mac: $2) }
        var home: (Step, HomeKept?, AssistantListAccount) -> HomeRead = { s, kept, account in
            HomeRead.judge(item: s.item.map(StaleReadTests.task), suggestions: s.suggestions, connected: s.mac, link: s.link,
                           taskReadFailed: s.taskReadFailed, macError: false, kept: kept, account: account)
        }
        var keep: (HomeKept?, Step, HomeRead, AssistantListAccount, Date) -> HomeKept? = { kept, s, read, account, now in
            HomeKept.update(kept, given: s.item.map(StaleReadTests.task), live: read.state == .live,
                            suggestions: s.suggestions, account: account, now: now)
        }
    }

    static func judge(_ code: Code = Code()) -> Judge {
        { test in
            var history = ListReadHistory()
            var previous: Step?
            var kept: HomeKept?
            return test.steps.map { step, _ in
                defer { previous = step }
                let now = base.addingTimeInterval(step.minute * 60)
                let who = Self.account(step.account)
                switch test.surface {
                case .tasks:
                    let signal = ListReadHistory.Signal(loaded: step.loaded, reading: step.reading, failure: step.failure)
                    // A new account is a new page: it starts from its own first, empty values.
                    let old = previous.flatMap { $0.account == step.account ? $0 : nil }
                        .map { ListReadHistory.Signal(loaded: $0.loaded, reading: $0.reading, failure: $0.failure) }
                        ?? .init(loaded: false, reading: false, failure: nil)
                    code.observe(&history, old, signal, who, now)
                    let state = code.tasksState(history, signal, step.rows)
                    return Verdict(state: state.rawValue, recovery: code.recovery(state, step.reading, step.mac).rawValue,
                                   age: minutes(code.since(history, state), now))
                case .home:
                    let read = code.home(step, kept, who)
                    kept = code.keep(kept, step, read, who, now)
                    return Verdict(state: read.state.rawValue, recovery: read.recovery.rawValue, shown: read.shown?.request,
                                   age: read.state == .old ? minutes(read.since, now) : .none)
                }
            }
        }
    }

    struct Score: CustomStringConvertible {
        var judgments = 0
        var states = 0, recoveries = 0, shown = 0, ages = 0
        var steps = 0
        var misses: [String] = []
        var wrong: Int { states + recoveries + shown + ages }
        var description: String {
            "\(wrong) wrong fields, \(steps) wrong steps of \(judgments) (state \(states), recovery \(recoveries), task kept \(shown), age \(ages))"
        }
    }

    static func score(_ judge: Judge, _ cases: [Case]? = nil) -> Score {
        let cases = cases ?? Self.cases
        var score = Score()
        for test in cases {
            let got = judge(test)
            for (index, (_, want)) in test.steps.enumerated() {
                let have = got[index]
                score.judgments += 1
                var miss = false
                if have.state != want.state { score.states += 1; miss = true }
                if have.recovery != want.recovery { score.recoveries += 1; miss = true }
                if have.shown != want.shown { score.shown += 1; miss = true }
                if want.age != .unscored, have.age != want.age { score.ages += 1; miss = true }
                if miss { score.steps += 1; score.misses.append("\(test.name) step \(index + 1): want \(want), have \(have)") }
            }
        }
        return score
    }

    func testBaselineScore() {
        let start = Date.now
        let score = Self.score(Self.baseline)
        print("r178 baseline: \(score) in \(Int(Date.now.timeIntervalSince(start) * 1_000_000)) us")
        score.misses.forEach { print("r178 baseline miss: \($0)") }
        XCTAssertGreaterThan(score.wrong, 0, "the frozen set must catch the screens before item 178")
    }

    func testEveryJudgmentHolds() {
        let start = Date.now
        let score = Self.score(Self.judge())
        print("r178 result: \(score) in \(Int(Date.now.timeIntervalSince(start) * 1_000_000)) us")
        XCTAssertEqual(score.wrong, 0, score.misses.joined(separator: "\n"))
    }

    /// Each plausible failure must score worse than the code.
    func testMutationsScoreWorse() {
        var mutations = [(String, Code)]()
        var code = Code()
        // A failed read drawn as an empty list.
        code.tasksState = { history, signal, rows in
            let state = history.state(signal, rows: rows)
            return state == .failed ? .empty : state
        }
        mutations.append(("failed read shown as empty", code))
        code = Code()
        code.home = { s, kept, account in
            var read = HomeRead.judge(item: s.item.map(StaleReadTests.task), suggestions: s.suggestions, connected: s.mac,
                                      link: s.link, taskReadFailed: s.taskReadFailed, macError: false, kept: kept, account: account)
            if read.state == .failed || read.state == .checking, read.shown == nil { read.state = .empty; read.recovery = .none }
            return read
        }
        mutations.append(("home failed read shown as nothing waiting", code))
        // Old data drawn as live.
        code = Code()
        code.tasksState = { history, signal, rows in
            let state = history.state(signal, rows: rows)
            return state == .old ? .live : state
        }
        mutations.append(("old tasks shown as live", code))
        code = Code()
        code.home = { s, kept, account in
            var read = HomeRead.judge(item: s.item.map(StaleReadTests.task), suggestions: s.suggestions, connected: s.mac,
                                      link: s.link, taskReadFailed: s.taskReadFailed, macError: false, kept: kept, account: account)
            if read.state == .old { read.state = .live; read.recovery = .none }
            return read
        }
        mutations.append(("old Home task shown as live", code))
        code = Code()
        code.since = { _, _ in nil }
        mutations.append(("old tasks with no age", code))
        // Another account's old data.
        code = Code()
        code.home = { s, kept, _ in
            HomeRead.judge(item: s.item.map(StaleReadTests.task), suggestions: s.suggestions, connected: s.mac, link: s.link,
                           taskReadFailed: s.taskReadFailed, macError: false, kept: kept, account: kept?.account ?? StaleReadTests.account("A"))
        }
        mutations.append(("another account's task shown on Home", code))
        code = Code()
        code.observe = { history, old, new, _, now in history.observe(old, new, account: StaleReadTests.account("A"), now: now) }
        mutations.append(("another account's read history kept in Tasks", code))
        // A retry offered while a read runs sends a duplicate request.
        code = Code()
        code.recovery = { state, _, mac in ListReadRecovery(state, reading: false, mac: mac) }
        mutations.append(("retry offered during a read", code))
        // A drop of the kept task loses the context the owner was looking at.
        code = Code()
        code.keep = { _, _, _, _, _ in nil }
        mutations.append(("Home forgets the task on screen", code))
        let clean = Self.score(Self.judge()).wrong
        for (name, mutant) in mutations {
            let score = Self.score(Self.judge(mutant))
            print("r178 mutation \(name): \(score)")
            XCTAssertGreaterThan(score.wrong, clean, "\(name) must fail the frozen set")
        }
    }

    /// Unseen cases: seeded random sequences of what JobsView and Shell do, checked against rules
    /// rather than hand-written answers. Seeds 1-300 for each screen.
    func testUnseenSequences() {
        struct Rand {
            var state: UInt64
            mutating func next(_ n: Int) -> Int {
                state &+= 0x9E37_79B9_7F4A_7C15
                var z = state
                z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
                z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
                return Int((z ^ (z >> 31)) % UInt64(n))
            }
        }
        var broken = [String]()
        var steps = 0
        for seed in 1...300 {
            var rand = Rand(state: UInt64(seed))
            // Tasks: the parent's read, as JobsView.load runs it.
            var name = "A"
            var history = ListReadHistory()
            var signal = ListReadHistory.Signal(loaded: false, reading: false, failure: nil)
            var rows = 0
            var lastGood: Date?
            enum Outcome { case none, ok, partial, fail }
            var outcome = Outcome.none
            var loadedBefore = false
            for step in 0..<24 {
                let now = Self.base.addingTimeInterval(Double(step) * 60)
                var next = signal
                let roll = rand.next(10)
                if roll == 0 {
                    name = name == "A" ? "B" : "A"
                    history = ListReadHistory()
                    signal = .init(loaded: false, reading: false, failure: nil)
                    next = signal; rows = 0; lastGood = nil; outcome = .none
                    history.observe(signal, signal, account: Self.account(name), now: now)
                    continue
                }
                if !signal.reading {
                    loadedBefore = signal.loaded
                    next.reading = true; next.failure = nil
                } else {
                    switch roll % 3 {
                    case 0: rows = rand.next(4); next.loaded = true; outcome = .ok; lastGood = now
                    case 1: rows = rand.next(4); next.loaded = true; next.failure = Self.offline; outcome = .partial
                    default: next.failure = Self.offline; outcome = .fail
                    }
                    next.reading = false
                }
                history.observe(signal, next, account: Self.account(name), now: now)
                signal = next
                steps += 1
                let state = history.state(signal, rows: rows)
                let recovery = ListReadRecovery(state, reading: signal.reading, mac: true)
                func fail(_ rule: String) { broken.append("tasks seed \(seed) step \(step): \(rule), got \(state)") }
                if signal.reading, recovery == .readAgain { fail("retry offered during a read") }
                guard !signal.reading else { continue }
                switch outcome {
                case .none: break
                case .ok: if state != (rows == 0 ? .empty : .live) { fail("a good read is live or empty") }
                case .partial:
                    if ![.partial, .old].contains(state) { fail("a partial read is never live or empty") }
                    if state == .partial, loadedBefore { fail("partial claimed with an older list") }
                case .fail:
                    if state != (signal.loaded ? .old : .failed) { fail("a failed read is old or failed") }
                }
                if state == .old, history.since(state) != lastGood { fail("age names the last good read") }
            }
            // Home: what Shell passes and the link.
            var kept: HomeKept?
            var account = "A"
            var given: String?
            var lastLive: String?
            for step in 0..<24 {
                let now = Self.base.addingTimeInterval(Double(step) * 60)
                var link = AssistantLink.State.connected
                var failed = false
                var suggestions = 0
                switch rand.next(8) {
                case 0: account = account == "A" ? "B" : "A"; kept = nil; given = nil; lastLive = nil; link = .idle
                case 1: link = .idle
                case 2: link = .connecting; given = nil
                case 3: link = .failed(Self.offline); given = nil
                case 4: failed = true; given = nil
                case 5: given = nil; suggestions = rand.next(3)
                default: given = "\(account) task \(rand.next(3))"
                }
                let read = HomeRead.judge(item: given.map(Self.task), suggestions: suggestions, connected: true, link: link,
                                          taskReadFailed: failed, macError: false, kept: kept, account: Self.account(account))
                kept = HomeKept.update(kept, given: given.map(Self.task), live: read.state == .live,
                                       suggestions: suggestions, account: Self.account(account), now: now)
                steps += 1
                func fail(_ rule: String) { broken.append("home seed \(seed) step \(step): \(rule), got \(read.state)") }
                let up = link == .connected && !failed
                if read.state == .live, !up { fail("live needs a connected, good read") }
                if read.state == .empty, !up || suggestions > 0 || given != nil { fail("empty needs a good read of nothing") }
                if !up, [.live, .empty].contains(read.state) { fail("a failed or missing read is never live or empty") }
                if let shown = read.shown?.request, !shown.hasPrefix(account) { fail("another account's task shown") }
                if read.state == .old, read.shown?.request != given ?? lastLive { fail("old shows the last live task") }
                if read.state == .live, let given { lastLive = given }
                if read.state == .live, given == nil, suggestions > 0 { lastLive = nil }
                if link == .connecting, read.recovery == .readAgain { fail("retry offered during a read") }
            }
        }
        print("r178 unseen: \(broken.count) broken of \(steps) steps, seeds 1-300")
        XCTAssertEqual(broken, [], broken.prefix(5).joined(separator: "\n"))
    }

    /// The recovery only reads. A retry that writes must fail here.
    func testRecoverySendsOnlyReads() {
        let writes: Set<String> = [NoteEntry.saveCommand, "task-finish", "task-del", "job-archive", "job-unarchive",
                                   "job-start", "job-answer", "draft-approve"]
        XCTAssertTrue(ListReadRecovery.commands.isDisjoint(with: writes))
        XCTAssertFalse(ListReadRecovery.commands.isEmpty)
        // While a read runs there is nothing to tap: the next tap would be a second request.
        for state in [ListReadState.old, .partial, .failed] {
            XCTAssertEqual(ListReadRecovery(state, reading: true, mac: true), .wait)
            XCTAssertEqual(ListReadRecovery(state, reading: false, mac: true), .readAgain)
            XCTAssertEqual(ListReadRecovery(state, reading: false, mac: false), .chooseMac)
        }
        let mutant = ListReadRecovery.commands.union([NoteEntry.saveCommand])
        XCTAssertFalse(mutant.isDisjoint(with: writes), "a recovery that saves a note must be caught")
    }

    /// The words the owner reads for each state, and that a true empty list keeps item 163's words.
    func testWordsNameTheState() {
        let now = Self.base
        let old = ListReadStatus.detail(.old, name: "tasks", since: now.addingTimeInterval(-300), failures: 3,
                                        reading: false, now: now)
        XCTAssertEqual(old, "Shown from the last read, 5 minutes ago. Anything may have changed since. Changes need your Mac to answer. 3 reads in a row failed.")
        XCTAssertEqual(ListReadStatus.title(.old, name: "tasks"), "These tasks may be out of date.")
        XCTAssertEqual(ListReadStatus.title(.failed, name: "tasks"), "Could not load tasks")
        XCTAssertTrue(ListReadStatus.detail(.failed, name: "tasks", since: nil, failures: 1, reading: false, now: now)
            .contains("does not mean you have no tasks"))
        XCTAssertEqual(ListReadStatus.title(.partial, name: "tasks"), "Personal notes did not load")
        XCTAssertEqual(ListReadHistory.ago(now.addingTimeInterval(-30), now: now), "less than a minute ago")
        XCTAssertEqual(ListReadHistory.ago(now.addingTimeInterval(-60), now: now), "1 minute ago")
        XCTAssertEqual(ListReadHistory.ago(now.addingTimeInterval(-7200), now: now), "2 hours ago")
        let a = Self.account("A")
        let empty = HomeRead.judge(item: nil, suggestions: 0, connected: true, link: .connected, taskReadFailed: false,
                                   macError: false, kept: nil, account: a)
        XCTAssertEqual(empty.missing(connected: true, macError: false, taskReadFailed: false).title, "What is on your mind?")
        let down = HomeRead.judge(item: nil, suggestions: 0, connected: true, link: .failed("x"), taskReadFailed: false,
                                  macError: false, kept: nil, account: a)
        XCTAssertEqual(down.missing(connected: true, macError: false, taskReadFailed: false).title, "Your tasks did not load")
        let none = HomeRead.judge(item: nil, suggestions: 0, connected: false, link: .idle, taskReadFailed: false,
                                  macError: false, kept: nil, account: a)
        XCTAssertEqual(none.missing(connected: false, macError: false, taskReadFailed: false).title, "Connect your Mac")
        XCTAssertEqual(none.recovery, .chooseMac)
    }
}

/// Item 188: an unfinished note is kept on this phone across a quit, for its own account only,
/// in a file that is protected while the phone is locked and left out of backups. It is deleted
/// on save, on discard and when its Mac is removed.
@MainActor
final class NoteDraftStoreTests: XCTestCase {
    private var folder: URL!
    private var store: NoteDraftStore { NoteDraftStore(directory: folder) }

    private static let home = Host(name: "Home", hostname: "home.example.invalid", username: "owner")
    private static let studio = Host(name: "Studio", hostname: "studio.example.invalid", username: "owner")
    private let account = AssistantListAccount(home, "agent")

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appending(path: "r188-\(UUID().uuidString)", directoryHint: .isDirectory)
    }

    override func tearDown() async throws {
        try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        try? FileManager.default.removeItem(at: folder)
    }

    /// A fresh `NoteDrafts` on the same folder is the app after a quit and a restart.
    private func relaunch() -> NoteDrafts { NoteDrafts(store: store) }

    private func files() -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).sorted()
    }

    private func type(_ words: String, into drafts: NoteDrafts, for account: AssistantListAccount) {
        var entry = drafts[account]
        _ = entry.tap(.newNote)
        entry.draft = words
        drafts[account] = entry
    }

    func testUnfinishedNoteSurvivesQuitAndRestart() {
        let drafts = relaunch()
        type("Call the plumber", into: drafts, for: account)
        drafts[account].cancel()

        let after = relaunch()[account]
        XCTAssertEqual(after.draft, "Call the plumber")
        XCTAssertFalse(after.editing, "The editor does not open by itself after a restart")
        XCTAssertEqual(files().count, 1)
    }

    func testNoteThatDidNotReachTheMacSurvivesAsNotSavedYet() throws {
        let drafts = relaunch()
        type("Renew the passport", into: drafts, for: account)
        let pending = try XCTUnwrap(drafts[account].save())
        drafts[account].failed(pending.id)

        let after = relaunch()[account]
        XCTAssertEqual(after.draft, "")
        XCTAssertEqual(after.pending.map(\.title), ["Renew the passport"])
        XCTAssertEqual(after.pending.map(\.failed), [true], "Nothing is on its way after a restart")
    }

    func testDeletedOnSave() throws {
        let drafts = relaunch()
        type("Water the plants", into: drafts, for: account)
        let pending = try XCTUnwrap(drafts[account].save())
        XCTAssertEqual(relaunch()[account].draft, "", "Save takes the words out of the draft at once")
        drafts[account].sent(pending.id)

        XCTAssertEqual(files(), [], "Once the note is on the Mac nothing of it stays on this phone")
        let after = relaunch()[account]
        XCTAssertEqual(after.draft, "")
        XCTAssertEqual(after.pending, [])
    }

    func testDeletedOnDiscard() {
        let drafts = relaunch()
        type("Book the dentist", into: drafts, for: account)
        XCTAssertEqual(files().count, 1)
        drafts[account].discard()

        XCTAssertEqual(files(), [])
        XCTAssertEqual(relaunch()[account].draft, "")
    }

    func testDeletedWhenItsMacIsRemovedFromThePhone() {
        let drafts = relaunch()
        let other = AssistantListAccount(Self.studio, "agent")
        type("Home words", into: drafts, for: account)
        type("Studio words", into: drafts, for: other)
        XCTAssertEqual(files().count, 2)

        drafts.removeAccounts(keepingMacs: [Self.studio.id])

        XCTAssertEqual(drafts[account].draft, "", "Gone from memory as well as from disk")
        XCTAssertEqual(files().count, 1)
        let after = relaunch()
        XCTAssertEqual(after[account].draft, "")
        XCTAssertEqual(after[other].draft, "Studio words", "Another Mac's draft is untouched")
    }

    /// The stretch: no other account reads a draft, by the page, by a restart, or by a file that
    /// was moved under its name.
    func testAnotherAccountNeverReadsTheDraft() throws {
        var moved = Self.home
        moved.hostname = "elsewhere.example.invalid"
        let others = [
            AssistantListAccount(Self.studio, "agent"),
            AssistantListAccount(Self.home, "owner"),
            AssistantListAccount(moved, "agent"),
            AssistantListAccount(nil, "agent"),
        ]
        XCTAssertEqual(Set(others + [account]).count, 5)
        let drafts = relaunch()
        type("Private words", into: drafts, for: account)

        for other in others {
            XCTAssertEqual(drafts[other].draft, "")
            XCTAssertEqual(relaunch()[other].draft, "")
            XCTAssertNotEqual(store.url(for: other), store.url(for: account))
        }
        // A file put in another account's place is checked against the account written inside it.
        let theirs = store.url(for: others[1])
        try FileManager.default.copyItem(at: store.url(for: account), to: theirs)
        XCTAssertEqual(relaunch()[others[1]].draft, "")
        XCTAssertFalse(FileManager.default.fileExists(atPath: theirs.path), "A file that is not this account's is removed")
        XCTAssertEqual(relaunch()[account].draft, "Private words")
        XCTAssertFalse(files().joined().contains("home"), "No host or user name in a file name")
    }

    func testFileIsProtectedWhileLockedAndLeftOutOfBackups() throws {
        let drafts = relaunch()
        type("Protected", into: drafts, for: account)
        type("Protected, written again", into: drafts, for: account)
        let url = store.url(for: account)

        XCTAssertEqual(try url.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true)
        XCTAssertEqual(try folder.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true)
        // A simulator does not report protection; a phone does, and then it must be complete.
        for path in [url.path, folder.path] {
            if let protection = try FileManager.default.attributesOfItem(atPath: path)[.protectionKey] as? FileProtectionType {
                XCTAssertEqual(protection, .complete, path)
            }
        }
    }

    /// Every write of a draft asks for complete protection, so the words cannot be read while
    /// the phone is locked.
    func testEveryWriteAsksForCompleteProtection() throws {
        final class Log: @unchecked Sendable { var options: [Data.WritingOptions] = [] }
        let log = Log()
        var recorded = store
        recorded.write = { data, url, options in
            log.options.append(options)
            try data.write(to: url, options: options)
        }
        let drafts = NoteDrafts(store: recorded)
        type("First", into: drafts, for: account)
        type("First and second", into: drafts, for: account)
        let pending = try XCTUnwrap(drafts[account].save())
        drafts[account].failed(pending.id)

        XCTAssertEqual(log.options.count, 3)
        for options in log.options {
            XCTAssertTrue(options.contains(.completeFileProtection), "\(options)")
            XCTAssertTrue(options.contains(.atomic), "A half-written draft is never left behind")
        }
        XCTAssertEqual(relaunch()[account].pending.map(\.title), ["First and second"])
    }

    func testDraftsLiveInTheAppsOwnApplicationSupport() {
        let path = NoteDraftStore.onPhone.directory.path
        XCTAssertTrue(path.hasPrefix(URL.applicationSupportDirectory.path), path)
        XCTAssertTrue(path.hasSuffix("/NoteDrafts"), path)
        XCTAssertFalse(path.contains("Documents"), "Not in the folder Files and iTunes share")
        XCTAssertEqual(NoteDraftStore.protection, .complete)
    }

    /// While the phone is locked the file cannot be read. The page then shows no draft, and
    /// closing the editor must not delete the words it could not read.
    func testUnreadableFileIsNeverReplacedByAnEmptyEntry() throws {
        type("Kept while locked", into: relaunch(), for: account)
        let url = store.url(for: account)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: url.path)
        XCTAssertEqual(store.load(account), .unreadable)

        let locked = relaunch()
        XCTAssertEqual(locked[account].draft, "")
        locked[account].editing = false
        locked[account].cancel()
        locked.removeAccounts(keepingMacs: [Self.home.id])

        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        XCTAssertEqual(relaunch()[account].draft, "Kept while locked")
        XCTAssertEqual(locked[account].draft, "Kept while locked", "Read again once the phone is unlocked")
    }
}

/// Item 189: what Home shows through a sequence of reads. A machine is fed the events Shell sees
/// and answers with what Home would draw. The rules (what the owner may be shown) are computed
/// here from the events alone; the code under test never sees them.
@MainActor
protocol HomeStateMachine {
    mutating func apply(_ event: HomeStateTests.Event, now: Date)
    func read(link: AssistantLink.State, kept: HomeKept?, account: AssistantListAccount, now: Date) -> HomeRead
    func keep(_ kept: HomeKept?, read: HomeRead, account: AssistantListAccount, now: Date) -> HomeKept?
    var suggestions: Int { get }
    var failed: Bool { get }
}

@MainActor
final class HomeStateTests: XCTestCase {
    enum Event: Equatable {
        /// Shell starts a read: the app came forward, Home opened, the link or the account changed.
        case begin(String)
        /// No read can run now: the scene is not active or the link is not connected.
        case stop
        /// The jobs read succeeded and Home's pick is this task (nil: none) with this job status.
        case found(String?, String)
        /// The ranked suggestions arrived (after the notes and the boards).
        case ranked(Int)
        /// The read threw.
        case fail
        /// The assistant link changed state.
        case link(AssistantLink.State)
        /// The owner left Home and came back: Home's own memory starts again.
        case away
    }

    struct Case {
        var name: String
        var steps: [(minute: Double, event: Event)]
    }

    struct Screen: Equatable {
        var state: ListReadState
        var shown: String?
        var since: Date?
        var headline: String
    }

    nonisolated static let base = Date(timeIntervalSince1970: 1_800_000_000)
    nonisolated static let empty = "What is on your mind?"
    nonisolated static func account(_ name: String) -> AssistantListAccount { AssistantListAccount(nil, "agent-\(name)") }
    /// A job whose look is `status`'s, named by its title. Same title, same job.
    nonisolated static func task(_ title: String, _ status: String) -> TaskItem {
        TaskItem(job: Assistant.Job(id: abs(title.hashValue % 10_000) + 1, session: "job-1", repo: "sample-app",
                                    path: "/work/sample-app", tier: "Default", model: "opus", task: title, status: status,
                                    lastEvent: nil, updatedAt: "2026-12-15T06:00:00Z", archivedAt: nil))!
    }
    nonisolated static func label(_ item: TaskItem?) -> String? { item.map { "\($0.request) [\($0.look.state)]" } }
    nonisolated static func suggestions(_ n: Int) -> [HomeSuggestion] {
        (0..<n).map { HomeSuggestion(repo: "other-\($0)", title: "Open item \($0)", reason: "Open in TODO.md",
                                     destination: .board, priority: 6) }
    }

    /// The frozen sequences. "W" waits for an answer; the same title "finished" is its result.
    static let cases: [Case] = [
        Case(name: "same task read again", steps: [
            (0, .begin("A")), (0.1, .found("W", "waiting")), (0.2, .ranked(1)),
            (10, .begin("A")), (10.2, .found("W", "waiting")), (10.3, .ranked(1))]),
        Case(name: "first launch", steps: [
            (0, .link(.connecting)), (0, .begin("A")), (0, .stop),
            (0.1, .link(.connected)), (0.1, .begin("A")), (0.3, .found("W", "waiting")), (0.4, .ranked(0))]),
        Case(name: "first launch with nothing open", steps: [
            (0, .begin("A")), (0.2, .found(nil, "")), (0.3, .ranked(0))]),
        Case(name: "read fails", steps: [
            (0, .begin("A")), (0.1, .found("W", "waiting")), (0.2, .ranked(1)),
            (30, .begin("A")), (31, .fail)]),
        Case(name: "away, slow read fails, next read finds it finished", steps: [
            (0, .begin("A")), (0.1, .found("W", "waiting")), (0.2, .ranked(0)),
            (60, .begin("A")), (60, .stop),
            (600, .begin("A")), (601, .fail),
            (602, .begin("A")), (603, .found("W", "finished")), (603.5, .ranked(0))]),
        Case(name: "polled, then a read fails", steps: [
            (0, .begin("A")), (0.1, .found("W", "waiting")), (0.2, .ranked(0)),
            (30, .found("W", "waiting")), (30, .ranked(0)), (30.5, .begin("A")), (31, .fail)]),
        Case(name: "link drops and comes back", steps: [
            (0, .begin("A")), (0.1, .found("W", "waiting")), (0.2, .ranked(0)),
            (5, .link(.connecting)), (5, .begin("A")), (5, .stop),
            (6, .link(.connected)), (6, .begin("A")), (6.2, .found("W", "waiting")), (6.3, .ranked(0))]),
        Case(name: "leave Home and come back, read fails", steps: [
            (0, .begin("A")), (0.1, .found("W", "waiting")), (0.2, .ranked(0)),
            (20, .away), (20, .begin("A")), (21, .fail)]),
        Case(name: "another account", steps: [
            (0, .begin("A")), (0.1, .found("W", "waiting")), (0.2, .ranked(0)),
            (5, .begin("B")), (5.2, .found(nil, "")), (5.3, .ranked(0))]),
        Case(name: "the task ends and nothing is left", steps: [
            (0, .begin("A")), (0.1, .found("W", "waiting")), (0.2, .ranked(0)),
            (10, .begin("A")), (10.2, .found(nil, "")), (10.3, .ranked(0))]),
    ]

    /// What the owner may be shown, from the events only.
    struct Truth {
        var account = "A"
        var task: String?
        var good: Date?
        var reading = false
        var failedSince = false
        var foundNothing = false
        var link = AssistantLink.State.connected

        mutating func see(_ event: Event, now: Date) {
            switch event {
            case .begin(let name):
                if name != account { self = Truth(account: name, link: link) }
                reading = true
            case .stop: reading = false
            case .found(let title, let status):
                task = title.map { HomeStateTests.label(HomeStateTests.task($0, status))! }
                good = now; failedSince = false; foundNothing = title == nil
            case .ranked: reading = false
            case .fail: reading = false; failedSince = true
            case .link(let state): link = state
            case .away: break
            }
        }

        /// Each rule the screen breaks.
        func broken(_ screen: Screen) -> [String] {
            var out = [String]()
            let settledNothing = foundNothing && !reading && !failedSince && link == .connected
            if screen.headline == HomeStateTests.empty, !settledNothing {
                out.append(task != nil ? "empty shown while a task waits" : "empty shown before a read found nothing")
            }
            if let task, screen.shown == nil { out.append("the known task vanished (\(task))") }
            if let shown = screen.shown, shown != task { out.append("wrong task shown (\(shown))") }
            if screen.shown != nil, screen.state != .live, screen.since != good { out.append("age not from the last good read") }
            if screen.shown != nil, failedSince || link != .connected, screen.state == .live {
                out.append("a stale task shown as live")
            }
            return out
        }
    }

    /// The headline TideHome draws, transcribed from TideHome.headline.
    static func headline(_ read: HomeRead, suggestions: Int, failed: Bool) -> String {
        if let item = read.shown { return item.verified ? "README test passed" : item.title }
        if suggestions == 0 || read.state != .live {
            return read.missing(connected: true, macError: false, taskReadFailed: failed).title
        }
        return "Up next"
    }

    static func run(_ start: some HomeStateMachine, _ test: Case) -> [(Screen, [String])] {
        var machine = start
        var truth = Truth()
        var kept: HomeKept?
        var out = [(Screen, [String])]()
        for (minute, event) in test.steps {
            let now = base.addingTimeInterval(minute * 60)
            // TideHome is drawn with `.id(account)`: leaving Home or another account starts its memory again.
            if event == .away { kept = nil }
            if case .begin(let name) = event, name != truth.account { kept = nil }
            machine.apply(event, now: now)
            truth.see(event, now: now)
            let who = account(truth.account)
            let read = machine.read(link: truth.link, kept: kept, account: who, now: now)
            kept = machine.keep(kept, read: read, account: who, now: now)
            let screen = Screen(state: read.state, shown: label(read.shown), since: read.since,
                                headline: headline(read, suggestions: machine.suggestions, failed: machine.failed))
            out.append((screen, truth.broken(screen)))
        }
        return out
    }

    struct Score: CustomStringConvertible {
        var steps = 0, wrong = 0, flashes = 0, rules = 0
        var misses = [String]()
        var description: String {
            "\(wrong) wrong steps of \(steps), \(flashes) empty with a task waiting, \(rules) rule breaks"
        }
    }

    static func score(_ machine: some HomeStateMachine) -> Score {
        var score = Score()
        for test in cases {
            for (index, (screen, broken)) in run(machine, test).enumerated() {
                score.steps += 1
                guard !broken.isEmpty else { continue }
                score.wrong += 1
                score.rules += broken.count
                if broken.contains("empty shown while a task waits") { score.flashes += 1 }
                score.misses.append("\(test.name) step \(index + 1): \(broken.joined(separator: "; ")) [\(screen.headline)]")
            }
        }
        return score
    }

    /// Shell and Home on main at 658cbf8, transcribed from Shell.loadTaskBadge and TideHome.
    struct MainShell: HomeStateMachine {
        var item: TaskItem?
        var list = 0
        var failed = false
        var account: String?
        var suggestions: Int { list }

        mutating func apply(_ event: Event, now: Date) {
            switch event {
            case .begin(let name):
                list = 0
                item = nil // at Home
                if name != account { item = nil; failed = false; account = name }
            case .stop: item = nil // the link is not connected
            case .found(let title, let status): item = title.map { HomeStateTests.task($0, status) }; failed = false
            case .ranked(let n): list = n
            case .fail: item = nil; failed = true
            case .link, .away: break
            }
        }

        func read(link: AssistantLink.State, kept: HomeKept?, account: AssistantListAccount, now: Date) -> HomeRead {
            HomeRead.judge(item: item, suggestions: list, connected: true, link: link, taskReadFailed: failed,
                           macError: false, kept: kept, account: account)
        }

        func keep(_ kept: HomeKept?, read: HomeRead, account: AssistantListAccount, now: Date) -> HomeKept? {
            HomeKept.update(kept, given: item, live: read.state == .live, suggestions: list, account: account, now: now)
        }
    }

    func testMainShowsTheEmptyStateWithATaskWaiting() {
        let start = Date.now
        let score = Self.score(MainShell())
        print("r189 main: \(score) in \(Int(Date.now.timeIntervalSince(start) * 1_000_000)) us")
        score.misses.forEach { print("r189 main miss: \($0)") }
        XCTAssertGreaterThan(score.flashes, 0, "the frozen set must catch the flash on main")
    }

    /// Shell and Home after item 189: HomeFeed, judged with its read state and read time.
    struct FeedShell: HomeStateMachine {
        enum Mutant { case none, clearAtStart, staleAge }
        var mutant = Mutant.none
        var feed = HomeFeed()
        var suggestions: Int { feed.suggestions.count }
        var failed: Bool { feed.failed }

        mutating func apply(_ event: Event, now: Date) {
            switch event {
            case .begin(let name):
                feed.begin(HomeStateTests.account(name), enabled: true)
                if mutant == .clearAtStart { feed.item = nil; feed.suggestions = [] }
            case .stop: feed.stop()
            case .found(let title, let status):
                feed.found(title.map { HomeStateTests.task($0, status) }, at: now, settled: false)
            case .ranked(let n): feed.ranked(HomeStateTests.suggestions(n))
            case .fail: feed.fail()
            case .link, .away: break
            }
        }

        private var readAt: Date? { mutant == .staleAge ? nil : feed.readAt }

        func read(link: AssistantLink.State, kept: HomeKept?, account: AssistantListAccount, now: Date) -> HomeRead {
            HomeRead.judge(item: feed.item, suggestions: suggestions, connected: true, link: link,
                           taskReadFailed: feed.failed, macError: false, kept: kept, account: account,
                           reading: feed.pending, readAt: readAt, now: now)
        }

        func keep(_ kept: HomeKept?, read: HomeRead, account: AssistantListAccount, now: Date) -> HomeKept? {
            HomeKept.update(kept, given: feed.item, live: [.live, .empty].contains(read.state), suggestions: suggestions,
                            account: account, now: now, readAt: readAt)
        }
    }

    func testHomeNeverShowsEmptyWithATaskWaiting() {
        let start = Date.now
        let score = Self.score(FeedShell())
        print("r189 result: \(score) in \(Int(Date.now.timeIntervalSince(start) * 1_000_000)) us")
        XCTAssertEqual(score.wrong, 0, score.misses.joined(separator: "\n"))
    }

    /// The hardest case step by step: what the owner reads.
    func testAwaySlowFailThenFinished() {
        let test = Self.cases.first { $0.name.hasPrefix("away") }!
        let screens = Self.run(FeedShell(), test).map(\.0)
        XCTAssertFalse(screens.contains { $0.headline == Self.empty })
        // The read after time away: the waiting task stays, labelled with its last read.
        XCTAssertEqual(screens[5].state, .checking)
        XCTAssertEqual(screens[5].shown, "W [needsInput]")
        XCTAssertEqual(screens[5].since, Self.base.addingTimeInterval(6))
        // The read failed: old, from the same read.
        XCTAssertEqual(screens[6].state, .old)
        XCTAssertEqual(screens[6].since, Self.base.addingTimeInterval(6))
        // The next read found it finished.
        XCTAssertEqual(screens[8].state, .live)
        XCTAssertEqual(screens[8].shown, "W [ready]")
    }

    /// Restoring the clear at the start of a read, or the age from the first sighting, must fail.
    func testMutantsScoreWorse() {
        let clean = Self.score(FeedShell())
        for mutant in [FeedShell.Mutant.clearAtStart, .staleAge] {
            let score = Self.score(FeedShell(mutant: mutant))
            print("r189 mutant \(mutant): \(score)")
            XCTAssertGreaterThan(score.wrong, clean.wrong, "\(mutant) must fail the frozen set")
        }
        XCTAssertGreaterThan(Self.score(FeedShell(mutant: .clearAtStart)).flashes, 0)
    }

    /// Unseen sequences: seeded random reads as Shell runs them, checked against the rules only.
    func testUnseenSequences() {
        struct Rand {
            var state: UInt64
            mutating func next(_ n: Int) -> Int {
                state &+= 0x9E37_79B9_7F4A_7C15
                var z = state
                z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
                z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
                return Int((z ^ (z >> 31)) % UInt64(n))
            }
        }
        var broken = [String]()
        var steps = 0
        for seed in 1...300 {
            var rand = Rand(state: UInt64(seed))
            var events = [(minute: Double, event: Event)]()
            var minute = 0.0
            var name = "A"
            var link = AssistantLink.State.connected
            for _ in 0..<12 {
                minute += [0.1, 0.5, 2, 30, 300][rand.next(5)]
                switch rand.next(7) {
                case 0: name = name == "A" ? "B" : "A"
                case 1:
                    link = [AssistantLink.State.connected, .connecting, .idle, .failed("offline")][rand.next(4)]
                    events.append((minute, .link(link)))
                case 2: events.append((minute, .away))
                default: break
                }
                events.append((minute, .begin(name)))
                guard link == .connected else { events.append((minute, .stop)); continue }
                minute += [0.05, 0.5, 3][rand.next(3)]
                let title = [nil, "W", "X"][rand.next(3)]
                let status = ["waiting", "started", "finished", "failed"][rand.next(4)]
                switch rand.next(5) {
                case 0: events.append((minute, .fail))
                case 1: events.append((minute, .found(title, status)))
                default:
                    events.append((minute, .found(title, status)))
                    minute += 0.1
                    events.append((minute, .ranked(rand.next(3))))
                    if rand.next(3) == 0 {
                        // A later attempt of the same read. The clock only moves forward.
                        minute += 30
                        events.append((minute, .found(title, status)))
                        events.append((minute, .ranked(rand.next(3))))
                    }
                }
            }
            let test = Case(name: "seed \(seed)", steps: events)
            for (index, (screen, rules)) in Self.run(FeedShell(), test).enumerated() {
                steps += 1
                if !rules.isEmpty { broken.append("seed \(seed) step \(index + 1): \(rules) [\(screen.headline)]") }
            }
        }
        print("r189 unseen: \(broken.count) broken of \(steps) steps, seeds 1-300")
        XCTAssertEqual(broken, [], broken.prefix(5).joined(separator: "\n"))
    }

    /// The suggestions Shell ranks carry the Mac's id, so a failure the owner already opened
    /// there is not suggested again (item 163's filter).
    func testSuggestionsKnowTheMac() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "r189-\(UUID().uuidString)"))
        let mac = UUID()
        let job = Assistant.Job(id: 41, session: "job-41", repo: "sample-app", path: "/work/sample-app", tier: "Default",
                                model: "opus", task: "Fix the login", status: "failed", lastEvent: nil,
                                updatedAt: "2026-12-15T06:00:00Z", archivedAt: nil)
        let now = try XCTUnwrap(TaskItem.parse("2026-12-15T07:00:00Z"))
        func suggested(_ mac: UUID) -> [String] {
            HomeFeed.suggest(jobs: [job], notes: [], projects: [], pinned: [], boards: [], excluding: nil,
                             mac: mac, now: now, defaults: defaults).map(\.title)
        }
        XCTAssertEqual(suggested(mac), ["Fix the login"], "an unopened failure is suggested")
        TaskSeenStore.markSeen(mac: mac, job: 41, updatedAt: job.updatedAt, now: now, defaults: defaults)
        XCTAssertEqual(suggested(mac), [], "a failure opened on this Mac is not suggested again")
        XCTAssertEqual(suggested(UUID()), ["Fix the login"], "another Mac has its own record")
        // The mutant that drops the Mac: ranked with no Mac suggests it again.
        XCTAssertEqual(HomeSuggestion.ranked(jobs: [job], notes: [], projects: [], pinned: [], boards: [], excluding: nil,
                                             now: now, defaults: defaults).count, 1)
    }

    /// Home's digest line: only with a last visit and something new besides the task on screen.
    func testDigestLine() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "r189-\(UUID().uuidString)"))
        let mac = UUID()
        func job(_ id: Int, _ title: String, _ updated: String) -> Assistant.Job {
            Assistant.Job(id: id, session: "job-\(id)", repo: "sample-app", path: "/work/sample-app", tier: "Default",
                          model: "opus", task: title, status: "waiting", lastEvent: nil, updatedAt: updated, archivedAt: nil)
        }
        let seen = job(1, "Old question", "2026-12-14T20:00:00Z")
        let visit = try XCTUnwrap(TaskItem.parse("2026-12-14T21:00:00Z"))
        let fresh = job(2, "New question", "2026-12-15T05:00:00Z")
        let other = job(3, "Another question", "2026-12-15T05:30:00Z")
        var feed = HomeFeed()
        feed.begin(Self.account("A"), enabled: true)
        // No record of a visit: no "since", no line.
        feed.observe([seen, fresh], rules: nil, mac: mac, defaults: defaults)
        XCTAssertNil(feed.missed)
        feed.leave()
        TaskSeenStore.markSeen(mac: mac, job: 1, updatedAt: seen.updatedAt, now: visit, defaults: defaults)
        feed.observe([seen, fresh], rules: nil, mac: mac, defaults: defaults)
        feed.found(TaskItem(job: fresh), at: .now, settled: true)
        XCTAssertNil(feed.missed, "the only new thing is the task already on screen")
        feed.observe([seen, fresh, other], rules: nil, mac: mac, defaults: defaults)
        let missed = try XCTUnwrap(feed.missed)
        XCTAssertEqual(missed.since, visit)
        XCTAssertEqual(missed.summary, "3 questions")
        feed.digestOpened = true
        XCTAssertNil(feed.missed, "opened once, the line leaves for this visit")
        feed.leave()
        feed.observe([seen, fresh, other], rules: nil, mac: mac, defaults: defaults)
        XCTAssertNotNil(feed.missed, "a new visit shows it again")
        // Another account starts from nothing.
        feed.begin(Self.account("B"), enabled: true)
        XCTAssertNil(feed.missed)
        XCTAssertNil(feed.item)
    }
}
