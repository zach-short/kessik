import Foundation

/// Only an owner instruction selects a route. Never parse a tool result or an attachment.
struct RunPlan: Equatable {
    enum Route: String, CaseIterable { case direct = "Local agent", managed = "Managed" }
    enum Builder: String, CaseIterable { case astra = "Astra", claude = "Claude" }

    var request: String
    var route: Route
    var builder: Builder
    var localOnly: Bool

    var participants: [String] {
        if localOnly || route == .direct { return ["Kessik", "Local agent"] }
        return ["Kessik", "Gemini 4 Neon", builder.rawValue]
    }

    static func draft(ownerText: String, route: Route, builder: Builder, localOnly: Bool) -> Self? {
        var text = ownerText.trimmingCharacters(in: .whitespacesAndNewlines)
        var selected = route
        let prefix = text.split(maxSplits: 1, whereSeparator: { $0.isWhitespace }).first
        if prefix?.lowercased() == "@agent" {
            selected = .direct
            text = String(text.dropFirst(6)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard !text.isEmpty else { return nil }
        return Self(request: text, route: localOnly ? .direct : selected, builder: builder, localOnly: localOnly)
    }
}

struct PreviewRun: Identifiable {
    let id = UUID()
    var project: String
    var plan: RunPlan
    var question: String?
    var choices: [String] = []
    var answer: String?
    var paused = false
    var status: String {
        if paused { return "Paused" }
        if question != nil && answer == nil { return "Needs input" }
        return answer == nil ? "Draft" : "Answered"
    }

    mutating func answerOnce(_ value: String) {
        guard !paused, question != nil, answer == nil, choices.contains(value) else { return }
        answer = value
    }

    static var examples: [PreviewRun] {
        [
            PreviewRun(project: "Kessik", plan: RunPlan(request: "Smooth the transition from Home to Chat",
                route: .managed, builder: .astra, localOnly: false),
                question: "Where should the transition start?",
                choices: ["From the Home message button", "From a project in the sidebar", "Both entry points"]),
            PreviewRun(project: "Kessik", plan: RunPlan(request: "Check the task list at large text sizes",
                route: .managed, builder: .claude, localOnly: false), paused: true),
            PreviewRun(project: "Personal", plan: RunPlan(request: "Organize my notes for tomorrow",
                route: .direct, builder: .astra, localOnly: true))
        ]
    }
}
