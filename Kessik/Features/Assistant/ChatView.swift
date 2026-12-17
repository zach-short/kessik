import SwiftUI

/// One chat with the assistant. The reply is made on the Mac by the local model; the app sends the
/// message, then asks for new messages until the turn ends. Dictation works from the keyboard's mic.
struct ChatView: View {
    @Environment(AppStore.self) private var store
    @Environment(MacLink.self) private var link
    @Environment(AssistantLink.self) private var assistant
    @Environment(DeskStore.self) private var desk: DeskStore?
    @Environment(ChatOutbox.self) private var outbox
    @Environment(ChatList.self) private var chats
    @Environment(ChatProfiles.self) private var profiles
    @Environment(\.showTab) private var showTab
    @Environment(\.openAgentTarget) private var openTarget
    @AppStorage(SettingsKey.assistantUser) private var user = "agent"
    @AppStorage(SettingsKey.remoteEnabled) private var remoteEnabled = false
    /// Item 195: Approve starts the job through the bridge. Off by default.
    @AppStorage(SettingsKey.bridgeStart) private var bridgeStart = SettingsKey.bridgeStartDefault
    let target: ChatTarget
    /// The shell owns navigation and the composer for the primary conversation.
    let root: Bool
    /// True for an earlier chat pushed from the drawer's Earlier chats (item 127): read only, with
    /// no chat box, a line that says so and a way to Everything. A send to it is never tried.
    let earlier: Bool
    /// True while a delete of this chat runs; sends to it bounce.
    @State private var closing = false
    @State var convID: Int?
    @State private var messages: [Assistant.Message] = []
    @State private var thinking = false
    @State private var error: String?
    @State private var editing: Assistant.Card?
    @State private var boardRequest: BoardRequest?
    @State private var boardAdvice: BoardAdvice?
    @State private var boardProject: String?
    @Environment(\.scenePhase) private var scenePhase
    @State private var busyCard: Int?
    @State private var checkingUsage: Int?
    @State private var launch: SessionLaunch?
    /// The job whose activity sheet is open. A tap on a job card opens this, never the terminal.
    @State private var activity: JobActivityTarget?
    @State private var taskDiscussion: TaskDiscussion?
    /// The terminal the sheet's link asked for; it opens once the sheet is gone.
    @State private var pendingLaunch: SessionLaunch?
    /// The data of the cards that replies name. Fetched with read verbs, never through the model.
    @State private var cards = ChatCardFeed()
    @State private var showHealth = false
    /// Jobs supply the latest state for each task and any unanswered questions from other chats.
    @State private var jobs: [Assistant.Job] = []
    @State private var reports: [Int: ChatTaskWatch.Report] = [:]
    /// Item 191: redraws the git check words when a result is stored, and the job whose review the hold stopped.
    @State private var gitRevision = 0
    @State private var gitHeld: Int?
    @State private var updatesPaused = false
    private var taskWatch: ChatTaskWatch? {
        guard root, !readOnly, !closing, scenePhase == .active, thread == nil, activity == nil, taskDiscussion == nil,
              launch == nil, target.instance == chats.state.shown.instance, target.mac == questionAccount.id,
              target.mac != nil || Self.sampleMode else { return nil }
        return ChatTaskWatch(instance: target.instance, account: questionAccount, messages: messages)
    }
    @State private var waiting = WaitingQuestions()
    @State private var questionRead = 0
    @State private var taskLookup: ChatTaskLookup?
    private var taskMatches: [TaskItem] {
        taskLookup?.items(messages: messages, jobs: jobs, waiting: root ? needsInput : []) ?? []
    }
    @State private var closeChoices: [ChatTaskClose] = []
    /// Item 161: the tasks that fit a question in the owner's own words, and that question.
    @State private var looseChoices: [TaskItem] = []
    @State private var looseQuestion: TaskDiscussion.Question?
    /// The jobs behind `looseChoices`, as offered. A tap opens one only if a fresh read agrees.
    @State private var looseJobs: [Assistant.Job] = []
    /// Item 166: the last reply, stamped with the account that read it. Its suggestions draw only
    /// under that account, and a tap confirms the target again with a fresh read.
    @State private var suggestionStamp: SuggestionStamp?
    /// The account the jobs were last read under, so a task suggestion waits for a real read.
    @State private var jobsAccount: AssistantListAccount?
    /// The drafts read for a draft suggestion, with the account they came from.
    @State private var suggestionDrafts: SuggestionDrafts?
    @State private var openingSuggestion: ChatSuggestionDestination?
    /// The task lines a lookup or a loose question put under the chat.
    private var shownMatches: [TaskItem] { looseChoices.isEmpty ? (taskLookup == nil ? [] : taskMatches) : looseChoices }
    /// The task this chat discussed last. "Did it pass?" means this task.
    @State private var lastAsked: Int?
    @State private var closeAccount: AssistantListAccount?
    @State private var closeNotice: String?
    /// Item 171: the line after a cancelled board request. Nothing was sent.
    @State private var boardNote: String?
    @State private var processingClose = false
    private var questionAccount: AssistantListAccount { AssistantListAccount(store.activeMac, user) }
    private var questionKey: WaitingQuestions.Key { .init(root ? jobs : [], questionAccount, questionRead) }
    /// The task whose thread is open over the chat.
    @State private var thread: TaskThreadTarget?
    /// The Kessik Desk task opened from a compact task line in Chat.
    @State private var openedDesk: DeskTaskSession?
    /// Item 128: the answer target over the chat box, saved per Mac and login.
    @State private var answerState = AnswerPillState()
    /// The account `answerState` was loaded for. It is shown and changed only under that account,
    /// after a job list and a pane read for it came back.
    @State private var answerAccount: AssistantListAccount?
    @State private var answering = false
    @State private var answerReceipt: AnswerReceipt?
    /// Review B1: whether the owner typed while the pill could not be seen.
    @State private var answerVisibility = AnswerVisibility()
    /// Item 196: the bridge jobs with an open request in the last `pending` read, for this account only.
    @State private var bridgeAsks: (account: AssistantListAccount, jobs: Set<Int>)?
    /// Item 196: the question card, opened only by the owner's tap on Answer.
    @State private var questionCard: QuestionCardTarget?
    /// True once this chat's messages came back (a new chat has none to wait for).
    @State private var loaded: Bool
    @State private var delivery = ChatDelivery()
    @Environment(\.chatVisible) private var chatVisible
    private var canRead: Bool {
        chatVisible && scenePhase == .active && !closing &&
            (!root || (target.instance == chats.state.shown.instance && chats.state.path.isEmpty))
    }
    /// The cursor of the next older page, or nil when no older message is left (item 127).
    @State private var older: Int?
    @State private var loadingOlder = false
    /// True a moment after the first page is on screen and scrolled to its end, so the top row
    /// does not load an older page before the person scrolls up.
    @State private var pageReady = false
    /// False once the mini refused a paged request (a mini older than home-server item 218): the
    /// chat then reads every message, as before.
    @State private var paged = true
    /// What the mini said about this chat: true for an earlier chat or a channel.
    @State private var replyReadOnly: Bool?
    /// The summary records of this chat, newest first, without text (item 129). Read again after
    /// each reply, because a running record moves.
    @State private var compactions: [Assistant.Compaction] = []
    @State private var showCompaction = false
    @Environment(\.dismiss) private var dismiss

    init(target: ChatTarget, root: Bool = false, earlier: Bool = false) {
        self.target = target
        self.root = root
        self.earlier = earlier
        _convID = State(initialValue: target.convID)
        _loaded = State(initialValue: target.convID == nil)
    }

    /// The starter shows only in an empty chat. An old chat shows nothing until its messages
    /// came, so a chip never sends into it by mistake.
    static func showsStarter(isEmpty: Bool, thinking: Bool, convID: Int?, loaded: Bool) -> Bool {
        isEmpty && !thinking && (convID == nil || loaded)
    }

    /// An earlier chat, or a chat the mini calls read only, takes no send and shows no chat box.
    static func isReadOnly(earlier: Bool, replyReadOnly: Bool?) -> Bool {
        earlier || replyReadOnly == true
    }

    private var readOnly: Bool { Self.isReadOnly(earlier: earlier, replyReadOnly: replyReadOnly) }

    @Environment(\.shellComposerTop) private var composerTop
    @State private var scrollBottom: CGFloat = 0
    /// True while the owner reads the end of the chat. Only the owner's own scroll changes it, so a
    /// move of the chat box (the keyboard, a taller box) never counts as leaving the end.
    @State private var atEnd = true

    /// Within this many points of the end, the chat counts as read to the end.
    static let endSlack: CGFloat = 60

    /// The points from the bottom of the visible list to the end of the chat, its bottom margin
    /// included.
    static func distanceToEnd(offset: CGFloat, container: CGFloat, content: CGFloat, bottom: CGFloat) -> CGFloat {
        content + bottom - (offset + container)
    }

    /// How far the chat box reaches up into the list: zero when the list already ends above it.
    private var boxOverlap: CGFloat {
        guard let composerTop, !readOnly else { return 0 }
        return max(0, scrollBottom - composerTop)
    }

    // While the first page settles, let the scroll view follow its bottom edge through
    // changes in lazy row heights and the composer inset. Short chats keep their top origin.
    private var openingPage: Bool { older != nil && !pageReady }

    var body: some View {
        // The chain is split into typed parts: the compiler of Xcode 26.6 could not type-check it as
        // one expression ("unable to type-check this expression in reasonable time"). Same modifiers,
        // same order.
        ScrollViewReader { proxy in
            let list = chatScroll(proxy)
            let following = followsEnd(list, proxy)
            let scrolling = scrollsOnChange(following, proxy)
            scrolling
            .fullScreenCover(item: $taskDiscussion) { discussion in
                TaskDiscussionView(discussion: discussion, target: discussion.selection,
                                   workerQuestion: discussion.selection.preview,
                                   workerUpdate: discussion.selection.workerUpdate)
                    .environment(\.channelAccent, profiles.profile(discussion.repo).accent)
            }
            // A task line opens its thread over the chat. The thread starts, approves and answers nothing.
            .fullScreenCover(item: $thread) { target in
                TaskThreadView(target: target)
            }
            .fullScreenCover(item: $openedDesk, onDismiss: {
                guard let mac = store.activeMac, mac.isDesk else { return }
                Task { await desk?.refresh(host: mac, link: link, full: false) }
            }) { session in
                DeskTaskView(session: session)
            }
        }
        .background(Theme.background)
        .modifier(AnswerTargetHost(pill: answerPillView, signature: answerSignature,
                                   refresh: refreshAnswerTarget))
        .onChange(of: answerState) {
            if let answerAccount, answerAccount == questionAccount { answerState.save(answerAccount) }
        }
        .task(id: bridgeReadKey) { await readBridgeAsks() }
        .sheet(item: $questionCard, onDismiss: { questionRead += 1 }) { card in
            QuestionCardView(target: card, calls: LinkQuestionCalls(link: link))
        }
        .task(id: root ? questionAccount : nil) {
            guard root else { return }
            answerAccount = nil
            answerReceipt = nil
            answerState = AnswerPillState.load(questionAccount)
            answerAccount = questionAccount
        }
        // The shell's floating buttons sit over the top of the page, so the system navigation bar
        // (title and back chevron) would draw under them. It is hidden; the title is drawn in the
        // page below the buttons, and the edge swipe on a pushed page goes back (item 84).
        .safeAreaInset(edge: .top, spacing: 0) { header }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if readOnly { earlierFooter }
        }
        .toolbar(root ? .automatic : .hidden, for: .tabBar)
        .toolbar(.hidden, for: .navigationBar)
        .navigationTitle(title)
        .onChange(of: taskWatch, initial: true) { _, watch in
            if root, target.instance == chats.state.shown.instance { chats.taskWatch = watch }
            if watch == nil { reports = [:]; updatesPaused = false }
        }
        .task(id: chats.taskUpdate) {
            if let update = chats.taskUpdate { await apply(update) }
        }
        .task(id: canRead) {
            delivery.setVisible(canRead)
            guard canRead else { return }
            if outbox.pending?.target == target.instance {
                Task { await sendPending() }
            } else {
                await load()
            }
        }
        .onChange(of: NetworkMonitor.shared.changes) { old, _ in
            guard old > 0, canRead, !delivery.sending, !Self.sampleMode else { return }
            if NetworkMonitor.shared.isOnline {
                if thinking || delivery.interrupted { follow() }
            } else {
                delivery.offline()
            }
        }
        .onAppear {
            answerVisibility.appeared(composing: composing)
            if let taskWatch { chats.taskWatch = taskWatch }
            if root { outbox.showsJump = !atEnd && !readOnly }
        }
        .onDisappear {
            answerVisibility.disappeared()
            if root { AnswerPrompt.shared.title = nil }
            if chats.taskWatch?.instance == target.instance { chats.taskWatch = nil }
            if root { outbox.showsJump = false }
            delivery.setVisible(false)
            if let convID {
                chats.setWriting(convID, false)
                chats.noteSeen(conv: convID, mac: target.mac)
            }
        }
        // The drawer marks a chat whose reply is being written.
        .onChange(of: thinking) { _, now in
            guard let convID else { return }
            chats.setWriting(convID, now)
            // A reply that ends on screen is read.
            if !now { chats.noteSeen(conv: convID, mac: target.mac) }
        }
        .onChange(of: outbox.pending) { _, _ in
            Task { await sendPending() }
        }
        // The empty root takes Everything's id once the mini names it, and reads it (item 127).
        .onChange(of: chats.state.shown) { _, now in
            guard root, convID == nil, !thinking, now.instance == target.instance, let id = now.convID else { return }
            convID = id
            loaded = false
            if canRead, !Self.sampleMode { follow() }
        }
        .sheet(item: $boardRequest) { request in
            ProjectBoardSheet(request: request, project: $boardProject, prepare: prepareRow) { repo, draft in
                guard target.instance == chats.state.shown.instance, !readOnly, !closing else { return }
                boardRequest = nil
                outbox.prepareProjectDraft(draft, project: repo)
            }
        }
        .onChange(of: questionAccount) { boardRequest = nil; boardAdvice = nil; boardProject = nil }
        .onChange(of: messages.last?.id, initial: true) { stampSuggestions() }
        .task(id: suggestionStamp) { await readSuggestionDrafts() }
        .onChange(of: questionAccount) {
            // A reply read under another account offers nothing here.
            suggestionStamp = nil
            openingSuggestion = nil
        }
        .sheet(item: $editing) { card in
            CardEditSheet(card: card) { task, tier in
                editing = nil
                Task { await approve(card, edits: ["task": task, "tier": tier]) }
            }
        }
        .sheet(isPresented: $showHealth) { HealthSheet() }
        .task(id: compactionKey) { await loadCompactions() }
        .sheet(isPresented: $showCompaction) {
            CompactionSheet(records: CompactionMarker.sheetRecords(compactions), read: readCompaction)
        }
        .sheet(item: $activity, onDismiss: {
            if let pendingLaunch { launch = pendingLaunch; self.pendingLaunch = nil }
        }) { target in
            JobActivitySheet(target: target) {
                pendingLaunch = target.terminal
                activity = nil
            }
        }
        .fullScreenCover(item: $launch) { launch in
            TerminalScreen(link: link, command: launch.command, title: launch.title, tmuxName: launch.tmuxName)
        }
    }

    /// The list of messages, its scroll settings and its end tracking.
    private func chatScroll(_ proxy: ScrollViewProxy) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                let rows = TaskChatRow.rows(messages)
                // Keep the measured page outside the lazy history. A single
                // lazy child as tall as a page can disappear at the end.
                let recent = older == nil ? 0 : min(ChatPaging.pageSize, rows.count)
                let missingMac = root && store.activeMac == nil && !Self.sampleMode
                LazyVStack(alignment: .leading, spacing: Theme.Space.m) {
                    if missingMac {
                        Notice(Self.noMacLine, icon: "desktopcomputer", tone: .info,
                               actionTitle: "Open Settings") { showTab(.settings) }
                    }
                    // Reserve the loader row immediately. Inserting it later moves the last message.
                    if older != nil {
                        ProgressView()
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .id("older")
                            .task(id: pageReady) { if pageReady { await loadOlder(proxy) } }
                            .accessibilityLabel("Loading older messages")
                    }
                    if !readOnly, boardAdvice == nil, Self.showsStarter(isEmpty: messages.isEmpty, thinking: thinking, convID: convID, loaded: loaded) { starter }
                    ForEach(rows.dropLast(recent)) { item in
                        markedRow(item, rows: rows).id(item.id)
                    }
                }
                // When the only lazy row is the loader, reserve its actual height.
                // A new estimate on return otherwise displaces the measured page.
                .frame(height: !missingMac && older != nil && recent == rows.count ? 44 : nil)
                if recent > 0 {
                    VStack(alignment: .leading, spacing: Theme.Space.m) {
                        ForEach(rows.suffix(recent)) { item in
                            markedRow(item, rows: rows).id(item.id)
                        }
                    }
                }
                outstandingTasks
                if let boardAdvice {
                    BoardSuggestions(advice: boardAdvice, show: showBoardRow)
                }
                if updatesPaused, taskWatch != nil {
                    Notice("Some task updates are unavailable. Pull to refresh.", icon: "arrow.clockwise", tone: .info)
                }
                if !closeChoices.isEmpty { closePicker }
                if let answerReceipt { answerReceiptView(answerReceipt) }
                if let gitHeld { gitNote(jobs.first { $0.id == gitHeld }) }
                if let closeNotice = closeNotice ?? boardNote { Bubble(text: closeNotice, mine: false) }
                if let receipt = delivery.receipt, receipt.message > (messages.last?.id ?? 0) {
                    Bubble(text: receipt.text, mine: true)
                }
                if thinking { TypingBubble(label: delivery.status).id("typing") }
                if let error { Notice.failure(error) }
                // A physical end target includes the full composer clearance, even when
                // the newest message sits in the measured page or has reply buttons.
                Color.clear.frame(height: boxOverlap + Theme.Space.xs + (shownPill == nil ? 0 : 52))
                    .accessibilityHidden(true).id("chat-end")
            }
            .padding(.horizontal, QuietStyle.inset)
            .padding(.vertical, Theme.Space.m)
        }
        .defaultScrollAnchor(openingPage ? .bottom : nil)
        .scrollDismissesKeyboard(.interactively)
        // The chat box floats over the page. If the stack did not give the list the room under
        // the box, the list takes it here, so the newest message ends above the box (item 124).
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("KessikPage")).maxY } action: { scrollBottom = $0 }
        .modifier(ChatEndTracker(atEnd: $atEnd))
    }

    /// What follows the chat to its end and refreshes it.
    private func followsEnd(_ content: some View, _ proxy: ScrollViewProxy) -> some View {
        content
            .onChange(of: atEnd || readOnly) { _, hideJump in
                if root { outbox.showsJump = !hideJump }
            }
            .onChange(of: outbox.jumpRevision) {
                if root && !readOnly { scrollDown(proxy, from: "jumpRevision") }
            }
            // A move of the box keeps the newest message above it only for an owner at the end.
            // Elsewhere it keeps the place: a flick that hides the keyboard moved the box, and the
            // chat jumped to its end from anywhere (owner, 2026-12-11).
            .onChange(of: boxOverlap) { if chatVisible && atEnd { scrollDown(proxy, from: "boxOverlap") } }
            // An explicit tap returns to the latest reply. The keyboard can shrink both
            // the scroll view and the composer by the same amount, leaving overlap unchanged.
            .onChange(of: outbox.focused) { _, focused in
                if focused && root && !readOnly { scrollDown(proxy, from: "focused") }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in
                if root && !readOnly && outbox.focused && atEnd { scrollDown(proxy, from: "keyboardDidShow") }
            }
            .refreshable {
                await refresh()
                questionRead += 1
                if updatesPaused { chats.reviewRevision += 1 }
            }
            .onChange(of: thread) { if thread == nil { questionRead += 1 } }
            .onChange(of: link.state) { questionRead += 1 }
            .task(id: questionKey) {
                let result = await WaitingQuestions.read(questionKey, link: link)
                guard !Task.isCancelled else { return }
                waiting = result
                updateActiveCard()
                if atEnd && !result.questions.isEmpty { scrollDown(proxy, from: "waitingQuestions") }
            }
    }

    /// What scrolls or resets when the chat changes.
    private func scrollsOnChange(_ content: some View, _ proxy: ScrollViewProxy) -> some View {
        content
            // Only a new last message scrolls down; an older page above keeps the place.
            .onChange(of: messages.last?.id) { old, _ in
                taskLookup = nil
                looseChoices = []
                if old == nil || atEnd || messages.last?.isUser == true { scrollDown(proxy, from: "lastMessage") }
            }
            .onChange(of: thinking) { if atEnd { scrollDown(proxy, from: "thinking") } }
            .onChange(of: delivery.receipt?.message) { _, id in
                if id != nil { scrollDown(proxy, from: "receipt") }
            }
            .onChange(of: shownMatches) { if !shownMatches.isEmpty { scrollDown(proxy, from: "shownMatches") } }
            .onChange(of: boardAdvice?.id) { if boardAdvice != nil { scrollDown(proxy, from: "boardAdvice") } }
            .onChange(of: closeChoices) { scrollDown(proxy, from: "closeChoices") }
            .onChange(of: closeNotice) { scrollDown(proxy, from: "closeNotice") }
            .onChange(of: chats.reviewRevision) {
                if !Self.sampleMode { Task { await loadJobs() } }
            }
            .onChange(of: questionAccount) {
                taskDiscussion = nil
                taskLookup = nil
                looseChoices = []
                lastAsked = nil
                closeChoices = []
                closeNotice = nil
            }
    }

    /// The line at the top of the Chat tab while no Mac is chosen.
    static let noMacLine = "Add your Mac in Settings to chat with the assistant."

    /// Nothing at the root: Everything has no title, no menu and no pen (item 127); the shell's
    /// floating buttons are its only controls. An earlier chat has a way back, its title and the
    /// More menu with Delete, in the page under the shell's buttons.
    @ViewBuilder
    private var header: some View {
        if !root {
            HStack(spacing: Theme.Space.xs) {
                // A hidden system bar can lose the edge swipe, so the way back is also a button.
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                        .font(.appBody.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Back")
                Text(title)
                    .font(.appHeadline)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                if let convID, convID != chats.primary(for: target.mac) {
                    Menu {
                        Button("Delete chat", systemImage: "trash", role: .destructive) { Task { await deleteChat() } }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.appBody)
                            .foregroundStyle(Theme.textSecondary)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("More")
                }
            }
            .padding(.leading, Theme.Space.xs)
            .padding(.trailing, Theme.Space.s)
            .frame(minHeight: 44)
            .background(Theme.background)
        }
    }

    /// In place of the chat box on an earlier chat: one short line and the way to Everything.
    private var earlierFooter: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.Space.m) { earlierLine; Spacer(minLength: 0); goToEverything }
            VStack(alignment: .leading, spacing: Theme.Space.s) { earlierLine; goToEverything }
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, Theme.Space.s)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface)
        .overlay(alignment: .top) { Divider().overlay(Theme.stroke) }
    }

    private var earlierLine: some View {
        Text(ChatOutbox.earlierLine)
            .font(.appFootnote)
            .foregroundStyle(Theme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var goToEverything: some View {
        Button("Go to Everything") {
            chats.state.openPrimary(chats.convs, primary: chats.primary(for: store.activeMac?.id),
                                    mac: store.activeMac?.id)
        }
        .font(.appSubheadline.weight(.semibold))
        .foregroundStyle(.tint)
        .frame(minHeight: 44)
    }

    private var title: String {
        guard let first = messages.first(where: \.isUser)?.text else { return earlier ? "Earlier chat" : "New chat" }
        return String(first.prefix(40))
    }

    // MARK: Rows

    /// True while a Debug launch argument fills the chat with synthetic tasks for screenshots.
    private static var sampleMode: Bool {
        #if DEBUG
        TaskSamples.any
        #else
        false
        #endif
    }

    /// The jobs that ask the owner something, newest first, as tasks. A job that only finished its
    /// turn is not one of them.
    private var needsInput: [TaskItem] {
        let asking = bridgeWaitingIDs
        return jobs.filter { $0.archivedAt == nil }.compactMap(TaskItem.init(job:)).map { waiting.applying($0, account: questionAccount) }
            .map { item in
                // Item 196: a bridge job with an open request waits for the owner, whatever its status says.
                guard let id = item.jobID, asking.contains(id) else { return item }
                var asked = item
                asked.look = TaskLook(state: .needsInput)
                return asked
            }
            .filter { $0.look.state == .needsInput }
    }

    // MARK: Answer target (item 128)

    /// The jobs whose plain question this chat may answer now, newest first: item 113's pane path. A bridge job
    /// (item 196) is answered on its question card, so it never takes the pill.
    private var answerableJobs: [Assistant.Job] {
        let bridge = bridgeJobIDs
        return paneAnswerableJobs.filter { !bridge.contains($0.id) }
    }

    /// Item 128's answerable jobs, bridge jobs included: a plain question read from the pane.
    private var paneAnswerableJobs: [Assistant.Job] {
        guard root, !readOnly else { return [] }
        let account = questionAccount
        return AnswerPillState.answerable(jobs.filter { _ in jobsAccount == account }) { job in
            TaskItem(job: job).map { waiting.applying($0, account: account) }?.question
        }
    }

    /// Item 196: the live jobs this phone started through the bridge (item 195 noted their clone), on this
    /// chat's Mac and login. Every other job keeps item 113's pane path.
    private var bridgeJobIDs: Set<Int> {
        guard root, !readOnly, jobsAccount == questionAccount, let checks = gitChecks() else { return [] }
        return Set(jobs.filter { $0.archivedAt == nil && !JobGitCheck.ended($0) && checks.record(job: $0.id, path: $0.path)?.clone != nil }
            .map(\.id))
    }

    /// Item 196: the bridge jobs with an open request, from the last `pending` read for this account.
    private var bridgeWaitingIDs: Set<Int> {
        guard let bridgeAsks, bridgeAsks.account == questionAccount else { return [] }
        return bridgeAsks.jobs.intersection(bridgeJobIDs)
    }

    /// Item 196: what restarts the `pending` read: the account, the live bridge jobs, a pull to refresh, the link.
    private var bridgeReadKey: BridgeReadKey {
        BridgeReadKey(account: questionAccount, jobs: bridgeJobIDs.sorted(), revision: questionRead,
                      connected: link.state == .connected)
    }

    private struct BridgeReadKey: Equatable {
        var account: AssistantListAccount
        var jobs: [Int]
        var revision: Int
        var connected: Bool
    }

    /// Item 196: reads `pending` while this chat has a live bridge job, every 20 seconds, on the admin login only
    /// when it is connected to this chat's Mac (it never connects by itself). No bridge job: no read at all.
    private func readBridgeAsks() async {
        let account = questionAccount
        while !Task.isCancelled {
            let bridge = bridgeJobIDs
            guard AnswerTapRoute.readsPending(bridgeJobs: bridge) else { bridgeAsks = nil; return }
            if gitReach == .ready, let pending = try? await LinkQuestionCalls(link: link).pending(),
               !Task.isCancelled, account == questionAccount {
                bridgeAsks = (account, Bridge.waitingJobs(pending, among: bridge))
            } else if !Task.isCancelled {
                bridgeAsks = nil
            }
            try? await Task.sleep(for: .seconds(20))
        }
    }

    /// True once this account's pill state, jobs and pane questions are all in. Until then no pill
    /// shows, and no send is routed by one.
    private var answerReady: Bool {
        root && !readOnly && answerAccount == questionAccount && jobsAccount == questionAccount
            && waiting.key?.account == questionAccount
    }

    /// True while this primary chat is the page in view with the shell's box under it: no page
    /// pushed over it, no sheet or cover, the Chat tab showing. The scene phase is left out: the
    /// app switcher, Notification Centre or Face ID mid-draft do not change where the owner types
    /// (review N1).
    private var answerOnTop: Bool {
        root && !readOnly && chatVisible && target.instance == chats.state.shown.instance
            && chats.state.path.isEmpty && !outbox.boxHidden && thread == nil && taskDiscussion == nil
            && activity == nil && launch == nil && editing == nil && boardRequest == nil && !showHealth
            && questionCard == nil
    }

    /// The pill on screen. Routing reads only this: what the owner sees is where the send goes.
    /// A pill hidden at any moment of the typing stays hidden until the box empties (review B1).
    private var shownPill: AnswerPill? {
        answerReady && answerOnTop && !answerVisibility.hiddenWhileComposing ? answerState.pill : nil
    }
    private var pillLive: Bool { answerState.live(answerableJobs) }

    /// While the owner composes, the pill does not change (`AnswerPillState.refresh`).
    private var composing: Bool {
        !outbox.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || outbox.pending != nil || answering
    }

    /// What changes the pill: the answerable jobs in their waits, readiness and composing.
    private var answerSignature: [String] {
        answerableJobs.map { "\($0.id)@\($0.updatedAt)" }
            + ["ready:\(answerReady)", "composing:\(composing)", "top:\(answerOnTop)",
               "pill:\(answerState.pill.map { "\($0.job)@\($0.updatedAt)" } ?? "")"]
    }

    /// The jobs that offer Answer on their line: answerable, and not the pill's job while live. Item 196: a
    /// bridge job with an open request, or with a plain question read from its pane, offers Answer too.
    private var answerOffers: Set<Int> {
        guard answerReady else { return [] }
        let pillJob = pillLive ? shownPill?.job : nil
        return AnswerTapRoute.offers(bridgeJobs: bridgeJobIDs, bridgeWaiting: bridgeWaitingIDs,
                                     paneAnswerable: Set(paneAnswerableJobs.map(\.id))).filter { $0 != pillJob }
    }

    private func refreshAnswerTarget() {
        answerVisibility.observe(composing: composing, onTop: answerOnTop)
        if root { AnswerPrompt.shared.title = shownPill?.title }
        guard answerReady else { return }
        answerState.refresh(answerable: answerableJobs, composing: composing)
    }

    private func chooseAnswer(_ id: Int) {
        guard answerReady, !answering, answerOnTop else { return }
        let pane = paneAnswerableJobs
        switch AnswerTapRoute.at(id, bridgeJobs: bridgeJobIDs, bridgeWaiting: bridgeWaitingIDs,
                                 paneAnswerable: Set(pane.map(\.id))) {
        case .card(let job):
            // Item 196: the bridge job's question card, read fresh from `pending` when it opens.
            guard gitReach == .ready, let found = jobs.first(where: { $0.id == job }) else { return }
            let plain = pane.contains(where: { $0.id == job })
                ? TaskItem(job: found).map { waiting.applying($0, account: questionAccount) }?.question?.title : nil
            questionCard = QuestionCardTarget(job: job, title: TaskLook.title(found.task), plainQuestion: plain)
        case .pill:
            answerState.choose(id, answerable: answerableJobs)
            if answerState.pill?.job == id { answerVisibility.tapped() }
        case .none:
            return
        }
    }

    @ViewBuilder private var answerPillView: some View {
        if let pill = shownPill {
            AnswerTargetPill(pill: pill, live: pillLive) { answerState.clear() }
                .padding(.bottom, boxOverlap + Theme.Space.xs + (outbox.notice == nil ? 0 : 28))
                .padding(.horizontal, QuietStyle.inset)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var isDeskHost: Bool { store.activeMac?.isDesk == true }

    /// Active Desk tasks and decisions that need the person, shown as compact Quiet task lines in Chat.
    private var deskChatItems: [TaskItem] {
        guard root, isDeskHost, let desk, let mac = store.activeMac, desk.hostID == mac.id else { return [] }
        return DeskTaskSelection.chatItems(tasks: desk.tasks, projects: desk.projects, readAt: desk.tasksReadAt)
    }

    private func openDeskItem(_ item: TaskItem) {
        guard let deskID = item.deskID,
              let mac = store.activeMac, mac.isDesk,
              let desk,
              let task = desk.tasks.first(where: { $0.id == deskID }) else { return }
        openedDesk = desk.session(for: task, on: mac, link: link)
    }

    /// Explicit lookups show every match. Otherwise the original turn owns its
    /// question, even when the owner has moved on to a different subject.
    @ViewBuilder private var outstandingTasks: some View {
        if !looseChoices.isEmpty {
            // Each line shows its project and worker number, so the owner can tell them apart.
            Bubble(text: "Which task do you mean?", mine: false)
            TaskLineList(items: looseChoices) { item in Task { await chooseLoose(item) } }
        } else if let lookup = taskLookup {
            let matches = taskMatches
            if !matches.isEmpty {
                if lookup == .waiting {
                    Bubble(text: "Which task do you want to review?", mine: false)
                }
                TaskLineList(items: matches, onOpen: openThread)
            }
        } else if root, isDeskHost {
            if !deskChatItems.isEmpty {
                TaskLineList(items: deskChatItems, onOpen: openDeskItem)
            }
        } else if root {
            let other = TaskChatRow.unrepresented(needsInput, in: messages)
            if !other.isEmpty {
                TaskLineList(items: other, onOpen: openThread, answerable: answerOffers, onAnswer: chooseAnswer)
            }
        }
    }

    /// A row, and under it the compaction marker when the newest summary ends in this row (item 129).
    @ViewBuilder
    private func markedRow(_ item: TaskChatRow, rows: [TaskChatRow]) -> some View {
        if CompactionMarker.markedRows(records: compactions, openTopicClean: CompactionMarker.openTopicClean(messages),
                                       messageIDs: messages.map(\.id), rowIDs: rows.map(\.id)).contains(item.id) {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                chatRow(item)
                compactionMarker
            }
        } else {
            chatRow(item)
        }
    }

    /// The one quiet divider: a line of small tertiary text that opens the read-only sheet.
    private var compactionMarker: some View {
        Button { showCompaction = true } label: {
            HStack(spacing: Theme.Space.s) {
                Rectangle().fill(Theme.stroke).frame(height: 1).accessibilityHidden(true)
                Text(verbatim: CompactionMarker.line)
                    .font(.appFootnote)
                    .foregroundStyle(Theme.textTertiary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .layoutPriority(1)
                Rectangle().fill(Theme.stroke).frame(height: 1).accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(CompactionMarker.line)
        .accessibilityHint("Opens the summary")
        .accessibilityIdentifier("compaction-marker")
    }

    /// Read the records again when the chat, its newest message or the turn's state changes: a
    /// running record moves after each reply.
    private var compactionKey: String { "\(convID ?? 0)/\(messages.last?.id ?? 0)/\(thinking)/\(loaded)" }

    private func loadCompactions() async {
        #if DEBUG
        if Self.sampleMode {
            compactions = CompactionSamples.records
            if SampleFlag.on("-KessikSampleCompactionSheet") { showCompaction = true }
            return
        }
        #endif
        guard canRead, loaded, !thinking, let mac = store.activeMac, target.mac == mac.id, let conv = convID else { return }
        let source = questionAccount
        let list = try? await assistant.call(AssistantReply.Compactions.self, to: mac, user: user,
                                             "compactions", [conv]).compactions
        guard !Task.isCancelled, source == questionAccount, convID == conv else { return }
        // A mini older than home-server item 220 refuses the verb: no marker, no message.
        compactions = (list ?? []).filter { $0.conv == conv }
    }

    /// The text of one record, for the sheet only.
    private func readCompaction(_ id: Int) async throws -> String {
        #if DEBUG
        if Self.sampleMode { return CompactionSamples.text(id) }
        #endif
        guard let mac = store.activeMac, target.mac == mac.id else { throw CompactionSheet.Unavailable() }
        return try await assistant.call(AssistantReply.OneCompaction.self, to: mac, user: user,
                                        "compaction", [id]).compaction.text ?? ""
    }

    /// One row of the chat: a message, or a run of cards past approval drawn as task lines. A
    /// proposed card and a rejected card keep the full card (`row`).
    @ViewBuilder
    private func chatRow(_ item: TaskChatRow) -> some View {
        switch item {
        case .message(let message):
            VStack(alignment: .leading, spacing: QuietStyle.replyGap) {
                if message.isUser, message.id == messages.first?.id, older == nil,
                   let date = TaskItem.parse(message.createdAt) {
                    timeDivider(date)
                }
                row(message)
            }
            .padding(.top, message.id == messages.first?.id ? 0 :
                (message.isUser ? QuietStyle.turnGap : QuietStyle.replyGap) - Theme.Space.m)
        case .tasks(let list):
            let lines = list.compactMap { message -> ChatTaskLine.Line? in
                guard let card = message.card else { return nil }
                let job = jobs.first { ChatTaskWatch.matches($0, card) }
                guard !TaskChatRow.isArchived(card, job: job) else { return nil }
                guard let item = TaskItem(card: card, job: job) else { return nil }
                var live = waiting.applying(item, account: questionAccount)
                if let report = reports[card.id], report.job == job { live.workerUpdate = report.text }
                guard live.question == nil, let job, let mac = store.activeMac, mac.id == target.mac else { return ChatTaskLine.plain(live) }
                // Items 191 and 194: a held job is not done until the owner has looked at its git check, and the line
                // says what the Tasks tab says.
                let gated = JobGitCheck(mac: mac, user: user).reporting(TaskRules(mac: mac, user: user).reporting(live, job: job), job: job)
                return ChatTaskLine.shape(gated, job: job, rules: TaskRules(mac: mac, user: user), reach: gitReach)
            }
            if !lines.isEmpty {
                taskLines(lines)
            }
            ForEach(list.compactMap { message in message.card.flatMap { card in
                jobs.first { ChatTaskWatch.matches($0, card) } } }) { job in
                gitNote(job)
            }
            ForEach(list) { message in
                if let card = message.card,
                   TaskChatRow.isArchived(card, job: jobs.first { $0.id == card.id }) {
                    Label("\(card.repo) · Archived task #\(card.id)", systemImage: "archivebox")
                        .font(.appFootnote).foregroundStyle(Theme.textSecondary)
                }
            }
        case .started(let list):
            // A job whose card already draws as a task line is not listed twice.
            let carded = Set(messages.compactMap { TaskChatRow.isTaskLine($0) ? $0.card?.id : nil })
            let refs = list.flatMap { $0.taskNotice?.refs ?? [] }.filter { !carded.contains($0.job) }
            let lines = refs.compactMap(noticeItem).map(heldShape)
            if !lines.isEmpty {
                taskLines(lines)
            }
            ForEach(lines.compactMap { line in jobs.first { $0.id == line.item.jobID } }) { job in
                gitNote(job)
            }
            // A started task the phone's list does not hold (archived or not read yet) is a plain line.
            ForEach(refs.filter { noticeItem($0) == nil }, id: \.job) { ref in
                Label("Started: \(TaskLook.title(ref.title))", systemImage: "bubble.left")
                    .font(.appFootnote).foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }
        case .notice(let message):
            if let notice = message.taskNotice {
                ForEach(notice.refs, id: \.job) { ref in
                    let item = noticeItem(ref)
                    TaskNoticeRow(kind: notice.kind, ref: ref, item: item, onOpen: openThread,
                                  onAnswer: root && answerOffers.contains(ref.job) ? { chooseAnswer(ref.job) } : nil)
                }
            }
        }
    }

    /// Item 194: a task line from a notice, shaped the way a card's line is.
    private func heldShape(_ item: TaskItem) -> ChatTaskLine.Line {
        guard item.question == nil, let mac = store.activeMac, mac.id == target.mac,
              let job = jobs.first(where: { $0.id == item.jobID }) else { return ChatTaskLine.plain(item) }
        return ChatTaskLine.shape(item, job: job, rules: TaskRules(mac: mac, user: user), reach: gitReach)
    }

    /// Item 194: the lines of a run. A held job's line says "Look at the git check" (`GitHold.word`), like the Tasks
    /// tab; the rest draw as before, with item 128's Answer.
    @ViewBuilder
    private func taskLines(_ lines: [ChatTaskLine.Line]) -> some View {
        ForEach(Array(ChatTaskLine.runs(lines).enumerated()), id: \.offset) { _, run in
            if run.held {
                VStack(alignment: .leading, spacing: 0) {
                    Divider()
                    ForEach(run.lines, id: \.item.id) { line in
                        HeldTaskLine(line: line, onOpen: { openThread(line.item) })
                        Divider()
                    }
                }
            } else {
                TaskLineList(items: run.lines.map(\.item), onOpen: openThread, answerable: root ? answerOffers : [], onAnswer: chooseAnswer)
            }
        }
    }

    /// The live task a notice names: the job now in the phone's list, with its read question.
    private func noticeItem(_ ref: TaskNoticeRef) -> TaskItem? {
        guard let job = jobs.first(where: { $0.id == ref.job }), job.archivedAt == nil,
              let item = TaskItem(job: job) else { return nil }
        return waiting.applying(item, account: questionAccount)
    }

    private func timeDivider(_ date: Date) -> some View {
        let day = Calendar.current.isDateInToday(date) ? "Today" : date.formatted(date: .abbreviated, time: .omitted)
        return HStack(spacing: Theme.Space.m) {
            Rectangle().fill(Theme.stroke).frame(height: 1).accessibilityHidden(true)
            Text(verbatim: day + " · " + date.formatted(date: .omitted, time: .shortened))
                .font(.appFootnote.weight(.medium))
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .layoutPriority(1)
            Rectangle().fill(Theme.stroke).frame(height: 1).accessibilityHidden(true)
        }
    }

    private func openThread(_ item: TaskItem) {
        if item.isDesk {
            openDeskItem(item)
            return
        }
        guard reviewOpens(jobs.first { $0.id == item.jobID }) else { return }
        thread = TaskThreadTarget.open(item, mac: store.activeMac?.id)
    }

    @ViewBuilder
    private func row(_ message: Assistant.Message) -> some View {
        if let card = message.card {
            HandoffCardView(card: card, busy: busyCard == card.id,
                            onApprove: { Task { await approve(card, edits: nil) } },
                            onEdit: {
                                if let request = card.boardRequest { boardRequest = request }
                                else { editing = card }
                            },
                            onReject: { Task { await reject(card) } },
                            onOpen: { openActivity(card) })
            // A tap on the card opens the job's activity. The buttons inside keep their own taps.
            .contentShape(Rectangle())
            .onTapGesture { openActivity(card) }
            if checkingUsage == card.id {
                ProgressView("Checking weekly Claude usage")
                    .font(.appFootnote)
            }
        } else if message.id == messages.last?.id, boardAdvice == nil, !readOnly, !thinking,
                  !closing, outbox.pending == nil, target.mac == questionAccount.id,
                  let offer = BoardChatAction.offer(in: messages, names: boardNames) {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                if let caption = offer.caption { Bubble(text: caption, mine: false) }
                BoardOpenButton(project: offer.project) {
                    guard !thinking, !closing, !readOnly, outbox.pending == nil,
                          message.id == messages.last?.id, target.mac == questionAccount.id,
                          target.instance == chats.state.shown.instance else { return }
                    if offer.project.isEmpty {
                        outbox.submit("Show board rows")
                    } else if boardNames.contains(offer.project) {
                        boardRequest = BoardRequest(project: offer.project)
                    }
                }
            }
        } else if message.role == "user" || message.role == "assistant" {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                Bubble(text: message.text, mine: message.isUser, date: TaskItem.parse(message.createdAt))
                if message.id == messages.last?.id, boardAdvice == nil, !readOnly, !thinking, !closing,
                   !message.replies.isEmpty, outbox.pending == nil {
                    ChatReplies(choices: message.replies) { choice in
                        guard !thinking, !closing, !readOnly, outbox.pending == nil,
                              message.id == messages.last?.id, target.mac == store.activeMac?.id else { return }
                        outbox.submit(choice)
                    }
                    .padding(.top, Theme.Space.xs)
                }
                if suggestionsLive(for: message) {
                    suggestionRows(message)
                }
                if let kind = message.cardKind {
                    ChatCardView(kind: kind, feed: cards, fetch: fetchCard, openHealth: { showHealth = true })
                    // A list card from a proposed place keeps the model's reason line.
                    if message.view?.kind == nil, let reason = message.proposal?.reason {
                        Text(verbatim: reason)
                            .font(.appFootnote)
                            .foregroundStyle(Theme.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, Theme.Space.l)
                    }
                } else if let card = message.appCard(remote: remoteEnabled) {
                    // A place the reply proposes (item 105). Only the owner's tap opens it.
                    AppCardView(card: card,
                                newerMessageExists: ChatCardRules.newerMessageExists(cardMessageID: message.id,
                                                                                    topicMessageIDs: messages.map(\.id)),
                                openJob: openJob)
                }
            }
        }
    }

    // MARK: Suggestions (item 166)

    /// The last reply's suggestions draw only under the account that read it, with nothing else
    /// waiting: no reply on its way, no pending send, no board answer and no read-only chat.
    private func suggestionsLive(for message: Assistant.Message) -> Bool {
        message.id == messages.last?.id && message.role == "assistant" && !readOnly && !thinking && !closing
            && outbox.pending == nil && boardAdvice == nil && target.mac == questionAccount.id
            && suggestionStamp == SuggestionStamp(message: message.id, account: questionAccount)
    }

    /// What the phone has read under the account on screen. A list read under another account is nil.
    private var suggestionContext: ChatSuggestionContext {
        let account = questionAccount
        return ChatSuggestionContext(
            account: account,
            jobs: jobsAccount == account ? jobs : nil,
            repos: chats.repoAccount == account && !chats.repos.isEmpty ? chats.repos : nil,
            drafts: suggestionDrafts?.account == account ? suggestionDrafts?.list : nil)
    }

    /// A button for each verified target, a plain line for a target that is gone, nothing for advice
    /// the phone cannot open.
    @ViewBuilder
    private func suggestionRows(_ message: Assistant.Message) -> some View {
        let states = ChatSuggestion.states(for: message, in: suggestionContext)
        if !states.isEmpty {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                ForEach(Array(states.enumerated()), id: \.offset) { _, state in
                    switch state {
                    case .ready(let offer):
                        ChatSuggestionButton(offer: offer, busy: openingSuggestion == offer.destination) {
                            Task { await openSuggestion(offer) }
                        }
                    case .unavailable(let line):
                        Label { Text(verbatim: line) } icon: { Image(systemName: "info.circle") }
                            .font(.appFootnote)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    case .checking:
                        EmptyView()
                    }
                }
            }
            .padding(.top, Theme.Space.xs)
        }
    }

    private func stampSuggestions() {
        guard let last = messages.last, !ChatSuggestion.find(in: last).isEmpty else {
            suggestionStamp = nil
            return
        }
        suggestionStamp = SuggestionStamp(message: last.id, account: questionAccount)
    }

    /// Reads the drafts for a reply that names them, under the reply's account.
    private func readSuggestionDrafts() async {
        guard let stamp = suggestionStamp, let last = messages.last, last.id == stamp.message,
              ChatSuggestion.find(in: last).contains(where: \.needsDrafts),
              let list = await freshDrafts(account: stamp.account), suggestionStamp == stamp else { return }
        suggestionDrafts = SuggestionDrafts(account: stamp.account, list: list)
    }

    private func freshDrafts(account: AssistantListAccount) async -> [Assistant.Draft]? {
        #if DEBUG
        if Self.sampleMode { return account == questionAccount ? TaskSamples.fixture?.suggestionReads?.drafts : nil }
        #endif
        guard let mac = store.activeMac, mac.id == target.mac, account == questionAccount,
              let list = try? await assistant.call(AssistantReply.Drafts.self, to: mac, user: user,
                                                   ChatCardKind.drafts.verb, ChatCardKind.drafts.numbers).drafts,
              !Task.isCancelled, account == questionAccount else { return nil }
        return list
    }

    #if DEBUG
    /// Debug sample mode only (row 185): a fixture with suggestion reads counts its jobs as read under
    /// the account on screen and lists its projects, so a suggestion is checked as after live reads.
    private func takeSampleSuggestionReads() {
        guard let reads = TaskSamples.fixture?.suggestionReads else { return }
        jobsAccount = questionAccount
        chats.selectProjects(for: questionAccount)
        chats.repos = reads.repos
    }
    #endif

    /// One deliberate tap on a suggestion. It only opens a page: a fresh read under the same account
    /// must still give the same target, and nothing is approved, sent or changed.
    private func openSuggestion(_ offer: ChatSuggestionOffer) async {
        guard openingSuggestion == nil, !processingClose, !readOnly, !closing, !thinking, outbox.pending == nil,
              thread == nil, activity == nil, taskDiscussion == nil else { return }
        let account = questionAccount
        let last = messages.last?.id
        guard target.mac == account.id, let stamp = suggestionStamp, stamp.message == last,
              stamp.account == account, offer.account == account else {
            closeNotice = "The conversation changed. Nothing was opened."
            return
        }
        openingSuggestion = offer.destination
        defer { openingSuggestion = nil }
        var fresh = suggestionContext
        switch offer.destination {
        case .task:
            guard let snapshot = await freshJobs(account: account, last: last) else { return }
            fresh.jobs = snapshot
        case .draft:
            guard let list = await freshDrafts(account: account) else {
                closeNotice = "I could not read your drafts. Nothing was opened."
                return
            }
            fresh.drafts = list
            suggestionDrafts = SuggestionDrafts(account: account, list: list)
        case .drafts, .project:
            break
        }
        guard account == questionAccount, last == messages.last?.id, !readOnly, !closing,
              let destination = ChatSuggestion.confirm(offer, fresh: fresh) else {
            closeNotice = "I could not verify that target any more. Nothing was opened or changed."
            return
        }
        switch destination {
        case .task(let id):
            guard let job = fresh.jobs?.first(where: { $0.id == id }), let item = TaskItem(job: job) else { return }
            openThread(waiting.applying(item, account: account))
        case .draft, .drafts:
            openTarget(.chatPage(.drafts))
        case .project(let name):
            chats.tasksGroup = TasksGroupRequest(repo: name)
            openTarget(.tab(.tasks))
        }
    }

    private static let samples = ["When was my last oil change?", "What is on my calendar tomorrow?",
                                  "Show the Kessik board", "Task in kessik: Improve the settings search and test it."]

    /// The empty chat shows only prompts that put chat text in the box. The place tiles of the
    /// old starter are gone: those places are in the drawer (item 110).
    private var starter: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            SectionLabel("Try asking")
            VStack(spacing: 0) {
                ForEach(Array(Self.samples.enumerated()), id: \.element) { index, sample in
                    if index > 0 { Divider().overlay(Theme.stroke).padding(.leading, Theme.Space.l) }
                    Button {
                        outbox.draft = sample
                        outbox.wantsFocus = true
                    } label: {
                        Text(sample)
                            .font(.appSubheadline)
                            .foregroundStyle(Theme.textPrimary)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .padding(.horizontal, Theme.Space.l)
                            .padding(.vertical, Theme.Space.s)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .card()
        }
        .padding(.top, Theme.Space.s)
    }

    /// Sends what the shell's chat box aimed at this screen. While a reply is coming, the text
    /// goes back into the box with a short line, so nothing is lost.
    private func sendPending() async {
        // Item 128: the target is the pill on screen at the press, read before anything else.
        let press = AnswerPress.at(pill: shownPill, shownLive: pillLive, fromComposer: outbox.pending?.fromComposer == true,
                                   root: root, onTop: answerOnTop, visibility: answerVisibility)
        guard let pending = outbox.pending, let body = outbox.take(for: target.instance) else { return }
        // An earlier chat never tries a send; the text goes back into the box.
        if readOnly {
            outbox.restore(body, notice: ChatOutbox.earlierLine)
            return
        }
        if closing {
            outbox.bounce(body, notice: ChatOutbox.deletingNotice)
            return
        }
        if let press {
            await answer(body, pill: press.pill, shownLive: press.shownLive)
            return
        }
        if thinking {
            outbox.bounce(body)
            return
        }
        guard !processingClose, busyCard == nil else { outbox.bounce(body); return }
        closeNotice = nil
        boardNote = nil
        closeChoices = []
        taskLookup = nil
        looseChoices = []
        looseQuestion = nil
        if let request = NamedWorkerRequest(body) {
            boardAdvice = nil
            boardProject = nil
            let question = request.openingQuestion(pending, root: root)
            if request.question != nil, question == nil {
                closeNotice = "Ask about one numbered task from the main chat."
                return
            }
            await prepareTasks(nil, named: request, question: question)
            return
        }
        // A short reply about the list on screen is read against that list as the owner saw it.
        if pending.fromComposer, let shown = boardAdvice, let turn = shown.turn(body, names: boardNames) {
            await followBoard(turn, shown: shown, said: body)
            return
        }
        if pending.fromComposer || BoardChatAction.isChoice(body) {
            let source = questionAccount
            let read = ProjectReadIntent.mentionsBoard(body)
            let advice = pending.fromComposer && BoardAdvice.requested(body)
            let start = pending.fromComposer && BoardAdvice.start(body, names: boardNames, previous: boardAdvice,
                                                                   lastProject: boardProject) != nil
            if (read || advice || start), !Self.sampleMode, let mac = store.activeMac, mac.id == target.mac,
               chats.repos.isEmpty || chats.repoAccount != source || chats.reposSent != true {
                thinking = true
                chats.selectProjects(for: source)
                await chats.syncRepos(mac: mac, assistant: assistant, link: link, user: user)
                thinking = false
                guard !Task.isCancelled, source == questionAccount, !closing, !readOnly,
                      target.instance == chats.state.shown.instance else { return }
            }
            if start, let row = BoardAdvice.start(body, names: boardNames, previous: boardAdvice, lastProject: boardProject) {
                boardRequest = row
                return
            }
            if advice, let request = BoardAdvice.recommendation(body, names: boardNames, previous: boardProject) {
                await answerBoard(request, question: body, listing: false)
                return
            }
            if read {
                let history = BoardChatAction.previous(in: messages, names: boardNames)
                let previous = pending.fromComposer ? boardProject ?? history : history
                if let request = ProjectReadIntent.resolve(body, names: boardNames, previous: previous) {
                    let explicit = BoardRequest.parse(body, names: boardNames) != nil
                    if explicit || request.number != nil || !request.openOnly || !pending.fromComposer {
                        if request.project != boardProject { boardAdvice = nil }
                        if request.project.isEmpty { boardProject = nil }
                        boardRequest = request
                    } else {
                        await answerBoard(request, question: body, listing: true)
                    }
                    return
                }
            }
        }
        // The board read last breaks a tie between loose matches when no task was discussed since.
        let boardRead = boardProject
        boardAdvice = nil
        boardProject = nil
        if let lookup = ChatTaskLookup(body) {
            await prepareTasks(lookup)
            return
        }
        if ChatTaskClose.requested(body) {
            await prepareTasks(nil)
            return
        }
        // A question about a task in loose words opens that task's discussion, never the worker.
        if LooseTaskRoute.of(body, root: root, fromComposer: pending.fromComposer, jobs: jobs, messages: messages,
                             lastAsked: lastAsked, boardRead: boardRead) != .chat,
           let question = TaskDiscussion.Question(body, id: pending.id) {
            if await askLoose(body, question: question, boardRead: boardRead) { return }
        }
        // A turn about something else ends the subject, so a later "it" names no old task.
        lastAsked = nil
        await send(body, id: pending.id, fromComposer: pending.fromComposer)
    }

    private var boardNames: [String] {
        Self.sampleMode || chats.repoAccount == questionAccount ? chats.repos : []
    }

    /// A tapped row from the list on screen. A later "the other one" means the row not tapped.
    private func showBoardRow(_ request: BoardRequest) {
        boardAdvice?.picked = request.number
        boardRequest = request
    }

    /// Item 171: a correction opens a page, reads a board or drops the list. It never sends or starts work.
    private func followBoard(_ turn: BoardTurn, shown: BoardAdvice, said: String) async {
        switch turn {
        case .pick(let row):
            boardAdvice?.note = nil
            boardAdvice?.picked = row.number
            boardRequest = row
        case .reask(let request):
            await answerBoard(request, question: shown.question, listing: shown.listing, said: said)
        case .unresolved(let line):
            boardAdvice?.note = line
        case .cancel:
            boardAdvice = nil
            boardProject = nil
            boardNote = "Cancelled. Nothing was started."
        }
    }

    private func answerBoard(_ request: BoardRequest, question: String, listing: Bool, said: String? = nil) async {
        let source = questionAccount
        let last = messages.last?.id
        // Projects answered earlier in this subject let "the other project" name one of them.
        let shown = boardAdvice
        boardAdvice = nil
        boardProject = nil
        guard !request.project.isEmpty else { boardRequest = request; return }
        thinking = true
        error = nil
        let board = await readBoard(request, for: source)
        thinking = false
        guard !Task.isCancelled, source == questionAccount, !closing, !readOnly,
              target.instance == chats.state.shown.instance, last == messages.last?.id else { return }
        guard let board else {
            // The board page explains the failure and can retry without sending a chat message.
            boardRequest = request
            return
        }
        boardProject = request.project
        boardAdvice = BoardAdvice(project: request.project, question: question, board: board, jobs: jobs, listing: listing,
                                  said: said, after: shown)
    }

    private func readBoard(_ request: BoardRequest, for source: AssistantListAccount) async -> BoardRequest.Board? {
        #if DEBUG && targetEnvironment(simulator) && KESSIK_HOME
        if let fixture = BoardChatFixture.active { return fixture.board(for: request) }
        #endif
        guard let mac = store.activeMac, target.mac == mac.id else { return nil }
        await loadJobs()
        guard source == questionAccount, !Task.isCancelled, !closing, !readOnly,
              target.instance == chats.state.shown.instance else { return nil }
        return try? await request.read(mac: mac, link: link, jobs: jobs)
    }

    private var closePicker: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            Text(closeChoices.count == 1 ? "Close this task?" : "Which task should I close?")
                .font(.appHeadline)
            ForEach(closeChoices) { choice in
                Divider()
                Text("\(choice.repo) · #\(choice.id)").font(.appFootnote.weight(.semibold)).foregroundStyle(Theme.textSecondary)
                Text(choice.task).font(.appBody).lineLimit(3)
                Button(choice.action, role: .destructive) {
                    Task { await closeTask(choice) }
                }
                .buttonStyle(.bordered)
                .accessibilityHint("Task \(choice.id) in \(choice.repo)")
            }
            Button("Cancel") { closeChoices = [] }
        }
        .disabled(processingClose)
        .padding(Theme.Space.l)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
    }

    /// Reads the jobs again before a task is chosen. Nil when the read failed or the chat moved on.
    private func freshJobs(account: AssistantListAccount, last: Int?) async -> [Assistant.Job]? {
        error = nil
        if Self.sampleMode { return jobs }
        guard let mac = store.activeMac, mac.id == target.mac else {
            closeNotice = "Connect to the Mac for this chat first."
            return nil
        }
        do {
            let result = try await assistant.call(AssistantReply.Jobs.self, to: mac, user: user, "jobs")
            guard account == questionAccount, !Task.isCancelled,
                  chats.state.shown.instance == target.instance else { return nil }
            guard last == messages.last?.id else {
                closeNotice = "The conversation changed. Please ask again."
                return nil
            }
            receiveJobs(result.jobs)
            return result.jobs
        } catch {
            self.error = describe(error, mac)
            return nil
        }
    }

    /// Opens the separate discussion for one verified job. The question goes to `task-ask`
    /// only; nothing reaches the worker.
    private func openDiscussion(_ job: Assistant.Job, question: TaskDiscussion.Question,
                                account: AssistantListAccount, last: Int?) {
        guard root, canRead, !Task.isCancelled, account == questionAccount,
              target.mac == account.id, chats.state.shown.instance == target.instance,
              last == messages.last?.id, thread == nil, activity == nil, taskDiscussion == nil,
              let item = TaskItem(job: job) else {
            closeNotice = "The conversation changed. Please ask again."
            return
        }
        var active = waiting.applying(item, account: account)
        if let report = reports[job.id], report.job == job { active.workerUpdate = report.text }
        if let mac = store.activeMac, active.question == nil {
            active = TaskRules(mac: mac, user: user).reporting(active, job: job)
        }
        guard let selection = JobActivityTarget(item: active), reviewOpens(job) else { return }
        lastAsked = job.id
        taskDiscussion = TaskDiscussion(account: account, target: selection,
                                        opening: question, sourceJob: job)
    }

    /// Item 161. Returns false when the fresh jobs no longer fit, so the text goes to Chat.
    private func askLoose(_ body: String, question: TaskDiscussion.Question, boardRead: String?) async -> Bool {
        let account = questionAccount
        let last = messages.last?.id
        processingClose = true
        defer { processingClose = false }
        guard let snapshot = await freshJobs(account: account, last: last) else { return true }
        guard !readOnly, !closing else { return true }
        // The route has no worker case: a lookup opens task-ask, offers a choice or stays in Chat.
        switch LooseTaskRoute.of(body, root: root, fromComposer: true, jobs: snapshot, messages: messages,
                                 lastAsked: lastAsked, boardRead: boardRead) {
        case .taskAsk(let job):
            openDiscussion(job, question: question, account: account, last: last)
        case .choose(let fitting):
            looseQuestion = question
            looseJobs = fitting
            looseChoices = fitting.compactMap(TaskItem.init(job:)).map { waiting.applying($0, account: account) }
        case .chat:
            return false
        }
        return true
    }

    /// The owner picked one of the fitting tasks. Read the jobs again, as a single match does,
    /// and open the task only if it is still the same current task.
    private func chooseLoose(_ item: TaskItem) async {
        guard !processingClose else { return }
        let account = questionAccount
        let last = messages.last?.id
        guard let question = looseQuestion, let id = item.jobID, looseChoices.contains(where: { $0.jobID == id }) else {
            looseChoices = []
            return
        }
        processingClose = true
        defer { processingClose = false }
        let snapshot = await freshJobs(account: account, last: last)
        guard let snapshot, !readOnly, !closing, looseQuestion == question,
              let job = LooseTaskRoute.confirm(id, offered: looseJobs, fresh: snapshot) else {
            looseChoices = []
            looseQuestion = nil
            if snapshot != nil { closeNotice = "I could not verify that task. Open Tasks to check its current state." }
            return
        }
        looseChoices = []
        looseQuestion = nil
        openDiscussion(job, question: question, account: account, last: last)
    }

    private func prepareTasks(_ lookup: ChatTaskLookup?, named: NamedWorkerRequest? = nil,
                              question: TaskDiscussion.Question? = nil) async {
        let account = questionAccount
        let last = messages.last?.id
        processingClose = true
        defer { processingClose = false }
        guard let snapshot = await freshJobs(account: account, last: last) else { return }
        if let named {
            guard !readOnly, !closing, let job = named.resolve(snapshot, messages: messages, root: root),
                  jobs.first(where: { $0.id == named.id }) == job else {
                closeNotice = "I could not verify task #\(named.id). Open Tasks to check its current state."
                return
            }
            if let question {
                openDiscussion(job, question: question, account: account, last: last)
            } else if !named.closing {
                if let item = TaskItem(job: job) { openThread(item) }
            } else if let choice = ChatTaskClose(job) {
                closeAccount = account
                closeChoices = [choice]
            } else {
                closeNotice = "I could not verify the session for task #\(named.id)."
            }
            return
        }
        if let lookup {
            if lookup == .waiting, waiting.key != questionKey {
                let key = questionKey
                let result = await WaitingQuestions.read(key, link: link)
                guard key == questionKey, last == messages.last?.id, !Task.isCancelled else { return }
                waiting = result
            }
            let items = lookup.items(messages: messages, jobs: jobs, waiting: root ? needsInput : [])
            if items.count == 1, let item = items.first {
                openThread(item)
            } else if items.isEmpty {
                closeNotice = lookup == .waiting ? "No tasks show a request for input." :
                    "I could not match this reply to a current task. Open Tasks to choose one."
            } else {
                taskLookup = lookup
            }
            return
        }
        closeAccount = account
        closeChoices = ChatTaskClose.choices(messages: messages, jobs: jobs)
        if closeChoices.isEmpty, root, !messages.contains(where: { $0.card != nil }) {
            // A waiting question can be the only task displayed in Everything.
            let waitingIDs = Set(needsInput.compactMap(\.jobID))
            closeChoices = jobs.filter { waitingIDs.contains($0.id) }.compactMap(ChatTaskClose.init)
        }
        if closeChoices.isEmpty {
            closeNotice = "I could not find an open task in this chat. I left your tasks unchanged."
        }
    }

    private func noteClosed(_ id: Int) {
        jobs.removeAll { $0.id == id }
        let stamp = Date.now.ISO8601Format()
        for index in messages.indices where messages[index].card?.id == id {
            messages[index].card?.archivedAt = stamp
        }
    }

    private func closeTask(_ choice: ChatTaskClose) async {
        guard !processingClose, !readOnly, !closing, !thinking, busyCard == nil,
              closeChoices.contains(choice), closeAccount == questionAccount else { return }
        processingClose = true
        defer { processingClose = false }
        let id = choice.id
        let account = questionAccount
        #if DEBUG
        if Self.sampleMode {
            noteClosed(id)
            closeChoices = []
            closeNotice = "Closed sample task #\(id)."
            return
        }
        #endif
        guard let mac = store.activeMac, mac.id == target.mac else { return }
        func current() -> Bool {
            !Task.isCancelled && !closing && !readOnly && account == questionAccount &&
                store.activeMac?.sameLogin(as: mac) == true && store.activeMac?.jump == mac.jump &&
                chats.state.shown.instance == target.instance
        }
        guard current() else { return }
        closeChoices = []
        closeNotice = "Checking task #\(id)..."
        var stopped = false
        do {
            if choice.proposed {
                let fresh = try await assistant.call(JobFollow.CardReply.self, to: mac, user: user, "card", [id])
                guard current(), choice.matches(fresh.card) else { throw AssistantRequest.BadArgument() }
                _ = try await assistant.call(AssistantReply.Empty.self, to: mac, user: user, "card-reject", [id])
                guard current() else { return }
                closeNotice = "Declined task #\(id)."
                await reload(card: id)
                return
            }
            if choice.live { _ = try await link.ensureConnected() }
            guard current() else { return }
            let fresh = try await assistant.call(AssistantReply.Jobs.self, to: mac, user: user, "jobs")
            guard current(), let job = fresh.jobs.first(where: { $0.id == id }),
                  ChatTaskClose(job) == choice else {
                closeNotice = "The task changed. Ask again to see its current state."
                return
            }
            if choice.live {
                guard link.host.id == mac.id, link.host.sameLogin(as: mac), link.host.jump == mac.jump else {
                    throw AssistantRequest.BadArgument()
                }
                let reply = try await link.run(Tmux.archiveCommand(job.session, expectedPath: job.path))
                guard reply.split(separator: "\n").last == Substring(Tmux.archivedMarker) else {
                    throw AssistantRequest.BadArgument()
                }
                stopped = true
            }
            guard current() else { return }
            _ = try await assistant.call(AssistantReply.Empty.self, to: mac, user: user, "job-archive", [id])
            guard current() else { return }
            noteClosed(id)
            chats.reviewRevision += 1
            closeNotice = stopped ? "Stopped and archived task #\(id)." : "Archived task #\(id)."
        } catch {
            guard current() else { return }
            closeNotice = stopped ? "Stopped task #\(id). I could not confirm the archive."
                : "I could not confirm that task #\(id) closed. Refresh before you try again."
        }
    }

    private func scrollDown(_ proxy: ScrollViewProxy, from caller: String) {
        guard !openingPage else { return }
        atEnd = true
        #if DEBUG && targetEnvironment(simulator)
        DebugState.shared.scrollToCount += 1
        MotionTrace.scrollTo(caller: caller)
        #endif
        // The measured page can change height while SwiftUI inserts the
        // reply. An animated scroll would target its previous height.
        withAnimation(older == nil ? .easeOut(duration: 0.2) : nil) {
            proxy.scrollTo("chat-end", anchor: .bottom)
        }
    }

    // MARK: Requests

    private func apply(_ update: ChatTaskWatch.Update) async {
        guard !Task.isCancelled, taskWatch == update.watch, chats.taskUpdate == update else { return }
        updatesPaused = update.failed || update.missing
        guard !update.failed else { reports = [:]; return }
        receiveJobs(update.jobs)
        guard let worker = update.nextWorker(reports: reports), jobs.contains(worker),
              let command = ChatTaskWatch.command(worker) else { return }
        let pane: String?
        #if DEBUG && targetEnvironment(simulator)
        if Self.sampleMode {
            pane = UITestMode.fixtureName == "liveChatTask" ? "⏺ Progress: Checked the empty state." : nil
        } else {
            pane = await readReport(command)
        }
        #else
        pane = await readReport(command)
        #endif
        guard !Task.isCancelled, taskWatch == update.watch, chats.taskUpdate == update,
              jobs.contains(worker) else { return }
        reports[worker.id] = pane.flatMap { ChatTaskWatch.Report(job: worker, pane: $0) }
    }

    private func readReport(_ command: String) async -> String? {
        guard let mac = store.activeMac, mac.id == link.host.id, mac.sameLogin(as: link.host),
              mac.jump == link.host.jump, link.state == .connected else { return nil }
        let output = try? await link.run(command)
        guard mac.id == link.host.id, mac.sameLogin(as: link.host), mac.jump == link.host.jump else { return nil }
        return output
    }

    private func receiveJobs(_ incoming: [Assistant.Job]) {
        let fresh = ChatTaskWatch.latest(incoming, after: jobs)
        if jobs != fresh { jobs = fresh }
        jobsAccount = questionAccount
        updateActiveCard()
        reports = reports.filter { fresh.contains($0.value.job) }
        if !Self.sampleMode { TaskSeenStore.observe(fresh, mac: target.mac) }
        gitRevision += 1
        if !Self.sampleMode { checkGit(fresh) }
    }

    /// Item 191: the read-only git check for each job end, from the chat's job read as from Shell's poll.
    private func checkGit(_ fresh: [Assistant.Job]) {
        JobGitCheck.poll(fresh, mac: store.activeMac, chatMac: target.mac, user: user, link: link) {
            chats.reviewRevision += 1
        }
    }

    private var gitReach: JobGitCheck.Reach {
        JobGitCheck.reach(mac: store.activeMac, chatMac: target.mac, linkHost: link.host,
                          connected: link.state == .connected)
    }

    /// Item 191, fix round 1: the one gate for every chat entry that opens a job's thread, discussion or activity.
    /// A held job opens nothing; its warning shows at the end of the chat with "I have looked".
    private func reviewOpens(_ job: Assistant.Job?) -> Bool {
        guard let held = JobGitCheck.heldJob(job, checks: gitChecks()) else { return true }
        gitHeld = held
        closeNotice = "Look at the git check for task #\(held) below first. Nothing was opened."
        return false
    }

    /// Item 191: the stored git check for this chat's Mac and login. Nil for another Mac's chat.
    private func gitChecks(_ mac: Host? = nil) -> JobGitCheck? {
        guard let mac = mac ?? store.activeMac, mac.id == target.mac else { return nil }
        return JobGitCheck(mac: mac, user: user)
    }

    /// The check's words under a job's task line: plain text, never Markdown, shown on this phone only. While the
    /// hold is on, the line's review waits for "I have looked".
    @ViewBuilder
    private func gitNote(_ job: Assistant.Job?) -> some View {
        let _ = gitRevision
        if let job, let checks = gitChecks(), let shown = checks.shown(job, reach: gitReach) {
            let held = checks.holds(job)
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                switch shown {
                case .pending(let text):
                    Label { Text(verbatim: text) } icon: { ProgressView() }
                case .warning(let text):
                    Label { Text(verbatim: text) } icon: { Image(systemName: "exclamationmark.triangle.fill") }
                        .foregroundStyle(Theme.warning)
                case .quiet(let text):
                    Text(verbatim: text).foregroundStyle(Theme.textTertiary)
                        .onAppear { checks.sawQuiet(job) }
                }
                if held, case .pending = shown {
                    Text(verbatim: JobGitCheck.lookedNote).foregroundStyle(Theme.textSecondary)
                }
                if held {
                    Button("I have looked") {
                        checks.look(job)
                        if gitHeld == job.id { gitHeld = nil }
                        gitRevision += 1
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("gitCheck.looked")
                }
            }
            .font(.appFootnote)
            .foregroundStyle(Theme.textPrimary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("gitCheck.\(job.id)")
        }
    }

    private func activeCardData(_ mac: Host) -> ChatCardData {
        let rules = TaskRules(mac: mac, user: user)
        return .jobs(jobs.filter { job in
            rules.visibleInJobsCard(job, waiting: waiting, account: questionAccount)
        })
    }

    private func updateActiveCard() {
        guard let mac = store.activeMac, mac.id == target.mac, cards.entry(.jobs).data != nil,
              !cards.entry(.jobs).loading else { return }
        let data = activeCardData(mac)
        if cards.entry(.jobs).data != data { cards.set(.jobs, data) }
    }

    /// Pull to refresh: new messages (unless a reply is coming, which polls already) and every
    /// card on screen.
    private func refresh() async {
        let kinds = ChatCardKind.allCases.filter { kind in messages.contains { $0.cardKind == kind } }
        await cards.reload(kinds, using: fetchCard)
        if !thinking { await load(includeJobs: false) }
        await loadJobs()
    }

    /// The data of one card, from its read verb. Nil when no Mac is chosen.
    private func fetchCard(_ kind: ChatCardKind) async throws -> ChatCardData? {
        guard let mac = store.activeMac else { return nil }
        switch kind {
        case .jobs:
            let source = questionAccount
            let list = try await assistant.call(AssistantReply.Jobs.self, to: mac, user: user, kind.verb, kind.numbers).jobs
            guard source == questionAccount, target.mac == mac.id, !Task.isCancelled else { return nil }
            receiveJobs(list)
            return activeCardData(mac)
        case .drafts:
            return .drafts(try await assistant.call(AssistantReply.Drafts.self, to: mac, user: user, kind.verb, kind.numbers).drafts)
        case .facts:
            return .facts(try await assistant.call(AssistantReply.Facts.self, to: mac, user: user, kind.verb, kind.numbers).facts)
        case .health:
            return .health(try await assistant.call(AssistantReply.HealthReply.self, to: mac, user: user, kind.verb, kind.numbers).health)
        }
    }

    /// A job's place card: reads the jobs and opens that job's activity sheet, which holds the link
    /// to its terminal. Nothing is typed.
    private func openJob(_ id: Int) async throws {
        guard let mac = store.activeMac else { throw AssistantRequest.BadArgument() }
        let jobs = try await assistant.call(AssistantReply.Jobs.self, to: mac, user: user, "jobs").jobs
        guard let job = jobs.first(where: { $0.id == id }) else { throw AssistantRequest.BadArgument() }
        guard reviewOpens(job) else { return }
        activity = JobActivityTarget(job: job)
    }

    /// Read the transcript independently of job and card lookups.
    private func load(includeJobs: Bool = true) async {
        #if DEBUG
        if Self.sampleMode {
            let fixture = TaskSamples.fixture
            messages = fixture?.chat ?? (TaskSamples.proposed ? TaskSamples.proposedChat : TaskSamples.chat)
            #if targetEnvironment(simulator) && KESSIK_HOME
            if let boardFixture = BoardChatFixture.active {
                chats.repos = boardFixture.repos
                messages = boardFixture.messages
            }
            #endif
            jobs = TaskSamples.proposed ? [] : TaskSamples.jobs
            takeSampleSuggestionReads()
            thinking = fixture?.thinking ?? false
            loaded = true
            if root, TaskSamples.openTasks { openTarget(.tab(.tasks)) }
            if let fixture, !fixture.older.isEmpty {
                older = 1
                try? await Task.sleep(for: .milliseconds(600))
                pageReady = true
            }
            if let late = fixture?.late, !messages.contains(where: { $0.id == late.id }) {
                try? await Task.sleep(for: .seconds(3))
                messages.append(late)
            }
            return
        }
        #endif
        guard canRead, !delivery.sending else { return }
        if root, convID == nil, let primary = chats.state.shown.convID {
            convID = primary
            loaded = false
        }
        follow()
        if includeJobs { await loadJobs() }
    }

    private func follow(sent: AssistantReply.SentSurface? = nil,
                        complete: @escaping (Assistant.Turn?) async -> Void = { _ in }) {
        guard canRead, let mac = store.activeMac, target.mac == mac.id, let conv = convID else { return }
        guard NetworkMonitor.shared.isOnline else { delivery.offline(); return }
        let source = questionAccount
        let cursor = sent != nil && loaded && !messages.isEmpty ? messages.last?.id : nil
        delivery.follow(conv: conv, after: cursor, last: messages.last?.id ?? 0, current: {
            source == questionAccount && conv == convID && !closing &&
                (!root || chats.state.shown.instance == target.instance)
        }, read: { after in
            if let after {
                return try await assistant.call(AssistantReply.ConvPage.self, to: mac, user: source.user,
                                                "conv", [conv, after])
            }
            return try await readNewest(mac: mac, conv: conv)
        }, apply: { page, newest in
            if newest {
                let gap = page.older != nil && (page.messages.first?.id ?? 0) > (messages.last?.id ?? 0)
                if !loaded || messages.isEmpty || gap {
                    messages = page.messages
                    older = page.older
                    if !pageReady {
                        Task {
                            try? await Task.sleep(for: .milliseconds(600))
                            pageReady = true
                        }
                    }
                } else {
                    messages = ChatPaging.replaceNewest(page.messages, in: messages)
                }
                loaded = true
                chats.noteSeen(conv: conv, mac: target.mac)
            } else if !page.messages.isEmpty {
                messages.append(contentsOf: page.messages)
            }
            if let readOnly = page.readOnly { replyReadOnly = readOnly }
            error = nil
            thinking = page.turn?.isRunning == true
            if thinking { chats.setWriting(conv, true) }
        }, failed: { failure, stopped in
            if stopped {
                thinking = false
                error = failure.map { describe($0, mac) } ?? "Chat updates stopped. Reopen Chat to check the reply."
            } else {
                error = "Chat may be out of date. Trying to reconnect."
            }
        }, finished: complete)
    }

    private func prepareRow(_ project: String, _ row: BoardRequest.Row) {
        guard let inspection = row.inspection(project: project), !thinking, !readOnly, !closing,
              busyCard == nil, outbox.pending == nil, target.instance == chats.state.shown.instance,
              target.mac == store.activeMac?.id else { return }
        boardRequest = nil
        boardAdvice = nil
        let account = questionAccount
        Task {
            guard account == questionAccount, !thinking, target.instance == chats.state.shown.instance else { return }
            await send("Start row \(row.id) in \(project)", id: UUID(), fromComposer: false, board: inspection)
        }
    }

    /// Item 128: a send with the pill. `AnswerRoute.decide` picks the destination from the pill
    /// as shown and a fresh job list; an answer goes through item 113's checked send to that job's
    /// pane (its Mac script checks the pane, the Claude Code version and the echo). A refusal or a
    /// send that typed nothing puts the text back in the box with the reason. Nothing here ever
    /// sends the text to the chat or to another task.
    private func answer(_ body: String, pill: AnswerPill, shownLive: Bool) async {
        closeNotice = nil
        answerReceipt = nil
        answering = true
        defer { answering = false }
        let source = questionAccount
        var fresh: [Assistant.Job]?
        if shownLive, let mac = store.activeMac, mac.id == target.mac {
            fresh = try? await assistant.call(AssistantReply.Jobs.self, to: mac, user: user, "jobs").jobs
        }
        guard source == questionAccount, !Task.isCancelled else {
            outbox.restore(body, notice: "The Mac changed. Nothing was sent.")
            return
        }
        if let fresh { receiveJobs(fresh) }
        switch AnswerRoute.decide(pill: pill, shownLive: shownLive, fromComposer: true, text: body, fresh: fresh) {
        case .chat:
            outbox.restore(body)
        case .refuse(let line):
            outbox.restore(body, notice: line)
            closeNotice = line
        case .answer(let job, let text):
            guard let mac = store.activeMac, mac.id == target.mac, link.host.id == mac.id,
                  link.host.sameLogin(as: mac), link.host.jump == mac.jump, source == questionAccount else {
                let line = "Connect to the Mac for this task first. Nothing was sent."
                outbox.restore(body, notice: line)
                closeNotice = line
                return
            }
            let outcome: JobReply.Outcome
            do {
                outcome = JobReply.outcome(of: try await link.run(JobReply.command(session: "job-\(job.id)", text: text)))
            } catch {
                outcome = JobReply.outcome(of: error)
            }
            answerReceipt = AnswerReceipt(title: pill.title, job: pill.job, text: text, line: outcome.line,
                                          sent: outcome == .sent)
            switch outcome {
            case .notSent, .cleared:
                // No key reached the job: the owner can try again with the same target.
                outbox.restore(body, notice: outcome.line)
            case .sent, .textLeft, .notConfirmed:
                // The text may be in the job: the pill goes, so a second send is a new choice.
                // The pill goes; nothing moves it to the next open question (review N2).
                answerState.clear()
                questionRead += 1
                Task { await loadJobs() }
            }
        }
    }

    private func answerReceiptView(_ receipt: AnswerReceipt) -> some View {
        VStack(alignment: .trailing, spacing: Theme.Space.xs) {
            Bubble(text: receipt.text, mine: true)
            Text(verbatim: "To \(receipt.title) #\(receipt.job). \(receipt.line)")
                .font(.appFootnote)
                .foregroundStyle(receipt.sent ? Theme.textSecondary : Theme.warning)
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("answer.receipt")
    }

    private func send(_ body: String, id: UUID, fromComposer: Bool, board: [String: Any]? = nil) async {
        guard let mac = store.activeMac, target.mac == mac.id else {
            outbox.restore(body, notice: ChatOutbox.noMacNotice)
            return
        }
        delivery.beginSend()
        thinking = true
        error = nil
        let account = user
        let originalChat = convID
        func sameAccount() -> Bool {
            store.activeMac?.id == mac.id && store.activeMac?.sameLogin(as: mac) == true &&
                store.activeMac?.jump == mac.jump && user == account
        }
        func current() -> Bool {
            sameAccount() && !Task.isCancelled && !closing && chats.state.shown.instance == target.instance
        }
        do {
            // Everything by its id, or null, which the mini routes to Everything. Never an earlier chat.
            let rules = TaskRules(mac: mac, user: account)
            let project = ProjectInspection.resolve(body, names: chats.repos)
            let direct = fromComposer && root && project.map { ReadmeTest.requested(body, project: $0) } == true
            var plannedPath: String?
            var payload = ChatOutbox.sendPayload(body, shown: convID, primary: chats.primary(for: mac.id))
            if let board {
                payload["project"] = board
            } else if let snapshot = await ProjectInspection.inspect(body, history: messages, known: chats.repos, on: mac, link: link) {
                payload["project"] = snapshot
                if direct, let project, snapshot["name"] as? String == project, let home = assistant.macHome {
                    let paths = JobStart.knownRepos(home: home).filter { ($0 as NSString).lastPathComponent == project }
                    if paths.count == 1, let path = paths.first, rules.permitsTest(path) { plannedPath = path }
                }
            }
            guard current() else {
                delivery.endSend()
                thinking = false
                if sameAccount() { outbox.restore(body, notice: ChatOutbox.lostNotice) }
                return
            }
            let sent = try await outbox.deliver(payload, id: id, account: rules.scope, current: current) { verb, data in
                try await assistant.call(AssistantReply.SentSurface.self, to: mac, user: account, verb, payload: data)
            }
            // The Mac accepted the send. Leaving this chat must not restore a second copy.
            guard current() else { delivery.endSend(); thinking = false; return }
            delivery.endSend(.init(message: sent.message, turn: sent.turn, text: body))
            // The mini says which app list it holds; another one (a reset mini) gets the list again.
            let held = sent.surface
            Task {
                guard sameAccount() else { return }
                await chats.noteSurface(held, mac: mac, assistant: assistant, user: account, remote: remoteEnabled)
            }
            if originalChat != sent.conv {
                messages = []
                older = nil
                loaded = false
                pageReady = false
            }
            convID = sent.conv
            chats.state.adopt(conv: sent.conv, for: target.instance)
            chats.setWriting(sent.conv, true)
            chats.noteSeen(conv: sent.conv, mac: target.mac)
            follow(sent: sent) { result in
                if let plannedPath, sent.permitsImmediateTest(after: result), error == nil, current() {
                    await runRequestedTest(sent, body: body, path: plannedPath, mac: mac, rules: rules)
                }
            }
        } catch {
            delivery.endSend()
            thinking = false
            guard sameAccount() else { return }
            // The fixed refusals of an earlier chat or a channel show as they are; the draft stays.
            if let refused = error as? AssistantLink.Refused, outbox.refused(body, message: refused.message) {
                self.error = ChatOutbox.refusal(refused.message)
                return
            }
            outbox.restore(body, notice: ChatOutbox.uncertainNotice)
            self.error = describe(error, mac)
        }
    }

    /// The newest page of the chat: 150 messages and the cursor of the older ones. A mini older
    /// than home-server item 218 refuses the page; the chat then reads every message, as before.
    private func readNewest(mac: Host, conv: Int) async throws -> AssistantReply.ConvPage {
        if paged {
            let request = ChatPaging.first(conv: conv)
            do {
                return try await assistant.call(AssistantReply.ConvPage.self, to: mac, user: user, "conv",
                                                request.numbers, payload: request.payload)
            } catch is AssistantLink.Refused {
                try Task.checkCancellation()
                paged = false
            }
        }
        return try await assistant.call(AssistantReply.ConvPage.self, to: mac, user: user, "conv", [conv])
    }

    /// One older page, above the messages on screen. The message that was at the top stays where it
    /// was, so the place the person reads does not jump.
    private func loadOlder(_ proxy: ScrollViewProxy) async {
        #if DEBUG
        if let page = TaskSamples.fixture?.older, !page.isEmpty {
            let top = messages.first?.id
            messages = ChatPaging.prepend(page, to: messages)
            older = nil
            if let top {
                var keep = Transaction()
                keep.disablesAnimations = true
                withTransaction(keep) { proxy.scrollTo(top, anchor: .top) }
                #if targetEnvironment(simulator)
                DebugState.shared.scrollToCount += 1
                MotionTrace.scrollTo(caller: "loadOlder")
                #endif
            }
            return
        }
        #endif
        guard !loadingOlder, let mac = store.activeMac, let convID,
              let request = ChatPaging.older(conv: convID, cursor: older) else { return }
        loadingOlder = true
        defer { loadingOlder = false }
        let top = messages.first?.id
        let source = questionAccount
        do {
            let r = try await assistant.call(AssistantReply.ConvPage.self, to: mac, user: user, "conv",
                                             request.numbers, payload: request.payload)
            guard !Task.isCancelled, source == questionAccount, self.convID == convID,
                  top == messages.first?.id, older == request.before else { return }
            messages = ChatPaging.prepend(r.messages, to: messages)
            older = r.older
            if let top {
                var keep = Transaction()
                keep.disablesAnimations = true
                withTransaction(keep) { proxy.scrollTo(top, anchor: .top) }
                #if DEBUG && targetEnvironment(simulator)
                DebugState.shared.scrollToCount += 1
                MotionTrace.scrollTo(caller: "loadOlder")
                #endif
            }
        } catch {
            guard !Task.isCancelled, source == questionAccount, self.convID == convID else { return }
            // The top row stays, so the next scroll to it tries again.
            self.error = describe(error, mac)
        }
    }

    /// Reads the jobs list for the task lines. A failure keeps the lines on the card data.
    private func loadJobs() async {
        let source = questionAccount
        guard let mac = store.activeMac, target.mac == mac.id else { return }
        if mac.isDesk {
            await desk?.refresh(host: mac, link: link, full: desk?.loaded != true)
            return
        }
        guard let list = try? await assistant.call(AssistantReply.Jobs.self, to: mac, user: user, "jobs").jobs,
              !Task.isCancelled, questionAccount == source else { return }
        receiveJobs(list)
    }

    private func reload(card id: Int) async {
        let source = questionAccount
        let generation = delivery.generation
        guard let mac = store.activeMac, let convID,
              let r = try? await readNewest(mac: mac, conv: convID),
              !Task.isCancelled, source == questionAccount, generation == delivery.generation,
              self.convID == convID, (r.messages.last?.id ?? 0) >= (messages.last?.id ?? 0),
              r.turn == nil || r.turn?.convId == convID else { return }
        messages = ChatPaging.replaceNewest(r.messages, in: messages)
    }

    /// Only a send from the composer can use its own grant. Never replay it
    /// from a history load, a suggested reply, a different login or a later turn.
    private func runRequestedTest(_ sent: AssistantReply.SentSurface, body: String, path: String,
                                  mac: Host, rules: TaskRules) async {
        let turn = messages.drop(while: { $0.id < sent.message })
        let cards = turn.compactMap(\.card)
        guard cards.count == 1, let card = cards.first,
              turn.first?.id == sent.message, turn.first?.isUser == true, turn.first?.text == body,
              !turn.dropFirst().contains(where: \.isUser), turn.first?.tainted == false,
              ReadmeTest.matches(card, message: sent.message, path: path) else { return }
        let last = messages.last?.id
        func current() -> Bool {
            guard let active = store.activeMac else { return false }
            return !Task.isCancelled && scenePhase == .active && !closing && !thinking && !readOnly &&
                target.instance == chats.state.shown.instance && convID == sent.conv && last == messages.last?.id &&
                rules.scope == TaskRules(mac: active, user: user).scope && rules.permitsTest(path) &&
                link.host.id == mac.id && link.host.sameLogin(as: mac) && link.host.jump == mac.jump
        }
        // Item 195: with bridge starts on, a typed request never signs a start by itself. The card waits for a tap.
        guard !bridgeStart, busyCard == nil, current() else { return }
        busyCard = card.id
        defer { busyCard = nil }
        guard let expected = await ReadmeTest.digest(path, append: ReadmeTest.line(sent.message), link: link),
              current() else { return }
        await approve(card, edits: ["recipe": ReadmeTest.kind, "message": sent.message, "path": path],
                      test: (rules, expected))
    }

    /// Approve, then start the job in tmux over the admin login. The assistant's user sends only fields;
    /// `JobStart` checks them and builds the command here. With bridge starts on (item 195) the bridge starts
    /// it instead, signed, in its own clone; the choice is read once, at the tap.
    private func approve(_ card: Assistant.Card, edits: [String: Any]?,
                         test: (rules: TaskRules, expected: String)? = nil) async {
        guard let mac = store.activeMac else { return }
        let owner = user
        let throughBridge = bridgeStart
        busyCard = card.id
        defer { busyCard = nil; checkingUsage = nil }
        error = nil
        do {
            let account = questionAccount
            let originalChat = convID
            let last = messages.last?.id
            checkingUsage = card.id
            _ = try await WeeklyUsage.refresh(on: mac, link: link)
            checkingUsage = nil
            var approval = edits
            if card.writer == "board-row" {
                let active = try await assistant.call(AssistantReply.Jobs.self, to: mac, user: owner, "jobs").jobs
                guard edits == nil, let request = card.boardRequest,
                      let board = try? await request.read(mac: mac, link: link, expectedPath: card.path, jobs: active),
                      let checked = board.rows.first?.approval(card) else {
                    throw JobStart.Rejected(reason: "the row changed or is unavailable. Dismiss the card and read the row again")
                }
                approval = checked
            }
            guard !Task.isCancelled, scenePhase == .active, !closing, !readOnly,
                  account == questionAccount, target.instance == chats.state.shown.instance,
                  convID == originalChat, messages.last?.id == last,
                  messages.contains(where: { $0.card == card }), busyCard == card.id,
                  test?.rules.permitsTest(card.path) != false else {
                throw JobStart.Rejected(reason: "the request changed during the usage check. Review it again")
            }
            let job = try await assistant.call(AssistantReply.Approved.self, to: mac, user: owner, "card-approve", [card.id], payload: approval).job
            let ok: Bool
            var note = ""
            do {
                guard owner == user, JobStart.reviewed(job, card: card, edits: edits) else {
                    throw JobStart.Rejected(reason: "the job differs from the reviewed task")
                }
                if card.repo == "kessik-test" && card.writer == ReadmeTest.kind {
                    guard job.model == "haiku", job.repo == card.repo, job.path == card.path else {
                        throw JobStart.Rejected(reason: "the test requires Haiku in the original project")
                    }
                }
                if let test {
                    guard let active = store.activeMac, !Task.isCancelled, scenePhase == .active,
                          test.rules.scope == TaskRules(mac: active, user: user).scope,
                          test.rules.permitsTest(card.path), ReadmeTest.matches(job, card: card) else {
                        throw JobStart.Rejected(reason: "the approved test changed")
                    }
                }
                // A manual approval of the unchanged test still gets a verified result.
                // Item 195: a bridge job works in its clone, so the README digest of the main checkout says
                // nothing about it, and no README check is kept for it.
                var expected = throughBridge ? nil : test?.expected
                if !throughBridge, edits == nil, let message = card.messageId,
                   ReadmeTest.matches(card, message: message, path: job.path), ReadmeTest.matches(job, card: card) {
                    guard link.host.id == mac.id, link.host.sameLogin(as: mac), link.host.jump == mac.jump,
                          let digest = await ReadmeTest.digest(job.path, append: ReadmeTest.line(message), link: link),
                          user == owner else {
                        throw JobStart.Rejected(reason: "could not verify the starting README")
                    }
                    expected = digest
                }
                try await start(job, on: mac, testDigest: expected, throughBridge: throughBridge)
                if let expected {
                    TaskRules(mac: mac, user: owner).track(job: job.id, path: job.path,
                                                           message: card.messageId, digest: expected)
                }
                ok = true
            } catch {
                ok = false
                note = describe(error, mac)
                self.error = note
            }
            _ = try? await assistant.call(AssistantReply.Empty.self, to: mac, user: owner, "card-started", [card.id],
                                          payload: ["ok": ok, "note": note])
            chats.reviewRevision += 1
            await reload(card: card.id)
            await loadJobs()
        } catch {
            self.error = describe(error, mac)
        }
    }

    /// The start step (item 195 moved its calls to `JobStart`, unchanged for the tmux path). A bridge refusal throws
    /// here like any failure: the card gets the bridge's reason and nothing starts in tmux.
    private func start(_ job: Assistant.JobSpec, on mac: Host, testDigest: String?, throughBridge: Bool) async throws {
        let calls = LinkStartCalls(link: link)
        let current = {
            link.host.id == mac.id && link.host.sameLogin(as: mac) && link.host.jump == mac.jump &&
                store.activeMac?.id == mac.id && !Task.isCancelled
        }
        let learned = { (home: String) in assistant.macHome = home }
        let launched = try await JobStart.launch(job, throughBridge: throughBridge, home: assistant.macHome,
                                                 testDigest: testDigest, calls: calls, checks: JobGitCheck(mac: mac, user: user),
                                                 current: current, learned: learned)
        if launched.needsTrust { open(job: job.id) }   // Claude Code asks to trust a new folder; only a person can answer
    }

    private func reject(_ card: Assistant.Card) async {
        guard let mac = store.activeMac else { return }
        busyCard = card.id
        defer { busyCard = nil }
        do {
            _ = try await assistant.call(AssistantReply.Empty.self, to: mac, user: user, "card-reject", [card.id])
            await reload(card: card.id)
        } catch {
            self.error = describe(error, mac)
        }
    }

    /// A job card tap opens the activity sheet; the terminal opens only from the link inside it.
    private func openActivity(_ card: Assistant.Card) {
        guard JobActivityTarget.opensSheet(forCardStatus: card.status),
              reviewOpens(jobs.first { ChatTaskWatch.matches($0, card) }) else { return }
        activity = JobActivityTarget(card: card)
    }

    /// The terminal for a job. Reached only when Claude Code asks to trust a new folder (only a
    /// person can answer that); the sheet's link opens its terminal through `pendingLaunch`.
    private func open(job id: Int) {
        let name = "job-\(id)"
        launch = SessionLaunch(command: Tmux.attachCommand(name), title: name, tmuxName: name)
    }

    private func deleteChat() async {
        guard let mac = store.activeMac, let convID else { return }
        closing = true
        do {
            _ = try await assistant.call(AssistantReply.Empty.self, to: mac, user: user, "delete-conv", [convID])
            // The chat on screen gives way to a new empty chat; a pushed chat goes back.
            chats.deletedOnScreen(convID, mac: mac.id)
            if !root { dismiss() }
        } catch {
            closing = false
            self.error = describe(error, mac)
        }
    }

    private func describe(_ error: Error, _ mac: Host) -> String {
        SSHSession.message(for: error, host: AssistantLink.host(for: mac, user: user))
    }
}

/// A reply only sends text. Long choices wrap instead of hiding the difference between tasks.
private struct ChatReplies: View {
    var choices: [String]
    var onTap: (String) -> Void
    @Environment(\.channelAccent) private var accent

    var body: some View {
        VStack(spacing: 0) {
            ForEach(choices.indices, id: \.self) { index in
                if index > 0 { Divider() }
                let choice = choices[index]
                Button { onTap(choice) } label: {
                    HStack(spacing: Theme.Space.m) {
                        Text(verbatim: choice)
                            .font(.appSubheadline.weight(.medium))
                            .foregroundStyle(QuietStyle.accent(accent))
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Image(systemName: "arrow.up.right")
                            .font(.appFootnote.weight(.medium))
                            .foregroundStyle(Theme.textSecondary)
                            .accessibilityHidden(true)
                    }
                    .padding(.vertical, Theme.Space.s)
                    .frame(maxWidth: .infinity, minHeight: QuietStyle.target, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Reply: \(choice)")
                .accessibilityHint("Sends this reply")
            }
        }
        .padding(.leading, QuietStyle.bubbleInset)
        .overlay(alignment: .leading) {
            Capsule().fill(QuietStyle.accent(accent)).frame(width: 2)
        }
    }
}

struct OwnerBubble: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, QuietStyle.bubbleInset)
            .padding(.vertical, QuietStyle.bubbleVertical)
            .background(QuietStyle.ownerFill, in:
                UnevenRoundedRectangle(topLeadingRadius: QuietStyle.corner, bottomLeadingRadius: QuietStyle.corner,
                                       bottomTrailingRadius: QuietStyle.tail, topTrailingRadius: QuietStyle.corner))
    }
}

/// Keep the assistant's answer full width and the owner's message on the right. With a `date`,
/// the time stays hidden until the owner taps the bubble, and another tap hides it again.
struct Bubble: View {
    var text: String
    var mine: Bool
    var date: Date? = nil
    @State private var showsTime = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if let date {
            VStack(alignment: mine ? .trailing : .leading, spacing: Theme.Space.xs) {
                content
                    .contentShape(Rectangle())
                    // Simultaneous, so a link in the assistant's answer still opens.
                    .simultaneousGesture(TapGesture().onEnded {
                        withAnimation(.easeOut(duration: 0.15)) { showsTime.toggle() }
                    })
                    .accessibilityAction(named: showsTime ? "Hide time" : "Show time") { showsTime.toggle() }
                if showsTime {
                    Text(verbatim: Self.time(date))
                        .font(.appCaption)
                        .foregroundStyle(Theme.textSecondary)
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
        } else {
            content
        }
    }

    static func time(_ date: Date) -> String {
        let time = date.formatted(date: .omitted, time: .shortened)
        return Calendar.current.isDateInToday(date) ? time
            : date.formatted(date: .abbreviated, time: .omitted) + " · " + time
    }

    @ViewBuilder
    private var content: some View {
        if mine {
            Text(verbatim: text)
                .font(.appBody)
                .foregroundStyle(Theme.textPrimary)
                .lineSpacing(2)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .modifier(OwnerBubble())
                .padding(.leading, typeSize.isAccessibilitySize ? Theme.Space.s : 54)
                .frame(maxWidth: .infinity, alignment: .trailing)
        } else {
            Text(LocalizedStringKey(text))
                .font(.appBody)
                .foregroundStyle(Theme.textPrimary)
                .lineSpacing(2)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Only the active reply animates. Historical messages stay still.
struct TypingBubble: View {
    let label: String
    @Environment(ChatProfiles.self) private var profiles

    var body: some View {
        let profile = profiles.profile()
        HStack(spacing: Theme.Space.s) {
            AgentMark(style: profile.style, state: .working, size: 30, colorOverride: profile.accent)
            Text(verbatim: label).font(.appSubheadline).foregroundStyle(Theme.textSecondary)
        }
        .padding(.vertical, Theme.Space.xs)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label == "Thinking" ? "The assistant is answering" : label)
    }
}

/// Keeps `atEnd` for `ChatView`: true while the owner's own scroll rests within
/// `ChatView.endSlack` of the end of the chat. Before iOS 18 the scroll cannot be read, and
/// `atEnd` stays true, as before 2026-12-11.
struct ChatEndTracker: ViewModifier {
    @Binding var atEnd: Bool
    /// Keep the latest threshold result for the start of a gesture, including after layout changes.
    @State private var nearEnd = true
    @State private var ownerScrolling = false

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content
                .onScrollGeometryChange(for: Bool.self) {
                    ChatView.distanceToEnd(offset: $0.contentOffset.y, container: $0.containerSize.height,
                                           content: $0.contentSize.height, bottom: $0.contentInsets.bottom) <= ChatView.endSlack
                } action: { _, near in
                    nearEnd = near
                    if ownerScrolling { atEnd = near }
                }
                .onScrollPhaseChange { _, phase in
                    ownerScrolling = phase == .interacting || phase == .decelerating
                    if ownerScrolling { atEnd = nearEnd }
                }
        } else {
            content
        }
    }
}

/// Item 166: the reply whose suggestions are on screen and the account that read it.
struct SuggestionStamp: Hashable {
    var message: Int
    var account: AssistantListAccount
}

/// The drafts read for a draft suggestion, with the account they came from.
struct SuggestionDrafts: Equatable {
    var account: AssistantListAccount
    var list: [Assistant.Draft]
}

/// Item 128: draws the answer target over the bottom of the chat and refreshes it when its inputs
/// change. A modifier of its own keeps the chat's long modifier chain quick to type-check.
private struct AnswerTargetHost<Pill: View>: ViewModifier {
    var pill: Pill
    var signature: [String]
    var refresh: () -> Void

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) { pill }
            .onChange(of: signature, initial: true) { refresh() }
    }
}

/// The read-only sheet of the summary (item 129). The text comes from `compaction <id>`, is drawn
/// as plain text and goes nowhere else: no send, no card, no log, no copy. It can hold words from mail.
struct CompactionSheet: View {
    struct Unavailable: LocalizedError {
        var errorDescription: String? { "The summary could not be read. Try again later." }
    }

    let records: [Assistant.Compaction]
    let read: (Int) async throws -> String
    @State private var selected: Int?
    @State private var text: String?
    @State private var failure: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.m) {
                    if let record = current {
                        Text(verbatim: Self.heading(record))
                            .font(.appFootnote).foregroundStyle(Theme.textTertiary)
                        if let failure {
                            Label(failure, systemImage: "exclamationmark.triangle")
                                .font(.appFootnote).foregroundStyle(Theme.warning)
                        } else if let text {
                            Text(verbatim: text).font(.appBody).foregroundStyle(Theme.textPrimary)
                        } else {
                            ProgressView()
                        }
                    }
                    let older = records.filter { $0.id != current?.id }
                    if !older.isEmpty {
                        Text("Older summaries").font(.appFootnote.weight(.medium)).foregroundStyle(Theme.textSecondary)
                            .padding(.top, Theme.Space.m)
                        ForEach(older) { record in
                            Button { selected = record.id } label: {
                                Text(verbatim: Self.heading(record))
                                    .font(.appBody).foregroundStyle(Theme.textPrimary)
                                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(QuietStyle.inset)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .navigationTitle("Summary")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .task(id: current?.id) { await load() }
        }
        .presentationDetents([.medium, .large])
    }

    private var current: Assistant.Compaction? {
        records.first { $0.id == selected } ?? records.first
    }

    /// What the line says about a record: the topic's end or the running summary, its size, and
    /// a note for a record that read outside text. No message count.
    static func heading(_ record: Assistant.Compaction) -> String {
        var parts = [record.final ? "Ended topic" : "Running summary"]
        if let when = Assistant.date(record.updatedAt) ?? Assistant.date(record.createdAt) {
            parts.append(when.formatted(date: .abbreviated, time: .shortened))
        }
        if record.tainted { parts.append("read outside text") }
        return parts.joined(separator: " · ")
    }

    private func load() async {
        guard let record = current else { return }
        text = nil
        failure = nil
        do {
            let value = try await read(record.id)
            guard !Task.isCancelled, current?.id == record.id else { return }
            text = value.isEmpty ? "Nothing was kept." : value
        } catch {
            guard !Task.isCancelled else { return }
            failure = (error as? LocalizedError)?.errorDescription ?? "The summary could not be read."
        }
    }
}

#if DEBUG
/// Synthetic records for the sample-mode screenshots of the marker and its sheet.
enum CompactionSamples {
    static var records: [Assistant.Compaction] {
        [Assistant.Compaction(id: 3, conv: 1, topic: 3, first: 1, last: 2, final: false, tainted: false, chars: 410,
                              updatedAt: ISO8601DateFormatter().string(from: .now.addingTimeInterval(-600))),
         Assistant.Compaction(id: 2, conv: 1, topic: 2, first: 1, last: 1, final: true, tainted: true, chars: 220,
                              updatedAt: ISO8601DateFormatter().string(from: .now.addingTimeInterval(-86400))),
         Assistant.Compaction(id: 1, conv: 1, topic: 1, first: 1, last: 1, final: true, tainted: false, chars: 300,
                              updatedAt: ISO8601DateFormatter().string(from: .now.addingTimeInterval(-172800)))]
    }

    static func text(_ id: Int) -> String {
        switch id {
        case 3: "You want the sessions list and the composer cleaned up, and the new list style tried. Three jobs run for it. You asked not to touch the settings screen."
        case 2: "A mail from the dentist asked to move Thursday. You wanted no reply sent."
        default: "You decided to keep the backup job after midnight."
        }
    }
}
#endif


/// Item 194: the chat's task line for a job, from the same gate and words as the Tasks tab (`GitHold`). Before this
/// the chat used `JobGitCheck.reporting`, which kept a held README job at "Ready for review".
enum ChatTaskLine {
    struct Line: Equatable {
        var item: TaskItem
        /// The word the line draws: the held word while held, else the item's own (`GitHold.word`).
        var word: String?
        var held: Bool
    }

    /// The line as the Tasks tab shapes it: the README rules, then the hold. A held line is never Ready for review,
    /// Finished or Done, and says `GitHold.word`.
    static func shape(_ item: TaskItem, job: Assistant.Job, rules: TaskRules, reach: JobGitCheck.Reach = .ready) -> Line {
        let hold = GitHold.of(job, checks: rules.gitChecks, reach: reach)
        let reported = rules.reporting(item, job: job)
        let shaped = GitHold.line(reported, hold: hold)
        // Held only where the hold changed the line: a working or failed job keeps its own word and look.
        return Line(item: shaped, word: GitHold.word(shaped, hold: hold), held: shaped.look.state != reported.look.state)
    }

    /// A line the hold does not touch (no job read, another Mac's chat, or a question the chat answers).
    static func plain(_ item: TaskItem) -> Line { Line(item: item, word: item.stateWord, held: false) }

    struct Run { var held: Bool; var lines: [Line] }

    /// Consecutive lines grouped by whether they are held, in order.
    static func runs(_ lines: [Line]) -> [Run] {
        var runs: [Run] = []
        for line in lines {
            if let last = runs.last, last.held == line.held { runs[runs.count - 1].lines.append(line) }
            else { runs.append(Run(held: line.held, lines: [line])) }
        }
        return runs
    }
}

/// Item 194: a held job's task line in the chat. It looks like `TaskLine` and says the held word. A held job has no
/// question to answer here; a tap goes to `onOpen`, which the git gate refuses with its notice.
private struct HeldTaskLine: View {
    var line: ChatTaskLine.Line
    var onOpen: () -> Void
    @Environment(ChatProfiles.self) private var profiles
    @Environment(\.channelAccent) private var accent

    private var heading: String {
        let item = line.item
        let worker = item.jobID.map { "Worker #\($0) \u{00B7} " } ?? ""
        return (item.repo.map { profiles.name($0) + " \u{00B7} " } ?? "") + worker + (line.word ?? "Task")
    }

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: Theme.Space.s) {
                Image(systemName: "bubble.left").font(.appBody).foregroundStyle(QuietStyle.accent(accent))
                    .frame(minWidth: 20)
                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                    Text(verbatim: heading).font(.appFootnote).foregroundStyle(Theme.textSecondary)
                    Text(verbatim: line.item.title).font(.appTaskTitle).foregroundStyle(QuietStyle.accent(accent))
                    if let update = line.item.workerUpdate {
                        Text(verbatim: update).font(.appFootnote).foregroundStyle(Theme.textSecondary).lineLimit(3)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.appFootnote.weight(.medium)).foregroundStyle(Theme.textSecondary)
            }
            .padding(.vertical, Theme.Space.s)
            .frame(minHeight: QuietStyle.target)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(heading). \(line.item.title)")
        .accessibilityHint("Opens the task")
        .accessibilityIdentifier("task.held")
    }
}
