import SwiftUI

/// What a tap on a job opens (item 104): a sheet with the job's activity, never the terminal. The
/// terminal opens only from the quiet link inside the sheet, and only for a job that is running or
/// waiting and has a session. A finished or failed job has no tmux session to attach to, so it
/// shows no link.
///
/// This is a bridge. The task sheet (item 72) and the thread (item 93) replace the content of this
/// sheet, not the routing: a job tap opens a sheet, and the terminal is one link inside it.
struct JobActivityTarget: Identifiable, Equatable {
    var id: Int
    /// The repo name, drawn as the sheet's title.
    var title: String
    /// What the job was asked to do. Empty draws nothing.
    var task: String
    var activity: AgentActivity

    /// A job from the Work tab. The session shows only while the job can have one.
    init(job: Assistant.Job) {
        id = job.id
        title = job.repo
        task = job.task
        var activity = AgentActivity(job: job)
        if !Self.canHaveSession(status: job.status) { activity.session = nil }
        self.activity = activity
    }

    /// A job card in the chat. The card carries no session name; the job's session is `job-<id>`.
    init(card: Assistant.Card) {
        id = card.id
        title = card.repo
        task = card.task
        var activity = AgentActivity(card: card)
        if Self.canHaveSession(status: card.status) { activity.session = "job-\(card.id)" }
        self.activity = activity
    }

    /// True while the job runs or waits: only then does its tmux session exist.
    static func canHaveSession(status: String) -> Bool {
        let stage = JobLook(status: status).stage
        return stage == .working || stage == .waiting
    }

    /// The terminal launch for the sheet's link. Nil when the job has no session to attach to.
    var terminal: SessionLaunch? {
        guard activity.hasSession, let name = activity.session else { return nil }
        return SessionLaunch(command: Tmux.attachCommand(name), title: name, tmuxName: name)
    }

    /// A proposed or declined card is not a job yet, so a tap on it opens nothing.
    static func opensSheet(forCardStatus status: String) -> Bool {
        let stage = JobLook(status: status).stage
        return stage != .needsOK && stage != .declined
    }
}

/// The sheet around the full activity form. A swipe down closes it; it has no Done button.
struct JobActivitySheet: View {
    var target: JobActivityTarget
    var onOpenTerminal: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                Text(target.title)
                    .font(.appTitle3)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if !target.task.isEmpty {
                    Text(target.task)
                        .font(.appSubheadline)
                        .foregroundStyle(Theme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                AgentActivityView(activity: target.activity, form: .full, onOpenTerminal: onOpenTerminal)
            }
            .padding(.horizontal, Theme.Space.l)
            .padding(.top, Theme.Space.xl)
            .padding(.bottom, Theme.Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.background)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.background)
        .presentationCornerRadius(Theme.Radius.sheet)
    }
}
