import SwiftUI

/// A job in the chat, as job card 4 of the calm design: the repo icon and the task on top, a
/// three-part bar (start, work, end), then one status line. Color sits in the marks only: the repo
/// icon carries the repo color, the status mark and the current bar part carry the status color.
/// A job that waits for you gets a thin amber outline, one line with what it asks, and one Open
/// button that opens the job's sheet. Nothing here answers the job. A proposed job shows the exact
/// text Claude gets and starts nothing until Approve. While the job starts, works or waits, the
/// card reads itself again every few seconds (`JobFollow`, item 122), so a job that starts to wait
/// shows it within seconds, not at the next load of the chat.
struct HandoffCardView: View {
    @Environment(ChatProfiles.self) private var profiles
    var card: Assistant.Card
    var busy: Bool
    var onApprove: () -> Void
    var onEdit: () -> Void
    var onReject: () -> Void
    var onOpen: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(AppStore.self) private var store
    @Environment(AssistantLink.self) private var assistant
    @Environment(MacLink.self) private var link
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(SettingsKey.assistantUser) private var user = "agent"
    /// The card as last read by the follow loop. Nil until a read comes back.
    @State private var read: Assistant.Card?
    /// What the job asks, read from its pane while it runs or waits. Nil when no menu shows.
    @State private var ask: JobAsk?
    /// Counts the changes of the chat's card, so a loop that stopped starts again.
    @State private var resume = 0
    @ScaledMetric(relativeTo: .footnote) private var iconWidth: CGFloat = 18
    /// The status the card draws. It follows `card.status`, but a successful approval holds the old
    /// stage for a moment so the check shows before the card changes.
    @State private var shownStatus: String
    /// True from the Approve tap until the answer comes back.
    @State private var approving = false
    /// True while the check shows after a successful approval.
    @State private var approved = false
    /// True after an approval that ended with the job still proposed.
    @State private var approveFailed = false
    /// Counts failures, so the error haptic fires on each one.
    @State private var failures = 0
    /// True while a tap on the effort control waits for the home agent (item 199). Approve waits too.
    @State private var effortSending = false
    /// The quiet line after an effort change that did not go through. Nil otherwise.
    @State private var effortNote: String?

    init(card: Assistant.Card, busy: Bool, onApprove: @escaping () -> Void, onEdit: @escaping () -> Void,
         onReject: @escaping () -> Void, onOpen: @escaping () -> Void) {
        self.card = card
        self.busy = busy
        self.onApprove = onApprove
        self.onEdit = onEdit
        self.onReject = onReject
        self.onOpen = onOpen
        _shownStatus = State(initialValue: card.status)
    }

    /// A question read from the pane wins over a `stop` event: the pane is the newer of the two.
    private var look: JobLook { JobLook(status: shownStatus, lastEvent: ask == nil ? current.lastEvent : nil) }
    /// The newest card: the one the follow loop read, else the one the chat holds.
    private var current: Assistant.Card { JobFollow.current(card, read: read) }
    /// The status to show: the newest card's, or waiting when its pane shows a question.
    private var liveStatus: String { JobFollow.status(current.status, asks: ask != nil) }
    private var repo: RepoLook { RepoLook(repo: card.repo) }

    /// The activity of the card: the same status, step and question the compact activity view took.
    private var activity: AgentActivity {
        AgentActivity(status: shownStatus, currentStep: current.lastEvent, place: card.repo,
                      question: ask.map { "Job \(card.id) asks: \($0.summary)" })
    }

    /// The state the card names: the word and tint of the task list and the thread pill (item 139).
    private var state: CardState {
        CardState(status: shownStatus, lastEvent: ask == nil ? current.lastEvent : nil, opened: opened)
    }

    /// True when this phone has a seen record for the job on the active Mac, so an ended job is Done.
    private var opened: Bool {
        TaskSeenStore.record(mac: store.activeMac?.id, job: card.id) != nil
    }

    private var stateBlock: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            HStack(spacing: 6) {
                Image(systemName: state.symbol)
                    .font(.appFootnote.weight(.medium))
                    .foregroundStyle(state.color)
                    .frame(width: iconWidth)
                    .accessibilityHidden(true)
                (Text(state.word)
                    .font(.appCaption.weight(.semibold))
                    .foregroundStyle(state.isAsking ? state.color : Theme.textPrimary)
                 + Text(" in \(card.repo)")
                    .font(.appCaption)
                    .foregroundStyle(Theme.textSecondary))
                    .contentTransition(.numericText())
            }
            .accessibilityElement(children: .combine)
            if let step = activity.step {
                Text(step)
                    .font(.appCaption)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : Theme.Motion.standard, value: activity.step)
        .sensoryFeedback(.warning, trigger: look.stage) { _, now in now == .waiting }
    }
    private var settle: Animation? { reduceMotion ? nil : Theme.Motion.settle }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            HStack(spacing: Theme.Space.s) {
                Image(systemName: repo.symbol)
                    .font(.appFootnote)
                    .foregroundStyle(profiles.profile(card.repo).accent)
                    .frame(width: iconWidth)
                    .accessibilityHidden(true)
                Text(card.task)
                    .font(.appSubheadline.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(look.stage == .needsOK ? nil : 2)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if look.stage != .needsOK && look.stage != .declined {
                HStack(spacing: 4) {
                    ForEach(0..<JobLook.parts, id: \.self) { i in
                        Capsule()
                            .fill(look.partColor(i))
                            .frame(height: 3)
                    }
                }
                .animation(settle, value: shownStatus)
                .accessibilityHidden(true)
            }

            stateBlock

            if look.stage == .needsOK, let summary = Self.summary(repo: card.repo, tier: card.tier) {
                Text(summary)
                    .font(.appCaption)
                    .foregroundStyle(Theme.textSecondary)
            }

            if look.stage == .needsOK {
                // Item 199: the job's effort, one tap before Approve. A board row shows its level as a line.
                JobEffortControl(card: current, busy: busy || approving || approved || effortSending) { pickEffort($0) }
                if let effortNote {
                    Text(effortNote)
                        .font(.appCaption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            ForEach(card.warnings, id: \.self) { warning in
                Label(warning, systemImage: "exclamationmark.shield")
                    .font(.appCaption)
                    .foregroundStyle(Theme.warning)
            }

            actions
        }
        .padding(Theme.Space.m)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
        .overlay {
            if look.stage == .waiting {
                RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                    .strokeBorder(look.color.opacity(0.45), lineWidth: 1)
            }
        }
        .sensoryFeedback(.success, trigger: approved) { _, now in now }
        .sensoryFeedback(.error, trigger: failures)
        .onChange(of: busy) { _, isBusy in
            guard !isBusy, approving else { return }
            approving = false
            // Still proposed after the answer: the approval did not go through.
            if card.status == "proposed" {
                approveFailed = true
                failures += 1
            }
        }
        .task(id: followKey) {
            guard followKey.runs else { return }
            await JobFollow.loop { await follow() }
        }
        .onChange(of: card) {
            read = nil
            resume += 1
        }
        .onChange(of: liveStatus) { _, new in
            guard !approving, !approved else { return }
            withAnimation(settle) { shownStatus = new }
        }
        .onChange(of: card.status) { old, new in
            guard old == "proposed", new != "proposed", approving else {
                withAnimation(settle) { shownStatus = liveStatus }
                return
            }
            // A successful approval: show the check, then let the card change stage.
            approveFailed = false
            approved = true
            Task {
                try? await Task.sleep(for: .milliseconds(reduceMotion ? 300 : 650))
                withAnimation(settle) { shownStatus = liveStatus }
                approved = false
                approving = false
            }
        }
    }

    /// The card's loop runs while the job can change, the app is active and no sheet of the same
    /// job follows it. A new `resume` starts a loop that stopped.
    private var followKey: JobFollow.Key {
        JobFollow.Key(runs: JobFollow.follows(status: current.status) && scenePhase == .active
                          && JobFollowers.shared.cardFollows(card.id),
                      resume: resume)
    }

    /// One read of the card, and of the pane while the job runs or waits. Both are reads only.
    private func follow() async -> JobFollow.Outcome {
        guard let mac = store.activeMac else { return .failed }
        let before = liveStatus
        do {
            let fresh = try await assistant.call(JobFollow.CardReply.self, to: mac, user: user, "card", [card.id]).card
            if let fresh, fresh.id == card.id, fresh != current { read = fresh }
        } catch {
            return JobFollow.outcome(of: error)
        }
        let status = current.status
        let stage = JobLook(status: status).stage
        guard stage == .working || stage == .waiting || stage == .yourTurn else {
            ask = nil
            return .read(changed: liveStatus != before)
        }
        do {
            ask = JobAsk(screen: try await link.run(JobFollow.paneCommand(session: "job-\(card.id)")))
        } catch {
            if error is TimedOut { return .timedOut }
            // A failed pane read keeps no old question once the Mac says the job no longer waits.
            if status != "waiting" { ask = nil }
        }
        return .read(changed: liveStatus != before)
    }

    /// Sends the level as `card-edit`; the card then shows the card the home agent returns. A failure keeps the
    /// old level and shows one quiet line.
    private func pickEffort(_ effort: String) {
        guard !effortSending else { return }
        let before = current
        effortNote = nil
        guard let mac = store.activeMac else {
            effortNote = "Effort not changed. It stays \(JobEffortChoice.title(JobEffortChoice.shown(before)))."
            return
        }
        let owner = user
        effortSending = true
        Task {
            let outcome = await JobEffortChoice.send(before, to: effort) { verb, numbers, payload in
                try await assistant.call(JobFollow.CardReply.self, to: mac, user: owner, verb, numbers, payload: payload).card
            }
            effortSending = false
            switch outcome {
            case .changed(let fresh)?: read = fresh
            case .failed(let line)?: effortNote = line; failures += 1
            case nil: break
            }
        }
    }

    /// The line under a proposed card: repo, model and tier. The tier is named as one ("Default tier"), so it is
    /// not read as the effort, which the control below shows (item 199). Nil for a tier the app does not know.
    static func summary(repo: String, tier name: String) -> String? {
        guard let tier = Assistant.tiers.first(where: { $0.name == name }) else { return nil }
        return "\(repo) · \(tier.model.capitalized) · \(tier.name) tier"
    }

    private func approveTapped() {
        approveFailed = false
        approving = true
        onApprove()
    }

    @ViewBuilder
    private var actions: some View {
        switch look.stage {
        case .needsOK:
            VStack(alignment: .leading, spacing: 0) {
                Button(action: approveTapped) {
                    HStack(spacing: Theme.Space.s) {
                        if approved {
                            Image(systemName: "checkmark")
                                .symbolEffect(.bounce, options: .nonRepeating, value: approved && !reduceMotion)
                        } else if busy {
                            ProgressView().tint(.white)
                        }
                        Text("Approve and start")
                    }
                }
                .buttonStyle(JobPillButtonStyle())
                .disabled(busy || approved || effortSending)
                if approveFailed && !busy {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Could not start the job.")
                            .font(.appCaption)
                            .foregroundStyle(Theme.danger)
                        Button("Try again", action: approveTapped).buttonStyle(JobLinkButtonStyle())
                    }
                }
                HStack(spacing: Theme.Space.l) {
                    Button(card.writer == "board-row" ? "Read row" : "Edit", action: onEdit).buttonStyle(JobLinkButtonStyle())
                    Button("Not now", action: onReject).buttonStyle(JobLinkButtonStyle())
                }
                .disabled(busy)
            }
        case .waiting, .yourTurn:
            Button("Open", action: onOpen).buttonStyle(JobPillButtonStyle())
        case .declined:
            EmptyView()
        default:
            EmptyView()
        }
    }
}

/// The word, tint and icon of the state line on the card. Jobs that are tasks take word and tint from
/// `TaskLook`, so the card says what the list and the thread pill say, including Done once the job
/// ended and was opened. A proposed or rejected job is not a task and keeps `JobLook`'s words.
struct CardState: Equatable {
    var word: String
    var color: Color
    var symbol: String
    /// True when the job asks the owner something, which tints the word.
    var isAsking: Bool

    /// `opened` is true when the owner has a seen record for the job on this phone.
    init(status: String, lastEvent: String?, opened: Bool) {
        let job = JobLook(status: status, lastEvent: lastEvent)
        guard var task = TaskLook(jobStatus: status, lastEvent: lastEvent) else {
            word = job.word
            color = job.color
            symbol = job.symbol
            isAsking = false
            return
        }
        if opened, status == "finished" || status == "failed" { task = TaskLook(state: .done) }
        word = task.word ?? job.word
        color = task.color
        symbol = task.state == .done ? "checkmark.circle" : job.symbol
        isAsking = task.state == .needsInput
    }
}

/// The state of a job as the card draws it. The Mac sends only the status word today, so the bar has
/// three parts the app can know: start, work and end. Steps, commits and the gate come later (row 107).
struct JobLook: Equatable {
    /// `waiting` is a job that asks the owner something (a permission prompt); `yourTurn` is a job that
    /// finished its turn and waits for the owner's next message, with nothing to answer.
    enum Stage: Equatable { case needsOK, starting, working, waiting, yourTurn, done, failed, declined }

    static let parts = 3
    /// The working blue. It has no `Theme` value yet, so it is defined here with a dark and a light
    /// value. Move it into `Theme` when `Theme.swift` is open to a row.
    static let working = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 0.50, green: 0.70, blue: 0.90, alpha: 1)
        : UIColor(red: 0.12, green: 0.40, blue: 0.75, alpha: 1) })
    static let waits = Theme.warning
    static let doneGreen = Theme.online
    static let failedRed = Theme.danger
    static let passed = Theme.textQuaternary
    static let track = Theme.surfaceRaised

    var stage: Stage

    /// The look of a job from its status word and its last event. The Mac sends `waiting` both when the
    /// job asks a permission question (last event `needs`) and when it finished its turn (last event
    /// `stop`). Only `stop` is "your turn"; a waiting job with any other last event, or none, still
    /// needs the owner, so a missing event never hides a question.
    init(status: String, lastEvent: String? = nil) {
        if status == "waiting", JobLook.finishedTurn(lastEvent) {
            stage = .yourTurn
            return
        }
        switch status {
        case "proposed": stage = .needsOK
        case "approved": stage = .starting
        case "started": stage = .working
        case "waiting": stage = .waiting
        case "finished": stage = .done
        case "failed": stage = .failed
        case "rejected": stage = .declined
        default: stage = .needsOK
        }
    }

    /// True for the last event of a job that finished its turn (the `Stop` hook).
    static func finishedTurn(_ lastEvent: String?) -> Bool {
        lastEvent?.trimmingCharacters(in: .whitespacesAndNewlines) == "stop"
    }

    var word: String {
        switch stage {
        case .needsOK: "Ready to start"
        case .starting: "Starting"
        case .working: "Working"
        case .waiting: "Needs you"
        case .yourTurn: "Your turn"
        case .done: "Done"
        case .failed: "Could not start"
        case .declined: "Declined"
        }
    }

    var symbol: String {
        switch stage {
        case .needsOK: "checkmark.seal"
        case .starting: "clock"
        case .working: "circle.dotted"
        case .waiting: "exclamationmark.circle"
        case .yourTurn: "text.bubble"
        case .done: "checkmark.circle"
        case .failed: "xmark.circle"
        case .declined: "minus.circle"
        }
    }

    var color: Color {
        switch stage {
        case .needsOK, .declined, .yourTurn: Theme.textSecondary
        case .starting, .working: Self.working
        case .waiting: Self.waits
        case .done: Self.doneGreen
        case .failed: Self.failedRed
        }
    }

    /// The part of the bar the job is in now, or nil when it has ended well (all parts grey).
    var current: Int? {
        switch stage {
        case .starting, .failed: 0
        case .working, .waiting, .yourTurn: 1
        case .done, .needsOK, .declined: nil
        }
    }

    func partColor(_ i: Int) -> Color {
        if stage == .done { return Self.passed }
        guard let current else { return Self.track }
        if i < current { return Self.passed }
        return i == current ? color : Self.track
    }
}

/// A repo's icon and color. The same name always gets the same look, so a repo is known at a glance.
struct RepoLook: Equatable {
    static let palette: [Color] = [
        Color(red: 0xD9 / 255, green: 0x91 / 255, blue: 0x6F / 255),
        Color(red: 0xA7 / 255, green: 0x96 / 255, blue: 0xD6 / 255),
        Color(red: 0xD4 / 255, green: 0x8F / 255, blue: 0xB0 / 255),
        Color(red: 0x8F / 255, green: 0xBF / 255, blue: 0xD9 / 255),
        Color(red: 0xC9 / 255, green: 0xB9 / 255, blue: 0x7A / 255),
    ]

    var symbol: String
    var color: Color

    init(repo: String) {
        let name = repo.lowercased()
        if name.contains("server") || name.contains("home") {
            symbol = "server.rack"
        } else if name.contains("sandbox") || name.contains("test") {
            symbol = "flask"
        } else if name.contains("kessik") || name.contains("app") || name.contains("ios") {
            symbol = "iphone"
        } else {
            symbol = "folder"
        }
        // A stable hash: Swift's own hashValue changes between launches.
        let sum = name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
        color = Self.palette[sum % Self.palette.count]
    }
}

/// The one filled button on a job card: an accent pill with white text, 36 pt tall inside a 44 pt target.
/// Approval stays brand red in every channel.
struct JobPillButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.appSubheadline.weight(.semibold))
            .foregroundStyle(Color.white)
            .padding(.horizontal, Theme.Space.l)
            .frame(minHeight: 36)
            .background(isEnabled ? Theme.accent : Theme.textTertiary, in: Capsule())
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .pressed(configuration.isPressed)
    }
}

/// Every other action on a job card: plain text, 44 pt tall.
struct JobLinkButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.appSubheadline.weight(.semibold))
            .foregroundStyle(Theme.textPrimary)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .pressed(configuration.isPressed)
    }
}

/// Edit a card's task and tier before approving it.
struct CardEditSheet: View {
    @Environment(\.dismiss) private var dismiss
    var card: Assistant.Card
    var onApprove: (_ task: String, _ tier: String) -> Void
    @State private var task: String
    @State private var tier: String

    init(card: Assistant.Card, onApprove: @escaping (_ task: String, _ tier: String) -> Void) {
        self.card = card
        self.onApprove = onApprove
        _task = State(initialValue: card.task)
        _tier = State(initialValue: card.tier)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextEditor(text: $task)
                        .frame(minHeight: 160)
                } header: {
                    Text("Task for Claude")
                } footer: {
                    Text("Claude gets this text and nothing else. Keep it to the coding work.")
                }
                Section("Model") {
                    Picker("Tier", selection: $tier) {
                        ForEach(Assistant.tiers, id: \.name) { t in
                            VStack(alignment: .leading) {
                                Text("\(t.name) · \(t.model)")
                                Text(t.note).font(.appCaption).foregroundStyle(Theme.textSecondary)
                            }
                            .tag(t.name)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }
                Section {
                    LabeledContent("Repo", value: card.repo)
                }
            }
            .navigationTitle("Edit job \(card.id)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Approve") { onApprove(task, tier) }
                        .disabled(task.trimmingCharacters(in: .whitespacesAndNewlines).count < 8)
                }
            }
        }
    }
}
