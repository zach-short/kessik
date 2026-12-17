import SwiftUI

/// One account-scoped coordinator for Tasks, its archive and session controls.
struct JobsView: View {
    @Environment(AppStore.self) private var store
    @AppStorage(SettingsKey.assistantUser) private var user = "agent"
    var archivedList = false

    var body: some View {
        JobsPage(archivedList: archivedList)
            .id(AssistantListAccount(store.activeMac, user))
    }
}

private struct JobsPage: View {
    @Environment(AppStore.self) private var store
    @Environment(MacLink.self) private var link
    @Environment(AssistantLink.self) private var assistant
    @Environment(DeskStore.self) private var sharedDesk: DeskStore?
    @State private var localDesk = DeskStore()
    @State private var openedDesk: DeskTaskSession?
    @AppStorage(SettingsKey.assistantUser) private var user = "agent"

    private var desk: DeskStore { sharedDesk ?? localDesk }
    private var isDeskHost: Bool { !archivedList && readHost?.isDesk == true }
    @State private var notes: [Assistant.Task] = []
    @State private var jobs: [Assistant.Job] = []
    @State private var loaded = false
    @State private var reading = false
    @State private var failure: String?
    @State private var source: AssistantListAccount?
    @State private var request = UUID()
    private var readHost: Host? {
        #if DEBUG && targetEnvironment(simulator) && KESSIK_HOME
        if let fixture = ListReadFixture.active { return fixture.host }
        #endif
        return store.activeMac
    }
    @State private var error: String?
    /// Item 193: the held job whose open was refused here; its words show at the top of the list.
    @State private var heldShown: Int?
    @State private var gitTick = 0
    @State private var launch: SessionLaunch?
    /// The job whose activity sheet is open. A job tap opens this, never the terminal (item 104).
    @State private var activity: JobActivityTarget?
    /// The terminal the sheet's link asked for; it opens once the sheet is gone.
    @State private var pendingLaunch: SessionLaunch?
    /// true: this screen lists Archived jobs.
    var archivedList = false
    @State private var editMode: EditMode = .inactive
    @State private var selection = Set<Int>()
    @State private var toast: String?
    @State private var undoIDs: [Int] = []
    @State private var startingTest = false
    #if DEBUG
    @State private var showingRecovery = false
    #endif

    private var selecting: Bool { editMode.isEditing }

    @ViewBuilder
    private var taskOptions: some View {
        if isDeskHost {
            Menu {
                Button("Full reload", systemImage: "arrow.clockwise") {
                    Task { await desk.refresh(host: readHost, link: link, full: true) }
                }
            } label: {
                Image(systemName: "ellipsis")
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Task options")
            .buttonStyle(.plain)
        } else {
            Menu {
                NavigationLink(value: ArchivedJobsRoute()) {
                    Label("Archived tasks", systemImage: "archivebox")
                }
                #if DEBUG
                Button("Preview job recovery", systemImage: "arrow.clockwise.icloud") { showingRecovery = true }
                #endif
                Button("Start a test job", systemImage: "play.circle") { startingTest = true }
            } label: {
                Image(systemName: "ellipsis")
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Task options")
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private var list: some View {
        if archivedList || selecting {
            archiveList
        } else if isDeskHost {
            TasksView(
                jobs: [],
                notes: .constant([]),
                deskTasks: desk.tasks,
                deskProjects: desk.projects,
                deskReadAt: desk.tasksReadAt,
                deskPendingNewTasks: desk.pendingNewTasks,
                deskUnreachableReason: desk.activeUnreachableReason,
                loaded: desk.loaded,
                reading: desk.reading,
                failure: desk.failure,
                reload: { await load(.retry) },
                select: { _ in },
                archive: { _ in },
                onOpenDesk: { task in
                    guard let host = readHost else { return }
                    openedDesk = desk.session(for: task, on: host, link: link)
                },
                onCreateDeskTask: { project, text, title in
                    guard let host = readHost else { return }
                    let write = await desk.createTask(on: host, link: link, project: project, text: text, title: title)
                    if case .accepted = write?.state {
                        await desk.refresh(host: host, link: link, full: false)
                    }
                },
                onQueueNewDeskTask: { project, text, title in
                    guard let host = readHost else { return }
                    desk.queueNewTaskForReconnect(on: host, project: project, text: text, title: title)
                },
                onQueueDeskWrite: { requestID in
                    desk.queuePendingNewTaskForReconnect(id: requestID)
                },
                onRetryDeskWrite: { requestID in
                    guard let host = readHost else { return }
                    let write = await desk.retryNewTask(id: requestID, on: host, link: link)
                    if case .accepted = write?.state {
                        await desk.refresh(host: host, link: link, full: false)
                    }
                },
                onCancelDeskWrite: { requestID in
                    desk.cancelSavedNewTask(id: requestID)
                },
                options: taskOptions
            )
            .toolbar(.hidden, for: .navigationBar)
        } else {
            TasksView(jobs: jobs, notes: $notes, loaded: loaded, reading: reading, failure: failure,
                      reload: { await load(.retry) }, select: startSelecting, archive: { id in
                          Task { await setArchived([id], true) }
                      }, options: taskOptions)
                .toolbar(.hidden, for: .navigationBar)
        }
    }

    private var archiveList: some View {
        // Selection is on only while selecting. A selectable list also drives navigation from
        // its rows, and with the archive link in it one tap pushed twice, so the
        // page could not go back.
        List(selection: selecting ? $selection : nil) {
            if let error { Notice.failure(error).plainRow() }
            if let held = shownHold {
                GitHoldNote(hold: held) { lookedAtGit(held.job) }.padding(.horizontal, Theme.Space.l).plainRow()
            }
            if failure != nil || (reading && !jobs.isEmpty) {
                ListReadStatus(name: archivedList ? "archived tasks" : "tasks", loaded: loaded,
                               reading: reading, failure: failure) {
                    Task { await load(.retry) }
                }.plainRow()
            } else if jobs.isEmpty {
                ListPlaceholder(loading: !loaded || reading, name: "archived tasks",
                                empty: .init(symbol: "archivebox", title: "No archived tasks.",
                                             detail: "Tasks you archive appear here. You can restore them to Tasks."))
                    .plainRow()
            }
            if !jobs.isEmpty {
                section(nil, jobs)
            }
        }
        .listStyle(.plain)
        .contentMargins(.bottom, selecting ? 0 : 2 * BottomBarMetrics.height + Theme.Space.l, for: .scrollContent)
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .environment(\.editMode, $editMode)
        .refreshable { await load(.refresh) }
    }

    var body: some View {
        list
        .modifier(ArchivedJobsDestination(enabled: !archivedList))
        .navigationTitle(selecting ? (selection.isEmpty ? "Select tasks" : "\(selection.count) selected")
                         : (archivedList ? "Archived tasks" : "Tasks"))
        .toolbar {
            // Select mode starts from a job's long-press menu (owner, 2026-12-11); Done ends it. The
            // item exists only in select mode: an empty item still took a row above the title.
            if selecting {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        withAnimation { editMode = .inactive; selection = [] }
                    }
                }
            }
            ToolbarItemGroup(placement: .bottomBar) {
                if selecting {
                    Button(selection.count == jobs.count ? "Select none" : "Select all") {
                        selection = selection.count == jobs.count ? [] : Set(jobs.map(\.id))
                    }
                    Spacer()
                    Button(archivedList ? "Restore" : "Archive") {
                        let ids = Array(selection)
                        withAnimation { editMode = .inactive; selection = [] }
                        Task { await setArchived(ids, !archivedList) }
                    }
                    .disabled(selection.isEmpty)
                }
            }
        }
        .toolbar(selecting ? .hidden : .automatic, for: .tabBar)
        // The chat box and the shell's tab bar step aside, so Select all and Archive are free.
        .preference(key: ShellBottomBarsHidden.self, value: selecting)
        .task { await load(.appear) }
        #if DEBUG
        .sheet(isPresented: $showingRecovery) { RecoveryPreview() }
        #endif
        .sheet(isPresented: $startingTest) {
            TestJobStartSheet(nextCard: (jobs.map(\.id).max() ?? 0) + 1) { Task { await load(.afterAction) } }
        }
        .sheet(item: $activity, onDismiss: {
            if let pendingLaunch { launch = pendingLaunch; self.pendingLaunch = nil }
        }) { target in
            JobActivitySheet(target: target) {
                pendingLaunch = target.terminal
                activity = nil
            }
        }
        .fullScreenCover(item: $launch, onDismiss: { Task { await load(.afterAction) } }) { launch in
            TerminalScreen(link: link, command: launch.command, title: launch.title, tmuxName: launch.tmuxName)
        }
        .fullScreenCover(item: $openedDesk, onDismiss: { Task { await load(.afterAction) } }) { session in
            DeskTaskView(session: session)
        }
        .overlay(alignment: .top) {
            if !archivedList, !selecting, let error {
                Button { self.error = nil } label: { Notice.failure(error) }
                    .accessibilityHint("Dismiss")
                    .padding()
                    .background(Theme.background)
            }
        }
        .overlay(alignment: .bottom) {
            if let toast {
                HStack(spacing: Theme.Space.m) {
                    Text(toast)
                        .font(.appSubheadline.weight(.medium))
                        .foregroundStyle(Theme.textPrimary)
                    if !undoIDs.isEmpty {
                        Button("Undo") { Task { await setArchived(undoIDs, archivedList, undo: true) } }
                            .font(.appSubheadline.weight(.semibold))
                            .foregroundStyle(.tint)
                            .frame(minHeight: 44)
                    }
                }
                .padding(.horizontal, Theme.Space.l)
                .padding(.vertical, undoIDs.isEmpty ? Theme.Space.m : 0)
                .background(.ultraThinMaterial, in: Capsule())
                .padding(.bottom, Theme.Space.l)
                .padding(.bottom, archivedList || selecting ? 0 : BottomBarMetrics.height + Theme.Space.s)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    @ViewBuilder
    private func section(_ title: String?, _ items: [Assistant.Job]) -> some View {
        Section {
            ForEach(items) { job in
                row(job)
                    .tag(job.id)
                    .contextMenu {
                        if !selecting {
                            Button("Select", systemImage: "checkmark.circle") { startSelecting(with: job.id) }
                            if archivedList {
                                Button("Restore", systemImage: "arrow.uturn.backward") {
                                    Task { await setArchived([job.id], false) }
                                }
                            } else {
                                Button("Archive", systemImage: "archivebox", role: .destructive) {
                                    Task { await setArchived([job.id], true) }
                                }
                            }
                        }
                    }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Theme.surface)
                    .listRowSeparatorTint(Theme.stroke)
                    // A full swipe archives at once, with no question; Undo and Archived jobs bring it back.
                    .swipeActions(edge: archivedList ? .leading : .trailing, allowsFullSwipe: true) {
                        if archivedList {
                            Button { Task { await setArchived([job.id], false) } } label: {
                                Label("Restore", systemImage: "arrow.uturn.backward")
                            }
                            .tint(Theme.online)
                        } else {
                            Button(role: .destructive) { Task { await setArchived([job.id], true) } } label: {
                                Label("Archive", systemImage: "archivebox")
                            }
                        }
                    }
            }
        } header: {
            if !selecting, let title { SectionLabel(title) }
        }
    }

    /// Select mode, with the pressed job already selected.
    private func startSelecting(with id: Int) {
        withAnimation {
            editMode = .active
            selection = [id]
        }
    }

    /// In select mode a tap anywhere on a job selects it or clears it; it opens no sheet.
    private func tapped(_ job: Assistant.Job) {
        guard selecting else {
            // Item 193, review N1: an archived or listed job held by its git check opens nothing and says why.
            if let item = TaskItem(job: job), let held = gitHold(job), !GitHold.opens(item, hold: held) {
                error = GitHold.refused(held.job)
                heldShown = held.job
                return
            }
            activity = JobActivityTarget(job: job)
            return
        }
        if selection.contains(job.id) { selection.remove(job.id) } else { selection.insert(job.id) }
    }

    private func row(_ job: Assistant.Job) -> some View {
        Button {
            tapped(job)
        } label: {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
                    Text(job.repo)
                        .font(.appHeadline)
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: Theme.Space.s)
                    JobStatus(status: job.status, lastEvent: job.lastEvent)
                }
                Text(job.task)
                    .font(.appSubheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Theme.Space.s) {
                        chips(job)
                        Spacer(minLength: Theme.Space.s)
                        time(job)
                    }
                    VStack(alignment: .leading, spacing: Theme.Space.xs) {
                        chips(job)
                        time(job)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Theme.Space.l)
            .padding(.vertical, Theme.Space.m)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func chips(_ job: Assistant.Job) -> some View {
        Chip(text: "\(job.tier) · \(job.model)", icon: "cpu")
        Chip(text: job.session, icon: "terminal")
    }

    private func time(_ job: Assistant.Job) -> some View {
        Text(Assistant.shortTime(job.updatedAt))
            .font(.appCaption)
            .foregroundStyle(Theme.textTertiary)
    }

    /// Archives or restores jobs. The job's tmux session goes with it: archiving a job archives its
    /// session on the Mac (as Zach, over the Sessions login), and restoring the job restores that session
    /// when the archive still holds it. A session that is gone or not reachable leaves the job as it is.
    /// The refused job's hold, read again on each draw, so "I have looked" clears it.
    private var shownHold: GitHold? {
        _ = gitTick
        return jobs.first { $0.id == heldShown }.flatMap(gitHold)
    }

    private func lookedAtGit(_ id: Int) {
        guard let mac = store.activeMac, let job = jobs.first(where: { $0.id == id }) else { return }
        TaskRules(mac: mac, user: user).gitChecks.look(job)
        if error == GitHold.refused(id) || error == GitHold.refusedArchive(id) { error = nil }
        heldShown = nil
        gitTick += 1
    }

    /// Item 193: the git check's hold on a job in this list.
    private func gitHold(_ job: Assistant.Job) -> GitHold? {
        guard let mac = store.activeMac else { return nil }
        return GitHold.of(job, checks: TaskRules(mac: mac, user: user).gitChecks, reach: JobGitCheck.reach(
            mac: mac, chatMac: nil, linkHost: link.host, connected: link.state == .connected))
    }

    private func setArchived(_ ids: [Int], _ on: Bool, undo: Bool = false) async {
        guard let mac = store.activeMac, !ids.isEmpty else { return }
        // Item 193, review N1: a selection with a held job archives nothing, so the held job keeps its warning.
        if on, let held = jobs.filter({ ids.contains($0.id) }).compactMap(gitHold).first,
           !GitHold.archives(held.job, hold: held) {
            error = GitHold.refusedArchive(held.job)
            heldShown = held.job
            return
        }
        error = nil
        let moved = jobs.filter { ids.contains($0.id) }
        withAnimation { jobs.removeAll { ids.contains($0.id) }; toast = nil }
        undoIDs = []
        do {
            _ = try await assistant.call(AssistantReply.Empty.self, to: mac, user: user, on ? "job-archive" : "job-restore", ids)
        } catch {
            self.error = SSHSession.message(for: error, host: AssistantLink.host(for: mac, user: user))
            await load(.afterAction)
            return
        }
        // The jobs whose session started again. Only these count as a restore for the toast (item 143).
        var started: [Int] = []
        var refused: [String] = []
        if (try? await link.ensureConnected()) == nil {
            if !on { refused.append("the Mac did not answer over the Sessions login") }
        } else {
            if on {
                for job in moved { _ = try? await link.run(Tmux.archiveCommand(job.session)) }
            } else {
                let archived = Tmux.parseArchived((try? await link.run(Tmux.listArchivedCommand)) ?? "")
                // The job check needs the Mac's current repo list, so a folder that is gone refuses the restore.
                if moved.contains(where: { job in archived.contains { $0.name == job.session } }),
                   let output = try? await link.run(JobStart.reposCommand), let parsed = JobStart.parseRepos(output) {
                    assistant.macHome = parsed.home
                }
                for job in moved {
                    guard let saved = archived.first(where: { $0.name == job.session }) else {
                        refused.append("\(job.session): no saved session on the Mac")
                        continue
                    }
                    // A job restores with its job settings, never bare (item 142). A refused one stays archived on the Mac.
                    let arguments: [String]
                    do {
                        arguments = try JobStart.restoreArguments(for: job, saved: saved, home: assistant.macHome ?? "")
                    } catch {
                        refused.append("\(job.session): \((error as? JobStart.Rejected)?.reason ?? error.localizedDescription)")
                        continue
                    }
                    let out = (try? await link.run(Tmux.startDetachedCommand(name: saved.name, path: saved.path, claudeArguments: arguments))) ?? ""
                    let outcome = JobRestoreOutcome(Tmux.parseStart(out), session: job.session)
                    if outcome.started {
                        _ = try? await link.run(Tmux.forgetArchivedCommand(saved))
                        started.append(job.id)
                    }
                    if let problem = outcome.problem { refused.append(problem) }
                }
            }
        }
        if !refused.isEmpty {
            self.error = "The session was not started again. " + refused.joined(separator: "; ") + "."
        }
        if undo { await load(.afterAction); return }
        // A restore toast only for sessions that started; the line above says what happened to the rest.
        guard let text = JobRestoreOutcome.toast(archived: on, ids: ids, started: started) else { return }
        undoIDs = ids  // Undo takes back the whole action, as the assistant restored every job record.
        show(text)
    }

    private func show(_ text: String) {
        withAnimation { toast = text }
        Task {
            try? await Task.sleep(for: .seconds(4))
            if toast == text { withAnimation { toast = nil }; undoIDs = [] }
        }
    }

    /// The 7-day archive after a list read. Only `JobsAutoArchive` decides whether it may run.
    private func archiveDone(_ mac: Host, cause: JobsReadCause, afterFailure: Bool) async {
        let archived = await JobsAutoArchive.run(cause: cause, afterFailure: afterFailure, jobs: jobs, mac: mac.id) { due in
            _ = try await assistant.call(AssistantReply.Empty.self, to: mac, user: user, "job-archive", due)
        }
        jobs.removeAll { archived.contains($0.id) }
    }

    private func load(_ cause: JobsReadCause) async {
        if isDeskHost {
            await desk.refresh(host: readHost, link: link, full: cause == .appear && !desk.loaded)
            return
        }
        #if DEBUG
        // Simulator screenshots, where no Mac answers (`-KessikSampleTasks`).
        if TaskSamples.any, !archivedList {
            jobs = TaskSamples.on ? TaskSamples.jobs : []
            notes = TaskSamples.on ? TaskSamples.notes : []
            loaded = true
            if TaskSamples.fixture?.selectsJobs == true, let first = jobs.first { startSelecting(with: first.id) }
            return
        }
        #endif
        let account = AssistantListAccount(readHost, user)
        if source != account {
            source = account
            loaded = false
            jobs = []
            notes = []
            selection = []; editMode = .inactive; activity = nil; undoIDs = []; toast = nil
            error = nil
        } else if reading {
            return
        }
        // A read that follows a failed one is a retry, whatever started it (item 186).
        let afterFailure = failure != nil
        let token = UUID()
        request = token
        failure = nil
        guard let mac = readHost else {
            reading = false
            failure = "Select a Mac in Settings to connect."
            return
        }
        reading = true
        defer { if request == token { reading = false } }
        do {
            let result = try await assistant.call(AssistantReply.Jobs.self, to: mac, user: user, archivedList ? "archived-jobs" : "jobs").jobs
            guard request == token, account == AssistantListAccount(readHost, user) else { return }
            var personal = notes
            var notesFailure: String?
            if !archivedList, store.activeMac != nil {
                do {
                    personal = try await assistant.call(AssistantReply.Tasks.self, to: mac, user: user, "tasks",
                                                        payload: ["filter": "all"]).tasks
                } catch {
                    notesFailure = SSHSession.message(for: error, host: AssistantLink.host(for: mac, user: user))
                }
            }
            guard request == token, account == AssistantListAccount(readHost, user), !Task.isCancelled else { return }
            jobs = result
            notes = personal
            loaded = true
            failure = notesFailure
            if !archivedList, store.activeMac != nil {
                TaskSeenStore.observe(result, mac: mac.id)
                await archiveDone(mac, cause: cause, afterFailure: afterFailure)
            }
            selection.formIntersection(result.map(\.id))
        } catch {
            guard request == token, account == AssistantListAccount(readHost, user) else { return }
            failure = SSHSession.message(for: error, host: AssistantLink.host(for: mac, user: user))
        }
        reading = false
        #if DEBUG && targetEnvironment(simulator) && KESSIK_HOME
        await ListReadFixture.active?.didLoad(archivedList ? "archived-jobs" : "jobs") { await load(.refresh) }
        #endif
    }
}


/// What started a Tasks list read (item 186).
enum JobsReadCause: CaseIterable {
    /// The page appears (`.task`): the ordinary load.
    case appear
    /// Try again or a recovery option on the read status line, or the Tasks page's own reload.
    case retry
    /// Pull to refresh on the archive list, or the list fixture's second read.
    case refresh
    /// A read after something else: a test job started, the terminal closed, a failed archive, an Undo.
    case afterAction
}

/// The one write a Tasks list read makes: the 7-day archive of Done jobs (item 137), with the existing
/// `job-archive` verb, for each Done job the owner saw 7 days ago or more. A failure stays quiet: a later
/// load tries again.
@MainActor
enum JobsAutoArchive {
    /// Whether a read may archive: only the page's appearance with no failed read before it (item 186).
    /// Every retry, refresh and reload only reads (owner, 2026-12-15: "Retry: Always read-only"); the
    /// archive waits for the next appearance.
    static func allowed(_ cause: JobsReadCause, afterFailure: Bool) -> Bool {
        cause == .appear && !afterFailure
    }

    /// Sends the due Done jobs through `send` when the read may write, and returns the ids archived.
    static func run(cause: JobsReadCause, afterFailure: Bool, jobs: [Assistant.Job], mac: UUID,
                    now: Date = .now, defaults: UserDefaults = .standard,
                    send: ([Int]) async throws -> Void) async -> [Int] {
        guard allowed(cause, afterFailure: afterFailure) else { return [] }
        let items = jobs.compactMap { TaskItem(job: $0)?.seen(mac: mac, defaults: defaults) }
        let due = TaskSeenStore.archiveDue(items, mac: mac, now: now, defaults: defaults)
        guard !due.isEmpty else { return [] }
        do {
            try await send(due)
        } catch {
            return []
        }
        TaskSeenStore.forget(mac: mac, jobs: due, defaults: defaults)
        return due
    }
}

/// The value that opens the archived jobs list, so the push goes into the stack's path.
struct ArchivedJobsRoute: Hashable {}

/// Registers the archived jobs page once, on the root jobs list only.
private struct ArchivedJobsDestination: ViewModifier {
    let enabled: Bool
    func body(content: Content) -> some View {
        if enabled {
            content.navigationDestination(for: ArchivedJobsRoute.self) { _ in JobsView(archivedList: true) }
        } else {
            content
        }
    }
}

/// What one `Tmux.parseStart` result means for a job restore (item 143). Only a session that started
/// counts: its archive entry is forgotten and the toast may show. A session that waits on the trust
/// question started too, as on the Sessions page. Every other result keeps the archive entry and says what happened, as the
/// Sessions page does. Pure, so a test drives it.
struct JobRestoreOutcome: Equatable {
    var started: Bool
    /// The line for the job's part of the error notice, or nil when there is nothing to say.
    var problem: String?

    init(started: Bool, problem: String?) {
        self.started = started
        self.problem = problem
    }

    init(_ result: Tmux.StartResult?, session: String) {
        switch result {
        case .started, .needsTrust:
            self.init(started: true, problem: nil)
        case .alreadyRunning:
            self.init(started: false, problem: "\(session): a session with this name is running already, so it stays archived")
        case .exitedAtOnce:
            self.init(started: false, problem: "\(session): Claude Code ended as soon as it started; the folder may be gone")
        case .noTmux:
            self.init(started: false, problem: "\(session): tmux was not found on the Mac")
        case nil:
            self.init(started: false, problem: "\(session): the Mac did not start it; the folder may not be a git repo any more")
        }
    }

    /// The toast after an archive or a restore. An archive names every job; a restore names only the
    /// jobs whose session started, and shows nothing when none did.
    static func toast(archived: Bool, ids: [Int], started: [Int]) -> String? {
        let shown = archived ? ids : started
        guard !shown.isEmpty else { return nil }
        return "\(shown.count == 1 ? "Job" : "\(shown.count) jobs") \(archived ? "archived" : "restored")"
    }
}
