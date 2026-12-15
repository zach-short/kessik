import SwiftUI

/// One task's own thread (item 126, design 4.5): a back button, a centred pill with the title and
/// the state, a round check for an own task note, the task as plain bubbles, and a reply composer
/// at the bottom. In phase 1 the composer is shown and off: a reply to a task comes with item 128.
///
/// It starts, approves, pushes and answers nothing. Its controls are the back button, the quiet
/// "Open the terminal" link of the agent activity view, and, for a note only, the finish check.
struct TaskThreadView: View {
    @Environment(ChatProfiles.self) private var profiles
    @State private var showAppearance = false
    var target: TaskThreadTarget
    /// Finishes or opens again an own task note. Returns true when the mini made the change.
    /// Nil for a job: phase 1 has no verb that may finish a job.
    var onFinish: ((Int, Bool) async -> Bool)?

    @Environment(\.dismiss) private var dismiss
    @Environment(MacLink.self) private var link
    @State private var done: Bool
    @State private var finishing = false
    @State private var launch: SessionLaunch?

    init(target: TaskThreadTarget, onFinish: ((Int, Bool) async -> Bool)? = nil) {
        self.target = target
        self.onFinish = onFinish
        _done = State(initialValue: target.item.look.state == .noteDone)
    }

    /// The task as its open thread draws it: a job that ended is Done here, as it is in the list
    /// from this open on (item 137), so the pill never says Ready for review while the list says
    /// Done, nor the other way round.
    private var item: TaskItem { target.item.opened }
    private var look: TaskLook { item.isNote ? TaskLook(noteDone: done) : item.look }

    /// The line under the composer while the job needs the owner.
    static let laterLine = "Replies to a task come in a later update. To answer now, open the terminal."

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.l) {
                ThreadBubble(text: item.request, mine: true)
                    .environment(\.channelAccent, profiles.profile(item.repo).accent)
                if item.isNote {
                    noteBody
                } else {
                    ThreadBubble(mine: false) {
                        AgentActivityView(activity: item.activity, form: .full) { openTerminal() }
                    }
                }
            }
            .padding(.horizontal, Theme.Space.l)
            .padding(.top, Theme.Space.l)
            .padding(.bottom, Theme.Space.xl)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.background.ignoresSafeArea())
        .safeAreaInset(edge: .top, spacing: 0) { topBar }
        .safeAreaInset(edge: .bottom, spacing: 0) { composer }
        .fullScreenCover(item: $launch) { launch in
            TerminalScreen(link: link, command: launch.command, title: launch.title, tmuxName: launch.tmuxName)
        }
        .sheet(isPresented: $showAppearance) { ChatAppearance(repo: item.repo) }
        .modifier(SwipeRightToClose { dismiss() })
    }

    // MARK: Parts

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

    /// The title on one line, and under it the state word in its color with the new updates.
    private var pill: some View {
        VStack(spacing: 2) {
            HStack(spacing: Theme.Space.xs) {
                Image(systemName: "bubble.left")
                    .font(.appCaption.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
                    .accessibilityHidden(true)
                Text(verbatim: item.title)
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
        let word = look.word ?? (item.isNote ? "Your task" : nil)
        guard let word else { return nil }
        var text = Text(verbatim: word).foregroundStyle(look.color)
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

    /// The reply composer. Phase 1 shows it and keeps it off.
    private var composer: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            PillComposer(text: .constant(""), prompt: "Reply to this task", onAdd: {}, onMic: {}) { _ in }
                .disabled(true)
                .accessibilityHint("Replies to a task come in a later update")
            if look.state == .needsInput {
                Text(Self.laterLine)
                    .font(.appFootnote)
                    .foregroundStyle(Theme.textSecondary)
                    // At the largest sizes the line stops growing, so the thread keeps its room.
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Theme.Space.s)
            }
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.top, Theme.Space.s)
        .padding(.bottom, Theme.Space.s)
        .background(Theme.background)
    }

    // MARK: Actions

    private func openTerminal() {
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

/// A plain bubble of the thread. The owner's words sit on the right in a raised bubble; the
/// agent's side sits on the left on the surface. Text is shown as data, never as markdown.
struct ThreadBubble<Content: View>: View {
    var mine: Bool
    @ViewBuilder var content: () -> Content

    init(mine: Bool, @ViewBuilder content: @escaping () -> Content) {
        self.mine = mine
        self.content = content
    }

    var body: some View {
        HStack {
            if mine { Spacer(minLength: 56) }
            let message = content()
                .padding(.horizontal, Theme.Space.m)
                .padding(.vertical, Theme.Space.s)
            if mine {
                message.modifier(OwnerBubble())
            } else {
                message.background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.card))
            }
            if !mine { Spacer(minLength: 32) }
        }
    }
}

extension ThreadBubble where Content == AnyView {
    init(text: String, mine: Bool) {
        self.init(mine: mine) {
            AnyView(Text(verbatim: text)
                .font(.appBody)
                .foregroundStyle(Theme.textPrimary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true))
        }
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
