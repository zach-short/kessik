import CryptoKit
import SwiftUI

/// The active list. Its parent owns reads, the archive, and live activity.
struct TasksView<Options: View>: View {
    @Environment(ChatProfiles.self) private var profiles
    @Environment(AppStore.self) private var store
    @Environment(AssistantLink.self) private var assistant
    @Environment(ChatList.self) private var chats
    @AppStorage(SettingsKey.assistantUser) private var user = "agent"
    @Environment(\.dynamicTypeSize) private var typeSize

    let jobs: [Assistant.Job]
    @Binding var notes: [Assistant.Task]
    var deskTasks: [DeskPhone.TaskSummary] = []
    var deskProjects: [DeskPhone.Project] = []
    var deskReadAt: Date? = nil
    var deskPendingNewTasks: [DeskPendingWrite] = []
    var deskUnreachableReason: DeskUnreachableReason? = nil
    let loaded: Bool
    let reading: Bool
    let failure: String?
    let reload: () async -> Void
    let select: (Int) -> Void
    let archive: (Int) -> Void
    var onOpenDesk: ((DeskPhone.TaskSummary) -> Void)? = nil
    var onCreateDeskTask: ((String, String, String?) async -> Void)? = nil
    var onQueueNewDeskTask: ((String, String, String?) -> Void)? = nil
    var onQueueDeskWrite: ((String) -> Void)? = nil
    var onRetryDeskWrite: ((String) async -> Void)? = nil
    var onCancelDeskWrite: ((String) -> Void)? = nil
    let options: Options
    @State private var newDeskTaskShown = false
    @State private var newDeskProject = ""
    @State private var newDeskTitle = ""
    @State private var newDeskPrompt = ""
    @State private var error: String?
    @AppStorage("tasks.compact") private var compact = false
    @State private var scope = TaskScope.today
    /// The group filter: nil is every group, "" is "Your tasks", else a repo.
    @State private var groupFilter: String?
    @State private var searching = false
    @State private var query = ""
    @FocusState private var searchFocused: Bool
    @State private var appearanceGroup: TaskGroup?
    @State private var collapsed: Set<String> = []
    @Environment(\.openAgentTarget) private var openTarget
    /// Item 173: the note draft and the notes on their way to the Mac, kept per account outside
    /// this view, so Cancel, Select, Archived tasks or a failed send do not lose them. Item 188:
    /// they also survive a quit, in a protected file on this phone (`NoteDraftStore`).
    private var entry: NoteEntry {
        get { NoteDrafts.shared[account] }
        nonmutating set { NoteDrafts.shared[account] = newValue }
    }
    private var draftText: Binding<String> { Binding { entry.draft } set: { entry.draft = $0 } }
    private var editorShown: Binding<Bool> {
        Binding { entry.editing } set: { if $0 { entry.editing = true } else { entry.cancel() } }
    }
    @FocusState private var noteFocused: Bool
    /// Notes finished in the last 8 seconds: their row shows Undo.
    @State private var justFinished: Set<Int> = []
    /// A second swipe after Undo gets its own deadline, even on the same row.
    @State private var removing: [TaskItem.Kind: UUID] = [:]
    @State private var committing = Set<Int>()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var rowMotion: Animation { reduceMotion ? .easeOut(duration: 0.15) : .snappy(duration: 0.28) }
    @State private var thread: TaskThreadTarget?
    @Environment(MacLink.self) private var link
    @Environment(\.scenePhase) private var phase
    @State private var waiting = WaitingQuestions()
    @State private var refreshID = 0
    private var account: AssistantListAccount { AssistantListAccount(store.activeMac, user) }
    private var readKey: WaitingQuestions.Key { .init(jobs, account, refreshID) }

    static var undoSeconds: Int { 8 }

    /// Bumped when a seen record changes, so the list reads it again (item 137).
    @State private var seenTick = 0
    /// The Done group starts closed each time the tab opens (item 137).
    @State private var doneOpen = false
    /// Item 168: what changed since the last visit, kept across reads of this account only.
    @State private var digest: TaskDigest?
    /// Jobs the owner archived or hid here. Only these may leave the digest without a trace.
    @State private var removedJobs: Set<TaskItem.Kind> = []
    /// Item 178: when this account's list was last read in full and how many reads in a row failed.
    @State private var history = ListReadHistory()
    private var readSignal: ListReadHistory.Signal { .init(loaded: loaded, reading: reading, failure: failure) }

    private var isDeskHost: Bool { store.activeMac?.isDesk == true }

    private func deskProjectTitle(for id: String) -> String? {
        deskProjects.first(where: { $0.id == id })?.title
    }

    private var items: [TaskItem] {
        if isDeskHost {
            return deskTasks.map { task in
                TaskItem(desk: task, projectTitle: deskProjectTitle(for: task.projectId), readAt: deskReadAt)
            }
        }
        _ = seenTick
        _ = chats.reviewRevision
        let mac = store.activeMac?.id
        let rules = store.activeMac.map { TaskRules(mac: $0, user: user) }
        let held = holds
        // A repeated or late copy of a job gives way to its newest version.
        return TaskDigest.newest(jobs.compactMap { job -> TaskItem? in
            guard let item = TaskItem(job: job) else { return nil }
            let result = rules?.reporting(item, job: job) ?? item
            // Item 193: a job held by its git check is never drawn Done, Ready for review or Finished here.
            return GitHold.line(waiting.applying(result.seen(mac: mac), account: account), hold: held[job.id])
        })
            + notes.map(TaskItem.init(note:))
    }

    /// Item 193: the jobs whose git check holds their review, with the chat's words. Read again on each draw, so a
    /// result that comes back or "I have looked" shows at once.
    private var holds: [Int: GitHold] {
        _ = seenTick
        guard let mac = store.activeMac else { return [:] }
        let checks = TaskRules(mac: mac, user: user).gitChecks
        let reach = gitReach(mac)
        var held = [Int: GitHold]()
        for job in jobs { if let hold = GitHold.of(job, checks: checks, reach: reach) { held[job.id] = hold } }
        return held
    }

    private func gitReach(_ mac: Host) -> JobGitCheck.Reach {
        JobGitCheck.reach(mac: mac, chatMac: nil, linkHost: link.host, connected: link.state == .connected)
    }

    /// The hold on one line, read now: the row, its swipe and its open use this.
    private func hold(_ item: TaskItem) -> GitHold? {
        _ = seenTick
        guard let mac = store.activeMac, let id = item.jobID else { return nil }
        let job = jobs.first { $0.id == id && $0.updatedAt == item.updatedAt } ?? jobs.first { $0.id == id }
        return GitHold.of(job, checks: TaskRules(mac: mac, user: user).gitChecks, reach: gitReach(mac))
    }

    /// Item 193: opens the task page unless the job is held; a held job opens nothing and says why.
    private func open(_ item: TaskItem) {
        if let deskID = item.deskID {
            if let task = deskTasks.first(where: { $0.id == deskID }) {
                onOpenDesk?(task)
            }
            return
        }
        guard GitHold.opens(item, hold: hold(item)) else {
            error = item.jobID.map(GitHold.refused)
            return
        }
        thread = TaskThreadTarget.open(item, mac: store.activeMac?.id)
    }

    /// "I have looked" for the end the hold is on, as in the chat.
    private func lookedAtGit(_ job: Int) {
        guard let mac = store.activeMac, let found = jobs.first(where: { $0.id == job }) else { return }
        TaskRules(mac: mac, user: user).gitChecks.look(found)
        if error == GitHold.refused(job) { error = nil }
        withAnimation(Theme.Motion.standard) { seenTick += 1 }
    }

    private var shown: [TaskItem] {
        let now = Date.now
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return items.filter { item in
            guard scope.includes(item, now: now) || justFinished.contains(item.noteID ?? -1)
                    || removing[item.kind] != nil else { return false }
            if let groupFilter, (item.repo ?? "") != groupFilter { return false }
            if !text.isEmpty, !item.request.localizedCaseInsensitiveContains(text),
               item.question?.title.localizedCaseInsensitiveContains(text) != true { return false }
            return true
        }
    }

    private var repos: [String] {
        Array(Set(items.compactMap(\.repo))).sorted()
    }

    var body: some View {
        List {
            header.plainRow()
            actions.plainRow()
            if searching { searchField.plainRow() }
            if let error { Notice.failure(error).plainRow() }
            content
            // The navigation stack can extend below the floating tab bar.
            Color.clear.frame(height: BottomBarMetrics.height + Theme.Space.s)
                .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                .listRowSeparator(.hidden).accessibilityHidden(true)
        }
        .listStyle(.plain)
        .tint(profiles.profile(groupFilter).accent)
        .environment(\.channelAccent, profiles.profile(groupFilter).accent)
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .environment(\.defaultMinListRowHeight, 0)
        .refreshable { await reload(); refreshID += 1 }
        .onChange(of: phase) { if phase == .active { refreshID += 1 } }
        .onChange(of: link.state) { refreshID += 1 }
        .task(id: readKey) {
            guard !isDeskHost else { return }
            let result = await WaitingQuestions.read(readKey, link: link)
            if !Task.isCancelled { waiting = result }
        }
        .onChange(of: loaded, initial: true) { _, ready in if ready { applySampleState() } }
        .onChange(of: readSignal, initial: true) { old, new in history.observe(old, new, account: account, now: .now) }
        .sheet(item: $appearanceGroup) { ChatAppearance(repo: $0.repo) }
        .sheet(isPresented: editorShown) { noteEditor }
        .sheet(isPresented: $newDeskTaskShown) { deskTaskSheet }
        // Item 188: a Mac removed from this phone takes its unfinished notes with it.
        .onChange(of: store.hosts.map(\.id), initial: true) { _, macs in
            NoteDrafts.shared.removeAccounts(keepingMacs: Set(macs))
        }
        .onChange(of: AssistantListAccount(store.activeMac, user)) { old, _ in
            // The draft stays with its own account and is never shown under another.
            NoteDrafts.shared[old].editing = false
            removing = [:]
            digest = nil
            removedJobs = []
            history = ListReadHistory()
        }
        // Item 130: a project in the drawer shows its tasks, all of them, not only today's.
        .onChange(of: chats.tasksGroup, initial: true) { _, request in
            guard let request else { return }
            groupFilter = request.repo
            scope = .all
            query = ""
            collapsed = []
            chats.tasksGroup = nil
        }
        .onChange(of: thread) { seenTick += 1; if thread == nil { refreshID += 1 } }
        .onChange(of: jobs, initial: true) { _, list in GitHoldJobs.note(list, rules: store.activeMac.map { TaskRules(mac: $0, user: user) }) }
        .onChange(of: DigestInput(loaded: loaded, items: items, removed: removedJobs), initial: true) { _, input in
            guard input.loaded, !isDeskHost else { return }
            digest = TaskDigest.make(input.items, account: account,
                                     since: TaskDigest.since(input.items, mac: store.activeMac?.id),
                                     previous: digest, removed: input.removed)
        }
        .fullScreenCover(item: $thread) { target in
            TaskThreadView(target: target, onFinish: target.item.isNote ? { id, done in await setDone(id, done) } : nil)
        }
    }

    // MARK: Parts

    private var header: some View {
        HStack(spacing: 0) {
            groupMenu
            Spacer(minLength: 0)
            Button {
                withAnimation(Theme.Motion.quick) {
                    searching.toggle()
                    if !searching { query = "" }
                }
                searchFocused = searching
            } label: {
                Image(systemName: searching ? "xmark" : "magnifyingglass")
                    .font(.appBody.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(searching ? "Close search" : "Search tasks")
            options
        }
    }

    private var groupMenu: some View {
        Menu {
            Picker("Show", selection: $scope) {
                ForEach(TaskScope.allCases) { item in Text(item.title).tag(item) }
            }
            Toggle("Compact rows", isOn: $compact)
            Picker("Project", selection: $groupFilter) {
                Text("All projects").tag(String?.none)
                ForEach(repos, id: \.self) { repo in Text(profiles.name(repo)).tag(String?.some(repo)) }
                Text("Personal notes").tag(String?.some(""))
            }
        } label: {
            HStack(spacing: Theme.Space.s) {
                Text(groupFilter.map { $0.isEmpty ? "Personal notes" : profiles.name($0) } ?? (scope == .today ? "Today" : "All tasks"))
                    .font(.appTitle3.weight(.semibold))
                    .lineLimit(1).truncationMode(.middle)
                if groupFilter != nil { Text(scope.title).font(.appFootnote) }
                Image(systemName: "chevron.down").font(.appFootnote.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
            }
            .foregroundStyle(Theme.textPrimary)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityHint("Filter by date or project")
    }

    @ViewBuilder
    private var actions: some View {
        if isDeskHost {
            HStack(spacing: Theme.Space.m) {
                Button {
                    searchFocused = false
                    if newDeskProject.isEmpty, let first = deskProjects.first?.id {
                        newDeskProject = first
                    }
                    newDeskTaskShown = true
                } label: {
                    Label("New task", systemImage: "plus.circle")
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .foregroundStyle(Theme.textPrimary)
                        .background(profiles.profile(groupFilter).accent.opacity(0.17), in: Capsule())
                }
                .disabled(deskProjects.isEmpty)
                .accessibilityHint("Start a new task in Kessik Desk")

                Button {
                    Task { await reload() }
                } label: {
                    Label(reading ? "Checking..." : "Refresh", systemImage: "arrow.clockwise")
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .foregroundStyle(Theme.textPrimary)
                        .background(Theme.surfaceRaised, in: Capsule())
                }
                .disabled(reading)
                .accessibilityHint("Reads the latest Kessik Desk tasks without making changes")
            }
            .font(.appSubheadline.weight(.semibold))
            .buttonStyle(.plain)
        } else {
            // At accessibility sizes the two titles get the full width, so neither word is cut.
            let layout = NoteEntry.stacked(typeSize) ? AnyLayout(VStackLayout(spacing: Theme.Space.s))
                : AnyLayout(HStackLayout(spacing: Theme.Space.m))
            layout {
                Button {
                    searchFocused = false
                    if entry.tap(.askAgent) == .chat { openTarget(.composeChat) }
                } label: {
                    Label(NoteEntry.Control.askAgent.title, systemImage: NoteEntry.Control.askAgent.symbol)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .foregroundStyle(Theme.textPrimary)
                        .background(profiles.profile(groupFilter).accent.opacity(0.17), in: Capsule())
                }
                .accessibilityHint(NoteEntry.Control.askAgent.hint)
                Button { _ = entry.tap(.newNote) } label: {
                    Label(entry.hasDraft ? "Finish note" : NoteEntry.Control.newNote.title,
                          systemImage: NoteEntry.Control.newNote.symbol)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(Theme.surfaceRaised, in: Capsule())
                }
                .accessibilityLabel(NoteEntry.Control.newNote.title)
                .accessibilityValue(entry.hasDraft ? "Draft kept" : "")
                .accessibilityHint(NoteEntry.Control.newNote.hint)
            }
            .font(.appSubheadline.weight(.semibold))
            .buttonStyle(.plain)
        }
    }

    private var deskTaskSheet: some View {
        let hostName = store.activeMac?.name ?? "your Mac"
        let unreachable = deskUnreachableReason
        return NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.l) {
                    if let unreachable {
                        VStack(alignment: .leading, spacing: Theme.Space.xs) {
                            Label(unreachable.headline(hostName: hostName), systemImage: unreachable.symbol)
                                .font(.appSubheadline.weight(.semibold))
                                .foregroundStyle(Theme.warning)
                            Text(verbatim: unreachable.message(hostName: hostName))
                                .font(.appFootnote)
                                .foregroundStyle(Theme.textSecondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(Theme.Space.m)
                        .card()
                    }
                    if !deskProjects.isEmpty {
                        CalmCard {
                            CalmPickerRow("Project", selection: $newDeskProject) {
                                ForEach(deskProjects) { project in
                                    Text(project.title).tag(project.id)
                                }
                            }
                            CalmFieldRow(label: "Title", prompt: "Optional", text: $newDeskTitle)
                        }
                    }
                    TextField("What should the worker do?", text: $newDeskPrompt, axis: .vertical)
                        .lineLimit(3...8)
                        .font(.appBody)
                        .foregroundStyle(Theme.textPrimary)
                        .padding(Theme.Space.l)
                        .floatingSurface(in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
                }
                .padding()
            }
            .navigationTitle("New Kessik Desk task")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { newDeskTaskShown = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(unreachable != nil ? "Queue for reconnect" : "Start") {
                        let project = newDeskProject.isEmpty ? (deskProjects.first?.id ?? "") : newDeskProject
                        let prompt = newDeskPrompt
                        let title = newDeskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                        newDeskTaskShown = false
                        newDeskTitle = ""
                        newDeskPrompt = ""
                        if unreachable != nil, let onQueueNewDeskTask {
                            onQueueNewDeskTask(project, prompt, title.isEmpty ? nil : title)
                        } else {
                            Task { await onCreateDeskTask?(project, prompt, title.isEmpty ? nil : title) }
                        }
                    }
                    .disabled(newDeskPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || deskProjects.isEmpty)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var noteEditor: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.l) {
                    Label(NoteEntry.editorLine, systemImage: "note.text")
                        .font(.appSubheadline).foregroundStyle(Theme.textSecondary)
                    TextField("Write a note", text: draftText, axis: .vertical)
                        .focused($noteFocused).lineLimit(3...8)
                        .font(.appBody)
                        .foregroundStyle(Theme.textPrimary)
                        .padding(Theme.Space.l)
                        .floatingSurface(in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
                    if entry.hasDraft {
                        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.m) {
                            Text(NoteEntry.keepLine)
                                .font(.appFootnote).foregroundStyle(Theme.textSecondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Button("Discard", role: .destructive) { entry.discard() }
                                .font(.appFootnote.weight(.semibold))
                                .frame(minWidth: 44, minHeight: 44)
                                .accessibilityLabel("Discard draft")
                        }
                    }
                }
                .padding()
            }
            .navigationTitle(NoteEntry.editorTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { entry.cancel() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        groupFilter = ""
                        collapsed = []
                        searching = false
                        query = ""
                        if let pending = withAnimation(Theme.Motion.standard, { entry.save() }) {
                            Task { await send(pending) }
                        }
                    }
                    .disabled(!entry.canSave)
                }
            }
            .task { noteFocused = true }
        }
        .presentationDetents([.medium, .large])
    }

    private var searchField: some View {
        HStack(spacing: Theme.Space.s) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Theme.textTertiary)
                .accessibilityHidden(true)
            TextField("Search tasks", text: $query)
                .font(.appBody)
                .foregroundStyle(Theme.textPrimary)
                .focused($searchFocused)
                .submitLabel(.search)
        }
        .padding(.horizontal, Theme.Space.l)
        .frame(minHeight: 44)
        .floatingSurface(in: Capsule())
    }

    @ViewBuilder
    private var content: some View {
        let visible = loaded ? shown : []
        let hasRows = !visible.isEmpty || (loaded && !entry.pending.isEmpty) || !deskPendingNewTasks.isEmpty
        // Item 178: old, partial and failed reads say so, with their age and a retry that only reads.
        let state = history.state(readSignal, rows: hasRows ? 1 : 0)
        if [.old, .partial, .failed].contains(state) || (reading && hasRows) {
            ListReadStatus(name: "tasks", loaded: loaded, reading: reading, failure: failure, state: state,
                           since: deskReadAt ?? history.since(state), failures: history.failures, mac: store.activeMac != nil) {
                Task { await reload() }
            }.plainRow()
        } else if !hasRows {
            ListPlaceholder(loading: !loaded || reading, name: "tasks", accent: profiles.profile().accent,
                            empty: emptyState).plainRow()
        }
        if isDeskHost, !deskPendingNewTasks.isEmpty {
            ForEach(deskPendingNewTasks) { write in
                deskPendingWriteRow(write).plainRow()
            }
        }
        if !isDeskHost, loaded, !entry.pending.isEmpty {
            // Item 173: a note on its way, or one that did not reach the Mac, is the first thing
            // under the button that made it, named as a personal note.
            ForEach(entry.pending) { pending in pendingRow(pending).rowStyle() }
        }
        if !isDeskHost, loaded, groupFilter == "", waitingCount > 0 {
            backToAll(waitingCount).plainRow()
        }
        if !isDeskHost, loaded, groupFilter == nil, query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           let digest, !digest.isEmpty, digest.since != nil || digest.needs.contains(where: { $0.kind == .missing }) {
            // With no record of a visit there is no "since", and the list below already says it all.
            digestSection(digest)
        }
        if !visible.isEmpty {
            ForEach(TaskGroup.make(visible)) { group in
                section(group)
            }
        }
    }

    private func deskPendingWriteRow(_ write: DeskPendingWrite) -> some View {
        let hostName = store.activeMac?.name ?? "your Mac"
        let needsQueue = write.needsQueueChoice
        let headline = needsQueue ? (write.unreachableReason?.headline(hostName: hostName) ?? write.state.headline) : write.state.headline
        let detail = needsQueue ? (write.unreachableReason?.message(hostName: hostName) ?? write.state.detail) : write.state.detail

        return VStack(alignment: .leading, spacing: Theme.Space.xs) {
            HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
                Text(verbatim: headline)
                    .font(.appSubheadline.weight(.semibold))
                    .foregroundStyle(write.state.canRetry ? Theme.warning : Theme.textPrimary)
                Spacer(minLength: Theme.Space.s)
                if let waiting = write.displayWaitingLabel {
                    Text(verbatim: waiting)
                        .font(.appCaption.weight(.semibold))
                        .foregroundStyle(Theme.warning)
                        .padding(.horizontal, Theme.Space.s)
                        .padding(.vertical, 3)
                        .background(Theme.warning.opacity(0.14), in: Capsule())
                }
            }
            Text(verbatim: write.action.preview)
                .font(.appFootnote)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(2)
            Text(verbatim: detail)
                .font(.appFootnote)
                .foregroundStyle(Theme.textSecondary)
            if write.state.canRetry || write.state.canCancel {
                HStack(spacing: Theme.Space.m) {
                    if needsQueue {
                        Button("Queue for reconnect") {
                            onQueueDeskWrite?(write.id)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        Button("Try again") {
                            Task { await onRetryDeskWrite?(write.id) }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    } else if write.state.canRetry {
                        Button(write.state == .savedOnPhone ? "Send now" : "Check & retry") {
                            Task { await onRetryDeskWrite?(write.id) }
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                    if write.state.canCancel {
                        Button("Cancel", role: .destructive) {
                            onCancelDeskWrite?(write.id)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.Space.m)
        .card()
    }

    private var emptyState: ListPlaceholder.Message {
        if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return .init(symbol: "magnifyingglass", title: "No matches", detail: "Try another word or change the task filter.")
        }
        if groupFilter == "" {
            return .init(symbol: "note.text", title: "No personal notes here", detail: "Tap New note to save a reminder.")
        }
        if groupFilter != nil {
            return .init(symbol: "folder", title: "No tasks in this view", detail: "Select All projects to see other tasks.")
        }
        if items.isEmpty {
            return .init(symbol: "checklist", title: "No tasks yet.", detail: "Ask the agent to start a task or save a personal note.")
        }
        return .init(symbol: "sun.max", title: "Nothing for today", detail: "Select All in the Today menu to see your other tasks.")
    }

    private func section(_ group: TaskGroup) -> some View {
        let open = group.done ? doneOpen : !collapsed.contains(group.id)
        return Section {
            if open {
                ForEach(group.items) { item in
                    row(item).rowStyle()
                }
            }
        } header: {
            groupHeader(group, open: open)
        }
    }

    private func groupHeader(_ group: TaskGroup, open: Bool) -> some View {
        func toggle() {
            withAnimation(Theme.Motion.standard) {
                if group.done {
                    doneOpen.toggle()
                } else if open {
                    collapsed.insert(group.id)
                } else {
                    collapsed.remove(group.id)
                }
            }
        }

        // A List section header does not present a row context menu.
        return Group {
            if let repo = group.repo {
                Menu {
                    Button("Show project tasks", systemImage: "checklist") {
                        chats.tasksGroup = TasksGroupRequest(repo: repo)
                    }
                    Button("Edit appearance", systemImage: "paintpalette") { appearanceGroup = group }
                } label: {
                    groupLabel(group, open: open)
                } primaryAction: {
                    toggle()
                }
                .menuIndicator(.hidden)
            } else {
                Button(action: toggle) { groupLabel(group, open: open) }
            }
        }
        .buttonStyle(.plain)
        .listRowInsets(EdgeInsets())
        .accessibilityLabel("\(groupName(group)), \(group.items.count) tasks")
        .accessibilityValue(open ? "Open" : "Closed")
        .accessibilityAddTraits(.isHeader)
    }

    private func groupName(_ group: TaskGroup) -> String {
        guard !group.done, let repo = group.repo else { return group.name }
        return profiles.name(repo)
    }

    private func groupLabel(_ group: TaskGroup, open: Bool) -> some View {
        let look = group.repo.map { RepoLook(repo: $0) }
        return HStack(spacing: Theme.Space.s) {
            Image(systemName: group.done ? "checkmark.circle" : look?.symbol ?? "person")
                .font(.appFootnote.weight(.semibold))
                .foregroundStyle(group.done ? Theme.textTertiary : group.repo.map { QuietStyle.accent(profiles.profile($0).accent) } ?? Theme.textSecondary)
                .accessibilityHidden(true)
            Text(verbatim: groupName(group))
                .font(.appFootnote.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .truncationMode(.middle)
            Text(verbatim: "\(group.items.count)")
                .font(.appFootnote)
                .foregroundStyle(Theme.textTertiary)
            Spacer(minLength: 0)
            Image(systemName: "chevron.down")
                .font(.appCaption.weight(.semibold))
                .foregroundStyle(Theme.textTertiary)
                .rotationEffect(.degrees(open ? 0 : -90))
                .accessibilityHidden(true)
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.top, Theme.Space.s)
        .padding(.bottom, Theme.Space.xs)
        .frame(minHeight: 44)
        .background(Theme.background)
        .contentShape(Rectangle())
    }

    // MARK: Rows

    @ViewBuilder
    private func row(_ item: TaskItem) -> some View {
        if removing[item.kind] != nil {
            undoRow(item.title, word: item.isNote ? "Deleted" : "Archived") {
                withAnimation(rowMotion) { removing[item.kind] = nil }
            }
            .transition(.opacity)
        } else if let note = item.noteID, committing.contains(note) {
            ProgressView("Deleting note").frame(minHeight: 44)
        } else {
            HStack(alignment: .top, spacing: Theme.Space.m) {
                ring(item)
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    Button {
                        open(item)
                    } label: {
                        rowText(item)
                    }
                    .buttonStyle(.plain)
                    if let held = hold(item) {
                        GitHoldNote(hold: held) { lookedAtGit(held.job) }
                    }
                }
            }
            .contextMenu {
                if let job = item.jobID {
                    Button("Select tasks", systemImage: "checkmark.circle") { select(job) }
                    Button("Archive", systemImage: "archivebox", role: .destructive) { archiveJob(job) }
                }
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                if !item.isDesk {
                    // The native destructive role removes the row before the Undo view can appear.
                    Button { scheduleRemoval(item) } label: {
                        Label(item.isNote ? "Delete" : "Archive", systemImage: item.isNote ? "trash" : "archivebox")
                    }
                    .tint(item.isNote ? Theme.danger : Theme.textSecondary)
                    if GitHold.canMarkDone(item, hold: hold(item)), item.jobID != nil {
                        // Item 137: a result the owner does not need to open is marked Done here.
                        Button { markDone(item) } label: {
                            Label("Done", systemImage: "checkmark")
                        }
                        .tint(Theme.online)
                    }
                }
            }
        }
    }

    /// The ring. A note's ring is its finish circle; a job's ring only shows the state.
    @ViewBuilder
    private func ring(_ item: TaskItem) -> some View {
        if let note = item.noteID {
            Button {
                Task { await finish(note, done: item.look.state == .note) }
            } label: {
                TaskRing(look: item.look)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.vertical, -Theme.Space.s - Theme.Space.xs)
            .accessibilityLabel(item.look.state == .note ? "Mark \(item.title) as done" : "Mark \(item.title) as not done")
        } else {
            TaskRing(look: item.look)
                .frame(width: 44, height: 20)
        }
    }

    private func rowText(_ item: TaskItem) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
                Text(verbatim: item.request.count > item.title.count ? item.title + "…" : item.title)
                    .font(.appTaskTitle)
                    .foregroundStyle(item.look.state == .noteDone ? Theme.textTertiary : Theme.textPrimary)
                    .strikethrough(item.look.state == .noteDone, color: Theme.textTertiary)
                    .lineLimit(typeSize.isAccessibilitySize ? 5 : (compact ? 1 : 2))
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if item.isDesk {
                    TimelineView(.periodic(from: .now, by: 30)) { context in
                        if let age = DeskPhone.effectiveAgeSeconds(readAt: item.deskReadAt, ageS: item.deskAgeS, now: context.date) {
                            Text(verbatim: DeskPhone.shortAge(age))
                                .font(.appFootnote)
                                .foregroundStyle(Theme.textTertiary)
                                .monospacedDigit()
                        } else if let date = item.date {
                            Text(verbatim: TaskLook.age(date, now: context.date))
                                .font(.appFootnote)
                                .foregroundStyle(Theme.textTertiary)
                                .monospacedDigit()
                        }
                    }
                    .fixedSize()
                } else if let date = item.date {
                    TimelineView(.periodic(from: .now, by: 60)) { context in
                        Text(verbatim: TaskLook.age(date, now: context.date))
                            .font(.appFootnote)
                            .foregroundStyle(Theme.textTertiary)
                            .monospacedDigit()
                    }
                    .fixedSize()
                }
            }
            if justFinished.contains(item.noteID ?? -1), let note = item.noteID {
                HStack(spacing: Theme.Space.s) {
                    Text("Done")
                        .font(.appFootnote.weight(.medium))
                        .foregroundStyle(Theme.textTertiary)
                    Button("Undo") { Task { await finish(note, done: false) } }
                        .font(.appFootnote.weight(.semibold))
                        .foregroundStyle(.tint)
                        .buttonStyle(.plain)
                }
            } else if let second = secondLine(item) {
                second
                    .font(.appFootnote)
                    .lineLimit(typeSize.isAccessibilitySize ? 4 : (compact ? 1 : 2))
                    .truncationMode(.tail)
            }
        }
        .padding(.vertical, Theme.Space.xs)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the task")
    }

    /// The state word in its color, a middle dot and the newest line.
    private func secondLine(_ item: TaskItem) -> Text? {
        if item.look.state == .failed, let retry = digest?.retry(of: item) {
            // The failure stays listed. A later run of the same request answers it.
            return Text(verbatim: "Retried as #\(retry.jobID ?? 0)").fontWeight(.medium).foregroundStyle(Theme.textSecondary)
                + Text(verbatim: " \u{00B7} " + (retry.stateWord ?? "")).foregroundStyle(Theme.textSecondary)
        }
        let label = item.question?.setup == true ? "Setup pending" : GitHold.word(item, hold: hold(item))
        let word = label.map { Text(verbatim: $0).fontWeight(.medium).foregroundStyle(item.look.color) }
        // The standard start, wait and stop events repeat the state word.
        let repeatsState = ["needs", "started", "stop"].contains(item.lastEvent ?? "")
        let detail = (repeatsState && item.question == nil ? nil : item.detail).map { Text(verbatim: $0).foregroundStyle(Theme.textSecondary) }
        switch (word, detail) {
        case let (word?, detail?): return word + Text(verbatim: " \u{00B7} ").foregroundStyle(Theme.textTertiary) + detail
        case let (word?, nil): return word
        case let (nil, detail?): return detail
        case (nil, nil): return nil
        }
    }

    private func pendingRow(_ pending: NoteEntry.Pending) -> some View {
        HStack(alignment: .top, spacing: Theme.Space.m) {
            TaskRing(look: TaskLook(noteDone: false))
                .frame(width: 44, height: 20)
                .opacity(0.5)
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                Text(verbatim: pending.title)
                    .font(.appBody)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(2)
                if pending.failed {
                    (Text(verbatim: NoteEntry.failedWord).fontWeight(.medium).foregroundStyle(Theme.danger)
                        + Text(verbatim: " \u{00B7} " + NoteEntry.failedLine).foregroundStyle(Theme.textSecondary))
                        .font(.appFootnote)
                    HStack(spacing: Theme.Space.l) {
                        Button("Try again") { Task { await send(pending) } }
                        Button("Edit") { withAnimation(Theme.Motion.standard) { entry.edit(pending.id) } }
                            .accessibilityLabel("Edit note")
                    }
                    .font(.appFootnote.weight(.semibold))
                    .foregroundStyle(.tint)
                    .buttonStyle(.borderless)
                    .frame(minHeight: 44)
                } else {
                    Text(verbatim: NoteEntry.sendingLine)
                        .font(.appFootnote)
                        .foregroundStyle(Theme.textTertiary)
                }
            }
            .padding(.vertical, Theme.Space.xs)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// The jobs that wait for the owner while the list shows only personal notes.
    private var waitingCount: Int {
        items.filter { !$0.isNote && [.needsInput, .yourTurn].contains($0.look.state) }.count
    }

    /// One tap back from Personal notes to the full list, where the waiting worker is.
    private func backToAll(_ waiting: Int) -> some View {
        Button {
            withAnimation(Theme.Motion.standard) { groupFilter = nil }
        } label: {
            HStack(spacing: Theme.Space.s) {
                Image(systemName: "arrow.uturn.backward").accessibilityHidden(true)
                Text(verbatim: "All tasks \u{00B7} \(waiting) waiting for you")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.appSubheadline.weight(.medium))
            .foregroundStyle(.tint)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Shows every task again")
    }

    private func undoRow(_ title: String, word: String, undo: @escaping () -> Void) -> some View {
        HStack(spacing: Theme.Space.m) {
            Image(systemName: word == "Deleted" ? "trash" : "archivebox").frame(width: 44)
            VStack(alignment: .leading, spacing: 3) {
                Text(word).font(.appSubheadline.weight(.medium))
                Text(verbatim: title).font(.appFootnote).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button("Undo", action: undo)
                .font(.appSubheadline.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
                .buttonStyle(.plain)
                .padding(.horizontal, Theme.Space.l)
                .frame(minHeight: 44)
                .background(Theme.surfaceRaised, in: Capsule())
        }
        .foregroundStyle(Theme.textSecondary)
        .frame(minHeight: 48)
    }

    // MARK: Since the last visit (item 168)

    private struct DigestInput: Equatable {
        var loaded: Bool
        var items: [TaskItem]
        var removed: Set<TaskItem.Kind>
    }

    @ViewBuilder
    private func digestSection(_ digest: TaskDigest) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            Text(verbatim: digest.since.map { "Since your last visit, \(TaskLook.age($0, now: .now)) ago" } ?? "What needs you")
                .font(.appHeadline)
                .foregroundStyle(Theme.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: digest.summary)
                .font(.appFootnote)
                .foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Theme.Space.l)
        .padding(.top, Theme.Space.s)
        .accessibilityElement(children: .combine)
        .plainRow()
        ForEach(digest.needs) { entry in digestRow(entry).rowStyle() }
        ForEach(digest.progress.filter(\.new)) { entry in digestRow(entry).rowStyle() }
    }

    private func digestRow(_ entry: TaskDigest.Entry) -> some View {
        let item = entry.item
        let missing = entry.kind == .missing
        let color = missing ? Theme.danger : entry.kind == .retried ? Theme.textSecondary : item.look.color
        let place = [item.repo.map { profiles.name($0) }, item.jobID.map { "#\($0)" }].compactMap { $0 }
            .joined(separator: " \u{00B7} ")
        let word = entry.kind == .retried ? "Retried as #\(entry.retry?.jobID ?? 0)" : entry.kind.word
        return HStack(alignment: .top, spacing: Theme.Space.m) {
            TaskRing(look: missing ? TaskLook(state: .failed) : item.look)
                .frame(width: 44, height: 20)
            Button {
                guard !missing else { return }
                open(item)
            } label: {
                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                    Text(verbatim: item.title)
                        .font(.appTaskTitle)
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(typeSize.isAccessibilitySize ? 5 : 2)
                        .multilineTextAlignment(.leading)
                    (Text(verbatim: entry.new ? "New" : "Earlier")
                        .fontWeight(.semibold)
                        .foregroundStyle(entry.new ? Theme.textPrimary : Theme.textTertiary)
                        + Text(verbatim: " \u{00B7} ").foregroundStyle(Theme.textTertiary)
                        + Text(verbatim: word).fontWeight(.medium).foregroundStyle(color)
                        + Text(verbatim: " \u{00B7} " + place).foregroundStyle(Theme.textSecondary))
                        .font(.appFootnote)
                    if missing {
                        Text("Not confirmed as read or passed. Check Archived tasks or the Mac.")
                            .font(.appFootnote)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                .padding(.vertical, Theme.Space.xs)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(.plain)
            .accessibilityHint(missing ? "" : "Opens the task")
            if missing {
                Button("Hide") { withAnimation(rowMotion) { _ = removedJobs.insert(entry.id) } }
                    .font(.appFootnote.weight(.semibold))
                    .buttonStyle(.plain)
                    .frame(minWidth: 44, minHeight: 44)
                    .accessibilityLabel("Hide \(item.title)")
                    .accessibilityHint("The job stays wherever it went. Only this reminder goes.")
            }
        }
    }

    /// An archive the owner asked for here, so the digest does not report the job as missing.
    private func archiveJob(_ job: Int) {
        guard GitHold.archives(job, hold: holds[job]) else {
            error = GitHold.refusedArchive(job)
            return
        }
        removedJobs.insert(.job(job))
        archive(job)
    }

    // MARK: Requests

    private func applySampleState() {
        #if DEBUG
        if TaskSamples.any {
            if TaskSamples.allScope { scope = .all }
            for job in jobs where TaskSamples.keepsSeen && TaskSamples.seenJobs.contains(job.id) {
                TaskSeenStore.markSeen(mac: nil, job: job.id, updatedAt: job.updatedAt)
            }
            seenTick += 1
            if TaskSamples.doneShown {
                collapsed = Set(TaskGroup.make(items).filter { !$0.done }.map(\.id))
                doneOpen = true
            }
            if TaskSamples.openThread, thread == nil, let item = jobs.compactMap(TaskItem.init(job:)).first(where: { $0.look.state == .needsInput }) {
                thread = TaskThreadTarget(item: item, newCount: 2)
            }
            return
        }
        #endif
    }

    /// A swipe can also mark a reviewed task as done, unless the job's git check holds it (item 193).
    private func markDone(_ item: TaskItem) {
        guard GitHold.markDone(item, hold: hold(item), mac: store.activeMac?.id) else {
            error = item.jobID.map(GitHold.refused)
            return
        }
        withAnimation(Theme.Motion.standard) { seenTick += 1 }
    }

    /// Sends a note to the owner's own list with `task-add`, the only command this page sends words with.
    private func send(_ pending: NoteEntry.Pending) async {
        entry.sending(pending.id)
        #if DEBUG
        if TaskSamples.any {
            let note = Assistant.Task(id: (notes.map(\.id).max() ?? 0) + 1, title: pending.title, repo: nil, due: nil,
                                      done: false, createdAt: ISO8601DateFormatter().string(from: .now), finishedAt: nil)
            withAnimation(Theme.Motion.standard) { notes.append(note); entry.sent(pending.id) }
            return
        }
        #endif
        guard let mac = store.activeMac else { entry.failed(pending.id); return }
        do {
            let note = try await assistant.call(AssistantReply.OneTask.self, to: mac, user: user, NoteEntry.saveCommand,
                                                payload: ["title": pending.title]).task
            withAnimation(Theme.Motion.standard) {
                notes.append(note)
                entry.sent(pending.id)
            }
        } catch {
            entry.failed(pending.id)
        }
    }

    /// Finishes a note, or opens it again. A finish shows Undo in the row for 8 seconds.
    private func finish(_ id: Int, done: Bool) async {
        guard await setDone(id, done) else { return }
        if done {
            withAnimation { _ = justFinished.insert(id) }
            Task {
                try? await Task.sleep(for: .seconds(Self.undoSeconds))
                withAnimation { _ = justFinished.remove(id) }
            }
        } else {
            withAnimation { _ = justFinished.remove(id) }
        }
    }

    /// Sends `task-finish` and puts the answer in the list. The row changes at once and goes back
    /// when the mini refuses.
    private func setDone(_ id: Int, _ done: Bool) async -> Bool {
        guard let index = notes.firstIndex(where: { $0.id == id }) else { return false }
        let old = notes[index]
        withAnimation(Theme.Motion.quick) {
            notes[index].done = done
            notes[index].finishedAt = done ? ISO8601DateFormatter().string(from: .now) : nil
        }
        #if DEBUG
        if TaskSamples.any { return true }
        #endif
        guard let mac = store.activeMac else { return false }
        do {
            let task = try await assistant.call(AssistantReply.OneTask.self, to: mac, user: user, "task-finish", [id],
                                                payload: ["done": done]).task
            if let now = notes.firstIndex(where: { $0.id == id }) { notes[now] = task }
            error = nil
            return true
        } catch {
            if let now = notes.firstIndex(where: { $0.id == id }) { withAnimation { notes[now] = old } }
            self.error = describe(error, mac)
            return false
        }
    }

    private func scheduleRemoval(_ item: TaskItem) {
        // Item 193, review N1: a held job is not archived, so it keeps its warning in the list.
        if let job = item.jobID, !GitHold.archives(job, hold: hold(item)) {
            error = GitHold.refusedArchive(job)
            return
        }
        let token = UUID()
        let source = account
        let seconds = UIAccessibility.isVoiceOverRunning ? 8 : 3
        withAnimation(rowMotion) { removing[item.kind] = token }
        Task {
            do { try await Task.sleep(for: .seconds(seconds)) } catch { return }
            guard removing[item.kind] == token else { return }
            defer { withAnimation(rowMotion) { removing[item.kind] = nil } }
            guard account == source, items.contains(where: { $0.kind == item.kind && $0.request == item.request }) else { return }
            if let job = item.jobID {
                archiveJob(job)
                return
            }
            guard let id = item.noteID else { return }
            #if DEBUG
            if TaskSamples.any {
                withAnimation(rowMotion) { notes.removeAll { $0.id == id } }
                return
            }
            #endif
            guard let mac = store.activeMac else { return }
            removing[item.kind] = nil
            committing.insert(id)
            defer { committing.remove(id) }
            do {
                _ = try await assistant.call(AssistantReply.Empty.self, to: mac, user: user, "task-del", [id])
                guard account == source else { return }
                withAnimation(rowMotion) { notes.removeAll { $0.id == id } }
            } catch {
                if account == source { self.error = describe(error, mac) }
            }
        }
    }

    private func describe(_ error: Error, _ mac: Host) -> String {
        SSHSession.message(for: error, host: AssistantLink.host(for: mac, user: user))
    }
}

/// Item 168: what changed since the owner last looked, built from the jobs list and this phone's
/// own seen records only. A job that leaves the list is never counted as read or as passed, an
/// older copy of a job never replaces a newer one, and nothing carries over to another account.
struct TaskDigest: Equatable {
    enum Kind: Int, Equatable {
        case question, failed, missing, review, finished, retried, idle

        var word: String {
            switch self {
            case .question: "Needs input"
            case .failed: "Could not finish"
            case .missing: "No longer listed"
            case .review: "Ready for review"
            case .finished: "Finished"
            case .retried: "Retried"
            case .idle: "Your turn"
            }
        }
    }

    struct Entry: Identifiable, Equatable {
        var kind: Kind
        /// The newest version read, or the last one read for a job that left the list.
        var item: TaskItem
        /// Changed after the last visit, with no record that the owner opened this version.
        var new: Bool
        /// The later run of the same request in the same project, for a retried failure.
        var retry: TaskItem?
        var id: TaskItem.Kind { item.kind }
    }

    var account: AssistantListAccount
    /// The last time the owner opened or marked a task on this Mac. Nil when there is no record.
    var since: Date?
    /// Unresolved: questions, failures nobody retried, and jobs that left the list.
    var needs: [Entry] = []
    /// Material progress: results to review, retried failures and workers that ended a turn.
    var progress: [Entry] = []
    var working = 0
    /// The newest version of each job read for this account, so a late copy loses.
    var latest: [Int: TaskItem] = [:]

    var isEmpty: Bool { needs.isEmpty && progress.isEmpty && working == 0 }

    func retry(of item: TaskItem) -> TaskItem? {
        progress.first { $0.id == item.kind && $0.kind == .retried }?.retry
    }

    /// The last visit: the newest time the owner opened or marked one of these jobs on this Mac.
    /// A Done job is left out: the archive clock stamps it with the time of the read, which is
    /// not a visit (audit N4).
    static func since(_ items: [TaskItem], mac: UUID?, defaults: UserDefaults = .standard) -> Date? {
        items.filter { $0.look.state != .done }
            .compactMap { $0.jobID.flatMap { TaskSeenStore.seenAt(mac: mac, job: $0, defaults: defaults) } }.max()
    }

    /// One row per job: a repeated or out-of-order copy gives way to the newest version.
    static func newest(_ items: [TaskItem]) -> [TaskItem] {
        var best = [TaskItem.Kind: TaskItem]()
        var order = [TaskItem.Kind]()
        for item in items {
            guard let known = best[item.kind] else { best[item.kind] = item; order.append(item.kind); continue }
            if !isOlder(item, than: known) { best[item.kind] = item }
        }
        return order.compactMap { best[$0] }
    }

    /// True when `item` changed strictly before `other`. Equal times keep the later read.
    static func isOlder(_ item: TaskItem, than other: TaskItem) -> Bool {
        guard let a = item.date, let b = other.date else { return false }
        return a < b
    }

    /// `previous` counts only for the same account. `removed` holds jobs the owner archived here.
    /// The last visit is fixed by the first read of this account: opening a task during this visit
    /// must not turn the tasks the owner has not opened into Earlier ones (audit B1).
    static func make(_ items: [TaskItem], account: AssistantListAccount, since: Date?,
                     previous: TaskDigest? = nil, removed: Set<TaskItem.Kind> = []) -> TaskDigest {
        let carried = previous?.account == account ? previous : nil
        var digest = TaskDigest(account: account, since: carried.map(\.since) ?? since)
        let visit = digest.since
        var latest = carried?.latest ?? [:]
        let jobs = newest(items.filter { !$0.isNote })
        for item in jobs {
            guard let id = item.jobID else { continue }
            if let known = latest[id], isOlder(item, than: known) { continue }
            latest[id] = item
        }
        let listed = Set(jobs.compactMap(\.jobID))
        // An archive that failed leaves the job listed, so it stays.
        for id in latest.keys where removed.contains(.job(id)) && !listed.contains(id) { latest[id] = nil }
        digest.latest = latest

        func isNew(_ item: TaskItem) -> Bool {
            if let seen = item.seenUpdate, TaskItem.covers(seen: seen, updatedAt: item.updatedAt) { return false }
            guard let visit, let date = item.date else { return true }
            return date > visit
        }
        for (id, item) in latest {
            guard listed.contains(id) else {
                // Gone from the list without the owner archiving it here: neither read nor passed.
                if item.look.state != .done {
                    digest.needs.append(Entry(kind: .missing, item: item, new: true))
                }
                continue
            }
            switch item.look.state {
            case .needsInput: digest.needs.append(Entry(kind: .question, item: item, new: isNew(item)))
            case .failed:
                let later = latest.values.filter {
                    listed.contains($0.jobID ?? -1) && $0.repo == item.repo && $0.request == item.request
                        && ($0.jobID ?? 0) > id && $0.look.state != .failed
                }.max { ($0.jobID ?? 0) < ($1.jobID ?? 0) }
                if let later {
                    digest.progress.append(Entry(kind: .retried, item: item, new: isNew(later), retry: later))
                } else {
                    digest.needs.append(Entry(kind: .failed, item: item, new: isNew(item)))
                }
            case .ready: digest.progress.append(Entry(kind: .review, item: item, new: isNew(item)))
            case .finished: digest.progress.append(Entry(kind: .finished, item: item, new: isNew(item)))
            case .yourTurn: digest.progress.append(Entry(kind: .idle, item: item, new: isNew(item)))
            case .working: digest.working += 1
            case .done, .note, .noteDone: break
            }
        }
        func order(_ a: Entry, _ b: Entry) -> Bool {
            if a.new != b.new { return a.new }
            if a.kind != b.kind { return a.kind.rawValue < b.kind.rawValue }
            let da = a.item.date ?? .distantPast, db = b.item.date ?? .distantPast
            if da != db { return da > db }
            return (a.item.jobID ?? 0) < (b.item.jobID ?? 0)
        }
        digest.needs.sort(by: order)
        digest.progress.sort(by: order)
        return digest
    }

    /// One line an owner can read first: what is open, what moved, what runs.
    var summary: String {
        func count(_ n: Int, _ one: String, _ many: String) -> String? { n == 0 ? nil : "\(n) \(n == 1 ? one : many)" }
        let questions = needs.filter { $0.kind == .question }.count
        let problems = needs.count - questions
        let parts = [
            count(questions, "question", "questions"),
            count(problems, "problem", "problems"),
            count(progress.filter { $0.kind == .review }.count, "ready for review", "ready for review"),
            count(progress.filter { $0.kind == .finished }.count, "finished", "finished"),
            count(progress.filter { $0.kind == .retried }.count, "retried", "retried"),
            count(progress.filter { $0.kind == .idle }.count, "turn ended", "turns ended"),
            count(working, "working", "working"),
        ].compactMap { $0 }
        return parts.isEmpty ? "Nothing in this list needs you." : parts.joined(separator: " · ")
    }
}

/// Item 173: where words typed on the Tasks page go. This page takes words for one place only,
/// the owner's personal notes (`task-add`). A worker request is written in Chat, which Ask agent
/// opens without carrying any text. The draft and the notes on their way to the Mac live here.
struct NoteEntry: Equatable {
    enum Control: CaseIterable, Equatable {
        case askAgent, newNote

        var title: String { self == .askAgent ? "Ask agent" : "New note" }
        var symbol: String { self == .askAgent ? "bubble.left" : "square.and.pencil" }
        var hint: String { self == .askAgent ? "Opens Chat without sending a message" : "Save a personal note on your Mac" }
        var destination: Destination { self == .askAgent ? .chat : .noteEditor }
    }

    enum Destination: Equatable { case chat, noteEditor }

    /// A note on its way to the Mac, drawn at once.
    struct Pending: Identifiable, Equatable {
        var id = UUID()
        var title: String
        var failed = false
    }

    static let saveCommand = "task-add"
    static let editorTitle = "Personal note"
    static let editorLine = "Saved on your Mac. The agent will not start a task."
    static let keepLine = "Cancel keeps this draft on this phone. It is not sent."
    static let sendingLine = "Personal note \u{00B7} Saving to your Mac"
    static let failedWord = "Not saved yet"
    static let failedLine = "Personal note, kept on this phone. No worker gets it."

    var draft = ""
    var editing = false
    var pending: [Pending] = []

    var canSave: Bool { !PillComposer.sendable(draft).isEmpty }
    var hasDraft: Bool { canSave }

    /// The two buttons sit side by side, and one above the other at accessibility sizes.
    static func stacked(_ size: DynamicTypeSize) -> Bool { size.isAccessibilitySize }

    /// What a Tasks page built again for this account starts with.
    @MainActor static func kept(for account: AssistantListAccount) -> NoteEntry { NoteDrafts.shared[account] }

    /// Records the page's entry for this account. The page itself writes through the same store.
    @MainActor static func keep(_ entry: NoteEntry, for account: AssistantListAccount) {
        NoteDrafts.shared[account] = entry
    }

    mutating func tap(_ control: Control) -> Destination {
        if control == .newNote { editing = true }
        return control.destination
    }

    /// Closes the editor. The words stay as the draft until saved or discarded.
    mutating func cancel() {
        editing = false
    }

    mutating func discard() {
        draft = ""
        editing = false
    }

    /// A note that did not reach the Mac goes back into the editor, after any draft.
    mutating func edit(_ id: UUID) {
        guard let index = pending.firstIndex(where: { $0.id == id && $0.failed }) else { return }
        let title = pending.remove(at: index).title
        draft = hasDraft ? draft + "\n" + title : title
        editing = true
    }

    /// The note to send, or nil when there is nothing to save.
    mutating func save() -> Pending? {
        let title = PillComposer.sendable(draft)
        guard !title.isEmpty else { return nil }
        let pending = Pending(title: title)
        self.pending.append(pending)
        draft = ""
        editing = false
        return pending
    }

    mutating func sending(_ id: UUID) { set(id, failed: false) }
    mutating func failed(_ id: UUID) { set(id, failed: true) }
    mutating func sent(_ id: UUID) { pending.removeAll { $0.id == id } }

    private mutating func set(_ id: UUID, failed: Bool) {
        guard let index = pending.firstIndex(where: { $0.id == id }) else { return }
        pending[index].failed = failed
    }
}

/// Item 173 kept each account's note entry for this run of the app. Item 188 keeps the unfinished
/// part (the draft and any note not yet on the Mac) on this phone across a quit, in that account's
/// own file. It is never shown under another account.
@MainActor @Observable
final class NoteDrafts {
    static let shared = NoteDrafts(store: NoteDraftStore.onPhone)
    private var entries: [AssistantListAccount: NoteEntry] = [:]
    /// What each account's file held when first read. Not observed: reading must not redraw.
    @ObservationIgnored private var read: [AssistantListAccount: NoteEntry] = [:]
    @ObservationIgnored let store: NoteDraftStore?

    init(store: NoteDraftStore?) { self.store = store }

    subscript(account: AssistantListAccount) -> NoteEntry {
        get { entries[account] ?? stored(account) ?? NoteEntry() }
        set {
            let known = entries[account] != nil || stored(account) != nil
            // A file that could not be read (the phone is locked) is never replaced by an empty entry.
            if !known && NoteDraftStore.Saved(newValue).isEmpty { return }
            let old = self[account]
            entries[account] = newValue
            if !known || NoteDraftStore.Saved(newValue) != NoteDraftStore.Saved(old) { store?.save(newValue, for: account) }
        }
    }

    /// Deletes the drafts of every Mac no longer saved on this phone.
    func removeAccounts(keepingMacs macs: Set<UUID>) {
        for account in Set(entries.keys).union(read.keys) where account.id.map({ !macs.contains($0) }) == true {
            entries[account] = nil
            read[account] = nil
        }
        store?.removeAccounts(keepingMacs: macs)
    }

    private func stored(_ account: AssistantListAccount) -> NoteEntry? {
        if let entry = read[account] { return entry }
        guard let store else { return nil }
        switch store.load(account) {
        case .missing: read[account] = NoteEntry(); return NoteEntry()
        case .found(let entry): read[account] = entry; return entry
        case .unreadable: return nil
        }
    }
}

/// Item 188: one file per account under Application Support/NoteDrafts. Each file is written with
/// complete file protection, so it cannot be read while the phone is locked, and it is excluded
/// from backups, so it never leaves this phone. The file holds only words the owner has not saved
/// yet, and it is deleted once nothing unsaved is left.
struct NoteDraftStore: Sendable {
    let directory: URL
    /// How the bytes reach the disk. Tests record the options, since a simulator neither enforces
    /// nor reports file protection.
    var write: @Sendable (Data, URL, Data.WritingOptions) throws -> Void = { try $0.write(to: $1, options: $2) }
    static let writeOptions: Data.WritingOptions = [.atomic, .completeFileProtection]

    static let onPhone = NoteDraftStore(directory: URL.applicationSupportDirectory.appending(path: "NoteDrafts", directoryHint: .isDirectory))
    static let protection = FileProtectionType.complete

    enum Load: Equatable { case missing, found(NoteEntry), unreadable }

    /// The part of an entry that is kept: the draft and the notes that have not reached the Mac.
    struct Saved: Codable, Equatable {
        var draft: String
        var unsent: [String]

        init(_ entry: NoteEntry) {
            draft = entry.draft
            unsent = entry.pending.map(\.title)
        }

        var isEmpty: Bool { PillComposer.sendable(draft).isEmpty && unsent.isEmpty }
    }

    /// The account written inside the file, checked on every read.
    private struct Owner: Codable, Equatable {
        var id: UUID?
        var address: String?
        var jump: JumpHost?
        var user: String

        init(_ account: AssistantListAccount) {
            id = account.id
            address = account.address
            jump = account.jump
            user = account.user
        }
    }

    private struct File: Codable {
        var owner: Owner
        var saved: Saved
    }

    /// The Mac's id, so removing a Mac finds its files without opening them, then a digest of the
    /// rest of the account, so no host or user name appears in a file name.
    func url(for account: AssistantListAccount) -> URL {
        let owner = Owner(account)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let bytes = (try? encoder.encode(owner)) ?? Data(owner.user.utf8)
        let digest = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        return directory.appending(path: "\(account.id?.uuidString ?? "none")-\(digest.prefix(32)).json")
    }

    func load(_ account: AssistantListAccount) -> Load {
        let url = url(for: account)
        guard FileManager.default.fileExists(atPath: url.path) else { return .missing }
        guard let data = try? Data(contentsOf: url) else { return .unreadable }
        guard let file = try? JSONDecoder().decode(File.self, from: data), file.owner == Owner(account) else {
            // Not this account's words, or not readable as a draft: never shown, and removed.
            try? FileManager.default.removeItem(at: url)
            return .missing
        }
        var entry = NoteEntry()
        entry.draft = file.saved.draft
        // Nothing is on its way after a restart: each unsent note waits for the owner as failed.
        entry.pending = file.saved.unsent.map { NoteEntry.Pending(title: $0, failed: true) }
        return .found(entry)
    }

    func save(_ entry: NoteEntry, for account: AssistantListAccount) {
        let saved = Saved(entry)
        let url = url(for: account)
        guard !saved.isEmpty else {
            try? FileManager.default.removeItem(at: url)
            return
        }
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                    attributes: [.protectionKey: Self.protection])
            var folder = directory
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try folder.setResourceValues(values)
            let data = try JSONEncoder().encode(File(owner: Owner(account), saved: saved))
            try write(data, url, Self.writeOptions)
            var file = url
            try file.setResourceValues(values)
        } catch {
            // The phone is locked or out of space: the words stay in memory for this run.
        }
    }

    func removeAccounts(keepingMacs macs: Set<UUID>) {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        for name in names {
            guard let id = UUID(uuidString: String(name.prefix(36))), !macs.contains(id) else { continue }
            try? FileManager.default.removeItem(at: directory.appending(path: name))
        }
    }
}

private extension View {
    /// A task row: the screen margin, generous height, a hairline between rows.
    func rowStyle() -> some View {
        listRowInsets(EdgeInsets(top: Theme.Space.s, leading: Theme.Space.xs, bottom: Theme.Space.s, trailing: Theme.Space.l))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .alignmentGuide(.listRowSeparatorLeading) { _ in 44 + Theme.Space.m + Theme.Space.xs }
    }
}
