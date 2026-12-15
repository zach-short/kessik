import SwiftUI

/// Starts one test job through the bridge (item 144): preview, check, then a signed start. The only
/// caller of `BridgeLink.startTestJob` is the Start button here; voice and quick replies never reach it.
struct TestJobStartSheet: View {
    @Environment(MacLink.self) private var link
    @Environment(\.dismiss) private var dismiss
    let nextCard: Int
    var onStarted: () -> Void = {}

    @State private var repo = Bridge.startRepos[0].name
    @State private var model = Bridge.startModels[0]
    @State private var effort = "low"
    @State private var cardText = ""
    @State private var task = Bridge.startTaskDefault
    /// The Mac's path of the repo, read when a preview runs.
    @State private var path: String?
    /// The fields a preview was made for, and what the bridge said. Any edit clears both.
    @State private var previewed: Bridge.StartFields?
    @State private var preview: Bridge.StartPreview?
    @State private var busy = false
    @State private var usage: WeeklyUsage?
    @State private var previewHost: Host?
    @State private var line: String?
    @State private var started: Bridge.StartResult?

    /// The Mac home, taken from the repo path, so it can be shown as "~".
    private var home: String? {
        guard let path, let folder = Bridge.startRepos.first(where: { $0.name == repo })?.folder else { return nil }
        let tail = "/Developer/" + folder
        return path.hasSuffix(tail) ? String(path.dropLast(tail.count)) : nil
    }

    private var bridge: BridgeLink { BridgeLink(link: link) }

    private var fields: Bridge.StartFields? {
        guard let path, let card = Int(cardText) else { return nil }
        return Bridge.StartFields(card: card, repo: repo, path: path, model: model, effort: effort, task: task)
    }

    /// Start needs a preview whose check passed and whose fields are the sheet's fields now.
    private var canStart: Bool {
        guard !busy, started == nil, let preview, let previewed, previewed == fields else { return false }
        return (try? Bridge.checkedStartTarget(previewed, preview: preview)) != nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Job") {
                    Picker("Repo", selection: $repo) { ForEach(Bridge.startRepos, id: \.name) { Text($0.name).tag($0.name) } }
                    Picker("Model", selection: $model) { ForEach(Bridge.startModels, id: \.self) { Text($0).tag($0) } }
                    Picker("Effort", selection: $effort) { ForEach(Bridge.startEfforts, id: \.self) { Text($0).tag($0) } }
                    HStack {
                        Text("Card number")
                        Spacer()
                        TextField("Card", text: $cardText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                    }
                }
                Section("Task") {
                    TextEditor(text: $task)
                        .frame(minHeight: 160)
                        .font(.appSubheadline)
                }
                if let preview {
                    Section("Preview") {
                        if let usage {
                            LabeledContent("Weekly usage", value: usage.summary)
                        }
                        LabeledContent("Folder", value: Bridge.shownPath(previewed?.path ?? "", home: home))
                        LabeledContent("Base", value: String(preview.base.prefix(10)))
                        LabeledContent("Claude home", value: String(preview.claudeHome.prefix(10)))
                        DisclosureGroup("Full commits") {
                            Text("base \(preview.base)\nclaude home \(preview.claudeHome)")
                                .font(.appCaption.monospaced())
                                .textSelection(.enabled)
                        }
                    }
                }
                if let started {
                    Section { Text("\(started.state == "failed" ? "Job \(started.job) started, then its session ended." : "Started job \(started.job), \(started.state).")").font(.appSubheadline) }
                }
                if busy { ProgressView("Checking the test job") }
                if let line { Section { Text(line).font(.appSubheadline).foregroundStyle(Theme.textSecondary) } }
                Section {
                    Button("Preview") { Task { await runPreview() } }
                        .disabled(busy || started != nil || Int(cardText) == nil)
                    Button("Start") { Task { await start() } }
                        .disabled(!canStart)
                }
            }
            .navigationTitle("Start a test job")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(started == nil ? "Cancel" : "Done") { dismiss() } } }
            .onAppear { if cardText.isEmpty { cardText = String(nextCard) } }
            .onChange(of: repo) { clear() }
            .onChange(of: model) { clear() }
            .onChange(of: effort) { clear() }
            .onChange(of: cardText) { clear() }
            .onChange(of: task) { clear() }
        }
    }

    /// An edit after a preview drops the preview.
    private func clear() {
        if preview != nil { preview = nil; previewed = nil }
    }

    private func message(_ error: Error) -> String {
        Bridge.startMessage(for: error, home: home) { BridgeLink.message(for: $0, host: link.host) }
    }

    private func runPreview() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        line = nil
        preview = nil
        previewed = nil
        previewHost = nil
        usage = nil
        do {
            guard let repoInfo = Bridge.startRepos.first(where: { $0.name == repo }) else { return }
            let host = link.host
            usage = try await WeeklyUsage.refresh(on: host, link: link)
            let path = try await bridge.startPath(for: repoInfo)
            self.path = path
            guard let fields else { return }
            let asked = fields
            let result = try await bridge.previewStart(fields)
            // A reply for fields that changed while it was on the way is dropped.
            guard self.fields == asked else { return }
            _ = try Bridge.checkedStartTarget(asked, preview: result)
            previewed = asked
            previewHost = host
            preview = result
        } catch {
            line = message(error)
        }
    }

    private func start() async {
        guard !busy, started == nil, let previewed, let preview, let previewHost else { return }
        busy = true
        defer { busy = false }
        line = nil
        do {
            usage = nil
            usage = try await WeeklyUsage.refresh(on: previewHost, link: link)
            guard self.previewed == previewed, fields == previewed, !Task.isCancelled else { return }
            started = try await bridge.startTestJob(previewed, preview: preview)
            onStarted()
        } catch {
            line = message(error)
        }
    }
}
