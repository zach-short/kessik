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
    let loaded: Bool
    let reading: Bool
    let failure: String?
    let reload: () async -> Void
    let select: (Int) -> Void
    let archive: (Int) -> Void
    let options: Options
    @State private var error: String?
    @AppStorage("tasks.compact") private var compact = false
    @State private var scope = TaskScope.today
    /// The group filter: nil is every group, "" is "Your tasks", else a repo.
    @State private var groupFilter: String?
    @State private var searching = false
    @State private var query = ""
    @FocusState private var searchFocused: Bool
    @State private var collapsed: Set<String> = []
    @Environment(\.openAgentTarget) private var openTarget
    @State private var editingNote = false
    @State private var note = ""
    @FocusState private var noteFocused: Bool
    @State private var adding: [PendingNote] = []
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

    /// A note on its way to the mini, drawn at once.
    struct PendingNote: Identifiable, Equatable {
        var id = UUID()
        var title: String
        var failed = false
    }

    static var undoSeconds: Int { 8 }

    /// Bumped when a seen record changes, so the list reads it again (item 137).
    @State private var seenTick = 0
    /// The Done group starts closed each time the tab opens (item 137).
    @State private var doneOpen = false

    private var items: [TaskItem] {
        _ = seenTick
        _ = chats.reviewRevision
        let mac = store.activeMac?.id
        return jobs.compactMap(TaskItem.init(job:)).map { waiting.applying($0.seen(mac: mac), account: account) }
            + notes.map(TaskItem.init(note:))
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
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .environment(\.defaultMinListRowHeight, 0)
        .refreshable { await reload(); refreshID += 1 }
        .onChange(of: phase) { if phase == .active { refreshID += 1 } }
        .onChange(of: link.state) { refreshID += 1 }
        .task(id: readKey) {
            let result = await WaitingQuestions.read(readKey, link: link)
            if !Task.isCancelled { waiting = result }
        }
        .onChange(of: loaded, initial: true) { _, ready in if ready { applySampleState() } }
        .sheet(isPresented: $editingNote) { noteEditor }
        .onChange(of: AssistantListAccount(store.activeMac, user)) {
            note = ""
            editingNote = false
            removing = [:]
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
                ForEach(repos, id: \.self) { repo in Text(repo).tag(String?.some(repo)) }
                Text("Personal notes").tag(String?.some(""))
            }
        } label: {
            HStack(spacing: Theme.Space.s) {
                Text(groupFilter.map { $0.isEmpty ? "Personal notes" : $0 } ?? (scope == .today ? "Today" : "All tasks"))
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

    private var actions: some View {
        HStack(spacing: Theme.Space.m) {
            Button {
                chats.state.path = []
                openTarget(.tab(.chat))
            } label: {
                Label("Ask agent", systemImage: "bubble.left")
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .foregroundStyle(Theme.textPrimary)
                    .background(profiles.profile().accent.opacity(0.17), in: Capsule())
            }
            .accessibilityHint("Opens Chat without sending a message")
            Button { editingNote = true } label: {
                Label("New note", systemImage: "square.and.pencil")
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(Theme.surfaceRaised, in: Capsule())
            }
            .accessibilityHint("Save a personal note on your Mac")
        }
        .font(.appSubheadline.weight(.semibold))
        .buttonStyle(.plain)
    }

    private var noteEditor: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.l) {
                    Label("Saved on your Mac. The agent will not start a task.", systemImage: "note.text")
                        .font(.appSubheadline).foregroundStyle(Theme.textSecondary)
                    TextField("Write a note", text: $note, axis: .vertical)
                        .focused($noteFocused).lineLimit(3...8)
                        .padding().background(Theme.surfaceRaised, in: RoundedRectangle(cornerRadius: 16))
                }
                .padding()
            }
            .navigationTitle("Personal note")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { editingNote = false; note = "" }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        groupFilter = ""
                        collapsed = []
                        searching = false
                        query = ""
                        add(note)
                        note = ""
                        editingNote = false
                    }
                    .disabled(PillComposer.sendable(note).isEmpty)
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
        .background(Theme.surface, in: Capsule())
    }

    @ViewBuilder
    private var content: some View {
        let visible = loaded ? shown : []
        let hasRows = !visible.isEmpty || (loaded && !adding.isEmpty)
        if failure != nil || (reading && hasRows) {
            ListReadStatus(name: "tasks", loaded: loaded, reading: reading, failure: failure) {
                Task { await reload() }
            }.plainRow()
        } else if !hasRows {
            TaskListPlaceholder(loading: !loaded || reading, accent: profiles.profile().accent,
                                empty: emptyState).plainRow()
        }
        if hasRows {
            ForEach(TaskGroup.make(visible)) { group in
                section(group)
            }
            if !adding.isEmpty {
                Section {
                    ForEach(adding) { pending in
                        pendingRow(pending).rowStyle()
                    }
                }
            }
        }
    }

    private var emptyState: TaskListPlaceholder.Message {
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
        let look = group.repo.map { RepoLook(repo: $0) }
        return Button {
            withAnimation(Theme.Motion.standard) {
                if group.done {
                    doneOpen.toggle()
                } else if open {
                    collapsed.insert(group.id)
                } else {
                    collapsed.remove(group.id)
                }
            }
        } label: {
            HStack(spacing: Theme.Space.s) {
                Image(systemName: group.done ? "checkmark.circle" : look?.symbol ?? "person")
                    .font(.appFootnote.weight(.semibold))
                    .foregroundStyle(group.done ? Theme.textTertiary : group.repo.map { profiles.profile($0).accent } ?? Theme.textSecondary)
                    .accessibilityHidden(true)
                Text(verbatim: group.name)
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
        .buttonStyle(.plain)
        .listRowInsets(EdgeInsets())
        .accessibilityLabel("\(group.name), \(group.items.count) tasks")
        .accessibilityValue(open ? "Open" : "Closed")
        .accessibilityAddTraits(.isHeader)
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
                Button {
                    thread = TaskThreadTarget.open(item, mac: store.activeMac?.id)
                } label: {
                    rowText(item)
                }
                .buttonStyle(.plain)
            }
            .contextMenu {
                if let job = item.jobID {
                    Button("Select tasks", systemImage: "checkmark.circle") { select(job) }
                    Button("Archive", systemImage: "archivebox", role: .destructive) { archive(job) }
                }
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                // The native destructive role removes the row before the Undo view can appear.
                Button { scheduleRemoval(item) } label: {
                    Label(item.isNote ? "Delete" : "Archive", systemImage: item.isNote ? "trash" : "archivebox")
                }
                .tint(item.isNote ? Theme.danger : Theme.textSecondary)
                if item.look.state == .ready, let job = item.jobID {
                    // Item 137: a result the owner does not need to open is marked Done here.
                    Button { markDone(job, updatedAt: item.updatedAt) } label: {
                        Label("Done", systemImage: "checkmark")
                    }
                    .tint(Theme.online)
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
                    .font(.appBody.weight(.medium))
                    .foregroundStyle(item.look.state == .noteDone ? Theme.textTertiary : Theme.textPrimary)
                    .strikethrough(item.look.state == .noteDone, color: Theme.textTertiary)
                    .lineLimit(typeSize.isAccessibilitySize ? 5 : (compact ? 1 : 2))
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let date = item.date {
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
                        .foregroundStyle(Theme.accent)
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
        let label = item.question?.setup == true ? "Setup pending" : item.look.word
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

    private func pendingRow(_ pending: PendingNote) -> some View {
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
                    HStack(spacing: Theme.Space.s) {
                        Text("Could not add")
                            .font(.appFootnote.weight(.medium))
                            .foregroundStyle(Theme.danger)
                        Button("Try again") { Task { await send(pending) } }
                            .font(.appFootnote.weight(.semibold))
                            .foregroundStyle(Theme.accent)
                            .buttonStyle(.plain)
                    }
                } else {
                    Text("Adding")
                        .font(.appFootnote)
                        .foregroundStyle(Theme.textTertiary)
                }
            }
            .padding(.vertical, Theme.Space.xs)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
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

    /// A swipe can also mark a reviewed task as done.
    private func markDone(_ job: Int, updatedAt: String?) {
        TaskSeenStore.markSeen(mac: store.activeMac?.id, job: job, updatedAt: updatedAt)
        withAnimation(Theme.Motion.standard) { seenTick += 1 }
    }

    private func add(_ text: String) {
        let title = PillComposer.sendable(text)
        guard !title.isEmpty else { return }
        let pending = PendingNote(title: title)
        withAnimation(Theme.Motion.standard) { adding.append(pending) }
        Task { await send(pending) }
    }

    private func send(_ pending: PendingNote) async {
        setFailed(pending.id, false)
        #if DEBUG
        if TaskSamples.any {
            let note = Assistant.Task(id: (notes.map(\.id).max() ?? 0) + 1, title: pending.title, repo: nil, due: nil,
                                      done: false, createdAt: ISO8601DateFormatter().string(from: .now), finishedAt: nil)
            withAnimation(Theme.Motion.standard) { notes.append(note); adding.removeAll { $0.id == pending.id } }
            return
        }
        #endif
        guard let mac = store.activeMac else { setFailed(pending.id, true); return }
        do {
            let note = try await assistant.call(AssistantReply.OneTask.self, to: mac, user: user, "task-add",
                                                payload: ["title": pending.title]).task
            withAnimation(Theme.Motion.standard) {
                notes.append(note)
                adding.removeAll { $0.id == pending.id }
            }
        } catch {
            setFailed(pending.id, true)
        }
    }

    private func setFailed(_ id: UUID, _ failed: Bool) {
        guard let index = adding.firstIndex(where: { $0.id == id }) else { return }
        adding[index].failed = failed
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
                archive(job)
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

private extension View {
    /// A task row: the screen margin, generous height, a hairline between rows.
    func rowStyle() -> some View {
        listRowInsets(EdgeInsets(top: Theme.Space.s, leading: Theme.Space.xs, bottom: Theme.Space.s, trailing: Theme.Space.l))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .alignmentGuide(.listRowSeparatorLeading) { _ in 44 + Theme.Space.m + Theme.Space.xs }
    }
}

/// A single row for both phases so a refresh cannot leave an empty message below the placeholders.
struct TaskListPlaceholder: View {
    struct Message {
        let symbol: String
        let title: String
        let detail: String
    }

    let loading: Bool
    let accent: Color
    let empty: Message

    var body: some View {
        if loading {
            TaskSkeleton()
        } else {
            VStack(spacing: Theme.Space.s) {
                Image(systemName: empty.symbol)
                    .font(.system(size: 30, weight: .medium))
                    .foregroundStyle(accent)
                    .frame(width: 72, height: 72)
                    .background(accent.opacity(0.11), in: Circle())
                    .padding(.bottom, Theme.Space.s)
                    .accessibilityHidden(true)
                Text(empty.title)
                    .font(.appTitle3.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                Text(empty.detail)
                    .font(.appSubheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: 270)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 3 * Theme.Space.xl)
            .accessibilityElement(children: .combine)
        }
    }
}

private struct TaskSkeleton: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dim = false

    var body: some View {
        VStack(spacing: Theme.Space.xl) {
            ForEach([0.82, 0.60, 0.72], id: \.self) { width in
                HStack(alignment: .top, spacing: Theme.Space.xl) {
                    Circle().stroke(lineWidth: 2).frame(width: 18, height: 18)
                    GeometryReader { space in
                        VStack(alignment: .leading, spacing: Theme.Space.s) {
                            Capsule().frame(width: space.size.width * width, height: 13)
                            Capsule().frame(width: space.size.width * 0.36, height: 9).opacity(0.65)
                        }
                    }
                    .frame(height: 30)
                }
            }
        }
        .padding(.vertical, Theme.Space.xl)
        .foregroundStyle(Theme.textPrimary.opacity(0.14))
        .opacity(dim && !reduceMotion ? 0.5 : 1)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1).repeatForever()) { dim = true }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading tasks")
    }
}
