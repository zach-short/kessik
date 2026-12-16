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
    @State private var appearanceGroup: TaskGroup?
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
    /// Item 168: what changed since the last visit, kept across reads of this account only.
    @State private var digest: TaskDigest?
    /// Jobs the owner archived or hid here. Only these may leave the digest without a trace.
    @State private var removedJobs: Set<TaskItem.Kind> = []

    private var items: [TaskItem] {
        _ = seenTick
        _ = chats.reviewRevision
        let mac = store.activeMac?.id
        let rules = store.activeMac.map { TaskRules(mac: $0, user: user) }
        // A repeated or late copy of a job gives way to its newest version.
        return TaskDigest.newest(jobs.compactMap { job -> TaskItem? in
            guard let item = TaskItem(job: job) else { return nil }
            let result = rules?.reporting(item, job: job) ?? item
            return waiting.applying(result.seen(mac: mac), account: account)
        })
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
        .tint(profiles.profile(groupFilter).accent)
        .environment(\.channelAccent, profiles.profile(groupFilter).accent)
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
        .sheet(item: $appearanceGroup) { ChatAppearance(repo: $0.repo) }
        .sheet(isPresented: $editingNote) { noteEditor }
        .onChange(of: AssistantListAccount(store.activeMac, user)) {
            note = ""
            editingNote = false
            removing = [:]
            digest = nil
            removedJobs = []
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
        .onChange(of: DigestInput(loaded: loaded, items: items, removed: removedJobs), initial: true) { _, input in
            guard input.loaded else { return }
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

    private var actions: some View {
        HStack(spacing: Theme.Space.m) {
            Button {
                searchFocused = false
                openTarget(.composeChat)
            } label: {
                Label("Ask agent", systemImage: "bubble.left")
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .foregroundStyle(Theme.textPrimary)
                    .background(profiles.profile(groupFilter).accent.opacity(0.17), in: Capsule())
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
                        .font(.appBody)
                        .foregroundStyle(Theme.textPrimary)
                        .padding(Theme.Space.l)
                        .floatingSurface(in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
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
        .floatingSurface(in: Capsule())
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
            ListPlaceholder(loading: !loaded || reading, name: "tasks", accent: profiles.profile().accent,
                            empty: emptyState).plainRow()
        }
        if loaded, groupFilter == nil, query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           let digest, !digest.isEmpty, digest.since != nil || digest.needs.contains(where: { $0.kind == .missing }) {
            // With no record of a visit there is no "since", and the list below already says it all.
            digestSection(digest)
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
                    Button("Archive", systemImage: "archivebox", role: .destructive) { archiveJob(job) }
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
                    .font(.appTaskTitle)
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
                + Text(verbatim: " \u{00B7} " + (retry.look.word ?? "")).foregroundStyle(Theme.textSecondary)
        }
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
                            .foregroundStyle(.tint)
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
                thread = TaskThreadTarget.open(item, mac: store.activeMac?.id)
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
        case question, failed, missing, review, retried, idle

        var word: String {
            switch self {
            case .question: "Needs input"
            case .failed: "Could not finish"
            case .missing: "No longer listed"
            case .review: "Ready for review"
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
            count(progress.filter { $0.kind == .retried }.count, "retried", "retried"),
            count(progress.filter { $0.kind == .idle }.count, "turn ended", "turns ended"),
            count(working, "working", "working"),
        ].compactMap { $0 }
        return parts.isEmpty ? "Nothing in this list needs you." : parts.joined(separator: " · ")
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
