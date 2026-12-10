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
                Text(verbatim: config.seenNote)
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
            Text(verbatim: data.note)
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
        checking = true
        result = nil
        confirmLeaves = false
        client?.close()
        let client = AgentClient(transport: model.makeTransport(mac, agentUser))
        self.client = client
        result = await client.check()
        checking = false
    }

    private func adopt(_ hello: AgentHello) async {
        guard let macID, let client, let data = hello.data else { return }
        let config = AgentConfig(macID: macID, user: agentUser, seenNote: data.note,
                                 confirmedLeaves: data.leavesMachine && confirmLeaves)
        await model.adopt(config, client: client, hello: hello)
        self.client = nil
        dismiss()
    }

    /// The typed user, or the placeholder word when the field is empty.
    private var agentUser: String {
        let trimmed = user.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? "agent" : trimmed
    }
}
