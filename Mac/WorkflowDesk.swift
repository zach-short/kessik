import SwiftUI

#if !PREVIEW_CHECK
@main
struct KessikMac: App {
    @State private var dark = false
    @StateObject private var workspace = Workspace.configured()
    var body: some Scene {
        Window("Kessik", id: "workspace") {
            WorkflowDesk(store: workspace).frame(minWidth: 850, minHeight: 590)
                .preferredColorScheme(dark ? .dark : .light)
                .onDisappear { workspace.cancel() }
        }
        .defaultSize(width: 1120, height: 742)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandMenu("Tools") {
                Toggle("Dark workspace", isOn: $dark)
                Divider()
                OpenWindowSearch()
                OpenClickTest()
            }
        }
        Window("Find in a window", id: "window-search") { FindWindow() }
            .defaultSize(width: 920, height: 720)
            .defaultLaunchBehavior(.suppressed)
        Window("Kessik click test", id: "clicks") { ClickWindow() }
            .windowResizability(.contentSize)
            .defaultLaunchBehavior(.suppressed)
        MenuBarExtra("Kessik", systemImage: "viewfinder") { ToolsMenu() }
    }
}

struct ToolsMenu: View {
    @Environment(\.openWindow) private var openWindow
    var body: some View {
        Button("Open Kessik") {
            NSApp.activate(ignoringOtherApps: true)
            openWindow(id: "workspace")
        }
        OpenWindowSearch()
        OpenClickTest()
        Divider()
        Button("Quit Kessik") { NSApp.terminate(nil) }
    }
}
#endif

struct WorkflowDesk: View {
    @ObservedObject var store: Workspace
    @State private var query = ""
    @State private var deleting = false
    @State private var activity = false
    @State private var editingBrief = false
    @State private var details = false
    @State private var sharing = false
    @State private var checking: Workflow?
    @State private var folded = Set<Project>()
    @State var asking: UUID?
    @State private var openQuestions = Set<UUID>()
    @State var overview = false
    @FocusState private var focus: Field?
    private enum Field { case search, request }
    @Environment(\.colorScheme) private var scheme
    private var palette: DeskColors { DeskColors(dark: scheme == .dark) }

    var body: some View {
        HStack(spacing: 0) {
            sidebar.frame(width: 234)
                .disabled(store.locked || store.openingTerminal)
            VStack(spacing: 0) {
                syncStatus
                if let warning = store.checkError {
                    Label(warning, systemImage: "exclamationmark.triangle").padding()
                }
                Group {
                    if let work = store.current {
                        header(work).id(work.id)
                        Divider()
                        if overview {
                            WorkSummary(store: store, select: select)
                        } else {
                            ScrollView {
                                editor(work).frame(maxWidth: 700, alignment: .leading)
                                    .padding(.horizontal, 34).padding(.vertical, 26)
                                    .frame(maxWidth: .infinity)
                            }.id(work.id)
                            footer(work).id(work.id)
                        }
                    } else if !store.locked {
                        welcome
                    } else {
                        Spacer()
                    }
                }.disabled(store.locked || store.openingTerminal)
            }.frame(minWidth: 616, maxWidth: .infinity, maxHeight: .infinity)
                .background(palette.paper)
                .foregroundStyle(palette.ink)
        }
        .tint(palette.accent)
        .onChange(of: store.current?.id) {
            focus = nil
            details = false
            sharing = false
            editingBrief = false
            if let id = store.current?.id, openQuestions.contains(id) {
                asking = id
            } else {
                asking = nil
                if store.current?.terminalReview == nil && !overview {
                    Task { @MainActor in
                        await Task.yield()
                        focus = .request
                    }
                }
            }
        }
        .onChange(of: store.current?.prompt) { editingBrief = false }
        .task { if store.paired && !store.connected && store.storageError == nil { await store.connect() } }
        .sheet(isPresented: $activity) { MiniActivity(store: store) }
        .sheet(item: $store.review) { ticket in review(ticket) }
        .sheet(item: $checking) { work in CheckEditor(store: store, work: work) }
        .confirmationDialog("Remove this request and its saved text?", isPresented: $deleting, titleVisibility: .visible) {
            Button("Remove request", role: .destructive) { store.removeCurrent() }
        } message: { Text("The project and any open Terminal session will stay as they are.") }
    }

    @ViewBuilder private var syncStatus: some View {
        if store.tooLarge {
            Label(PairError.tooLarge.localizedDescription, systemImage: "exclamationmark.triangle").padding()
        }
        if overview, let notice = store.notice {
            Text(notice).textSelection(.enabled).padding()
        }
        if store.connecting || store.openingTerminal {
            HStack {
                ProgressView().controlSize(.small)
                Text(store.connecting ? "Reading workflows from mini..." : "Saving the review before opening Terminal...")
            }.padding()
        }
        if let message = store.storageError {
            HStack {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                Spacer()
                if store.conflict {
                    Button("Keep a copy and reload") { store.keepCopyAndReload() }
                } else {
                    Button("Retry") { store.retryStorage() }.keyboardShortcut("r")
                }
            }.padding().background(Color.orange.opacity(0.14))
        }
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("What should we change?").deskTitle()
            Text("Choose a project to start your first request. You can return to it from the sidebar.")
                .font(.system(size: 17)).fixedSize(horizontal: false, vertical: true)
            Button("Choose project...") { choose() }.controlSize(.large).buttonStyle(.borderedProminent)
                .tint(DeskColors.green)
            Divider()
            Label(store.paired
                ? "The mini saves the folder path, checkout details, edits and attached text over SSH. Terminal stays on this Mac."
                : "Kessik saves requests on this Mac. You can draft with a local model or review a brief for a coding agent.", systemImage: "lock")
                .foregroundStyle(palette.muted).fixedSize(horizontal: false, vertical: true)
            if let notice = store.notice { Text(notice) }
        }.frame(maxWidth: 480).padding(32).frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var pairStatus: String {
        if !store.paired { return store.storageError == nil ? "This Mac" : "Save unavailable" }
        if store.connecting { return "Reading mini" }
        if store.conflict { return "Save conflict" }
        if !store.connected { return "Mini unavailable" }
        if store.tooLarge { return "Edits on this Mac" }
        if store.saving { return "Saving to mini..." }
        return store.workflows.isEmpty ? "Mini library" : "Saved on mini"
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "sun.max").font(.system(size: 25, weight: .medium))
                    .foregroundStyle(DeskColors.sun).accessibilityHidden(true)
                Text("Kessik").font(.custom("Georgia", size: 26))
                Spacer()
                Button { choose() } label: { Image(systemName: "folder.badge.plus").frame(width: 30, height: 32) }
                    .help("Choose a project (Command-O)").accessibilityLabel("Choose a project")
                    .keyboardShortcut("o")
            }.padding(.horizontal, 10).padding(.top, 30).padding(.bottom, 16)
            Button { reuse() } label: {
                nav("New request", "square.and.pencil", "⌘N")
            }.keyboardShortcut("n").help("Start with this project's instructions and destination")
                .background(.white.opacity(!overview && store.current?.ready != true ? 0.13 : 0), in: RoundedRectangle(cornerRadius: 8))
            Button {
                overview.toggle()
                if overview { asking = nil }
                else if let id = store.current?.id, openQuestions.contains(id) { asking = id }
                focus = nil
            } label: {
                nav("All work", "tray", String(store.workflows.count))
            }.keyboardShortcut("1").disabled(store.current == nil)
                .background(.white.opacity(overview ? 0.13 : 0), in: RoundedRectangle(cornerRadius: 8))
            HStack(spacing: 9) {
                Button { focus = .search } label: { Image(systemName: "magnifyingglass").frame(width: 18) }
                    .accessibilityLabel("Find a request").keyboardShortcut("f")
                TextField("", text: $query, prompt: Text("Find").foregroundColor(.white.opacity(0.86)))
                    .textFieldStyle(.plain).focused($focus, equals: .search).accessibilityLabel("Find a request")
                    .onSubmit {
                        let matches = store.groups(matching: query).flatMap(\.requests)
                        if matches.count == 1, let work = matches.first { select(work.id) }
                    }
                    .onExitCommand { query = ""; focus = nil }
                if !query.isEmpty {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }.accessibilityLabel("Clear search")
                } else {
                    Text("⌘F").font(.caption).foregroundStyle(.white.opacity(0.72))
                }
            }.padding(.horizontal, 11).frame(height: 35)
                .background(.white.opacity(focus == .search ? 0.12 : 0), in: RoundedRectangle(cornerRadius: 8))
            Divider().padding(.vertical, 12)
            Text("PROJECTS").font(.system(size: 10, weight: .semibold)).tracking(1.6)
                .foregroundStyle(.white.opacity(0.7)).padding(.horizontal, 12).padding(.bottom, 8)
            projectList
            Spacer().frame(height: store.paired ? 110 : 146)
            if store.paired {
                Button { activity = true } label: { nav("Task activity", "list.bullet.rectangle", "⇧⌘T") }
                    .keyboardShortcut("t", modifiers: [.command, .shift])
                    .background(DeskColors.forest.opacity(0.65), in: RoundedRectangle(cornerRadius: 8))
            }
            HStack {
                Label(pairStatus, systemImage: store.paired ? "macmini" : "laptopcomputer")
                    .font(.system(size: 13, weight: .medium))
                Spacer()
                if store.paired {
                    Button { Task { await store.connect() } } label: { Image(systemName: "arrow.clockwise") }
                        .disabled(store.saving || store.busy)
                        .accessibilityLabel("Reload workflows from mini").help("Reload workflows from mini")
                }
                Menu {
                    Text("Reach is not connected.")
                    Text("Reach has no desktop access.")
                } label: { Image(systemName: "rectangle.dashed.badge.record") }
                    .menuIndicator(.hidden).fixedSize().help("Reach is not connected")
                    .accessibilityLabel("Reach, not connected")
            }.padding(.horizontal, 10).frame(height: 42)
        }.padding(.horizontal, 11).padding(.bottom, 6)
            .background(alignment: .bottom) { CoastView() }
            .background(DeskColors.forest.ignoresSafeArea())
            .foregroundStyle(.white).buttonStyle(.plain).environment(\.colorScheme, .dark)
    }

    private func nav(_ title: String, _ icon: String, _ hint: String) -> some View {
        HStack(spacing: 9) {
            Image(systemName: icon).frame(width: 18)
            Text(title).font(.system(size: 14, weight: .medium))
            Spacer()
            Text(hint).font(.caption).foregroundStyle(.white.opacity(0.74))
        }.padding(.horizontal, 11).frame(height: 36).contentShape(Rectangle())
    }

    private var projectList: some View {
        let groups = store.groups(matching: query)
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 3) {
                    if groups.isEmpty && !query.isEmpty {
                        Text("No matching requests").padding(10)
                    }
                    ForEach(groups) { group in
                        let open = !folded.contains(group.id) || !query.isEmpty
                        Button {
                            if open { folded.insert(group.id) } else { folded.remove(group.id) }
                        } label: {
                            HStack(spacing: 9) {
                                Image(systemName: "folder").frame(width: 18)
                                Text(group.label).font(.system(size: 14, weight: .medium)).lineLimit(2).truncationMode(.middle)
                                Spacer()
                                Image(systemName: open ? "chevron.down" : "chevron.right").font(.caption2)
                            }.padding(.horizontal, 11).frame(minHeight: 34).contentShape(Rectangle())
                        }.disabled(!query.isEmpty).help(group.id.path).accessibilityValue(open ? "Expanded" : "Collapsed")
                        if open {
                            ForEach(group.requests) { work in
                                let selected = !overview && work.id == store.current?.id
                                Button { select(work.id) } label: {
                                    HStack(spacing: 8) {
                                        StageMark(stage: store.stage(work), sidebar: true)
                                        Text(work.title).lineLimit(1).font(.system(size: 13))
                                        Spacer(minLength: 0)
                                        if store.failure(work) != nil {
                                            Text("Failed").foregroundStyle(Color(red: 1, green: 0.7, blue: 0.6)).font(.caption)
                                        } else if group.requests.contains(where: { $0.id != work.id && $0.title == work.title }) {
                                            Text(work.reference).font(.caption2.monospaced())
                                        }
                                    }.padding(.leading, 22).padding(.trailing, 8).frame(height: 30)
                                        .background(.white.opacity(selected ? 0.15 : 0), in: RoundedRectangle(cornerRadius: 7))
                                        .contentShape(Rectangle())
                                }.id(work.id).help(work.project.path + "\n" + work.title + " · " + work.reference)
                                    .accessibilityLabel("\(group.label), \(work.title), \(work.reference), \(store.stage(work).rawValue)")
                                    .accessibilityAddTraits(selected ? .isSelected : [])
                            }
                        }
                    }
                }.padding(.bottom, 8)
            }.task(id: store.current?.id) {
                await Task.yield()
                if let id = store.current?.id { proxy.scrollTo(id) }
            }
        }
    }

    private func select(_ id: UUID) {
        store.select(id)
        overview = false
        query = ""
        asking = openQuestions.contains(id) ? id : nil
        if let project = store.current?.project { folded.remove(project) }
        focus = asking == nil && store.current?.terminalReview == nil ? .request : nil
    }

    private func header(_ work: Workflow) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "folder").font(.title3).foregroundStyle(palette.accent)
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(work.project.name).font(.headline).lineLimit(1).truncationMode(.middle)
                    if let branch = work.project.branch {
                        Label(branch, systemImage: "arrow.triangle.branch").lineLimit(1).foregroundStyle(palette.muted).help("Branch when you chose this folder")
                    }
                    Text("·  \(work.reference)").font(.caption.monospaced()).foregroundStyle(palette.muted)
                }
                Text(work.project.path).font(.system(.callout, design: .monospaced)).foregroundStyle(palette.muted)
                    .lineLimit(1).truncationMode(.middle).textSelection(.enabled).help(work.project.path)
            }
            Spacer()
            if overview {
                Button("Back to request") { select(work.id) }
            } else {
                Button { if let current = store.current { ask(current) } } label: { Label("Ask", systemImage: "questionmark.bubble") }
                    .keyboardShortcut("/").help("Ask on this Mac (Command-/)")
                Menu {
                    Button("Choose project...") { choose() }
                    Button("Focus request") { focus = .request }.keyboardShortcut("l").disabled(work.terminalReview != nil)
                    Button("Remove request...", role: .destructive) { deleting = true }
                } label: { Image(systemName: "ellipsis.circle") }.menuIndicator(.hidden).fixedSize()
                    .accessibilityLabel("Request options")
            }
        }.padding(.horizontal, 24).frame(height: 68)
    }

    private func ask(_ work: Workflow) {
        if asking == nil {
            openQuestions.insert(work.id)
            asking = work.id
        } else {
            openQuestions.remove(work.id)
            asking = nil
        }
        focus = asking == nil && work.terminalReview == nil ? .request : nil
    }

    private func binding<Value>(_ work: Workflow, _ key: WritableKeyPath<Workflow, Value>) -> Binding<Value> {
        Binding(get: {
            guard let current = store.current, current.id == work.id else { return work[keyPath: key] }
            return current[keyPath: key]
        }, set: { value in store.edit(work.id) { $0[keyPath: key] = value } })
    }

    private func editor(_ work: Workflow) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            if let date = work.terminalReview {
                terminal(work, date)
            } else {
                Text(work.ready ? "Your request" : "What should we change?").deskTitle()
                VStack(alignment: .leading, spacing: 10) {
                    TextField("Describe the outcome and how to check it", text: binding(work, \.request), axis: .vertical)
                        .lineLimit(3...9).font(.system(size: 17)).textFieldStyle(.plain)
                        .focused($focus, equals: .request).accessibilityLabel("Request")
                    HStack {
                        if let excerpt = work.excerpt {
                            DisclosureGroup(excerpt.file) {
                                Text(excerpt.text).font(.system(.body, design: .monospaced)).textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            Button("Remove") { store.edit(work.id) { $0.excerpt = nil } }
                        } else {
                            Button { attach(work) } label: { Label("Add a text file...", systemImage: "paperclip") }.keyboardShortcut("a", modifiers: [.command, .shift])
                                .buttonStyle(.borderless)
                            Spacer()
                            Label(store.paired ? "Edits go to mini" : "Local draft", systemImage: "lock")
                                .foregroundStyle(palette.muted)
                        }
                    }
                }.padding(18).background(palette.surface, in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(focus == .request ? palette.accent : palette.muted.opacity(0.3)))
                    .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
                    .disabled(store.busy)
                VStack(alignment: .leading, spacing: 12) {
                    DisclosureGroup(isExpanded: $details) {
                        VStack(alignment: .leading, spacing: 12) {
                            TextField("Instructions to reuse with New request", text: binding(work, \.instructions), axis: .vertical)
                                .lineLimit(2...6).textFieldStyle(.roundedBorder).accessibilityLabel("Project instructions")
                            Picker("Destination", selection: binding(work, \.destination)) {
                                ForEach(Destination.allCases, id: \.self) {
                                    Text(store.paired && $0 == .local ? "Mini only" : $0.rawValue).tag($0)
                                }
                            }.pickerStyle(.segmented).disabled(work.localOverride)
                            if work.localOverride { Text("Remove the initial @agent to choose a coding agent.") }
                            Text("New request reuses these instructions and this destination in the same checkout.").foregroundStyle(palette.muted)
                        }.padding(.vertical, 10).disabled(store.busy)
                    } label: {
                        Button { details.toggle() } label: {
                            Label("Workflow", systemImage: "slider.horizontal.3").font(.headline)
                        }.buttonStyle(.plain).keyboardShortcut("i").help("Workflow settings (Command-I)")
                        Text(work.recipient(paired: store.paired) + "  ·  " + (work.instructions.isEmpty ? "No instructions" : work.instructions))
                            .lineLimit(1).foregroundStyle(palette.muted)
                    }
                    Divider()
                    DisclosureGroup(isExpanded: $sharing) {
                        Text(store.sharing(work)).fixedSize(horizontal: false, vertical: true).lineSpacing(3)
                            .textSelection(.enabled).padding(.vertical, 8)
                    } label: {
                        Button { sharing.toggle() } label: {
                            Label("Sharing", systemImage: "lock").font(.headline)
                        }.buttonStyle(.plain).keyboardShortcut("s", modifiers: [.command, .shift])
                            .help("Sharing details (Shift-Command-S)")
                        Text(store.paired ? "Mini saves edits and attached text over SSH" : "Saved on this Mac")
                            .foregroundStyle(palette.muted)
                    }
                }.font(.system(size: 14))
                if !work.suggestion.isEmpty || editingBrief { suggestion(work) }
            }
        }
    }

    private func suggestion(_ work: Workflow) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider()
            HStack {
                Label(store.paired ? "Draft from mini" : "Local draft", systemImage: "text.alignleft")
                    .font(.headline).foregroundStyle(palette.accent)
                Spacer()
                if work.destination != .local && work.terminalReview == nil {
                    Toggle("Include in handoff", isOn: binding(work, \.includeSuggestion)).disabled(store.busy || work.suggestion.isEmpty)
                }
                if work.terminalReview == nil {
                    Button(editingBrief ? "Done" : "Edit draft") { editingBrief.toggle() }.disabled(store.busy)
                }
            }
            if editingBrief && work.terminalReview == nil {
                TextEditor(text: binding(work, \.suggestion)).font(.system(size: 16))
                    .frame(minHeight: 190).disabled(store.busy).accessibilityLabel("Edit suggestion")
            } else {
                Text(work.suggestion).font(.system(size: 16)).lineSpacing(4).textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("Check for missing or invented details.").foregroundStyle(palette.muted)
        }
    }

    private func terminal(_ work: Workflow, _ date: Date) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(store.stage(work).rawValue, systemImage: store.failure(work) == nil ? "terminal" : "xmark.octagon")
                .font(.headline).foregroundStyle(store.failure(work) == nil ? palette.accent : palette.failure)
            Text(work.title).deskTitle()
            if let note = store.failure(work) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Failed check  ·  Your record on this Mac").font(.headline).foregroundStyle(palette.failure)
                    Text("Expected  \(note.expected)")
                    Text("Observed  \(note.observed)").fontWeight(.medium)
                    if !note.report.isEmpty { Text("Worker report you entered  ·  \(note.report)") }
                    Text(note.date.formatted()).foregroundStyle(palette.muted)
                }.textSelection(.enabled).padding(16).frame(maxWidth: .infinity, alignment: .leading)
                    .background(palette.failure.opacity(0.09), in: RoundedRectangle(cornerRadius: 12))
            }
            Text(store.nextStep(work)).font(.system(size: 16))
            Text("Terminal review requested for \(work.destination.rawValue) on this Mac at \(date.formatted()). Kessik has no delivery receipt.")
                .foregroundStyle(palette.muted)
            Button(store.failure(work) == nil ? "Record a failed check..." : "Update check...") { checking = work }
                .disabled(store.checkError != nil)
            DisclosureGroup("Reviewed brief") {
                Text(work.brief).textSelection(.enabled).padding(.vertical, 8)
            }
        }
    }

    private func footer(_ work: Workflow) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider()
            if let notice = store.notice {
                Label(notice, systemImage: "info.circle").padding(.horizontal, 24).textSelection(.enabled)
            }
            if let id = asking, let target = store.workflows.first(where: { $0.id == id }) {
                WorkQuestion(store: store, target: target, choose: { asking = $0 },
                             close: { ask(work) }).id(target.id)
                    .padding(.horizontal, 24)
            } else if work.terminalReview != nil {
                Button(store.paired ? "Copy to a new paired draft" : "Copy to a new local draft") {
                    store.add(work.localCopy())
                    if let id = store.current?.id { select(id) }
                }.padding(.horizontal, 24)
            } else {
                Text(store.paired
                     ? "Draft sends the request, instructions and attached text to the mini model. It may log them."
                     : "Draft sends the request, instructions and attached text to 127.0.0.1:8080. It may log them.")
                    .foregroundStyle(palette.muted).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 24)
                HStack(spacing: 12) {
                    if store.busy {
                        ProgressView().controlSize(.small)
                        Text(store.paired ? "Drafting on mini..." : "Drafting on this Mac...")
                        Spacer()
                        Button("Stop") { store.cancel() }.keyboardShortcut(.cancelAction)
                    } else {
                        if work.destination == .local {
                            Label("No coding agent receives this draft.", systemImage: "lock").foregroundStyle(palette.muted)
                            Spacer()
                        }
                        Button(store.paired ? "Draft on mini" : "Draft locally") { store.draft() }
                            .keyboardShortcut(.return, modifiers: .command)
                            .buttonStyle(.borderedProminent).controlSize(.large).disabled(!work.ready || store.tooLarge)
                            .tint(DeskColors.green)
                        if work.destination != .local {
                            Spacer()
                            Text("In Terminal, type \"send\" to start.").foregroundStyle(palette.muted)
                                .fixedSize(horizontal: false, vertical: true)
                            Button("Review for \(work.destination.rawValue)...") { store.beginReview() }
                                .keyboardShortcut("k").disabled(!work.ready || store.tooLarge).fixedSize()
                        }
                    }
                }.padding(.horizontal, 24)
            }
        }.padding(.bottom, 18)
    }

    private func review(_ ticket: Handoff) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Review for \(ticket.workflow.destination.rawValue)").font(.title2.bold())
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    Text(ticket.workflow.project.path)
                    Text(ticket.executable).foregroundStyle(.secondary)
                }.font(.system(.callout, design: .monospaced)).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading).padding()
                Divider()
                Text(ticket.workflow.brief).textSelection(.enabled).font(.system(size: 15))
                    .frame(maxWidth: .infinity, alignment: .leading).padding()
            }.background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
            Text("Opening Terminal records a review. Type \"send\" there within five minutes to start the agent. Return alone cancels. The agent can read files and use your account and network. Other processes may see the prompt.")
                .fixedSize(horizontal: false, vertical: true)
            if let error = store.storageError { Text(error).foregroundStyle(palette.failure) }
            HStack {
                Spacer()
                Button("Cancel") { store.review = nil }.keyboardShortcut(.cancelAction)
                Button("Open Terminal review") { Task { await store.showTerminal(ticket) } }.disabled(store.locked)
                    .buttonStyle(.borderedProminent)
            }
        }.padding(24).frame(width: 610, height: 535)
            .background(Color(nsColor: .windowBackgroundColor))
    }

    private func reuse() {
        guard let work = store.current else { choose(); return }
        do {
            try work.project.check()
            store.add(work.fresh())
            if let id = store.current?.id { select(id) }
        } catch { store.notice = error.localizedDescription }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = "Choose project"
        panel.message = store.paired
            ? "The mini saves this folder path, checkout details, text and attachments over SSH. Project files stay here unless attached."
            : "Start a blank workflow. Existing requests stay with their projects."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            store.add(Workflow(project: try Project(url)))
            if let id = store.current?.id { select(id) }
        } catch { store.notice = error.localizedDescription }
    }

    private func attach(_ work: Workflow) {
        let panel = NSOpenPanel()
        panel.directoryURL = work.project.url
        panel.message = store.paired
            ? "Selecting a file saves its name and text on the mini immediately. Choose only text you want to share."
            : "Choose a project file to include in the request. Check its contents before sharing."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let excerpt = try Excerpt(url, project: work.project)
            store.edit(work.id) { $0.excerpt = excerpt }
        } catch { store.notice = error.localizedDescription }
    }
}
