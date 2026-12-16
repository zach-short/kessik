import SwiftUI

#if !PREVIEW_CHECK
@main
struct KessikMac: App {
    @StateObject private var workspace = Workspace.configured()
    var body: some Scene {
        Window("Kessik", id: "workspace") {
            WorkflowDesk(store: workspace).frame(minWidth: 850, minHeight: 590)
                .onDisappear { workspace.cancel() }
        }
        .defaultSize(width: 1060, height: 728)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandMenu("Tools") {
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
    @FocusState private var focus: Field?
    @Environment(\.colorScheme) private var scheme
    private enum Field { case search, request }
    private var accent: Color {
        scheme == .dark ? Color(red: 1, green: 0.57, blue: 0.49) : Color(red: 0.71, green: 0.22, blue: 0.16)
    }

    var body: some View {
        VStack(spacing: 0) {
            if store.tooLarge {
                Label(PairError.tooLarge.localizedDescription, systemImage: "exclamationmark.triangle").padding()
            }
            if store.connecting {
                HStack {
                    ProgressView().controlSize(.small)
                    Text("Reading workflows from mini...")
                }.padding()
            }
            if let message = store.storageError {
                HStack {
                    Label(message, systemImage: "exclamationmark.triangle")
                    if store.conflict {
                        Button("Keep a copy and reload") { store.keepCopyAndReload() }
                    } else {
                        Button("Retry") { store.retryStorage() }
                    }
                }.padding()
            }
            HStack(spacing: 0) {
                sidebar.frame(width: 258).background(.primary.opacity(0.035))
                Divider()
                if let work = store.current {
                    VStack(spacing: 0) {
                        header(work)
                        Divider()
                        ScrollView {
                            editor(work).frame(maxWidth: 730, alignment: .leading)
                                .padding(.horizontal, 32).padding(.vertical, 26)
                                .frame(maxWidth: .infinity)
                        }.id(work.id)
                        footer(work)
                    }
                } else {
                    welcome
                }
            }.disabled(store.locked || store.openingTerminal)
        }
        .background(scheme == .dark ? Color(red: 0.079, green: 0.095, blue: 0.122) : Color(nsColor: .windowBackgroundColor))
        .tint(accent)
        .onChange(of: store.current?.id) { editingBrief = false }
        .onChange(of: store.current?.prompt) { editingBrief = false }
        .task { if store.paired && !store.connected { await store.connect() } }
        .sheet(isPresented: $activity) { MiniActivity(store: store) }
        .sheet(item: $store.review) { ticket in review(ticket) }
        .confirmationDialog("Remove this workflow and its saved text?", isPresented: $deleting, titleVisibility: .visible) {
            Button("Remove workflow", role: .destructive) { store.removeCurrent() }
        } message: { Text("The project and any open Terminal session will stay as they are.") }
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 18) {
            TideFrame(scene: .harbor, light: TideLight(hour: 18), time: 0)
                .frame(height: 180).clipShape(RoundedRectangle(cornerRadius: 18))
                .accessibilityHidden(true)
            Text("What would you like to change?").font(.system(size: 29, weight: .medium, design: .serif))
            Text(store.paired
                ? "Choose a project on this Mac. The mini saves your workflows and drafts a brief with its local model."
                : "Choose a project and write a request. Draft a brief on this Mac or review it for a coding agent.")
                .font(.system(size: 16)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Button("Choose project...") { choose() }.controlSize(.large).buttonStyle(.borderedProminent)
                .tint(Color(red: 0.73, green: 0.24, blue: 0.18))
            Label(store.paired
                ? "The mini receives the project path, checkout details, request, instructions and any file you attach over SSH."
                : "Kessik saves drafts on this Mac. You choose which text to share.", systemImage: "lock")
                .foregroundStyle(.secondary)
            if let notice = store.notice { Text(notice) }
        }.frame(maxWidth: 500).padding(32).frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var pairStatus: String {
        if store.connecting { return "Connecting to mini" }
        if !store.connected { return store.saving ? "Edits on this Mac" : "Mini unavailable" }
        if store.tooLarge { return "Edits on this Mac" }
        if store.saving { return "Saving to mini..." }
        return store.workflows.isEmpty ? "Mini connected" : "Saved on mini"
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Kessik").font(.system(size: 26, weight: .semibold, design: .serif))
                Spacer()
                Button { choose() } label: { Image(systemName: "folder.badge.plus") }
                    .help("Choose a project (Command-O)").accessibilityLabel("Choose a project")
                    .keyboardShortcut("o")
            }.padding(.horizontal, 6)
            if store.paired {
                HStack {
                    Label(pairStatus,
                          systemImage: "macmini").fontWeight(.medium)
                    Spacer()
                    Button { Task { await store.connect() } } label: { Image(systemName: "arrow.clockwise") }
                        .buttonStyle(.plain).disabled(store.saving || store.busy)
                        .accessibilityLabel("Reload workflows from mini").help("Reload workflows from mini")
                }.padding(.horizontal, 6)
                Button { activity = true } label: {
                    Label("Task activity", systemImage: "list.bullet.rectangle").frame(maxWidth: .infinity, minHeight: 25)
                }.keyboardShortcut("t", modifiers: [.command, .shift])
            }
            Button { reuse() } label: {
                Label("New workflow", systemImage: "plus").frame(maxWidth: .infinity, minHeight: 27)
            }.keyboardShortcut("n").help("Reuse this project, its instructions and destination with a blank request")
            HStack {
                Button { focus = .search } label: { Image(systemName: "magnifyingglass") }
                    .buttonStyle(.plain).accessibilityLabel("Find a workflow").keyboardShortcut("f")
                TextField("Find a workflow", text: $query).textFieldStyle(.plain).focused($focus, equals: .search)
                if !query.isEmpty {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).accessibilityLabel("Clear search")
                }
            }.padding(8).background(.background, in: RoundedRectangle(cornerRadius: 8))
            Text("Workflows").font(.headline).foregroundStyle(.secondary).padding(.leading, 6)
            if store.workflows.isEmpty {
                Text("Your saved requests will appear here.").foregroundStyle(.secondary).padding(.horizontal, 6)
            }
            List(selection: Binding(get: { store.current?.id }, set: { if let id = $0 { store.select(id) } })) {
                ForEach(store.workflows.filter {
                    query.isEmpty || ($0.project.path + " " + $0.request).localizedCaseInsensitiveContains(query)
                }) { work in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(work.title).font(.system(size: 14, weight: .medium)).lineLimit(2)
                        HStack {
                            Text(work.project.name).truncationMode(.middle)
                            Spacer()
                            Text(work.id == store.current?.id && store.busy ? "Drafting" : work.state)
                        }.font(.callout).foregroundStyle(.secondary).lineLimit(1)
                    }.padding(.vertical, 8).tag(work.id).help(work.project.path)
                }
            }.listStyle(.sidebar).scrollContentBackground(.hidden).padding(.horizontal, -10)
            if store.current != nil {
                TideFrame(scene: .harbor, light: TideLight(hour: 18), time: 0)
                    .frame(height: 105).clipShape(RoundedRectangle(cornerRadius: 12)).accessibilityHidden(true)
            }
        }.padding(.horizontal, 14).padding(.top, 32).padding(.bottom, 16)
    }

    private func header(_ work: Workflow) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "folder").font(.title2).foregroundStyle(accent)
            VStack(alignment: .leading, spacing: 3) {
                Text(work.project.name).font(.headline).lineLimit(1)
                Text(work.project.path).font(.system(.callout, design: .monospaced))
                    .lineLimit(1).truncationMode(.middle).textSelection(.enabled).help(work.project.path)
            }
            Spacer()
            Button("Change project...") { choose() }.help("Keep this workflow and open a blank one")
            Menu {
                Button("Remove workflow...", role: .destructive) { deleting = true }
            } label: { Image(systemName: "ellipsis.circle") }.menuIndicator(.hidden).fixedSize()
                .accessibilityLabel("Workflow options")
        }.padding(.horizontal, 24).frame(height: 74)
    }

    private func binding<Value>(_ work: Workflow, _ key: WritableKeyPath<Workflow, Value>) -> Binding<Value> {
        Binding(get: {
            guard let current = store.current, current.id == work.id else { return work[keyPath: key] }
            return current[keyPath: key]
        }, set: { value in store.edit(work.id) { $0[keyPath: key] = value } })
    }

    private func editor(_ work: Workflow) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("What needs to change?").font(.system(size: 26, weight: .medium, design: .serif))
            VStack(alignment: .leading, spacing: 12) {
                TextField("Describe the outcome and how to check it", text: binding(work, \.request), axis: .vertical)
                    .lineLimit(3...9).font(.system(size: 17)).textFieldStyle(.plain)
                    .focused($focus, equals: .request).accessibilityLabel("Request")
                Divider()
                TextField("Instructions to reuse in this project (optional)", text: binding(work, \.instructions), axis: .vertical)
                    .lineLimit(1...4).textFieldStyle(.plain).font(.system(size: 14)).accessibilityLabel("Project instructions")
                if let excerpt = work.excerpt {
                    HStack {
                        DisclosureGroup(excerpt.file) {
                            Text(excerpt.text).font(.system(.body, design: .monospaced)).textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        Button("Remove") { store.edit(work.id) { $0.excerpt = nil } }
                    }
                } else {
                    Button { attach(work) } label: { Label("Add a text file...", systemImage: "paperclip") }
                        .buttonStyle(.borderless)
                }
            }.padding(16).background(.background, in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(.primary.opacity(0.12)))
                .disabled(store.busy || work.terminalReview != nil)
            if work.terminalReview == nil {
                HStack {
                    if store.busy {
                        ProgressView().controlSize(.small)
                        Text(store.paired ? "Drafting on mini..." : "Drafting on this Mac...")
                        Button("Stop") { store.cancel() }.keyboardShortcut(.cancelAction)
                    } else {
                        Button(store.paired ? "Draft on mini" : (work.suggestion.isEmpty ? "Draft locally" : "Draft again")) { store.draft() }
                            .keyboardShortcut(.return, modifiers: .command)
                            .buttonStyle(.borderedProminent).controlSize(.large).disabled(!work.ready || store.tooLarge)
                            .tint(Color(red: 0.73, green: 0.24, blue: 0.18))
                        Text("Command-Return").font(.callout).foregroundStyle(.secondary)
                    }
                }
                Text(store.paired
                    ? "The mini saves edits and attachments over SSH. Draft on mini sends this text to its local model, which may log it."
                    : "Draft locally sends your request, instructions and any attached text to 127.0.0.1:8080. The server may log them.")
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if !work.suggestion.isEmpty || editingBrief {
                Divider()
                HStack {
                    Label(store.paired ? "Draft from mini" : "Local draft", systemImage: "text.alignleft").font(.headline).foregroundStyle(accent)
                    Spacer()
                    if work.destination != .local && work.terminalReview == nil {
                        Toggle("Include in handoff", isOn: binding(work, \.includeSuggestion)).disabled(store.busy)
                    }
                }
                if work.terminalReview == nil {
                    HStack {
                        Text("Check the draft for missing or invented details.").foregroundStyle(.secondary)
                        Spacer()
                        Button(editingBrief ? "Done" : "Edit draft") { editingBrief.toggle() }.disabled(store.busy)
                    }
                }
                if editingBrief && work.terminalReview == nil {
                    TextEditor(text: binding(work, \.suggestion)).font(.system(size: 16))
                        .frame(minHeight: 215).disabled(store.busy).accessibilityLabel("Local draft")
                } else {
                    Text(work.suggestion).font(.system(size: 16)).lineSpacing(4).textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func footer(_ work: Workflow) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider()
            if let notice = store.notice {
                Label(notice, systemImage: "info.circle").padding(.horizontal, 24).textSelection(.enabled)
            }
            if let date = work.terminalReview {
                Label("Check Terminal for the \(work.destination.rawValue) review requested at \(date.formatted()). Kessik cannot confirm a send or a result.",
                      systemImage: "terminal").padding(.horizontal, 24)
                Button(store.paired ? "Copy to a new paired draft" : "Copy to a new local draft") {
                    store.add(work.localCopy())
                    query = ""
                }.padding(.horizontal, 24)
            } else {
                HStack {
                    Picker("Destination", selection: binding(work, \.destination)) {
                        ForEach(Destination.allCases, id: \.self) { Text(store.paired && $0 == .local ? "Mini only" : $0.rawValue).tag($0) }
                    }.pickerStyle(.segmented).fixedSize().disabled(store.busy || work.localOverride)
                    Spacer()
                    if work.destination != .local {
                        Button("Review handoff...") { store.beginReview() }
                            .keyboardShortcut("k")
                            .disabled(!work.ready || store.busy || store.tooLarge)
                    }
                }.padding(.horizontal, 24)
                Label(work.localOverride ? "Remove the initial @agent to choose a coding agent." :
                        work.destination == .local ? "No coding agent receives this draft." :
                        "\(work.destination.rawValue) runs on this Mac only after you confirm in Terminal.",
                      systemImage: "lock").foregroundStyle(.secondary).padding(.horizontal, 24)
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
            Text("Type send in Terminal to start the agent in this folder. It can read project files and use your account. The prompt is visible in process arguments. Return alone cancels.")
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Cancel") { store.review = nil }.keyboardShortcut(.cancelAction)
                Button("Open Terminal review") { Task { await store.showTerminal(ticket) } }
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
            query = ""
            focus = .request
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
            query = ""
            focus = .request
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
