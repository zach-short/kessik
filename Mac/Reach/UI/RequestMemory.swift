import Foundation

// Save intent, never a pin, browser consent, target field or recording operation.
struct RequestMemory {
    private struct Plan {
        let question: String
        let project: UUID
        let sources: [Product: UUID]
        let answer: Answer?
        let wrongWindow: Bool
        let omissions: Set<String>
        var needsResolution = false
    }
    private var question: String?
    private var paused: Plan?
    private var resolving: Plan?
    var canResume: Bool { paused != nil }

    static func interrupt(_ text: String) -> Bool {
        text.key.matches(#"^(?:(?:please|actually|hey)[, ]+)?(?:stop|cancel|never mind|nevermind|pause|hold on|wait|wrong window|wrong one|wrong tab)\b"#)
    }

    mutating func pause(_ turn: Conversation, wrongWindow: Bool) {
        if let plan = resolving {
            paused = Plan(question: plan.question, project: plan.project, sources: turn.project.sources.mapValues(\.id),
                          answer: plan.answer, wrongWindow: wrongWindow, omissions: plan.omissions, needsResolution: true)
            resolving = nil
        } else if let question {
            paused = Plan(question: question, project: turn.project.id,
                          sources: turn.project.sources.mapValues(\.id),
                          answer: turn.answer, wrongWindow: wrongWindow, omissions: turn.omitted)
        } else if wrongWindow, let old = paused {
            paused = Plan(question: old.question, project: old.project, sources: old.sources,
                          answer: old.answer, wrongWindow: true, omissions: old.omissions, needsResolution: old.needsResolution)
        }
        question = nil
    }

    mutating func ask(_ input: String, in turn: inout Conversation) {
        let q = input.key.trimmingCharacters(in: CharacterSet(charactersIn: ".!?"))
        if Self.interrupt(q) {
            pause(turn, wrongWindow: q.contains("wrong"))
            turn.stop(paused == nil ? "Stopped." : "Paused. Continue when ready.")
            return
        }
        if q.matches(#"^(?:please )?(?:continue|resume|go on|carry on|pick (?:it )?up)(?: (?:from )?where (?:we|i|you) (?:left off|stopped)| (?:that|it|the last request))?$"#) {
            guard let plan = paused, plan.project == turn.project.id else {
                turn.stop("No paused request for this project.")
                return
            }
            let changed = plan.sources != turn.project.sources.mapValues(\.id)
            let rejected = plan.answer?.sectionApp ?? Product.terminal
            if plan.wrongWindow, plan.sources[rejected] == turn.project.sources[rejected]?.id {
                turn.stop("Choose the correct " + rejected.rawValue + " snapshot, then continue.")
                return
            }
            paused = nil
            question = plan.question
            if !changed, let answer = plan.answer, !plan.needsResolution {
                turn.restore(answer, omissions: plan.omissions)
                turn.status = "Resumed from the same snapshot. Nothing sent."
            } else {
                turn.ask(plan.question)
                finish(plan, in: &turn)
            }
            return
        }
        if let plan = resolving {
            resolving = nil
            if turn.answersPendingChoice(q) {
                turn.ask(input)
                finish(plan, in: &turn)
                return
            }
        }
        let prior = turn.answer
        let choosing = !turn.choices.isEmpty
        turn.ask(input)
        paused = nil
        guard turn.answer?.literal == nil, turn.show == nil,
              turn.answer != nil || !turn.choices.isEmpty else { question = nil; return }
        if !choosing && (question == nil || prior == nil || prior?.failure != turn.answer?.failure || Question(q).failure) {
            question = input
        }
    }

    private mutating func finish(_ plan: Plan, in turn: inout Conversation) {
        // Review hold: a repeated destination question must not restore a superseded answer.
        if turn.awaitingDestination {
            self = RequestMemory()
            turn.stop("Destination needs a new request. Ask for a draft with one app name.")
            return
        }
        if !turn.choices.isEmpty {
            resolving = plan
            return
        }
        guard turn.answer != nil else { return }
        if let dest = plan.answer?.destination, turn.answer?.destination != dest {
            turn.ask("Draft for " + dest)
        }
        for omission in plan.omissions.sorted() where turn.answer != nil {
            turn.ask(omission)
        }
        if turn.answer != nil, plan.answer?.brief == true { turn.ask("Make it shorter") }
    }
}
