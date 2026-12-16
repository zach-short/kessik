import Foundation
import Observation

/// A separate transcript. Only the account and task that opened it may read or extend it.
@MainActor
@Observable
final class TaskDiscussion: Identifiable {
    struct Turn: Decodable, Identifiable {
        let requestId: UUID
        let question: String
        let answer: String
        var observedAt: String?
        var historical: Bool?
        var id: UUID { requestId }
    }

    struct Reply: Decodable {
        let job: Int
        let repo: String
        let turns: [Turn]
    }

    struct Question: Equatable {
        let text: String
        let id: UUID

        init?(_ raw: String, id: UUID = UUID()) {
            let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty, clean.unicodeScalars.count <= 1000 else { return nil }
            text = clean
            self.id = id
        }

        func matches(_ turn: Turn) -> Bool { id == turn.requestId && text == turn.question }
    }

    let account: AssistantListAccount
    let selection: JobActivityTarget
    /// Only a direct question from Chat needs a route to the task page.
    private(set) var sourceJob: Assistant.Job?
    var job: Int { selection.id }
    var repo: String { selection.title }
    var task: String { selection.task }
    private var opening: Question?
    var draft = ""
    private(set) var turns: [Turn]?
    private(set) var pending: Question? {
        didSet { Self.keep(pending, replacing: oldValue, for: key) }
    }
    /// A question sent from an earlier page for this task that no reply confirmed (item 172).
    private(set) var resumed: UUID?
    /// The answer to that question, found when the page came back.
    private(set) var arrived: UUID?
    private(set) var busy = false
    private(set) var error: String?

    init(account: AssistantListAccount, target: JobActivityTarget, opening: Question? = nil,
         sourceJob: Assistant.Job? = nil) {
        self.account = account
        selection = target
        self.opening = opening
        self.sourceJob = sourceJob
    }

    /// A new snapshot may advance the same job. Never substitute a newer job
    /// in the same project or a job under a different path or login.
    func activity(in jobs: [Assistant.Job], account: AssistantListAccount, rules: TaskRules?) -> TaskItem? {
        guard let sourceJob, self.account == account, sourceJob.archivedAt == nil,
              sourceJob.id == job, sourceJob.repo == repo, sourceJob.task == task,
              sourceJob.session == "job-\(job)" else { return nil }
        let candidates = jobs.filter { $0.id == job }
        guard candidates.count == 1, let fresh = candidates.first,
              fresh.repo == repo, fresh.task == task, fresh.path == sourceJob.path,
              fresh.archivedAt == nil, fresh.session == "job-\(job)",
              let before = TaskItem.parse(sourceJob.updatedAt), let now = TaskItem.parse(fresh.updatedAt),
              now >= before, sourceJob.status != "finished" || fresh.status == "finished",
              var item = TaskItem(job: fresh) else { return nil }
        if fresh == sourceJob && fresh.updatedAt == selection.activity.updatedAt &&
            fresh.status == selection.activity.status && fresh.lastEvent == selection.activity.lastEvent {
            item.question = selection.preview
            item.workerUpdate = selection.workerUpdate
        }
        self.sourceJob = fresh
        return rules?.reporting(item, job: fresh) ?? item
    }

    /// A question already submitted in Chat replaces the initial history read.
    /// A later appearance only reads, even if the first answer was lost.
    /// A page opened after a lost connection takes back its unconfirmed question and reads first.
    func takeOpening() -> Question? {
        guard let opening else {
            if pending == nil, turns == nil, let held = Self.unconfirmed[key] {
                pending = held
                resumed = held.id
            }
            return nil
        }
        self.opening = nil
        pending = opening
        return opening
    }

    /// Unconfirmed questions in memory, one per login and task. Nothing is written to disk.
    /// The key holds the whole account, so another login or task never sees the question.
    private struct Key: Hashable {
        let account: AssistantListAccount
        let job: Int
        let repo: String
        let task: String
    }

    private static var unconfirmed: [Key: Question] = [:]
    private var key: Key { Key(account: account, job: job, repo: repo, task: task) }

    private static func keep(_ question: Question?, replacing old: Question?, for key: Key) {
        if let question {
            unconfirmed[key] = question
        } else if let old, unconfirmed[key]?.id == old.id {
            unconfirmed[key] = nil
        }
    }

    func matches(_ target: JobActivityTarget, account: AssistantListAccount) -> Bool {
        account == self.account && target.id == job && target.title == repo && target.task == task
    }

    /// No worker output, credentials or previous messages go in a question.
    func payload(_ question: Question?) -> [String: Any] {
        var body: [String: Any] = ["job": job, "repo": repo]
        if let question {
            body["question"] = question.text
            body["request_id"] = question.id.uuidString
        }
        return body
    }

    func edit() {
        guard !busy, let pending else { return }
        draft = pending.text
        self.pending = nil
        error = nil
    }

    /// Reading again recovers a lost response without repeating the question.
    /// An explicit retry uses the original identity, even after a disconnect.
    func run(_ question: Question?, isCurrent: () -> Bool,
             request: ([String: Any]) async throws -> Reply) async {
        guard !busy, isCurrent(), job > 0, !repo.isEmpty else { return }
        if let question {
            guard pending == question || (turns != nil && pending == nil) else { return }
            pending = question
        }
        busy = true
        error = nil
        defer { busy = false }
        do {
            let reply = try await request(payload(question))
            guard isCurrent() else { return }
            guard reply.job == job, reply.repo == repo, reply.turns.count <= 20,
                  Set(reply.turns.map(\.id)).count == reply.turns.count,
                  reply.turns.allSatisfy({ !$0.question.isEmpty && !$0.answer.isEmpty }),
                  question.map({ reply.turns.contains(where: $0.matches) }) ?? true else {
                error = "The reply did not match this conversation. Try again."
                return
            }
            turns = reply.turns
            if let pending, reply.turns.contains(where: pending.matches) {
                if resumed == pending.id { arrived = pending.id }
                self.pending = nil
            } else if let pending {
                error = resumed == pending.id
                    ? "Your earlier question is not on the Mac yet. Retry sends it once, so it cannot be asked twice."
                    : "No answer appeared in the latest history."
            }
        } catch {
            guard isCurrent() else { return }
            switch (error as? AssistantLink.Refused)?.message {
            case "ValueError: unknown verb 'task-ask'":
                self.error = "Update the assistant on your Mac to ask about tasks."
            case "ValueError: This job has no task thread. Open its thread before asking a question.":
                self.error = "This task has no conversation on the Mac."
            case "ValueError: Restore this task before asking a question.":
                self.error = "Restore this task to ask about it."
            case "ValueError: Reopen this task from its project and try again.":
                self.error = "Reopen this task from its project and try again."
            default:
                if let pending, resumed == pending.id {
                    self.error = "Could not check whether your earlier question arrived. Retry checks again."
                } else {
                    self.error = pending == nil ? "Could not load this conversation." : "Could not confirm an answer."
                }
            }
        }
    }
}
