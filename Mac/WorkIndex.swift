import Foundation

struct CheckNote: Codable {
    let review: Date
    var date = Date()
    var expected = ""
    var observed = ""
    var report = ""

    var complete: Bool {
        [expected, observed].allSatisfy { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }
}

enum WorkStage: String, CaseIterable {
    case failed = "Failed check"
    case terminal = "Check Terminal"
    case brief = "Review draft"
    case request = "Draft"
}

struct ProjectGroup: Identifiable {
    let id: Project
    let label: String
    let requests: [Workflow]
}

extension Workspace {
    func failure(_ work: Workflow) -> CheckNote? {
        guard let note = checks[work.id], note.review == work.terminalReview else { return nil }
        return note
    }

    func stage(_ work: Workflow) -> WorkStage {
        if failure(work) != nil { return .failed }
        if work.terminalReview != nil { return .terminal }
        return work.suggestion.isEmpty ? .request : .brief
    }

    func groups(matching query: String) -> [ProjectGroup] {
        let grouped = Dictionary(grouping: workflows, by: \.project)
        var seen = Set<Project>()
        return workflows.compactMap { work in
            let project = work.project
            guard seen.insert(project).inserted, let all = grouped[project] else { return nil }
            let matches = all.filter { row in
                query.isEmpty || [project.path, row.request, row.reference, stage(row).rawValue]
                    .contains { $0.localizedCaseInsensitiveContains(query) }
            }
            guard !matches.isEmpty else { return nil }
            let peers = grouped.keys.filter { $0.name == project.name && $0 != project }
            var label = project.name
            if peers.contains(where: { $0.path == project.path }) {
                label = project.path + " · " + (project.branch ?? "Checkout") + " · " + all.last!.reference
            } else if !peers.isEmpty {
                for count in 2...max(2, project.url.pathComponents.count) {
                    label = project.url.pathComponents.suffix(count).joined(separator: "/")
                    if !peers.contains(where: { $0.path.hasSuffix("/" + label) }) { break }
                }
            }
            return ProjectGroup(id: project, label: label, requests: matches)
        }
    }

    func sharing(_ work: Workflow) -> String {
        let attachment = work.excerpt.map { " and the text of \($0.file) (\($0.text.utf8.count) bytes)" } ?? ""
        let inputs = "the request" + (work.instructions.isEmpty ? "" : ", project instructions") + attachment
        let storage = paired
            ? "Edits go to the mini over SSH, including \(inputs), the checkout path and identity, destination, suggestion and review state. This Mac keeps pending edits until the mini confirms."
            : "This Mac saves \(inputs) and the workflow in plain text."
        let handoff = work.destination == .local ? "No coding agent is selected." :
            "Only typing \"send\" in Terminal starts \(work.destination.rawValue) here with the reviewed brief. It can read files and use its own network access."
        return "\(storage) Draft sends \(inputs) to the model on \(paired ? "the mini" : "this Mac at 127.0.0.1:8080"). It may log the text. \(handoff)"
    }

    func nextStep(_ work: Workflow) -> String {
        if busy && current?.id == work.id { return "Drafting continues here. Switching requests cancels it. No worker starts." }
        switch stage(work) {
        case .failed: return "Check the failure before another handoff. Kessik will not retry or grant access."
        case .terminal: return "Check Terminal before sending again. Kessik cannot tell whether the agent started or finished."
        case .brief: return "Review the suggestion when ready. No agent starts while you wait."
        case .request: return "This request can wait. Kessik will not start an agent or run checks."
        }
    }

    // A small read-only lookup. No prompt, service call or implicit task switch.
    func answer(_ question: String, about work: Workflow) -> String {
        guard workflows.contains(work) else { return "The request changed. Select it again." }
        let text = question.lowercased()
        let words = Set(text.split { !$0.isLetter && !$0.isNumber }.map(String.init))
        if workflows.contains(where: { other in
            other.id != work.id && (words.contains(other.reference.lowercased()) ||
                (other.project.name != work.project.name && text.contains(other.project.name.lowercased())) ||
                (other.ready && other.title != work.title && text.contains(other.title.lowercased())))
        }) {
            return "That may be a different request. Choose its project and title above."
        }
        if !words.isDisjoint(with: ["leave", "leaves", "shared", "share", "sharing", "sent", "files", "privacy", "receives"]) {
            return sharing(work)
        }
        if !words.isDisjoint(with: ["check", "checks", "failed", "passed", "result", "done", "status", "happened"]) {
            if let note = failure(work) { return "Failed check. Expected \(note.expected). Observed \(note.observed). " + nextStep(work) }
            return "No check result is available. " + nextStep(work)
        }
        if !words.isDisjoint(with: ["wait", "waiting", "continues", "continue", "next", "stop", "pause"]) {
            return nextStep(work)
        }
        return "I can explain sharing, checks or what can wait for the selected request. I cannot send instructions or approve work."
    }
}
