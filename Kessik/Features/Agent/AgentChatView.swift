import SwiftUI
import Observation

@MainActor
@Observable
final class AgentChatModel {
    enum Phase: Equatable {
        case noAgent
        case checking
        case off(String)
        case ready
    }

    private(set) var config: AgentConfig?
    private(set) var phase: Phase = .noAgent
    private(set) var hello: AgentHello?
    private(set) var messages: [AgentMessage] = []
    private(set) var conv: Int?
    private(set) var turn: AgentTurn?
    private(set) var sending = false
    var notice: String?

    @ObservationIgnored private var client: AgentClient?
    @ObservationIgnored let defaults: UserDefaults
    @ObservationIgnored let makeTransport: (Host, String) -> AgentTransport

    init(defaults: UserDefaults = .standard, makeTransport: ((Host, String) -> AgentTransport)? = nil) {
        self.defaults = defaults
        self.makeTransport = makeTransport ?? { mac, user in AgentChatModel.liveTransport(mac: mac, user: user, defaults: defaults) }
        config = AgentConfig.load(defaults)
    }

    static func liveTransport(mac: Host, user: String, defaults: UserDefaults) -> AgentTransport {
        #if DEBUG
        if FakeAgentTransport.isOn { return FakeAgentTransport.shared }
        #endif
        if let adapter = ClaudeCodeAdapter.live(mac: mac, user: user, defaults: defaults) { return adapter }
        return SSHAgentTransport(mac: mac, user: user)
    }

    var usesClaudeCode: Bool {
        guard let config, let channel = ClaudeCodeStore(defaults: defaults).channel() else { return false }
        return channel.macID == config.macID && channel.user == config.user
    }

    static func macs(from hosts: [Host]) -> [Host] {
        #if DEBUG
        if FakeAgentTransport.isOn { return hosts + [FakeAgentTransport.mac] }
        #endif
        return hosts
    }

    var latestChoices: [String] {
        guard !sending, let turn, let last = messages.last, last.role == .assistant else { return [] }
        return turn.replyChoices
    }

    func connect(hosts: [Host]) async {
        guard let config else {
            phase = .noAgent
            return
        }
        guard let mac = Self.macs(from: hosts).first(where: { $0.id == config.macID }) else {
            phase = .off("The Mac of this agent is no longer saved. Open the agent settings.")
            return
        }
        phase = .checking
        client?.close()
        let client = AgentClient(transport: makeTransport(mac, config.user))
        self.client = client
        let result = await client.check()
        hello = try? result.get()
        switch AgentGate.decide(check: result, config: config) {
        case .on:
            phase = .ready
            await loadNewest()
        case .off(let reason):
            phase = .off(reason)
        }
    }

    func adopt(_ config: AgentConfig, client: AgentClient, hello: AgentHello) async {
        if !(client.transport is ClaudeCodeAdapter) { ClaudeCodeStore(defaults: defaults).remove() }
        AgentConfig.save(config, defaults)
        self.config = config
        self.client?.close()
        self.client = client
        self.hello = hello
        messages = []
        conv = nil
        turn = nil
        switch AgentGate.decide(check: .success(hello), config: config) {
        case .on:
            phase = .ready
            await loadNewest()
        case .off(let reason):
            phase = .off(reason)
        }
    }

    var needsAgreement: Bool {
        guard client?.chatReady == true, let config, let data = hello?.data, phase != .ready else { return false }
        return data.note != config.seenNote || (data.leavesMachine && !config.confirmedLeaves)
    }

    func acceptStatement(confirmLeaves: Bool) async {
        guard needsAgreement, var config, let hello, let data = hello.data else { return }
        config.seenNote = data.note
        config.confirmedLeaves = data.leavesMachine && confirmLeaves
        AgentConfig.save(config, defaults)
        self.config = config
        if case .on = AgentGate.decide(check: .success(hello), config: config) {
            phase = .ready
            await loadNewest()
        }
    }

    func remove() {
        AgentConfig.save(nil, defaults)
        ClaudeCodeStore(defaults: defaults).remove()
        client?.close()
        client = nil
        config = nil
        hello = nil
        messages = []
        conv = nil
        turn = nil
        notice = nil
        phase = .noAgent
    }

    func newChat() {
        messages = []
        conv = nil
        turn = nil
        notice = nil
    }

    static let waitLine = "The agent is still answering. Your message is kept; send it when the answer is in."

    var canSend: Bool { phase == .ready && client != nil && !sending }

    @discardableResult
    func send(_ text: String) async -> Bool {
        guard canSend, let client else {
            if sending { notice = Self.waitLine }
            return false
        }
        notice = nil
        sending = true
        defer { sending = false }
        var sentOut = false
        do {
            let sent = try await client.send(text, conv: conv)
            sentOut = true
            conv = sent.conv
            try await fetchNew()
            try await follow(turn: sent.turn)
            try await fetchNew()
        } catch {
            handle(error)
        }
        return sentOut
    }

    private func handle(_ error: Error) {
        if error is CancellationError { return }
        switch error as? AgentError {
        case .chatOff?:
            phase = .off(client?.lastFailure?.reason ?? "The agent did not pass the check again. Try again.")
        case .statementChanged?:
            phase = .off(AgentError.statementChanged.errorDescription ?? "")
        case let known?:
            notice = known.errorDescription
        case nil:
            notice = AgentError.malformed.errorDescription
        }
    }

    private func loadNewest() async {
        guard let client else { return }
        do {
            if let newest = try await client.conversations().first {
                conv = newest.id
                try await fetchNew()
                if let running = turn, !running.finished {
                    sending = true
                    defer { sending = false }
                    try await follow(turn: running.id)
                    try await fetchNew()
                }
            }
        } catch {
            handle(error)
        }
    }

    private func fetchNew() async throws {
        guard let client, let conv else { return }
        var pages = 0
        while pages < 20 {
            pages += 1
            let page = try await client.conversation(conv, after: messages.last?.id ?? 0)
            let known = Set(messages.map(\.id))
            messages += page.messages.filter { !known.contains($0.id) }
            if let latest = page.turn { turn = latest }
            if page.more != true || page.messages.isEmpty { break }
        }
    }

    var followPolls: Int {
        usesClaudeCode ? (ClaudeCodeCommand.runLimit + 60) * 2 / 3 : 400
    }

    private func follow(turn id: Int) async throws {
        guard let client else { return }
        for _ in 0..<followPolls {
            try Task.checkCancellation()
            guard let latest = try await client.turn(id) else { return }
            turn = latest
            if latest.finished {
                if latest.status == .error { notice = "The agent could not answer that." }
                return
            }
            try await Task.sleep(for: .milliseconds(1500))
        }
    }
}

struct AgentChatView: View {
    @Environment(AppStore.self) private var store
    @State private var model = AgentChatModel()
    @State private var draft = ""
    @State private var settingsOpen = false
    @State private var claudeOpen = false
    @State private var outgoing: Outgoing?

    struct Outgoing: Equatable {
        var id = UUID()
        var text: String
    }

    var body: some View {
        Group {
            if model.phase == .ready {
                chat
            } else {
                setup
            }
        }
        .task { await model.connect(hosts: store.hosts) }
        .task(id: outgoing) {
            guard let message = outgoing else { return }
            let sent = await model.send(message.text)
            if !sent && draft.isEmpty { draft = message.text }
            if outgoing == message { outgoing = nil }
        }
        .sheet(isPresented: $settingsOpen) {
            if model.usesClaudeCode {
                ClaudeCodeSettingsView(model: model)
            } else {
                AgentSettingsView(model: model)
            }
        }
        .sheet(isPresented: $claudeOpen) {
            ClaudeCodeSettingsView(model: model)
        }
    }

    // MARK: Setup and off

    private var setup: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            Text("Chat with an agent")
                .font(.appHeadline)
                .foregroundStyle(Theme.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: setupLine)
                .font(.appBody)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if model.phase == .checking {
                ProgressView().accessibilityLabel("Checking the agent")
            } else {
                HStack(spacing: Theme.Space.m) {
                    Button(model.config == nil ? "Add an agent" : "Agent settings") { settingsOpen = true }
                        .buttonStyle(.calmPrimary)
                    if model.config == nil {
                        Button("Use Claude Code") { claudeOpen = true }
                            .buttonStyle(.calmPlain)
                    }
                    if case .off = model.phase {
                        Button("Try again") { Task { await model.connect(hosts: store.hosts) } }
                            .buttonStyle(.calmPlain)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.Space.l)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
        .padding(Theme.Space.l)
        .frame(maxHeight: .infinity)
    }

    private var setupLine: String {
        switch model.phase {
        case .noAgent:
            "No agent is connected. Chat talks with an agent on one of your Macs: your own agent or Claude Code. Each agent says where your data goes before Chat turns on."
        case .checking:
            "Checking the agent."
        case .off(let reason):
            reason
        case .ready:
            ""
        }
    }

    // MARK: Chat

    private var chat: some View {
        VStack(spacing: 0) {
            header
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: Theme.Space.m) {
                        ForEach(model.messages) { message in
                            AgentBubble(message: message).id(message.id)
                        }
                        footer.id("footer")
                    }
                    .padding(Theme.Space.l)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: model.messages.count) { _, _ in
                    withAnimation { proxy.scrollTo("footer", anchor: .bottom) }
                }
            }
            if outgoing != nil || model.sending {
                Text(verbatim: AgentChatModel.waitLine)
                    .font(.appFootnote)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Theme.Space.l)
            }
            PillComposer(text: $draft, prompt: "Message \(model.hello?.shownName ?? "the agent")") { text in
                submit(text)
            }
            .padding(.horizontal, Theme.Space.l)
            .padding(.bottom, Theme.Space.s)
        }
    }

    /// Sends the composer's text, or keeps it in the field while a turn runs. The composer empties
    /// the field after this returns, so a kept text is put back on the next pass of the main queue.
    private func submit(_ text: String) {
        guard outgoing == nil, model.canSend else {
            model.notice = AgentChatModel.waitLine
            DispatchQueue.main.async { if draft.isEmpty { draft = text } }
            return
        }
        outgoing = Outgoing(text: text)
    }

    private var header: some View {
        HStack(spacing: Theme.Space.m) {
            Text(verbatim: model.hello?.shownName ?? "Agent")
                .font(.appHeadline)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button { model.newChat() } label: {
                Image(systemName: "square.and.pencil")
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .disabled(outgoing != nil || model.sending)
            .accessibilityLabel("New chat")
            Button { settingsOpen = true } label: {
                Image(systemName: "gearshape")
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Agent settings")
        }
        .font(.appBody)
        .foregroundStyle(Theme.textSecondary)
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, Theme.Space.s)
    }

    @ViewBuilder private var footer: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            if model.sending || (model.turn.map { !$0.finished } ?? false) {
                AgentActivityPill(words: model.turn?.activityWords)
            }
            let choices = model.latestChoices
            if !choices.isEmpty {
                AgentReplyChips(choices: choices) { choice in
                    if outgoing == nil && model.canSend { outgoing = Outgoing(text: choice) }
                }
            }
            if let notice = model.notice {
                Text(verbatim: notice)
                    .font(.appFootnote)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if model.messages.isEmpty && !model.sending && model.notice == nil {
                Text("Write a message to start a chat.")
                    .font(.appFootnote)
                    .foregroundStyle(Theme.textTertiary)
            }
        }
    }
}

struct AgentBubble: View {
    var message: AgentMessage

    var body: some View {
        VStack(alignment: message.role == .user ? .trailing : .leading, spacing: Theme.Space.s) {
            if message.role == .user {
                HStack {
                    Spacer(minLength: 56)
                    Text(verbatim: AgentText.shown(message.text))
                        .font(.appBody)
                        .foregroundStyle(Theme.textPrimary)
                        .textSelection(.enabled)
                        .padding(.horizontal, Theme.Space.m)
                        .padding(.vertical, Theme.Space.s)
                        .background(Theme.surfaceRaised, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
                }
            } else {
                Text(verbatim: AgentText.shown(message.text))
                    .font(.appBody)
                    .foregroundStyle(Theme.textPrimary)
                    .lineSpacing(2)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

struct AgentActivityPill: View {
    var words: String?

    var body: some View {
        HStack(spacing: Theme.Space.s) {
            ProgressView().controlSize(.small)
            Text(verbatim: words ?? "Working")
                .font(.appFootnote)
                .foregroundStyle(Theme.textSecondary)
        }
        .padding(.horizontal, Theme.Space.m)
        .padding(.vertical, Theme.Space.xs)
        .background(Theme.surface, in: Capsule())
        .accessibilityElement(children: .combine)
    }
}

struct AgentReplyChips: View {
    var choices: [String]
    var onTap: (String) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.Space.s) { chips }
            VStack(alignment: .leading, spacing: Theme.Space.s) { chips }
        }
    }

    private var chips: some View {
        ForEach(choices, id: \.self) { choice in
            Button { onTap(choice) } label: {
                HStack(spacing: Theme.Space.xs) {
                    Image(systemName: "arrowshape.turn.up.left")
                        .font(.appCaption)
                    Text(verbatim: choice)
                        .font(.appFootnote)
                        .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                        .fixedSize(horizontal: false, vertical: typeSize.isAccessibilitySize)
                        .multilineTextAlignment(.leading)
                }
                .foregroundStyle(Theme.textPrimary)
                .padding(.horizontal, Theme.Space.m)
                .padding(.vertical, Theme.Space.s)
                .frame(minWidth: 44, minHeight: 44)
                .overlay(Capsule(style: .continuous).stroke(Theme.stroke))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Reply: \(choice)")
        }
    }
}
