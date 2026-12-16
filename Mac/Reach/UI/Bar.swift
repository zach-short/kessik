import SwiftUI

final class RequestPanel: NSPanel {
    var dismiss: () -> Void = {}
    override var canBecomeKey: Bool { true }
    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown && event.keyCode == 53 {
            dismiss()
            return
        }
        super.sendEvent(event)
    }
}

struct Bar: View {
    @ObservedObject var desk: Desk
    @ObservedObject var voice: Voice
    @ObservedObject var op: OperatorClient
    let workspace: () -> Void
    let resize: (Bool) -> Void
    @FocusState private var editing: Bool
    @State private var dropping = false

    private var query: String { desk.input.trimmed }

    private func wireVoice() {
        voice.onPartial = { text in
            guard op.backend != "off" else { return }
            op.sendPartial(text)
        }
        voice.onCommit = { text in
            commitQuery(text, fromVoice: true)
        }
        voice.onCancelSpeculative = {
            op.cancelSpeculative()
        }
    }

    private func commitQuery(_ text: String, fromVoice: Bool) {
        let clean = text.trimmed
        guard !clean.isEmpty else { return }
        desk.expanded = true
        // Narrow verified skills keep their path when they apply. Everything else,
        // and every correction while the operator works, goes to the general operator.
        let skill = ChromeSwitch.matches(clean.lowercased()) && !ChromeSwitch.candidates.isEmpty
        if op.backend == "off" || (skill && !op.busy) {
            op.cancelSpeculative()
            op.phase = .idle
            desk.submit(clean)
        } else {
            if fromVoice || op.speculative || op.phase == .listening {
                op.commit(clean)
            } else {
                op.ask(clean)
            }
            desk.input = ""
        }
        editing = true
    }

    private func send() {
        if voice.active {
            guard let spoken = voice.finishAndCommit(desk) else { return }
            commitQuery(spoken, fromVoice: true)
            return
        }
        guard !query.isEmpty else { return }
        commitQuery(query, fromVoice: false)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button(action: workspace) {
                    Image(systemName: "waveform").font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(.teal).frame(width: 34, height: 40)
                }.help("Open Reach workspace").accessibilityLabel("Open Reach workspace")
                TextField(dropping ? "Use selected test output" : "Ask Reach or drop test output", text: $desk.input)
                    .textFieldStyle(.plain).font(.system(size: 16))
                    .focused($editing).onSubmit(send)
                if op.busy {
                    Button("Stop") { op.stop() }.foregroundStyle(.red).accessibilityLabel("Stop Reach")
                } else if desk.busy || desk.movie != nil {
                    Button("Stop") { desk.interrupt() }.foregroundStyle(.red)
                } else {
                    if desk.selection == nil && desk.pendingSnapshot == nil && desk.handoff == nil {
                        Button {
                            voice.stop()
                            desk.expanded = true
                            desk.readSelection()
                        } label: { Image(systemName: "text.cursor").frame(width: 26, height: 36) }
                        .accessibilityLabel("Review selected text")
                        .help("Review the current iTerm2 or Chrome test selection")
                        .disabled(!query.isEmpty || voice.active)
                    }
                    Button {
                        voice.stop()
                        desk.expanded = true
                        desk.choose()
                    } label: { Image(systemName: "macwindow.badge.plus").frame(width: 30, height: 36) }
                    .accessibilityLabel("Choose a test window").help("Read one iTerm2 or Chrome test window")
                    .disabled(!query.isEmpty || voice.active)
                    Button {
                        if voice.active {
                            voice.stop()
                            op.cancelSpeculative()
                            editing = true
                        } else {
                            desk.expanded = true
                            if op.backend != "off" { op.prepare() }
                            wireVoice()
                            voice.start(desk)
                        }
                    } label: {
                        Image(systemName: voice.active ? "stop.fill" : "mic.fill")
                            .foregroundStyle(voice.active ? Color.white : Color.primary)
                            .frame(width: 36, height: 36)
                            .background(voice.active ? Color.red : Color.primary.opacity(0.08), in: Circle())
                    }.accessibilityLabel(voice.active ? "Stop microphone" : "Start microphone")
                    .help(voice.active ? "Stop microphone" : "Dictate on this Mac")
                    .disabled(desk.selection != nil || desk.pendingSnapshot != nil)
                    if !query.isEmpty {
                        Button(action: send) {
                            Image(systemName: "arrow.up.circle.fill").font(.system(size: 31)).foregroundStyle(Color.accentColor)
                        }.accessibilityLabel("Ask Reach")
                    }
                }
                Button { (NSApp.windows.first { $0 is RequestPanel } as? RequestPanel)?.dismiss() } label: {
                    Image(systemName: "xmark").frame(width: 24, height: 36).foregroundStyle(.secondary)
                }.accessibilityLabel("Dismiss Reach").help("Dismiss Reach (Escape)")
            }.padding(.horizontal, 12).frame(height: 58)
            if desk.expanded {
                Divider()
                VStack(alignment: .leading, spacing: 9) {
                    if voice.active {
                        HStack {
                            Label(voice.listening ? "Listening..." : "Waiting for microphone and speech access...",
                                  systemImage: voice.listening ? "waveform" : "hourglass")
                                .foregroundStyle(voice.listening ? Color.teal : Color.secondary)
                                .fontWeight(.semibold)
                            if voice.listening && op.speculative {
                                ProgressView().controlSize(.small)
                            }
                            Spacer()
                            if !op.target.isEmpty {
                                Text(op.target).lineLimit(1).foregroundStyle(.secondary)
                                    .help("Computer / app / window Reach will affect")
                            }
                        }
                        if !op.goal.isEmpty {
                            Text("Planning / " + op.goal).lineLimit(2)
                        } else if let proposal = voice.proposal {
                            Text("Tentative / " + proposal).lineLimit(2).foregroundStyle(.secondary)
                        } else if voice.listening {
                            Text("Pause or press Return when done. Stop cancels.").foregroundStyle(.secondary)
                        }
                    } else if let selection = desk.selection {
                        Text(selection.app.rawValue + " / Check the selected text").fontWeight(.medium)
                        ScrollView {
                            Text(verbatim: selection.sample.text).font(.system(.body, design: .monospaced))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        HStack(spacing: 18) {
                            Button("Use selection") { desk.readSelection(accepting: selection) }
                            Button("Choose window...") { desk.choose() }
                            Button("Discard") { desk.interrupt() }
                        }.foregroundStyle(Color.accentColor)
                    } else if op.phase != .idle {
                        OperatorView(op: op)
                    } else if desk.busy {
                        HStack {
                            ProgressView().controlSize(.small)
                            Text(desk.message ?? desk.turn.status)
                        }
                    } else if let notice = voice.notice {
                        Text(notice)
                    } else if let pending = desk.pendingSnapshot {
                        SnapshotReview(desk: desk, source: pending.source, reading: pending.reading)
                    } else {
                        result
                    }
                    Spacer(minLength: 0)
                }.padding(.horizontal, 20).padding(.vertical, 13)
                    .frame(maxWidth: .infinity, minHeight: 179, maxHeight: 179, alignment: .topLeading)
            }
        }
        .buttonStyle(.plain)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(dropping ? Color.accentColor : .primary.opacity(0.16)))
        .dropDestination(for: String.self) { items, _ in
            guard items.count == 1, let text = items.first, !voice.active, desk.movie == nil else { return false }
            desk.expanded = true
            desk.useSelection(text)
            return true
        } isTargeted: { dropping = $0 }
        .onChange(of: desk.expanded) { _, value in resize(value) }
        .onChange(of: desk.focusID) { _, _ in editing = true }
        .onChange(of: desk.input) { oldValue, newValue in
            guard !voice.updating, oldValue != newValue else { return }
            if voice.active {
                voice.cancelForManualEdit()
            } else if op.speculative || op.phase == .listening {
                op.cancelSpeculative()
            }
        }
        .onAppear {
            wireVoice()
            editing = true
        }
    }

    @ViewBuilder private var result: some View {
        let answer = desk.turn.answer
        HStack {
            if desk.handoff != nil && desk.message?.hasPrefix("Checking ") == true { ProgressView().controlSize(.small) }
            Text(desk.sourceLabel).lineLimit(1).fontWeight(.medium)
            Spacer()
            if let destination = answer?.destination {
                Text(destination + " / Unsent").fontWeight(.semibold)
            }
        }.foregroundStyle(.secondary)
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                if let message = desk.chromeSwitch?.detail ?? desk.message { Text(message) }
                if let answer {
                    Text(verbatim: answer.body).font(.system(size: 15)).textSelection(.enabled)
                    if let topic = desk.topic {
                        Text("Possible cause / " + topic.reference).foregroundStyle(.secondary)
                    }
                } else if desk.message == nil && desk.chromeSwitch == nil {
                    Text(desk.turn.status)
                }
                ForEach(desk.turn.choices.indices, id: \.self) { i in
                    Button(String(i + 1) + ". " + desk.turn.choices[i]) { desk.submit(String(i + 1)) }
                        .disabled(!query.isEmpty).foregroundStyle(Color.accentColor)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.id(desk.generation)
        if query.isEmpty && !desk.busy {
            HStack(spacing: 15) {
                if desk.handoff != nil {
                    Button("Stop review") { desk.interrupt() }
                } else if let target = desk.chromeSwitch?.target {
                    ChromeSwitchButton(desk: desk, target: target, request: desk.generation)
                    Button("Cancel") { desk.interrupt() }
                } else if desk.turn.show != nil && desk.pin == nil && desk.chromeSwitch == nil {
                    Button("Open workspace", action: workspace)
                } else if desk.pausedRequest.canResume {
                    Button("Continue") { desk.submit("Continue") }
                } else if let answer {
                    if let target = answer.destination {
                        Button("Shorter") { desk.submit("Make it shorter") }
                            .disabled(answer.literal != nil || answer.brief)
                        if answer.literal != nil || !desk.custom {
                            Text("Drag to " + target).draggable(answer.body).help("Manual drop only. Reach cannot verify the destination.")
                        } else {
                            Text("Local preview only").foregroundStyle(.secondary)
                        }
                    } else {
                        Button("Draft for Claude") { desk.submit("Draft for Claude") }
                        Button("ChatGPT") { desk.submit("Draft for ChatGPT") }
                    }
                    if desk.topic != nil {
                        Button("Guide in Chrome") { desk.openHandoff(topic: desk.topic) }
                    }
                } else if desk.turn.missingSource != nil {
                    Button("Read selection") { desk.readSelection() }
                    Button("Choose window...") { desk.choose() }
                    Button("Try a sample") { desk.configure([]); desk.submit("What happened here?") }
                } else if let pin = desk.pin {
                    Button("Raise " + pin.title) { if desk.pin?.window == pin.window { desk.message = pin.raise() } }
                }
            }.fontWeight(.medium).foregroundStyle(Color.accentColor)
        }
    }
}


struct ChromeSwitchButton: View {
    @ObservedObject var desk: Desk
    let target: NSRunningApplication
    let request: UUID

    var body: some View {
        Button("Switch to Chrome") { desk.switchToChrome(target, request: request) }
            .disabled(!desk.input.isEmpty || desk.busy || desk.movie != nil || desk.handoff != nil)
    }
}


struct OperatorView: View {
    @ObservedObject var op: OperatorClient

    private var label: (String, String, Color) {
        switch op.phase {
        case .thinking: ("Thinking", "ellipsis", .secondary)
        case .acting: ("Acting", "cursorarrow.motionlines", .teal)
        case .waiting: ("Waiting for you", "hand.raised", .orange)
        case .stopped: ("Stopped", "stop.circle", .red)
        case .suspended: ("Paused, you have control", "hand.point.up.left", .orange)
        case .done: (op.verified == true ? "Done, verified" : "Done", "checkmark.circle", .green)
        case .unavailable: ("Unavailable", "exclamationmark.triangle", .red)
        case .listening: ("Listening", "waveform", .teal)
        case .idle: ("Ready", "circle", .secondary)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label(label.0, systemImage: label.1).foregroundStyle(label.2).fontWeight(.semibold)
                if (op.busy && op.phase != .waiting) || (op.phase == .listening && op.speculative) { ProgressView().controlSize(.small) }
                Spacer()
                if !op.target.isEmpty { Text(op.target).lineLimit(1).foregroundStyle(.secondary).help("Computer / app / window Reach will affect") }
            }
            if op.phase == .listening && !op.goal.isEmpty {
                Text("Planning / " + op.goal)
            } else if !op.say.isEmpty {
                Text(op.say)
            }
            if let answer = op.answer { Text(verbatim: answer).textSelection(.enabled) }
            if !op.detail.isEmpty { Text(op.detail).foregroundStyle(.secondary).lineLimit(3) }
            if op.needsApproval {
                HStack(spacing: 15) {
                    Button("Approve") { op.approve(true) }
                    Button("Not now") { op.approve(false) }
                }.fontWeight(.medium).foregroundStyle(Color.accentColor)
            }
        }
    }
}
