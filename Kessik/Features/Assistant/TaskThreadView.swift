import SwiftUI

/// Task detail keeps note actions separate from live activity and its checked reply field.
struct TaskThreadView: View {
    @Environment(AppStore.self) private var store
    @Environment(ChatList.self) private var chats
    @Environment(ChatProfiles.self) private var profiles
    @State private var showAppearance = false
    @State private var reviewInReader = false
    var target: TaskThreadTarget
    let fromDiscussion: Bool
    /// Finishes or opens again an own task note. Returns true when the mini made the change.
    /// Nil for a job: phase 1 has no verb that may finish a job.
    var onFinish: ((Int, Bool) async -> Bool)?

    @Environment(\.dismiss) private var dismiss
    @Environment(MacLink.self) private var link
    @State private var done: Bool
    @State private var finishing = false
    @State private var launch: SessionLaunch?
    @AppStorage(SettingsKey.assistantUser) private var user = "agent"
    /// Bumped by "I have looked", so the hold is read again.
    @State private var gitTick = 0

    init(target: TaskThreadTarget, fromDiscussion: Bool = false, onFinish: ((Int, Bool) async -> Bool)? = nil) {
        self.target = target
        self.fromDiscussion = fromDiscussion
        self.onFinish = onFinish
        _done = State(initialValue: target.item.look.state == .noteDone)
    }

    private var item: TaskItem { target.item }
    private var look: TaskLook { item.isNote ? TaskLook(noteDone: done) : item.look }

    var body: some View {
        Group {
            if let activity = JobActivityTarget(item: item) {
                JobActivitySheet(target: activity, embedded: true, fromDiscussion: fromDiscussion, onRead: { openTerminal(reader: true) }) {
                    openTerminal()
                }
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.Space.l) {
                        Bubble(text: item.request, mine: true)
                        noteBody
                    }
                    .padding(Theme.Space.l)
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.background.ignoresSafeArea())
        .safeAreaInset(edge: .top, spacing: 0) { topBar }
        .safeAreaInset(edge: .bottom) {
            if let held = hold {
                // Item 193: the chat's words and "I have looked" instead of Mark done.
                GitHoldNote(hold: held) { lookedAtGit() }
                    .padding(Theme.Space.l)
                    .background(Theme.background)
            } else if item.look.canMarkDone, item.jobID != nil, item.updatedAt != nil {
                Button {
                    // Read again at the tap: a check that came back while the page was open holds it.
                    guard GitHold.markDone(item, hold: hold, mac: store.activeMac?.id) else { gitTick += 1; return }
                    chats.reviewRevision += 1
                    dismiss()
                } label: {
                    Label("Mark done", systemImage: "checkmark")
                        .font(.appSubheadline.weight(.medium))
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .foregroundStyle(Theme.background)
                        .background(Theme.textPrimary, in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(Theme.Space.l)
            }
        }
        .fullScreenCover(item: $launch) { launch in
            TerminalScreen(link: link, command: launch.command, title: launch.title, tmuxName: launch.tmuxName, openInReader: reviewInReader)
        }
        .environment(\.channelAccent, profiles.profile(item.repo).accent)
        .tint(profiles.profile(item.repo).accent)
        .sheet(isPresented: $showAppearance) { ChatAppearance(repo: item.repo) }
        .modifier(SwipeRightToClose { dismiss() })
    }

    // MARK: Parts

    /// Item 193: the git check's hold on this job, from the newest job list read for this Mac.
    private var hold: GitHold? {
        _ = gitTick
        _ = chats.reviewRevision
        guard let mac = store.activeMac, item.jobID != nil else { return nil }
        let reach = JobGitCheck.reach(mac: mac, chatMac: nil, linkHost: link.host, connected: link.state == .connected)
        return GitHold.of(GitHoldJobs.job(item.jobID, rules: TaskRules(mac: mac, user: user)), checks: TaskRules(mac: mac, user: user).gitChecks,
                          reach: reach)
    }

    private func lookedAtGit() {
        guard let mac = store.activeMac, let job = GitHoldJobs.job(item.jobID, rules: TaskRules(mac: mac, user: user)) else { return }
        TaskRules(mac: mac, user: user).gitChecks.look(job)
        gitTick += 1
    }

    private var topBar: some View {
        ZStack {
            pill
                .padding(.horizontal, 44 + Theme.Space.m)
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                        .font(.appBody.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .frame(width: 44, height: 44)
                        .floatingSurface(in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back")
                Spacer(minLength: 0)
                if item.isNote {
                    check
                } else if let repo = item.repo {
                    let profile = profiles.profile(repo)
                    Button { showAppearance = true } label: {
                        AgentMark(style: profile.style, state: projectMood, size: 27,
                                  colorOverride: profile.accent)
                            .personalMark(profiles, repo: repo)
                            .frame(width: 44, height: 44)
                            .floatingSurface(in: Circle())
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Edit project appearance")
                    .accessibilityValue(repo)
                }
            }
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.top, Theme.Space.xs)
        .padding(.bottom, Theme.Space.s)
        .background(Theme.background)
    }

    /// Keep the changing state in the activity view. The header identifies the project and engine.
    private var pill: some View {
        VStack(spacing: 2) {
            HStack(spacing: Theme.Space.xs) {
                Image(systemName: item.isNote ? "checklist" : "folder")
                    .font(.appCaption.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
                    .accessibilityHidden(true)
                Text(verbatim: item.repo.map { profiles.name($0) } ?? item.title)
                    .font(.appSubheadline.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            if let state = stateText {
                state
                    .font(.appCaption)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, Theme.Space.s)
        // The pill is chrome: at the largest sizes its text stops growing so the title still reads.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .frame(minHeight: 44)
        .floatingSurface(in: Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var projectMood: AgentMood {
        switch look.state {
        case .working: .working
        case .needsInput, .yourTurn: .waiting
        case .failed: .error
        default: .idle
        }
    }

    private var stateText: Text? {
        let word = item.isNote ? (look.word ?? "Your task") : item.model
        guard let word else { return nil }
        var text = Text(verbatim: word).foregroundStyle(Theme.textSecondary)
        if target.newCount > 0 {
            text = text
                + Text(verbatim: " \u{00B7} ").foregroundStyle(Theme.textTertiary)
                + Text(verbatim: "\(target.newCount) new").foregroundStyle(Theme.textSecondary)
        }
        return text
    }

    /// The round check that finishes an own task note. A job has none in phase 1.
    private var check: some View {
        Button {
            Task { await toggleDone() }
        } label: {
            let mark = Image(systemName: "checkmark")
                .font(.appBody.weight(.semibold))
                .frame(width: 44, height: 44)
                .contentShape(Circle())
            if done {
                mark.foregroundStyle(Color.white).background(Theme.online, in: Circle())
            } else {
                mark.foregroundStyle(Theme.textSecondary).floatingSurface(in: Circle())
            }
        }
        .buttonStyle(.plain)
        .disabled(finishing)
        .accessibilityLabel(done ? "Mark as not done" : "Mark as done")
        .sensoryFeedback(.success, trigger: done) { _, now in now }
    }

    private var noteBody: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            Text("Your own task. Nothing runs for it.")
                .font(.appFootnote)
                .foregroundStyle(Theme.textSecondary)
            if let detail = item.detail {
                Text(verbatim: detail)
                    .font(.appFootnote)
                    .foregroundStyle(Theme.textTertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Actions

    private func openTerminal(reader: Bool = false) {
        reviewInReader = reader
        guard let name = item.session, !name.isEmpty else { return }
        launch = SessionLaunch(command: Tmux.attachCommand(name), title: name, tmuxName: name)
    }

    private func toggleDone() async {
        guard let id = item.noteID, let onFinish else { return }
        finishing = true
        defer { finishing = false }
        let wanted = !done
        withAnimation(Theme.Motion.quick) { done = wanted }
        if await onFinish(id, wanted) == false {
            withAnimation(Theme.Motion.quick) { done = !wanted }
        }
    }
}

/// Item 193: a held job's git check outside the chat, in the chat's words (plain text, never Markdown), with the
/// chat's "I have looked".
struct GitHoldNote: View {
    let hold: GitHold
    let looked: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            Label { Text(verbatim: hold.words) } icon: { Image(systemName: "exclamationmark.triangle.fill") }
                .foregroundStyle(Theme.warning)
            Button("I have looked", action: looked)
                .buttonStyle(.bordered)
                .accessibilityIdentifier("gitHold.looked")
        }
        .font(.appFootnote)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("gitHold.\(hold.job)")
    }
}

/// A swipe right closes a full-screen page, as Back does (owner, 2026-12-11). The page follows the
/// finger; a short or slow swipe springs back. A vertical scroll never starts it.
struct SwipeRightToClose: ViewModifier {
    var close: () -> Void
    @State private var dragX: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// How far, or how far a flick would carry, before the page closes.
    static let distance: CGFloat = 110
    static let flick: CGFloat = 260

    static func closes(translation: CGFloat, predicted: CGFloat) -> Bool {
        translation > distance || predicted > flick
    }

    func body(content: Content) -> some View {
        content
            .offset(x: dragX)
            .simultaneousGesture(
                DragGesture(minimumDistance: 24)
                    .onChanged { value in
                        let w = value.translation.width
                        guard w > 0, abs(w) > abs(value.translation.height) * 1.5 else { return }
                        dragX = w
                    }
                    .onEnded { value in
                        guard dragX > 0 else { return }
                        if Self.closes(translation: dragX, predicted: value.predictedEndTranslation.width) {
                            close()
                        } else {
                            withAnimation(reduceMotion ? nil : Theme.Motion.standard) { dragX = 0 }
                        }
                    }
            )
    }
}
