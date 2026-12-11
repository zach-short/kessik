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
        return stage == .working || stage == .waiting || stage == .yourTurn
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

/// The sheet around the full activity form. A swipe down closes it; it has no Done button. While
/// the job starts, works or waits, the sheet reads the card and the job's pane again every few
/// seconds (`JobFollow`, item 122), so it shows the state now and, for a waiting job, what the job
/// asks. It answers nothing: the terminal link is the way to answer.
struct JobActivitySheet: View {
    var target: JobActivityTarget
    var onOpenTerminal: () -> Void

    @Environment(AppStore.self) private var store
    @Environment(AssistantLink.self) private var assistant
    @Environment(MacLink.self) private var link
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(SettingsKey.assistantUser) private var user = "agent"
    @State private var read: Assistant.Card?
    @State private var ask: JobAsk?

    /// The target's activity with the newest status, step and question.
    private var activity: AgentActivity {
        Self.activity(target.activity, read: read, ask: ask)
    }

    /// Pure, so a test can check it: the read card's status and step replace the target's, a pane
    /// question makes a working job waiting, and the session stays only while the job can have one.
    static func activity(_ base: AgentActivity, read: Assistant.Card?, ask: JobAsk?) -> AgentActivity {
        var activity = base
        if let read {
            activity.status = read.status
            activity.currentStep = read.lastEvent
        }
        activity.status = JobFollow.status(activity.status, asks: ask != nil)
        if !JobActivityTarget.canHaveSession(status: activity.status) { activity.session = nil }
        activity.question = ask?.text
        return activity
    }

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
                AgentActivityView(activity: activity, form: .full, onOpenTerminal: onOpenTerminal)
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
        // The sheet owns the loop of its job while it is up; the card of the job pauses its own.
        .onAppear { JobFollowers.shared.sheetOpened(target.id) }
        .onDisappear { JobFollowers.shared.sheetClosed(target.id) }
        .task(id: followKey) {
            guard followKey.runs else { return }
            await JobFollow.loop { await follow() }
        }
    }

    /// The sheet's loop runs while the job can change and the app is active. Opening the sheet
    /// again, or the app becoming active, starts a loop that stopped.
    private var followKey: JobFollow.Key {
        JobFollow.Key(runs: JobFollow.follows(status: activity.status) && scenePhase == .active, resume: 0)
    }

    /// One read of the card, and of the pane while the job has a session. Reads only.
    private func follow() async -> JobFollow.Outcome {
        guard let mac = store.activeMac else { return .failed }
        let before = activity.status
        do {
            let fresh = try await assistant.call(JobFollow.CardReply.self, to: mac, user: user, "card", [target.id]).card
            if let fresh, fresh.id == target.id { read = fresh }
        } catch {
            return JobFollow.outcome(of: error)
        }
        let status = read?.status ?? target.activity.status
        guard JobActivityTarget.canHaveSession(status: status), let session = target.activity.session,
              !session.isEmpty else {
            ask = nil
            return .read(changed: activity.status != before)
        }
        do {
            ask = JobAsk(screen: try await link.run(JobFollow.paneCommand(session: session)))
        } catch {
            if error is TimedOut { return .timedOut }
            // A failed pane read keeps no old question once the Mac says the job no longer waits.
            if status != "waiting" { ask = nil }
        }
        return .read(changed: activity.status != before)
    }
}
