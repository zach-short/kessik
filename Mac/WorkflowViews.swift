import SwiftUI

struct DeskColors {
    let dark: Bool
    static let forest = Color(red: 0.078, green: 0.18, blue: 0.176)
    static let sun = Color(red: 1, green: 0.82, blue: 0.52)
    static let green = Color(red: 0.055, green: 0.385, blue: 0.32)
    var paper: Color { dark ? Color(red: 0.075, green: 0.108, blue: 0.10) : Color(red: 0.98, green: 0.978, blue: 0.964) }
    var surface: Color { dark ? Color(white: 0.15) : .white }
    var ink: Color { dark ? .white : Color(red: 0.095, green: 0.18, blue: 0.16) }
    var muted: Color { dark ? Color(white: 0.76) : Color(red: 0.30, green: 0.38, blue: 0.36) }
    var accent: Color { dark ? Color(red: 0.52, green: 0.86, blue: 0.74) : Self.green }
    var failure: Color { dark ? Color(red: 1, green: 0.68, blue: 0.60) : Color(red: 0.68, green: 0.16, blue: 0.10) }
}

extension Text {
    func deskTitle() -> some View {
        self.font(.custom("Georgia", size: 31)).tracking(-0.8).fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

struct CoastView: View {
    private static let image: NSImage? = {
        #if PREVIEW_CHECK
        NSImage(contentsOfFile: "Mac/Coast.png")
        #else
        Bundle.main.image(forResource: "Coast")
        #endif
    }()
    var body: some View {
        if let image = Self.image {
            Image(nsImage: image).resizable().scaledToFit()
                .overlay(LinearGradient(colors: [.clear, .clear, DeskColors.forest.opacity(0.86)],
                                        startPoint: .center, endPoint: .bottom))
                .accessibilityHidden(true)
        }
    }
}

struct StageMark: View {
    let stage: WorkStage
    var sidebar = false
    @Environment(\.colorScheme) var scheme
    var body: some View {
        let colors = DeskColors(dark: scheme == .dark)
        Group {
            switch stage {
            case .failed: Image(systemName: "xmark.octagon").foregroundStyle(colors.failure)
            case .terminal: Image(systemName: "terminal").foregroundStyle(sidebar ? DeskColors.sun : colors.ink)
            case .brief: Image(systemName: "doc.text").foregroundStyle(colors.accent)
            case .request: Image(systemName: "circle.dotted").foregroundStyle(colors.muted)
            }
        }.frame(width: 16).accessibilityHidden(true)
    }
}

struct WorkSummary: View {
    @ObservedObject var store: Workspace
    let select: (UUID) -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let colors = DeskColors(dark: scheme == .dark)
        let grouped = Dictionary(grouping: store.workflows, by: store.stage)
        let failures = grouped[.failed]?.count ?? 0
        let reviews = grouped[.terminal]?.count ?? 0
        let drafts = store.workflows.count - reviews - failures
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("All work").deskTitle()
                Text("Failed checks  \(failures)     ·     Check Terminal  \(reviews)     ·     Drafts  \(drafts)")
                    .font(.headline)
                Text("Drafts can wait. Check Terminal for work that may still be running. This list has no live agent status.")
                    .foregroundStyle(colors.muted).fixedSize(horizontal: false, vertical: true)
                ForEach(WorkStage.allCases, id: \.self) { stage in
                    if let rows = grouped[stage] {
                        Text(stage.rawValue).font(.headline).foregroundStyle(stage == .failed ? colors.failure : colors.accent)
                            .padding(.top, 12).accessibilityAddTraits(.isHeader)
                        ForEach(rows) { work in
                            Button { select(work.id) } label: {
                                HStack(spacing: 12) {
                                    StageMark(stage: stage)
                                    VStack(alignment: .leading, spacing: 5) {
                                        Text(work.title).font(.system(size: 16, weight: .medium)).lineLimit(2)
                                        Text(work.project.path + "  ·  " + work.reference).lineLimit(1).truncationMode(.middle)
                                            .foregroundStyle(colors.muted)
                                        if let note = store.failure(work) {
                                            Text("Observed  \(note.observed)").lineLimit(2).foregroundStyle(colors.failure)
                                        }
                                    }
                                    Spacer()
                                    VStack(alignment: .trailing, spacing: 4) {
                                        Text(work.recipient(paired: store.paired))
                                        if let date = work.terminalReview { Text(date.formatted()).font(.caption) }
                                    }.foregroundStyle(colors.muted).fixedSize()
                                    Image(systemName: "chevron.right")
                                }.contentShape(Rectangle())
                            }.buttonStyle(.plain)
                            Divider()
                        }
                    }
                }
            }.frame(maxWidth: 720, alignment: .leading).padding(32).frame(maxWidth: .infinity)
        }
    }
}

struct WorkQuestion: View {
    @ObservedObject var store: Workspace
    let target: Workflow
    let choose: (UUID) -> Void
    let close: () -> Void
    @FocusState private var focused: Bool
    @Environment(\.colorScheme) private var scheme
    @State private var submitted: String?
    private var question: String { store.questions[target.id] ?? "" }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Ask on this Mac").font(.headline)
                Text("No instructions or approvals.").foregroundStyle(DeskColors(dark: scheme == .dark).muted)
                Spacer()
                if store.busy { Button("Stop drafting") { store.cancel() } }
                Button("Close", action: close).keyboardShortcut(.cancelAction)
            }
            Menu {
                ForEach(store.groups(matching: "")) { group in
                    Menu(group.id.path) {
                        ForEach(group.requests) { work in
                            Button(work.title + " · " + work.reference) { submitted = nil; choose(work.id) }
                        }
                    }
                }
            } label: {
                Text(target.project.name + "   /   " + target.title + "  ·  " + target.reference)
                    .lineLimit(1).truncationMode(.middle)
            }.accessibilityLabel("Question about \(target.project.path), \(target.title), \(target.reference)")
            Text(target.project.path).font(.caption.monospaced()).lineLimit(1).truncationMode(.middle)
                .help(target.project.path).foregroundStyle(DeskColors(dark: scheme == .dark).muted)
            if let submitted {
                ScrollView {
                    Text(store.answer(submitted, about: target)).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                }.frame(height: 78).id(submitted)
            } else {
                HStack {
                    ForEach(["What leaves my Mac?", "What can wait?", "What failed?"], id: \.self) { prompt in
                        Button(prompt) { submitted = prompt }
                    }
                }.controlSize(.small)
            }
            HStack {
                TextField("Ask about sharing, checks or waiting", text: Binding(get: { question }, set: {
                    submitted = nil
                    store.questions[target.id] = $0
                })).focused($focused).onSubmit { submitted = question }
                    .task { await Task.yield(); focused = true }
                Button("Ask here") { submitted = question }.disabled(question.isEmpty)
            }
        }
    }
}

struct CheckEditor: View {
    @ObservedObject var store: Workspace
    let work: Workflow
    @Environment(\.dismiss) var dismiss
    @State private var note: CheckNote

    init(store: Workspace, work: Workflow) {
        self.store = store
        self.work = work
        _note = State(initialValue: store.failure(work) ?? CheckNote(review: work.terminalReview ?? Date()))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Record a failed check").font(.title2)
            Text(work.title).font(.headline).lineLimit(2)
            Text(work.project.path + "  ·  " + work.reference).textSelection(.enabled).lineLimit(2).truncationMode(.middle)
            Text("This Mac stores your observation in plain text. Kessik does not run the check, contact the worker or retry the request.")
                .fixedSize(horizontal: false, vertical: true)
            TextField("Expected result", text: $note.expected, axis: .vertical).lineLimit(1...3)
            TextField("Observed failure", text: $note.observed, axis: .vertical).lineLimit(1...3)
            TextField("Worker report (optional)", text: $note.report, axis: .vertical).lineLimit(1...3)
            HStack {
                if store.failure(work) != nil {
                    Button("Remove record", role: .destructive) { store.record(nil, for: work); dismiss() }
                }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save failed check") {
                    note.date = Date()
                    store.record(note, for: work)
                    dismiss()
                }.disabled(!note.complete || store.locked)
            }
        }.padding(24).frame(width: 540)
    }
}
