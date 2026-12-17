import SwiftUI

/// Detail screen for a single Kessik Desk task followed through `kessik-phone`.
/// Keeps reads strictly read-only, shows record age (`now - read_at + age_s`), separates observed
/// ledger facts from verification, enforces once-only replies, and makes Steer vs Ask visibly distinct.
struct DeskTaskView: View {
    @State var session: DeskTaskSession
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(ChatProfiles.self) private var profiles
    @Environment(MacLink.self) private var link
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var sendKind: DeskPhone.SendKind = .steer
    @State private var draft = ""
    @State private var confirmStop = false
    /// Local selections per `question_id` -> `part_id` -> set of option submission values.
    @State private var questionPicks: [String: [String: Set<String>]] = [:]
    /// Custom free-text answers per `question_id` -> `part_id` -> text.
    @State private var customAnswers: [String: [String: String]] = [:]

    private var accent: Color {
        profiles.profile(session.projectName ?? session.detail?.projectId).accent
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.l) {
                if let error = session.loadError {
                    readStatusCard(error)
                } else if session.detail == nil && session.loading {
                    ProgressView("Reading task from Kessik Desk")
                        .font(.appSubheadline)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, Theme.Space.xl)
                }

                if session.detail != nil {
                    summaryCard
                }

                if !session.writes.isEmpty {
                    writesSection
                }

                if !displayedPending.isEmpty || !orphanedResolutions.isEmpty {
                    pendingSection
                }

                if !session.facts.isEmpty {
                    factsSection
                }

                if !session.timeline.isEmpty || session.truncated || session.didReset {
                    timelineSection
                }
            }
            .padding(.horizontal, Theme.Space.l)
            .padding(.vertical, Theme.Space.m)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.background.ignoresSafeArea())
        .safeAreaInset(edge: .top, spacing: 0) { topBar }
        .safeAreaInset(edge: .bottom, spacing: 0) { composerBar }
        .tint(accent)
        .task(id: scenePhase == .active) {
            guard scenePhase == .active else { return }
            await session.runForegroundRefreshLoop(isForeground: { scenePhase == .active })
        }
        .onAppear {
            if scenePhase == .active, session.hasQueuedWrites, NetworkMonitor.shared.isOnline {
                Task { await session.flushQueuedWrites() }
            }
        }
        .onChange(of: NetworkMonitor.shared.isOnline) { _, online in
            if online, session.hasQueuedWrites {
                Task { await session.flushQueuedWrites() }
            }
        }
        .onChange(of: link.state) { _, state in
            if state == .connected, session.hasQueuedWrites {
                Task { await session.flushQueuedWrites() }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, NetworkMonitor.shared.isOnline, session.hasQueuedWrites {
                Task { await session.flushQueuedWrites() }
            }
        }
        .onChange(of: session.readAt) { _, readAt in
            if readAt != nil, session.loadError == nil, session.hasQueuedWrites {
                Task { await session.flushQueuedWrites() }
            }
        }
        .confirmationDialog("Stop this task?", isPresented: $confirmStop, titleVisibility: .visible) {
            Button("Stop task", role: .destructive) {
                Task { await session.stop() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Interrupts the running turn and holds queued messages. The task and its history stay.")
        }
        .modifier(SwipeRightToClose { dismiss() })
    }

    // MARK: - Top Bar

    private var topBar: some View {
        ZStack {
            headerPill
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
                Button {
                    Task { await session.refresh() }
                } label: {
                    Group {
                        if session.loading {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .font(.appBody.weight(.semibold))
                                .foregroundStyle(Theme.textPrimary)
                        }
                    }
                    .frame(width: 44, height: 44)
                    .floatingSurface(in: Circle())
                    .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(session.loading)
                .accessibilityLabel("Refresh task")
                .accessibilityHint("Reads the latest state from Kessik Desk without making changes.")
            }
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.top, Theme.Space.xs)
        .padding(.bottom, Theme.Space.s)
        .background(Theme.background)
    }

    private var headerPill: some View {
        VStack(spacing: 2) {
            HStack(spacing: Theme.Space.xs) {
                Image(systemName: "desktopcomputer")
                    .font(.appCaption.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
                    .accessibilityHidden(true)
                Text(verbatim: session.projectName ?? session.detail?.projectId ?? "Kessik Desk")
                    .font(.appSubheadline.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            if let model = session.detail?.model?.displayLabel {
                Text(verbatim: model)
                    .font(.appCaption)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, Theme.Space.s)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .frame(minHeight: 44)
        .floatingSurface(in: Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    // MARK: - Stale / Failed Read Card

    private func readStatusCard(_ error: String) -> some View {
        let unreachable = session.activeUnreachableReason
        let title = unreachable?.headline(hostName: session.hostDisplayName)
            ?? (session.detail != nil ? "Task data may be out of date" : "Could not read task")
        let symbol = unreachable?.symbol ?? "exclamationmark.triangle"
        let bodyText = unreachable?.message(hostName: session.hostDisplayName) ?? error

        return VStack(alignment: .leading, spacing: Theme.Space.s) {
            Label(title, systemImage: symbol)
                .font(.appHeadline)
                .foregroundStyle(Theme.warning)

            if session.detail != nil {
                TimelineView(.periodic(from: .now, by: 15)) { context in
                    if let age = session.readAgeSeconds(at: context.date) {
                        Text(verbatim: "Shown from the last read, \(DeskPhone.formatAge(age)).")
                            .font(.appSubheadline)
                            .foregroundStyle(Theme.textPrimary)
                    }
                }
            }

            Text(verbatim: bodyText)
                .font(.appFootnote)
                .foregroundStyle(Theme.textSecondary)

            Button(session.loading ? "Checking..." : "Refresh (read-only)") {
                Task { await session.refresh() }
            }
            .buttonStyle(.bordered)
            .disabled(session.loading)
            .accessibilityHint("Reads the task again. Nothing on your Mac changes.")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.Space.l)
        .card()
    }

    // MARK: - Summary & Status

    private var statusDisplay: (word: String, symbol: String, color: Color) {
        if !session.pending.filter({ session.canAnswer($0) }).isEmpty {
            return ("Needs input", "bubble.left.fill", Theme.warning)
        }
        switch session.detail?.status ?? "" {
        case "running": return ("Working", "clock", Theme.textSecondary)
        case "waiting": return ("Your turn", "bubble.left.and.bubble.right", Theme.textSecondary)
        case "interrupted": return ("Stopped without proof", "stop.circle", Theme.warning)
        case "failed": return ("Could not finish", "exclamationmark.circle.fill", Theme.danger)
        case "completed": return ("Finished (unverified)", "checkmark.circle", Theme.textSecondary)
        case "idle": return ("Idle", "pause.circle", Theme.textSecondary)
        default: return (session.detail?.status ?? "Unknown", "circle", Theme.textSecondary)
        }
    }

    private var summaryCard: some View {
        let info = statusDisplay
        return VStack(alignment: .leading, spacing: Theme.Space.m) {
            Text(verbatim: session.displayTitle)
                .font(.appHeadline)
                .foregroundStyle(Theme.textPrimary)
                .textSelection(.enabled)

            HStack(spacing: Theme.Space.s) {
                Label(info.word, systemImage: info.symbol)
                    .font(.appSubheadline.weight(.semibold))
                    .foregroundStyle(info.color)
                Spacer(minLength: Theme.Space.s)
                if session.isWorking {
                    Button(role: .destructive) {
                        confirmStop = true
                    } label: {
                        Label("Stop", systemImage: "stop.fill")
                            .font(.appFootnote.weight(.semibold))
                            .padding(.horizontal, Theme.Space.m)
                            .frame(minHeight: 36)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityLabel("Stop \(session.displayTitle)")
                }
            }

            TimelineView(.periodic(from: .now, by: 15)) { context in
                let recordAge = session.taskAgeSeconds(at: context.date).map(DeskPhone.formatAge)
                let readAge = session.readAgeSeconds(at: context.date).map(DeskPhone.formatAge)
                let parts = [
                    recordAge.map { "Changed \($0)" },
                    readAge.map { "Read \($0)" },
                    session.detail?.runtimeMode,
                ].compactMap { $0 }
                if !parts.isEmpty {
                    Text(verbatim: parts.joined(separator: " \u{00B7} "))
                        .font(.appFootnote)
                        .foregroundStyle(Theme.textSecondary)
                }
            }

            if session.isStoppedWithoutProof || session.verification != nil {
                HStack(alignment: .top, spacing: Theme.Space.s) {
                    Image(systemName: "info.circle")
                        .font(.appFootnote)
                        .foregroundStyle(Theme.textSecondary)
                        .accessibilityHidden(true)
                    Text(verbatim: session.verificationNotice)
                        .font(.appFootnote)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.Space.l)
        .card()
    }

    // MARK: - Delivery / Outbox Writes

    private var writesSection: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            SectionLabel("Your actions")
            ForEach(session.writes) { write in
                writeCard(write)
            }
        }
    }

    private func writeCard(_ write: DeskPendingWrite) -> some View {
        let needsQueueChoice = write.needsQueueChoice
        let headline: String = {
            if needsQueueChoice, let reason = write.unreachableReason {
                return reason.headline(hostName: session.hostDisplayName)
            }
            return write.state.headline
        }()
        let detailText: String = {
            if needsQueueChoice, let reason = write.unreachableReason {
                return reason.message(hostName: session.hostDisplayName)
            }
            return write.state.detail
        }()
        let icon: (symbol: String, color: Color) = {
            if needsQueueChoice, let reason = write.unreachableReason {
                return (reason.symbol, Theme.warning)
            }
            switch write.state {
            case .savedOnPhone: return ("iphone.and.arrow.forward", Theme.warning)
            case .checkingArrival: return ("arrow.triangle.2.circlepath", Theme.warning)
            case .accepted: return ("checkmark.circle", Theme.online)
            case .alreadyAnswered: return ("checkmark.circle.badge.questionmark", Theme.textSecondary)
            case .refused: return ("exclamationmark.circle", Theme.danger)
            }
        }()

        return VStack(alignment: .leading, spacing: Theme.Space.s) {
            HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
                Label(headline, systemImage: icon.symbol)
                    .font(.appSubheadline.weight(.semibold))
                    .foregroundStyle(icon.color)
                Spacer(minLength: Theme.Space.s)
                if let waiting = write.displayWaitingLabel {
                    Text(verbatim: waiting)
                        .font(.appCaption.weight(.semibold))
                        .foregroundStyle(Theme.warning)
                        .padding(.horizontal, Theme.Space.s)
                        .padding(.vertical, 3)
                        .background(Theme.warning.opacity(0.14), in: Capsule())
                }
                Text(verbatim: write.action.label)
                    .font(.appCaption.weight(.medium))
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.horizontal, Theme.Space.s)
                    .padding(.vertical, 3)
                    .background(Theme.surfaceRaised, in: Capsule())
            }
            Text(verbatim: write.action.preview)
                .font(.appFootnote)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(3)
            Text(verbatim: detailText)
                .font(.appFootnote)
                .foregroundStyle(Theme.textSecondary)

            if write.state.canRetry || write.state.canCancel {
                HStack(spacing: Theme.Space.m) {
                    if needsQueueChoice {
                        Button("Queue for reconnect") {
                            session.queueForReconnect(id: write.id)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        Button("Try again") {
                            Task { await session.retryWrite(id: write.id) }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    } else if write.state.canRetry {
                        Button(write.state == .savedOnPhone ? "Send now" : "Check & retry") {
                            Task { await session.retryWrite(id: write.id) }
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                    if write.state.canCancel {
                        Button("Cancel", role: .destructive) {
                            session.cancelSavedWrite(id: write.id)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.Space.l)
        .card()
        .accessibilityElement(children: .contain)
    }

    // MARK: - Pending Questions & Approvals (once-only)

    private var displayedPending: [DeskPhone.PendingItem] {
        session.pending
    }

    private var orphanedResolutions: [DeskQuestionResolution] {
        let openIDs = Set(session.pending.map(\.questionId))
        return session.resolutions.values
            .filter { !openIDs.contains($0.questionID) }
            .sorted { $0.questionID < $1.questionID }
    }

    private var pendingSection: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            SectionLabel("Waiting on you")
            ForEach(displayedPending) { item in
                pendingCard(item)
            }
            ForEach(orphanedResolutions, id: \.questionID) { res in
                resolvedCard(res)
            }
        }
    }

    private func resolvedCard(_ res: DeskQuestionResolution) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            Label(
                res.headline,
                systemImage: res.alreadyAnsweredOnOtherDevice ? "laptopcomputer.and.iphone" : "checkmark.circle.fill"
            )
            .font(.appSubheadline.weight(.semibold))
            .foregroundStyle(res.alreadyAnsweredOnOtherDevice ? Theme.textSecondary : Theme.online)

            Text(verbatim: "Recorded choice: \(res.summary)")
                .font(.appBody)
                .foregroundStyle(Theme.textPrimary)
                .textSelection(.enabled)

            if let resolvedAt = res.recorded?.resolvedAt, let date = DeskPhone.parseDate(resolvedAt) {
                Text(verbatim: "Resolved \(date.formatted(date: .abbreviated, time: .shortened))")
                    .font(.appFootnote)
                    .foregroundStyle(Theme.textTertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.Space.l)
        .card()
    }

    private func pendingCard(_ item: DeskPhone.PendingItem) -> some View {
        let resolution = session.resolutions[item.questionId]
        let isSending = session.replyingIDs.contains(item.questionId)
        let enabled = session.canAnswer(item)

        return VStack(alignment: .leading, spacing: Theme.Space.m) {
            HStack(alignment: .firstTextBaseline) {
                Label(
                    item.isApproval ? "Approval needed" : "Question",
                    systemImage: item.isApproval ? "hand.raised.fill" : "questionmark.circle.fill"
                )
                .font(.appFootnote.weight(.semibold))
                .foregroundStyle(resolution == nil ? Theme.warning : Theme.textSecondary)
                Spacer(minLength: Theme.Space.s)
                TimelineView(.periodic(from: .now, by: 15)) { context in
                    if let age = DeskPhone.effectiveAgeSeconds(readAt: session.readAt, ageS: item.ageS, now: context.date) {
                        Text(verbatim: DeskPhone.formatAge(age))
                            .font(.appCaption)
                            .foregroundStyle(Theme.textTertiary)
                    }
                }
            }

            if let resolution {
                resolvedCardBody(resolution)
            } else if let pendingReply = session.pendingReplyWrite(for: item.questionId) {
                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                    Label("Waiting to send", systemImage: "clock.arrow.circlepath")
                        .font(.appSubheadline.weight(.semibold))
                        .foregroundStyle(Theme.warning)
                    Text(verbatim: "Saved answer: \(pendingReply.action.preview)")
                        .font(.appBody)
                        .foregroundStyle(Theme.textPrimary)
                    Text("Will send automatically when your Mac is reachable, using the same request ID.")
                        .font(.appFootnote)
                        .foregroundStyle(Theme.textSecondary)
                }
            } else if item.isApproval {
                approvalBody(item, enabled: enabled, isSending: isSending)
            } else {
                questionBody(item, enabled: enabled, isSending: isSending)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.Space.l)
        .card()
    }

    private func resolvedCardBody(_ res: DeskQuestionResolution) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            Label(
                res.headline,
                systemImage: res.alreadyAnsweredOnOtherDevice ? "laptopcomputer.and.iphone" : "checkmark.circle.fill"
            )
            .font(.appSubheadline.weight(.semibold))
            .foregroundStyle(res.alreadyAnsweredOnOtherDevice ? Theme.textSecondary : Theme.online)
            Text(verbatim: "Recorded choice: \(res.summary)")
                .font(.appBody)
                .foregroundStyle(Theme.textPrimary)
                .textSelection(.enabled)
            Text("Controls are closed because this question was already answered.")
                .font(.appFootnote)
                .foregroundStyle(Theme.textTertiary)
        }
    }

    @ViewBuilder
    private func approvalBody(_ item: DeskPhone.PendingItem, enabled: Bool, isSending: Bool) -> some View {
        if let prompt = item.prompt, !prompt.isEmpty {
            Text(verbatim: prompt)
                .font(.appHeadline)
                .foregroundStyle(Theme.textPrimary)
                .textSelection(.enabled)
        }
        if let reason = item.reason, !reason.isEmpty {
            Text(verbatim: reason)
                .font(.appSubheadline)
                .foregroundStyle(Theme.textSecondary)
        }
        if let decisions = item.decisions, !decisions.isEmpty {
            VStack(spacing: Theme.Space.s) {
                ForEach(decisions) { choice in
                    Button(role: choice.isDestructive ? .destructive : nil) {
                        Task { await session.replyApproval(questionID: item.questionId, decision: choice.decision) }
                    } label: {
                        Text(verbatim: choice.label)
                            .font(.appSubheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(choice.isDestructive ? Theme.danger : accent)
                    .disabled(!enabled)
                    .accessibilityHint("Sends \(choice.label) to \(session.displayTitle).")
                }
            }
        }
        if isSending {
            ProgressView("Sending decision...")
                .font(.appFootnote)
        }
    }

    @ViewBuilder
    private func questionBody(_ item: DeskPhone.PendingItem, enabled: Bool, isSending: Bool) -> some View {
        let parts = item.questions ?? []
        ForEach(parts) { part in
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                if let header = part.header, !header.isEmpty {
                    Text(verbatim: header)
                        .font(.appFootnote.weight(.semibold))
                        .foregroundStyle(Theme.textSecondary)
                }
                Text(verbatim: part.question)
                    .font(.appHeadline)
                    .foregroundStyle(Theme.textPrimary)
                ForEach(part.options, id: \.submissionValue) { option in
                    let selected = isOptionSelected(questionID: item.questionId, partID: part.id, value: option.submissionValue)
                    Button {
                        toggleOption(questionID: item.questionId, part: part, value: option.submissionValue)
                    } label: {
                        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.m) {
                            Image(systemName: optionSymbol(multi: part.isMultiSelect, selected: selected))
                                .foregroundStyle(selected ? accent : Theme.textSecondary)
                            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                                Text(verbatim: option.label)
                                    .font(.appBody)
                                    .foregroundStyle(Theme.textPrimary)
                                if let desc = option.description, !desc.isEmpty {
                                    Text(verbatim: desc)
                                        .font(.appFootnote)
                                        .foregroundStyle(Theme.textSecondary)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .multilineTextAlignment(.leading)
                        }
                        .padding(Theme.Space.m)
                        .frame(minHeight: 44)
                        .background(Theme.surfaceRaised, in: RoundedRectangle(cornerRadius: Theme.Radius.control))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!enabled)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }

                if part.allowsCustom {
                    TextField(
                        "Or enter your own answer",
                        text: customBinding(questionID: item.questionId, partID: part.id),
                        axis: .vertical
                    )
                    .font(.appBody)
                    .lineLimit(1...4)
                    .padding(Theme.Space.m)
                    .frame(minHeight: 44)
                    .background(Theme.surfaceRaised, in: RoundedRectangle(cornerRadius: Theme.Radius.control))
                    .disabled(!enabled)
                }
            }
        }

        Button {
            Task { await submitQuestion(item) }
        } label: {
            Text(isSending ? "Sending answer..." : "Send answer")
                .font(.appSubheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.borderedProminent)
        .disabled(!enabled || !canSubmitQuestion(item))
        .accessibilityHint("Sends your answer once to \(session.displayTitle).")
    }

    private func optionSymbol(multi: Bool, selected: Bool) -> String {
        if multi {
            return selected ? "checkmark.square.fill" : "square"
        }
        return selected ? "checkmark.circle.fill" : "circle"
    }

    private func isOptionSelected(questionID: String, partID: String, value: String) -> Bool {
        questionPicks[questionID]?[partID]?.contains(value) == true
    }

    private func toggleOption(questionID: String, part: DeskPhone.QuestionPart, value: String) {
        var byPart = questionPicks[questionID] ?? [:]
        var set = byPart[part.id] ?? []
        if part.isMultiSelect {
            if set.contains(value) { set.remove(value) } else { set.insert(value) }
        } else {
            set = [value]
            customAnswers[questionID]?[part.id] = ""
        }
        byPart[part.id] = set
        questionPicks[questionID] = byPart
    }

    private func customBinding(questionID: String, partID: String) -> Binding<String> {
        Binding(
            get: { customAnswers[questionID]?[partID] ?? "" },
            set: { newValue in
                var byPart = customAnswers[questionID] ?? [:]
                byPart[partID] = newValue
                customAnswers[questionID] = byPart
                if !newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    questionPicks[questionID]?[partID] = []
                }
            }
        )
    }

    private func answerForPart(_ part: DeskPhone.QuestionPart, questionID: String) -> DeskPhone.AnswerValue? {
        let custom = (customAnswers[questionID]?[part.id] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if part.allowsCustom && !custom.isEmpty {
            return .single(custom)
        }
        let picked = Array(questionPicks[questionID]?[part.id] ?? []).sorted()
        guard !picked.isEmpty else { return nil }
        return part.isMultiSelect ? .multiple(picked) : .single(picked[0])
    }

    private func canSubmitQuestion(_ item: DeskPhone.PendingItem) -> Bool {
        let parts = item.questions ?? []
        guard !parts.isEmpty else { return false }
        return parts.allSatisfy { answerForPart($0, questionID: item.questionId) != nil }
    }

    private func submitQuestion(_ item: DeskPhone.PendingItem) async {
        let parts = item.questions ?? []
        guard !parts.isEmpty else { return }
        if parts.count == 1, let single = answerForPart(parts[0], questionID: item.questionId) {
            await session.replySingleQuestion(questionID: item.questionId, answer: single)
        } else {
            var map: [String: DeskPhone.AnswerValue] = [:]
            for part in parts {
                guard let value = answerForPart(part, questionID: item.questionId) else { return }
                map[part.id] = value
            }
            await session.replyMultiQuestion(questionID: item.questionId, answers: map)
        }
    }

    // MARK: - Observed Facts (strictly separated)

    private var factsSection: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            SectionLabel("Observed facts")
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                if let run = session.facts.runStatus {
                    factBlock(
                        title: "Latest run status",
                        icon: "play.circle",
                        subtitle: [
                            run.status,
                            run.startedAt.flatMap(DeskPhone.parseDate).map { "Started \($0.formatted(date: .omitted, time: .shortened))" },
                            run.finishedAt.flatMap(DeskPhone.parseDate).map { "Finished \($0.formatted(date: .omitted, time: .shortened))" },
                        ].compactMap { $0 }.joined(separator: " \u{00B7} ")
                    )
                }

                if !session.facts.processExits.isEmpty {
                    VStack(alignment: .leading, spacing: Theme.Space.xs) {
                        Label("Command exits (not a verified result)", systemImage: "terminal")
                            .font(.appFootnote.weight(.semibold))
                            .foregroundStyle(Theme.textSecondary)
                        ForEach(session.facts.processExits) { exit in
                            HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
                                Text(verbatim: exit.command ?? "Command")
                                    .font(Theme.mono)
                                    .foregroundStyle(Theme.textPrimary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                if let code = exit.exitCode {
                                    Text(verbatim: "exit \(code)")
                                        .font(.appCaption.weight(.semibold))
                                        .foregroundStyle(code == 0 ? Theme.textSecondary : Theme.danger)
                                }
                            }
                        }
                    }
                }

                if !session.facts.filesChangedInLatestRun.isEmpty {
                    VStack(alignment: .leading, spacing: Theme.Space.xs) {
                        Label("Files changed in latest run", systemImage: "doc.text")
                            .font(.appFootnote.weight(.semibold))
                            .foregroundStyle(Theme.textSecondary)
                        ForEach(session.facts.filesChangedInLatestRun, id: \.self) { file in
                            Text(verbatim: file)
                                .font(Theme.mono)
                                .foregroundStyle(Theme.textPrimary)
                                .textSelection(.enabled)
                        }
                    }
                }

                if let reply = session.facts.workerReply, let text = reply.text, !text.isEmpty {
                    VStack(alignment: .leading, spacing: Theme.Space.xs) {
                        Label("Worker's last message", systemImage: "text.bubble")
                            .font(.appFootnote.weight(.semibold))
                            .foregroundStyle(Theme.textSecondary)
                        Text(verbatim: text)
                            .font(.appBody)
                            .foregroundStyle(Theme.textPrimary)
                            .textSelection(.enabled)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Theme.Space.l)
            .card()
        }
    }

    private func factBlock(title: String, icon: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            Label(title, systemImage: icon)
                .font(.appFootnote.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
            if !subtitle.isEmpty {
                Text(verbatim: subtitle)
                    .font(.appSubheadline)
                    .foregroundStyle(Theme.textPrimary)
            }
        }
    }

    // MARK: - Recent / Incremental Timeline

    private var timelineSection: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            SectionLabel("Activity")
            if session.truncated {
                Notice("More than 100 earlier entries were omitted.", icon: "ellipsis.circle", tone: .info)
            }
            if session.didReset {
                Notice("Cursor was too old to replay. Showing current task state.", icon: "arrow.clockwise", tone: .info)
            }
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                ForEach(session.timeline) { event in
                    VStack(alignment: .leading, spacing: Theme.Space.xs) {
                        HStack {
                            Text(verbatim: event.role ?? event.type ?? "Event")
                                .font(.appCaption.weight(.semibold))
                                .foregroundStyle(Theme.textSecondary)
                            Spacer(minLength: Theme.Space.s)
                            if let at = event.at, let date = DeskPhone.parseDate(at) {
                                Text(verbatim: date.formatted(date: .omitted, time: .shortened))
                                    .font(.appCaption)
                                    .foregroundStyle(Theme.textTertiary)
                            }
                        }
                        Text(verbatim: event.summary)
                            .font(.appBody)
                            .foregroundStyle(Theme.textPrimary)
                            .textSelection(.enabled)
                    }
                    if event.id != session.timeline.last?.id {
                        Divider()
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Theme.Space.l)
            .card()
        }
    }

    // MARK: - Steer vs Ask Composer

    private var canSendDraft: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var composerBar: some View {
        let unreachable = session.activeUnreachableReason
        return VStack(alignment: .leading, spacing: Theme.Space.s) {
            if let unreachable {
                Label(
                    unreachable.headline(hostName: session.hostDisplayName) + " — queue to send on reconnect.",
                    systemImage: unreachable.symbol
                )
                .font(.appCaption.weight(.medium))
                .foregroundStyle(Theme.warning)
            }

            // Visibly distinct mode toggle: Steer (accent, changes assignment) vs Ask (neutral, question only).
            HStack(spacing: Theme.Space.s) {
                modeChip(.steer, icon: "arrow.turn.up.right")
                modeChip(.ask, icon: "questionmark.bubble")
            }

            Text(verbatim: sendKind.detail)
                .font(.appCaption)
                .foregroundStyle(sendKind == .steer ? accent : Theme.textSecondary)

            HStack(alignment: .bottom, spacing: Theme.Space.s) {
                TextField(
                    sendKind == .steer ? "Steer this task..." : "Ask a question without changing work...",
                    text: $draft,
                    axis: .vertical
                )
                .font(.appBody)
                .lineLimit(1...6)
                .padding(.horizontal, Theme.Space.m)
                .padding(.vertical, Theme.Space.s)
                .frame(minHeight: 44)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.control))

                Button {
                    let text = draft
                    let kind = sendKind
                    draft = ""
                    if unreachable != nil {
                        session.queueSendForReconnect(kind: kind, text: text)
                    } else {
                        Task { await session.send(kind: kind, text: text) }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: unreachable != nil
                              ? "clock.arrow.circlepath"
                              : (sendKind == .steer ? "arrow.turn.up.right" : "questionmark.bubble"))
                            .font(.appFootnote.weight(.semibold))
                        Text(verbatim: unreachable != nil ? "Queue for reconnect" : sendKind.label)
                            .font(.appSubheadline.weight(.semibold))
                    }
                    .padding(.horizontal, Theme.Space.m)
                    .frame(minHeight: 44)
                    .foregroundStyle(sendKind == .steer || unreachable != nil ? Theme.background : Theme.textPrimary)
                    .background(
                        unreachable != nil ? Theme.warning : (sendKind == .steer ? accent : Theme.surfaceRaised),
                        in: Capsule()
                    )
                    .overlay {
                        if sendKind == .ask && unreachable == nil {
                            Capsule().stroke(Theme.stroke, lineWidth: 1)
                        }
                    }
                }
                .buttonStyle(.plain)
                .disabled(!canSendDraft)
                .accessibilityLabel(unreachable != nil
                                    ? "Queue \(sendKind.label.lowercased()) for reconnect"
                                    : (sendKind == .steer ? "Send steer to \(session.displayTitle)" : "Send ask to \(session.displayTitle)"))
            }
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.top, Theme.Space.s)
        .padding(.bottom, Theme.Space.m)
        .background(Theme.background)
        .overlay(alignment: .top) { Divider() }
    }

    private func modeChip(_ kind: DeskPhone.SendKind, icon: String) -> some View {
        let selected = sendKind == kind
        return Button {
            withAnimation(reduceMotion ? nil : Theme.Motion.quick) { sendKind = kind }
        } label: {
            Label(kind.label, systemImage: icon)
                .font(.appFootnote.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 38)
                .foregroundStyle(
                    selected
                        ? (kind == .steer ? Theme.background : Theme.textPrimary)
                        : Theme.textSecondary
                )
                .background(
                    selected
                        ? (kind == .steer ? accent : Theme.surfaceRaised)
                        : Color.clear,
                    in: Capsule()
                )
                .overlay {
                    Capsule().stroke(
                        selected && kind == .steer ? accent : Theme.stroke,
                        lineWidth: selected ? 1.5 : 1
                    )
                }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityHint(kind.detail)
    }
}
