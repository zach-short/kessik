import SwiftUI

// The agent's settings page (item 75): add an agent on a saved Mac, run the capability check, show
// the data statement before the first chat, and remove the agent. Chat turns on only from here,
// after the user saw the statement, and after an extra confirmation when data leaves the Mac.

struct AgentSettingsView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var model: AgentChatModel

    @State private var macID: UUID?
    @State private var user = ""
    @State private var checking = false
    @State private var result: Result<AgentHello, AgentCheckFailure>?
    @State private var client: AgentClient?
    @State private var confirmLeaves = false
    /// The Mac and user the shown result is for. Turn on Chat saves these, never the fields.
    @State private var checkedMacID: UUID?
    @State private var checkedUser: String?

    private var macs: [Host] { AgentChatModel.macs(from: store.hosts) }

    var body: some View {
        NavigationStack {
            Form {
                if let config = model.config {
                    savedSection(config)
                } else {
                    addSection
                    resultSection
                }
            }
            .font(.appBody)
            .navigationTitle(model.config == nil ? "Add an agent" : "Agent")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .onAppear {
            if macID == nil { macID = store.activeMac?.id ?? macs.first?.id }
        }
        // A change to the Mac or the user after a check clears the check.
        .onChange(of: macID) { _, _ in clearCheck() }
        .onChange(of: user) { _, _ in clearCheck() }
        // A checked client that was not turned on is closed with the sheet.
        .onDisappear { clearCheck() }
    }

    private func clearCheck() {
        client?.close()
        client = nil
        result = nil
        checkedMacID = nil
        checkedUser = nil
        confirmLeaves = false
    }

    // MARK: Add

    @ViewBuilder private var addSection: some View {
        Section {
            if macs.isEmpty {
                Text("Save a Mac in Settings first. The agent runs on one of your Macs.")
                    .foregroundStyle(Theme.textSecondary)
            } else {
                Picker("Mac", selection: $macID) {
                    ForEach(macs) { mac in
                        Text(verbatim: mac.name).tag(Optional(mac.id))
                    }
                }
                TextField("Agent user", text: $user, prompt: Text("agent"))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button {
                    Task { await runCheck() }
                } label: {
                    if checking { ProgressView() } else { Text("Check the agent") }
                }
                .disabled(checking || macID == nil)
            }
        } footer: {
            Text("The agent user is the login on your Mac whose key runs only the agent. Kessik asks the agent what it can do before Chat turns on.")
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
            }
        case .success(let hello):
            Section("Check") {
                LabeledContent("Agent") { Text(verbatim: hello.shownName) }
                Text("The agent passed the check.")
                    .foregroundStyle(Theme.textSecondary)
            }
            if let data = hello.data {
                dataSection(data)
                Section {
                    if data.leavesMachine {
                        Toggle("I understand that this agent sends data off my Mac", isOn: $confirmLeaves)
                    }
                    Button("Turn on Chat") { Task { await adopt(hello) } }
                        .disabled(data.leavesMachine && !confirmLeaves)
                }
            }
        }
    }

    // MARK: Saved

    @ViewBuilder private func savedSection(_ config: AgentConfig) -> some View {
        Section("Agent") {
            LabeledContent("Mac") { Text(verbatim: macs.first { $0.id == config.macID }?.name ?? "Not saved") }
            LabeledContent("Agent user") { Text(verbatim: config.user) }
            if let hello = model.hello {
                LabeledContent("Name") { Text(verbatim: hello.shownName) }
            }
            LabeledContent("Chat") { Text(statusWords) }
        }
        if let data = model.hello?.data {
            dataSection(data)
            if model.needsAgreement {
                Section {
                    if data.leavesMachine {
                        Toggle("I understand that this agent sends data off my Mac", isOn: $confirmLeaves)
                    }
                    Button("Turn on Chat") { Task { await model.acceptStatement(confirmLeaves: confirmLeaves) } }
                        .disabled(data.leavesMachine && !confirmLeaves)
                }
            }
        } else {
            Section("Your data") {
                Text(verbatim: AgentText.shown(config.seenNote))
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        Section {
            Button("Check again") { Task { await model.connect(hosts: store.hosts) } }
            Button("Remove agent", role: .destructive) { model.remove() }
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

    // MARK: Data statement

    private func dataSection(_ data: AgentDataStatement) -> some View {
        Section {
            Text(verbatim: AgentText.shown(data.note))
                .fixedSize(horizontal: false, vertical: true)
            Label(data.leavesMachine ? "This agent sends data off your Mac." : "This agent keeps your data on your Mac.",
                  systemImage: data.leavesMachine ? "exclamationmark.triangle" : "lock")
                .foregroundStyle(data.leavesMachine ? Theme.warning : Theme.textSecondary)
        } header: {
            Text("Your data")
        } footer: {
            Text("This is what the agent says about your data. Kessik itself sends your chats only to this agent.")
        }
    }

    // MARK: Actions

    private func runCheck() async {
        guard let mac = macs.first(where: { $0.id == macID }) else { return }
        clearCheck()
        checking = true
        let user = agentUser
        let client = AgentClient(transport: model.makeTransport(mac, user))
        self.client = client
        let checked = await client.check()
        checking = false
        // The fields changed while the check ran: this result is for other values, so drop it.
        guard self.client === client, macID == mac.id, agentUser == user else {
            client.close()
            return
        }
        checkedMacID = mac.id
        checkedUser = user
        result = checked
    }

    private func adopt(_ hello: AgentHello) async {
        guard let checkedMacID, let checkedUser, let client, let data = hello.data,
              checkedMacID == macID, checkedUser == agentUser else { return }
        let config = AgentConfig(macID: checkedMacID, user: checkedUser, seenNote: data.note,
                                 confirmedLeaves: data.leavesMachine && confirmLeaves)
        // The model owns the client from here, so the sheet must not close it.
        self.client = nil
        await model.adopt(config, client: client, hello: hello)
        dismiss()
    }

    /// The typed user, or the placeholder word when the field is empty.
    private var agentUser: String {
        let trimmed = user.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? "agent" : trimmed
    }
}
