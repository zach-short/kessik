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

        init?(_ raw: String) {
            let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty, clean.unicodeScalars.count <= 1000 else { return nil }
            text = clean
            id = UUID()
        }

        func matches(_ turn: Turn) -> Bool { id == turn.requestId && text == turn.question }
    }

    let account: AssistantListAccount
    let job: Int
    let repo: String
    let task: String
    var draft = ""
    private(set) var turns: [Turn]?
    private(set) var pending: Question?
    private(set) var busy = false
    private(set) var error: String?

    init(account: AssistantListAccount, target: JobActivityTarget) {
        self.account = account
        job = target.id
        repo = target.title
        task = target.task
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
            guard turns != nil, pending == nil || pending == question else { return }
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
                self.pending = nil
            } else if pending != nil {
                error = "No answer appeared in the latest history."
            }
        } catch {
            guard isCurrent() else { return }
            switch (error as? AssistantLink.Refused)?.message {
            case "ValueError: unknown verb 'task-ask'":
                self.error = "Update the assistant on your Mac to ask about tasks."
            case "ValueError: Restore this task before asking a question.":
                self.error = "Restore this task to ask about it."
            case "ValueError: Reopen this task from its project and try again.":
                self.error = "Reopen this task from its project and try again."
            default:
                self.error = pending == nil ? "Could not load this conversation." : "Could not confirm an answer."
            }
        }
    }
}
