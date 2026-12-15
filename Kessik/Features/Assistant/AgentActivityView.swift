import SwiftUI

/// What the agent activity view shows for one job. Every field is optional or empty by default:
/// a missing field leaves its line out, and nothing here is guessed. It reads only fields that
/// the current job types carry (the status word, the last event, the update time, the session).
struct AgentActivity: Equatable {
    /// The status word the Mac sends (`proposed`, `approved`, `started`, `waiting`, `finished`,
    /// `failed`, `rejected`).
    var status: String
    /// The current step: the job's last event. Nil or empty draws no line.
    var currentStep: String?
    /// When the job last changed, as the Mac sends it (ISO 8601). Nil or unreadable draws no time.
    var updatedAt: String?
    /// The repo name, drawn after the state word on the card. Nil draws nothing.
    var place: String?
    /// The job's tmux session. Nil or empty means no terminal link.
    var session: String?
    /// What a waiting job asks, read from its pane (item 122). Nil when it is not known.
    var question: String?
    /// The job's raw last event (`stop`, `needs`, ...), when `currentStep` holds display text instead.
    /// Nil uses `currentStep`.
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

    /// A waiting job that finished its turn is "Your turn", not "Needs you". A question read from the
    /// pane wins over the event.
    var look: JobLook {
        let hasQuestion = !(question?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "").isEmpty
        return JobLook(status: status, lastEvent: hasQuestion ? nil : (lastEvent ?? currentStep))
    }

    /// The event names the Mac stores as the last event (`started`, `working`, `stop`, `needs`,
    /// `end`). They are internal values that the state word already says, so they draw no line.
    static let eventWords: Set<String> = ["started", "working", "stop", "needs", "end"]
    /// The step of a waiting job when what it asks is not known.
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

    /// True only when the job has a session to open.
    var hasSession: Bool { !(session ?? "").isEmpty }

    /// "5 min ago", "2 h ago", "3 d ago", or "just now". Pure, so a test sets `now`.
    static func ago(_ date: Date, now: Date) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(date)))
        switch seconds {
        case ..<60: return "just now"
        case ..<3600: return "\(seconds / 60) min ago"
        case ..<86_400: return "\(seconds / 3600) h ago"
        default: return "\(seconds / 86_400) d ago"
        }
    }

    /// The state line: the state word, then how long ago when the time is known. For example
    /// "Working, 4 min ago", "Needs you", "Done, 2 min ago".
    func stateLine(now: Date, word: String? = nil) -> String {
        let title = word ?? look.word
        guard let date, look.stage != .needsOK, look.stage != .declined else { return title }
        return "\(title), \(Self.ago(date, now: now))"
    }
}

/// The agent activity view of a job (item 95). The full form is for the job's detail; the compact
/// form is for the card in the chat. It starts, approves and pushes nothing: its one control is the
/// quiet "Open the terminal" link, which calls a closure the caller passes and shows only when the
/// job has a session.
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
