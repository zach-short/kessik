import SwiftUI

// The Claude Code settings of a chat channel (item 76): choose the Mac and the repository folder,
// see the permission mode in plain words, check that Claude Code answers on the Mac, see where the
// data goes, and turn on Chat. Editing is off by default (see `ClaudeCodeDefaults.mode`) and turns
// on for this channel only after a plain confirmation of what it allows. There is no setting that
// skips permission checks and no approve button.

struct ClaudeCodeSettingsView: View {
    @Environment(AppStore.self) private var store
    @Environment(MacLink.self) private var activeLink
    @Environment(\.dismiss) private var dismiss
    var model: AgentChatModel

    @State private var macID: UUID?
    @State private var folder: String?
    @State private var mode: ClaudeCodeMode = ClaudeCodeDefaults.mode
    @State private var saved: ClaudeCodeChannel?
    @State private var pickerLink: MacLink?
    @State private var picking = false
    @State private var askEdits = false
    @State private var checking = false
    @State private var result: Result<AgentHello, AgentCheckFailure>?
    @State private var client: AgentClient?
    /// The channel the shown result is for. Turn on Chat saves this, never the fields.
    @State private var checked: ClaudeCodeChannel?
    @State private var confirmLeaves = false

    private var channels: ClaudeCodeStore { ClaudeCodeStore(defaults: model.defaults) }
    private var macs: [Host] { AgentChatModel.macs(from: store.hosts) }
    private var mac: Host? { macs.first { $0.id == macID } }

    var body: some View {
        NavigationStack {
            Form {
                if let saved {
                    savedSection(saved)
                    modeSection
                    savedActions
                } else {
                    setupSection
                    modeSection
                    checkSection
                    resultSection
                }
            }
            .font(.appBody)
            .navigationTitle("Claude Code")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .onAppear(perform: load)
        .onChange(of: macID) { _, _ in
            if saved == nil {
                folder = nil
                clearCheck()
            }
        }
        .onChange(of: folder) { _, _ in clearCheck() }
        .onChange(of: mode) { _, _ in clearCheck() }
        .onDisappear { clearCheck() }
        .sheet(isPresented: $picking) {
            if let pickerLink {
                FolderPicker(link: pickerLink, sessions: []) { path in
                    if ClaudeCodeChannel.validFolder(path) { folder = path }
                    picking = false
                }
            }
        }
        .confirmationDialog("Allow Claude Code to change files?", isPresented: $askEdits, titleVisibility: .visible) {
            Button("Allow edits in this chat") { setMode(.edits) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(verbatim: editsWarning)
        }
    }

    private var editsWarning: String {
        let place = (saved?.folder ?? folder).map { ($0 as NSString).lastPathComponent } ?? "this folder"
        return "A message in this chat can then change files in \(place) without asking. It still cannot run commands, and any other request that needs your permission is refused. Changed files can include scripts that run later, when you or your tools run them."
    }

    private func load() {
        saved = channels.channel()
        if let saved {
            macID = saved.macID
            folder = saved.folder
            mode = saved.mode
        } else if macID == nil {
            macID = store.activeMac?.id ?? macs.first?.id
        }
    }

    private func clearCheck() {
        client?.close()
        client = nil
        result = nil
        checked = nil
        confirmLeaves = false
    }

    // MARK: Setup

    @ViewBuilder private var setupSection: some View {
        Section {
            if macs.isEmpty {
                Text("Save a Mac in Settings first. Claude Code runs on one of your Macs.")
                    .foregroundStyle(Theme.textSecondary)
            } else {
                Picker("Mac", selection: $macID) {
                    ForEach(macs) { mac in
                        Text(verbatim: mac.name).tag(Optional(mac.id))
                    }
                }
                Button {
                    openPicker()
                } label: {
                    LabeledContent("Folder") {
                        Text(verbatim: folder.map { ($0 as NSString).lastPathComponent } ?? "Choose")
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
                .disabled(mac == nil)
            }
        } footer: {
            Text("The chat talks with Claude Code in this folder on your Mac. Claude Code must be installed and signed in there. Kessik never asks for its password and never reads its sign-in.")
        }
    }

    @ViewBuilder private var modeSection: some View {
        Section {
            LabeledContent("Mode") { Text(mode.title) }
            Text(mode.detail)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Toggle("Allow edits in this chat", isOn: Binding(
                get: { mode == .edits },
                set: { on in
                    if on { askEdits = true } else { setMode(.readOnly) }
                }))
        } header: {
            Text("Permissions")
        } footer: {
            Text("The chat cannot approve a permission request. When Claude Code asks for one, the chat shows it as text. To allow it, run Claude Code at the Mac.")
        }
    }

    private func setMode(_ new: ClaudeCodeMode) {
        mode = new
        if saved != nil {
            channels.update(ClaudeCodeChannel.mainID) { $0.mode = new }
            saved = channels.channel()
        }
    }

    @ViewBuilder private var checkSection: some View {
        Section {
            Button {
                Task { await runCheck() }
            } label: {
                if checking { ProgressView() } else { Text("Check Claude Code") }
            }
            .disabled(checking || mac == nil || folder == nil)
        }
    }

    @ViewBuilder private var resultSection: some View {
        switch result {
        case .none:
            EmptyView()
        case .failure(let failure):
            Section("Check") {
                Text(verbatim: failure.reason)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        case .success(let hello):
            Section("Check") {
                Text("Claude Code answered on this Mac.")
                    .foregroundStyle(Theme.textSecondary)
            }
            if let data = hello.data {
                Section {
                    Text(verbatim: AgentText.shown(data.note))
                        .fixedSize(horizontal: false, vertical: true)
                    Label("Claude Code sends data off your Mac.", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(Theme.warning)
                } header: {
                    Text("Your data")
                }
                Section {
                    Toggle("I understand that Claude Code sends data off my Mac", isOn: $confirmLeaves)
                    Button("Turn on Chat") { Task { await adopt(hello) } }
                        .disabled(data.leavesMachine && !confirmLeaves)
                }
            }
        }
    }

    // MARK: Saved

    @ViewBuilder private func savedSection(_ channel: ClaudeCodeChannel) -> some View {
        Section("Claude Code") {
            LabeledContent("Mac") { Text(verbatim: macs.first { $0.id == channel.macID }?.name ?? "Not saved") }
            LabeledContent("Folder") {
                Text(verbatim: channel.folderName)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            LabeledContent("Chat") { Text(statusWords) }
            Text(channel.sessionID == nil ? "The next message starts a new Claude Code session." : "The next message continues the same Claude Code session.")
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder private var savedActions: some View {
        Section {
            Button("Start a new session") {
                channels.update(ClaudeCodeChannel.mainID) { $0.sessionID = nil }
                saved = channels.channel()
                model.newChat()
            }
            Button("Check again") { Task { await model.connect(hosts: store.hosts) } }
            Button("Remove Claude Code", role: .destructive) {
                channels.remove()
                model.remove()
                saved = nil
                dismiss()
            }
        } footer: {
            Text("Remove forgets this chat's Mac, folder and session on this phone. The session stays on the Mac.")
        }
    }

    private var statusWords: String {
        switch model.phase {
        case .ready: "On"
        case .checking: "Checking"
        case .noAgent: "Off"
        case .off(let reason): reason
        }
    }

    // MARK: Actions

    private func openPicker() {
        guard let mac else { return }
        pickerLink = activeLink.host.id == mac.id ? activeLink : MacLink(host: mac)
        picking = true
    }

    /// The channel the fields describe, or nil while one is missing.
    private var candidate: ClaudeCodeChannel? {
        guard let mac, let folder, ClaudeCodeChannel.validFolder(folder) else { return nil }
        return ClaudeCodeChannel(macID: mac.id, user: mac.username, folder: folder, mode: mode)
    }

    private func runCheck() async {
        guard let mac, let channel = candidate else { return }
        clearCheck()
        checking = true
        let adapter = ClaudeCodeAdapter(shell: SSHAgentTransport(mac: mac, user: mac.username), channel: channel, store: channels)
        let client = AgentClient(transport: adapter)
        self.client = client
        let outcome = await client.check()
        checking = false
        // The fields changed while the check ran: this result is for other values, so drop it.
        guard self.client === client, candidate == channel else {
            client.close()
            return
        }
        checked = channel
        result = outcome
    }

    private func adopt(_ hello: AgentHello) async {
        guard let checked, let client, let data = hello.data, candidate == checked else { return }
        channels.save(checked)
        let config = AgentConfig(macID: checked.macID, user: checked.user, seenNote: data.note,
                                 confirmedLeaves: data.leavesMachine && confirmLeaves)
        // The model owns the client from here, so the sheet must not close it.
        self.client = nil
        await model.adopt(config, client: client, hello: hello)
        dismiss()
    }
}
