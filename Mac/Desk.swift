import SwiftUI

#if !PREVIEW_CHECK
@main
struct KessikPreview: App {
    var body: some Scene {
        WindowGroup("Kessik") { Desk().frame(minWidth: 920, minHeight: 635) }
            .defaultSize(width: 1090, height: 738)
            .windowStyle(.hiddenTitleBar)
        Window("Find in a window", id: "window-search") { FindWindow() }
            .defaultSize(width: 920, height: 720)
            .defaultLaunchBehavior(.suppressed)
        Window("Kessik click test", id: "clicks") { ClickWindow() }
            .windowResizability(.contentSize)
            .defaultLaunchBehavior(.suppressed)
        MenuBarExtra("Kessik", systemImage: "viewfinder") {
            OpenWindowSearch()
            OpenClickTest()
            Divider()
            Button("Quit Kessik") { NSApp.terminate(nil) }
        }
    }
}

#endif
struct Desk: View {
    @State private var runs = PreviewRun.examples
    @State private var selected = 0
    @State private var newTask = false
    @State private var request = ""
    @State private var route = RunPlan.Route.managed
    @State private var builder = RunPlan.Builder.astra
    @State private var localOnly = false
    @State private var project = "Kessik"
    @State private var query = ""
    @State private var filter = false
    @FocusState private var typing: Bool
    private let coral = Color(red: 1, green: 0.55, blue: 0.46)
    private let base = Color(red: 0.079, green: 0.095, blue: 0.122)
    private var draft: RunPlan? {
        .draft(ownerText: request, route: route, builder: builder, localOnly: localOnly)
    }
    private var item: PreviewRun { runs[selected] }
    private var plan: RunPlan {
        newTask ? draft ?? RunPlan(request: "", route: route, builder: builder, localOnly: localOnly) : item.plan
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar.frame(width: 260).background(.black.opacity(0.18))
            Divider()
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Image(systemName: "square.stack.3d.up")
                    Text(newTask ? "New task" : item.project).fontWeight(.medium)
                    Spacer()
                    OpenWindowSearch()
                    OpenClickTest()
                }.padding(.horizontal, 26).frame(height: 60)
                Divider()
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        if newTask { editor } else { decision }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(32)
                }
                Divider()
                HStack {
                    Text("Sample workspace. Tasks stay in this window.")
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer()
                }.padding(20)
            }
            Divider()
            inspector.frame(width: 244).background(.white.opacity(0.016))
        }
        .tint(coral).background(base).preferredColorScheme(.dark)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 16) {
            TideFrame(scene: .harbor, light: TideLight(hour: 18), time: 0)
                .frame(height: 134)
                .overlay(alignment: .topLeading) {
                    Text("Kessik").font(.system(size: 25, weight: .semibold, design: .serif))
                        .foregroundStyle(.white).padding(15)
                }
                .clipShape(RoundedRectangle(cornerRadius: 15))
            Button {
                newTask = true
                project = item.project
                localOnly = item.plan.localOnly
                typing = true
            } label: {
                Label("New task", systemImage: "plus").frame(maxWidth: .infinity, minHeight: 26)
            }
            .buttonStyle(.bordered).keyboardShortcut("n", modifiers: [.command, .shift])
            TextField("Find a task", text: $query).textFieldStyle(.roundedBorder)
            HStack {
                Text(filter ? "Needs input" : "Tasks").font(.headline)
                Spacer()
                Button { filter.toggle() } label: {
                    Image(systemName: filter ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                }.buttonStyle(.plain).help("Show only tasks waiting for you")
            }
            ScrollView {
                VStack(spacing: 6) {
                    ForEach(runs.indices, id: \.self) { i in
                        let task = runs[i]
                        if (!filter || task.status == "Needs input") && (query.isEmpty || (task.plan.request + task.project).localizedCaseInsensitiveContains(query)) {
                            Button {
                                selected = i
                                newTask = false
                            } label: {
                                VStack(alignment: .leading, spacing: 7) {
                                    Text(task.plan.request).lineLimit(2).multilineTextAlignment(.leading)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    HStack {
                                        Text(task.project).foregroundStyle(.secondary)
                                        Spacer()
                                        Text(task.status).foregroundStyle(task.status == "Needs input" ? Color.orange : .secondary)
                                    }.font(.caption)
                                }
                                .padding(12).background(selected == i && !newTask ? Color.white.opacity(0.085) : .clear,
                                                        in: RoundedRectangle(cornerRadius: 11))
                                .contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }
        }.padding(.horizontal, 16).padding(.top, 32)
    }

    @ViewBuilder private var decision: some View {
        Text(item.plan.request).font(.system(size: 28, weight: .medium, design: .serif))
            .fixedSize(horizontal: false, vertical: true)
        if let question = item.question {
            Label(item.status, systemImage: "bubble.left").fontWeight(.semibold).foregroundStyle(coral)
            Text(question).font(.title3.weight(.medium))
            VStack(spacing: 9) {
                ForEach(item.choices, id: \.self) { choice in
                    Button { runs[selected].answerOnce(choice) } label: {
                        HStack {
                            Image(systemName: item.answer == choice ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(item.answer == choice ? coral : .secondary)
                            Text(choice)
                            Spacer()
                        }.padding(14).background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 12))
                    }.buttonStyle(.plain).disabled(item.paused || item.answer != nil)
                }
            }
            if item.answer != nil { Text("Answer saved in this preview.").foregroundStyle(.secondary) }
        } else {
            Text(item.paused ? "This task is paused." : "Ready to review. No provider is connected.")
                .foregroundStyle(.secondary)
        }
        if !item.paused && item.answer == nil {
            Button("Pause task") { runs[selected].paused = true }
        } else if item.paused {
            Button("Resume preview") { runs[selected].paused = false }
        }
    }

    @ViewBuilder private var editor: some View {
        Text("What needs doing?").font(.system(size: 28, weight: .medium, design: .serif))
        TextField("Describe the outcome", text: $request, axis: .vertical)
            .lineLimit(4...10).font(.title3).textFieldStyle(.plain).focused($typing)
            .padding(16).background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 12))
        TextField("Project", text: $project)
        Toggle("Keep on this Mac", isOn: $localOnly)
        Picker("Route", selection: $route) {
            ForEach(RunPlan.Route.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }.disabled(localOnly)
        if plan.participants.count == 3 {
            Picker("Builder", selection: $builder) {
                ForEach(RunPlan.Builder.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
        }
        Text("Start a request with @agent to give it directly to the local agent.").foregroundStyle(.secondary)
        Button("Save preview task") {
            guard let draft else { return }
            runs.insert(PreviewRun(project: project, plan: draft), at: 0)
            selected = 0
            request = ""
            query = ""
            filter = false
            newTask = false
        }.buttonStyle(.borderedProminent).disabled(draft == nil || project.trimmingCharacters(in: .whitespaces).isEmpty)
    }

    private var inspector: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Assignment").font(.headline)
            ForEach(Array(plan.participants.enumerated()), id: \.offset) { i, name in
                HStack(spacing: 12) {
                    Image(systemName: ["bubble.left", "point.3.connected.trianglepath.dotted", "hammer"][i])
                        .foregroundStyle(coral).frame(width: 30, height: 30).background(coral.opacity(0.11), in: Circle())
                    VStack(alignment: .leading, spacing: 4) {
                        Text(name).fontWeight(.medium)
                        Text(i == 0 ? "Chat" : (i == 1 && plan.participants.count == 3 ? "Manager" : "Builder"))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            Divider()
            Label(plan.participants.count == 2 ? "Local only" : "Review before sharing", systemImage: "lock")
            Text("Kessik keeps the task and its decisions. An assignment cannot grant permission to spend, publish or change access.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Spacer()
            Text("Drafts last until this window closes.").font(.caption).foregroundStyle(.secondary)
        }.padding(.horizontal, 22).padding(.top, 24).padding(.bottom, 20)
    }
}
