import SwiftUI

struct AgentActivity: Equatable {
    var status: String
    var currentStep: String?
    var updatedAt: String?
    var place: String?
    var session: String?
    var question: String?
    var lastEvent: String?

    init(status: String, currentStep: String? = nil, updatedAt: String? = nil,
         place: String? = nil, session: String? = nil, question: String? = nil, lastEvent: String? = nil) {
        self.status = status
        self.currentStep = currentStep
        self.updatedAt = updatedAt
        self.place = place
        self.session = session
        self.question = question
        self.lastEvent = lastEvent
    }

    init(card: Assistant.Card) {
        self.init(status: card.status, currentStep: card.lastEvent, place: card.repo)
    }

    init(job: Assistant.Job) {
        self.init(status: job.status, currentStep: job.lastEvent, updatedAt: job.updatedAt,
                  place: job.repo, session: job.session)
    }

    var look: JobLook {
        let hasQuestion = !(question?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "").isEmpty
        return JobLook(status: status, lastEvent: hasQuestion ? nil : (lastEvent ?? currentStep))
    }

    static let eventWords: Set<String> = ["started", "working", "stop", "needs", "end"]
    static let waitingLine = "Waiting for your answer in the terminal"

    var step: String? {
        if look.stage == .waiting {
            let asked = question?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return asked.isEmpty ? Self.waitingLine : JobFollow.capped(asked)
        }
        let text = currentStep?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return text.isEmpty || Self.eventWords.contains(text) ? nil : text
    }

    var date: Date? {
        guard let updatedAt else { return nil }
        let plain = ISO8601DateFormatter()
        if let date = plain.date(from: updatedAt) { return date }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fractional.date(from: updatedAt)
    }

    var hasSession: Bool { !(session ?? "").isEmpty }

    static func ago(_ date: Date, now: Date) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(date)))
        switch seconds {
        case ..<60: return "just now"
        case ..<3600: return "\(seconds / 60) min ago"
        case ..<86_400: return "\(seconds / 3600) h ago"
        default: return "\(seconds / 86_400) d ago"
        }
    }

    func stateLine(now: Date, word: String? = nil) -> String {
        let title = word ?? look.word
        guard let date, look.stage != .needsOK, look.stage != .declined else { return title }
        return "\(title), \(Self.ago(date, now: now))"
    }
}

struct AgentActivityView: View {
    enum Form { case full, compact }

    var activity: AgentActivity
    var form: Form = .full
    var stateWord: String?
    var onOpenTerminal: () -> Void = {}

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .footnote) private var iconWidth: CGFloat = 18

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            TimelineView(.periodic(from: .now, by: 60)) { context in
                stateRow(now: context.date)
            }
            if let step = activity.step {
                Text(step)
                    .font(.appCaption)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(form == .compact ? 2 : nil)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(.opacity)
            }
            if form == .full, activity.hasSession {
                Button(action: onOpenTerminal) {
                    Label("Open the terminal", systemImage: "terminal")
                        .font(.appFootnote)
                        .foregroundStyle(Theme.textSecondary)
                        .frame(minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .animation(reduceMotion ? nil : Theme.Motion.standard, value: activity.step)
        .sensoryFeedback(.warning, trigger: activity.look.stage) { _, now in now == .waiting }
    }

    private func stateRow(now: Date) -> some View {
        let look = activity.look
        return HStack(spacing: 6) {
            Image(systemName: look.symbol)
                .font(.appFootnote.weight(.medium))
                .foregroundStyle(look.color)
                .frame(width: iconWidth)
                .accessibilityHidden(true)
            (Text(activity.stateLine(now: now, word: stateWord))
                .font(.appCaption.weight(.semibold))
                .foregroundStyle(look.stage == .waiting ? look.color : Theme.textPrimary)
             + Text(activity.place.map { " in \($0)" } ?? "")
                .font(.appCaption)
                .foregroundStyle(Theme.textSecondary))
                .contentTransition(.numericText())
        }
        .accessibilityElement(children: .combine)
    }
}
