import SwiftUI

/// The Tasks tab (item 126, design 4.6): a calm list of the jobs past approval and the owner's own
/// task notes, grouped by repo. Today and All, a filter by group and a search of the titles. A row
/// has the state ring, the title, the time of the last change, and a second line with the state
/// word, a middle dot and the newest line. A tap opens the task's thread.
///
/// A note is the owner's own: the add field makes one (no work starts), its ring finishes it, and a
/// swipe deletes it, each with an inline Undo. Nothing here starts, approves, pushes or answers a
/// job, and no job text is sent to any verb.
struct TasksView: View {
    @Environment(ChatProfiles.self) private var profiles
    @Environment(AppStore.self) private var store
    @Environment(AssistantLink.self) private var assistant
    @Environment(ChatList.self) private var chats
    @AppStorage(SettingsKey.assistantUser) private var user = "agent"
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var jobs: [Assistant.Job] = []
    @State private var notes: [Assistant.Task] = []
    @State private var loaded = false
    @State private var error: String?
    @State private var scope = TaskScope.today
    /// The group filter: nil is every group, "" is "Your tasks", else a repo.
    @State private var groupFilter: String?
    @State private var searching = false
    @State private var query = ""
    @FocusState private var searchFocused: Bool
    @State private var collapsed: Set<String> = []
    /// The shell's box: on this tab a send adds a task here (owner, 2026-12-11).
    @Environment(ChatOutbox.self) private var outbox
    @State private var adding: [PendingNote] = []
    /// Notes finished in the last 8 seconds: their row shows Undo.
    @State private var justFinished: Set<Int> = []
    /// Notes the owner deleted in the last 8 seconds: their row shows Undo, and the delete is
    /// sent when the time is up.
    @State private var deleting: Set<Int> = []
    @State private var thread: TaskThreadTarget?

    /// A note on its way to the mini, drawn at once.
    struct PendingNote: Identifiable, Equatable {
        var id = UUID()
        var title: String
        var failed = false
    }

    static let undoSeconds = 8

    /// Bumped when a seen record changes, so the list reads it again (item 137).
    @State private var seenTick = 0
    /// The Done group starts closed each time the tab opens (item 137).
    @State private var doneOpen = false

    private var items: [TaskItem] {
        _ = seenTick
        let mac = store.activeMac?.id
        return jobs.compactMap { TaskItem(job: $0)?.seen(mac: mac) } + notes.map(TaskItem.init(note:))
    }

    private var shown: [TaskItem] {
        let now = Date.now
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return items.filter { item in
            guard scope.includes(item, now: now) || justFinished.contains(item.noteID ?? -1)
                    || deleting.contains(item.noteID ?? -1) else { return false }
            if let groupFilter, (item.repo ?? "") != groupFilter { return false }
            if !text.isEmpty, !item.title.localizedCaseInsensitiveContains(text) { return false }
            return true
        }
    }

    private var repos: [String] {
        Array(Set(items.compactMap(\.repo))).sorted()
    }

    var body: some View {
        List {
            header.plainRow()
            controls.plainRow()
            if searching { searchField.plainRow() }
            if let error { Notice.failure(error).plainRow() }
            content
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .environment(\.defaultMinListRowHeight, 0)
        .refreshable { await load() }
        .task { await load() }
        .onChange(of: outbox.taskDraft) { _, text in
            guard let text else { return }
            outbox.taskDraft = nil
            add(text)
        }
        // Item 130: a project in the drawer shows its tasks, all of them, not only today's.
        .onChange(of: chats.tasksGroup, initial: true) { _, request in
            guard let request else { return }
            groupFilter = request.repo
            if request.repo != nil { scope = .all }
            chats.tasksGroup = nil
        }
        .onChange(of: thread) { seenTick += 1 }
        .fullScreenCover(item: $thread) { target in
            TaskThreadView(target: target, onFinish: target.item.isNote ? { id, done in await setDone(id, done) } : nil)
        }
    }

    // MARK: Parts

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.m) {
            Text("Tasks")
                .font(.appLargeTitle.weight(.bold))
                .foregroundStyle(Theme.textPrimary)
                .accessibilityAddTraits(.isHeader)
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
        }
    }

    /// Today and All, and the group filter.
    private var controls: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.Space.m) {
                segments
                Spacer(minLength: 0)
                groupMenu
            }
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                segments
                groupMenu
            }
        }
    }

    private var segments: some View {
        HStack(spacing: Theme.Space.xs) {
            ForEach(TaskScope.allCases) { item in
                Button {
                    withAnimation(Theme.Motion.quick) { scope = item }
                } label: {
                    Text(item.title)
                        .font(.appSubheadline.weight(.semibold))
                        .foregroundStyle(scope == item ? Theme.textPrimary : Theme.textSecondary)
                        .padding(.horizontal, Theme.Space.l)
                        .frame(minHeight: 36)
                        .background {
                            if scope == item { Capsule().fill(Theme.surfaceRaised) }
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(scope == item ? .isSelected : [])
            }
        }
        .sensoryFeedback(.selection, trigger: scope)
    }

    private var groupMenu: some View {
        Menu {
            Picker("Group", selection: $groupFilter) {
                Text("All projects").tag(String?.none)
                ForEach(repos, id: \.self) { repo in
                    Text(repo).tag(String?.some(repo))
                }
                Text(TaskGroup.ownName).tag(String?.some(""))
            }
        } label: {
            HStack(spacing: Theme.Space.xs) {
                Text(groupFilter.map { $0.isEmpty ? TaskGroup.ownName : $0 } ?? "All projects")
                    .lineLimit(1)
                    .truncationMode(.middle)
                Image(systemName: "chevron.down")
                    .font(.appCaption.weight(.semibold))
            }
            .font(.appSubheadline.weight(.medium))
            .foregroundStyle(Theme.textSecondary)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Show tasks of")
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
        #if DEBUG
        let sample = TaskSamples.any
        #else
        let sample = false
        #endif
        if !loaded {
            SkeletonRows(count: 4).plainRow()
        } else if store.activeMac == nil && !sample {
            CalmState(.offline("Add your Mac in Settings to see your tasks.", nil)).plainRow()
        } else if shown.isEmpty && adding.isEmpty {
            CalmState(.empty(emptyLine, nil)).plainRow()
        } else {
            ForEach(TaskGroup.make(shown)) { group in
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

    private var emptyLine: String {
        if !query.trimmingCharacters(in: .whitespaces).isEmpty { return "No task has that in its title." }
        if items.isEmpty { return "No tasks yet. Add one below, or ask for work in the chat." }
        return scope == .today ? "Nothing for today. All has the rest." : "No tasks in this group."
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
        let id = item.noteID ?? -1
        if deleting.contains(id) {
            undoRow(item.title, word: "Deleted") { withAnimation { _ = deleting.remove(id) } }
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
            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                if let note = item.noteID {
                    Button(role: .destructive) { delete(note) } label: {
                        Label("Delete", systemImage: "trash")
                    }
                } else if item.look.state == .ready, let job = item.jobID {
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
                Text(verbatim: item.title)
                    .font(.appBody)
                    .foregroundStyle(item.look.state == .noteDone ? Theme.textTertiary : Theme.textPrimary)
                    .strikethrough(item.look.state == .noteDone, color: Theme.textTertiary)
                    .lineLimit(typeSize.isAccessibilitySize ? 5 : 2)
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
                    .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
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
        let word = item.look.word.map { Text(verbatim: $0).fontWeight(.medium).foregroundStyle(item.look.color) }
        let detail = item.detail.map { Text(verbatim: $0).foregroundStyle(Theme.textSecondary) }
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
            Color.clear.frame(width: 44, height: 20)
            Text(verbatim: title)
                .font(.appBody)
                .foregroundStyle(Theme.textTertiary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(word)
                .font(.appFootnote)
                .foregroundStyle(Theme.textTertiary)
            Button("Undo", action: undo)
                .font(.appFootnote.weight(.semibold))
                .foregroundStyle(Theme.accent)
                .buttonStyle(.plain)
                .frame(minHeight: 44)
        }
    }

    // MARK: Requests

    private func load() async {
        #if DEBUG
        if TaskSamples.any {
            jobs = TaskSamples.on ? TaskSamples.jobs : []
            notes = TaskSamples.on ? TaskSamples.notes : []
            if TaskSamples.allScope { scope = .all }
            for job in jobs where TaskSamples.keepsSeen && TaskSamples.seenJobs.contains(job.id) {
                TaskSeenStore.markSeen(mac: nil, job: job.id, updatedAt: job.updatedAt)
            }
            seenTick += 1
            if TaskSamples.doneShown {
                collapsed = Set(TaskGroup.make(items).filter { !$0.done }.map(\.id))
                doneOpen = true
            }
            loaded = true
            if TaskSamples.openThread, thread == nil, let item = jobs.compactMap(TaskItem.init(job:)).first(where: { $0.look.state == .needsInput }) {
                thread = TaskThreadTarget(item: item, newCount: 2)
            }
            return
        }
        #endif
        guard let mac = store.activeMac else {
            loaded = true
            return
        }
        // One after the other, over the one login. Jobs that came stay when the notes fail.
        do {
            let list = try await assistant.call(AssistantReply.Jobs.self, to: mac, user: user, "jobs").jobs
            jobs = list
            TaskSeenStore.observe(list, mac: mac.id)
            await archiveDone(mac)
            notes = try await assistant.call(AssistantReply.Tasks.self, to: mac, user: user, "tasks",
                                             payload: ["filter": "all"]).tasks
            error = nil
        } catch {
            self.error = describe(error, mac)
        }
        loaded = true
    }

    /// The swipe on a Ready for review line: the job counts as seen, so it is Done and leaves
    /// Today, with no thread opened.
    private func markDone(_ job: Int, updatedAt: String?) {
        TaskSeenStore.markSeen(mac: store.activeMac?.id, job: job, updatedAt: updatedAt)
        withAnimation(Theme.Motion.standard) { seenTick += 1 }
    }

    /// Archives on the mini, with the existing `job-archive` verb, each Done job the owner saw 7
    /// days ago or more. A failure stays quiet: the next load tries again.
    private func archiveDone(_ mac: Host) async {
        let due = TaskSeenStore.archiveDue(items, mac: mac.id)
        guard !due.isEmpty else { return }
        do {
            _ = try await assistant.call(AssistantReply.Empty.self, to: mac, user: user, "job-archive", due)
            jobs.removeAll { due.contains($0.id) }
            TaskSeenStore.forget(mac: mac.id, jobs: due)
        } catch {
            return
        }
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

    /// A swipe deletes a note: the row shows Undo for 8 seconds, then `task-del` is sent. Undo
    /// in that time sends nothing.
    private func delete(_ id: Int) {
        withAnimation { _ = deleting.insert(id) }
        Task {
            try? await Task.sleep(for: .seconds(Self.undoSeconds))
            guard deleting.contains(id) else { return }
            await sendDelete(id)
        }
    }

    private func sendDelete(_ id: Int) async {
        #if DEBUG
        if TaskSamples.any {
            withAnimation { notes.removeAll { $0.id == id }; _ = deleting.remove(id) }
            return
        }
        #endif
        guard let mac = store.activeMac else { withAnimation { _ = deleting.remove(id) }; return }
        do {
            _ = try await assistant.call(AssistantReply.Empty.self, to: mac, user: user, "task-del", [id])
            withAnimation { notes.removeAll { $0.id == id }; _ = deleting.remove(id) }
        } catch {
            withAnimation { _ = deleting.remove(id) }
            self.error = describe(error, mac)
        }
    }

    private func describe(_ error: Error, _ mac: Host) -> String {
        SSHSession.message(for: error, host: AssistantLink.host(for: mac, user: user))
    }
}

private extension View {
    /// A task row: the screen margin, generous height, a hairline between rows.
    func rowStyle() -> some View {
        listRowInsets(EdgeInsets(top: Theme.Space.m, leading: Theme.Space.xs, bottom: Theme.Space.m, trailing: Theme.Space.l))
            .listRowBackground(Color.clear)
            .listRowSeparatorTint(Theme.stroke)
            .alignmentGuide(.listRowSeparatorLeading) { _ in 44 + Theme.Space.m + Theme.Space.xs }
    }
}
