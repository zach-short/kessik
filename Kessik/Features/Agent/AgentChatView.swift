import SwiftUI
import Observation

// The public Chat (item 75, answer 6): a chat with the user's own agent over the open protocol. It
// shows the setup card until an agent is added and has passed the capability check. It has no mic,
// no voice and no approvals. A quick-reply chip sends its text as the user's message and nothing
// more. Every text from the agent is shown verbatim: no markdown, no links, nothing that opens.

/// The state of the public Chat: the saved agent, the check, and one conversation.
@MainActor
@Observable
final class AgentChatModel {
    enum Phase: Equatable {
        /// No agent is saved.
        case noAgent
        /// The check runs.
        case checking
        /// The check failed or the user has not agreed yet. The text says why, in calm words.
        case off(String)
        /// Every check passed: Chat is on.
        case ready
    }

    private(set) var config: AgentConfig?
    private(set) var phase: Phase = .noAgent
    private(set) var hello: AgentHello?
    private(set) var messages: [AgentMessage] = []
    private(set) var conv: Int?
    /// The newest turn: its activity while it runs, its choices once it is done.
    private(set) var turn: AgentTurn?
    private(set) var sending = false
    /// One calm line under the chat after a send fails. Kessik never retries on its own.
    var notice: String?

    @ObservationIgnored private var client: AgentClient?
    /// The app settings this model reads and writes: the agent config and the Claude Code channels.
    @ObservationIgnored let defaults: UserDefaults
    @ObservationIgnored let makeTransport: (Host, String) -> AgentTransport

    init(defaults: UserDefaults = .standard, makeTransport: ((Host, String) -> AgentTransport)? = nil) {
        self.defaults = defaults
        self.makeTransport = makeTransport ?? { mac, user in AgentChatModel.liveTransport(mac: mac, user: user, defaults: defaults) }
        config = AgentConfig.load(defaults)
    }

    /// The transport for a saved agent: Claude Code (item 76) when a Claude Code channel is saved for
    /// this Mac and user, else the protocol agent's own login.
    static func liveTransport(mac: Host, user: String, defaults: UserDefaults) -> AgentTransport {
        #if DEBUG
        if FakeAgentTransport.isOn { return FakeAgentTransport.shared }
        #endif
        if let adapter = ClaudeCodeAdapter.live(mac: mac, user: user, defaults: defaults) { return adapter }
        return SSHAgentTransport(mac: mac, user: user)
    }

    /// True when the saved agent is Claude Code on a Mac (item 76), so its settings show.
    var usesClaudeCode: Bool {
        guard let config, let channel = ClaudeCodeStore(defaults: defaults).channel() else { return false }
        return channel.macID == config.macID && channel.user == config.user
    }

    /// The Macs an agent can be on: the saved Macs, and the test Mac when the Debug fake agent is on.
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

    /// Connects to the saved agent and runs the check. Called when Chat opens and on Try again.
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

    /// Saves an agent the user checked and agreed to in the settings, and turns Chat on.
    func adopt(_ config: AgentConfig, client: AgentClient, hello: AgentHello) async {
        // A protocol agent replaces a saved Claude Code channel, so the next launch picks the right one.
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

    /// True when the agent passed the check but Chat waits for the user to see a new or changed
    /// data statement, or to confirm that data leaves the Mac.
    var needsAgreement: Bool {
        guard client?.chatReady == true, let config, let data = hello?.data, phase != .ready else { return false }
        return data.note != config.seenNote || (data.leavesMachine && !config.confirmedLeaves)
    }

    /// Records that the user saw the agent's current data statement in the settings.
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

    /// Removes the agent. Chat goes back to the setup card.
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

    /// Sends the user's text, then follows the turn until it ends. A chip tap comes here as text.
    /// The line shown while a turn runs, when the user tries to send again.
    static let waitLine = "The agent is still answering. Your message is kept; send it when the answer is in."

    /// True when a message can go out now. While a turn runs it cannot, and the view keeps the draft.
    var canSend: Bool { phase == .ready && client != nil && !sending }

    /// Sends the user's text, then follows the turn until it ends. A chip tap comes here as text.
    /// It returns false, with a calm line, when the text did not go out, so the view keeps it.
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

    /// A failed request: one calm line. A check that failed on a new connection turns Chat off.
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
                // A turn that still runs (after the chat came back, or after a relaunch) is followed
                // again, and nothing else goes out until it ends.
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

    /// Reads the messages after the newest one shown, page by page.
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

    /// How many polls a turn is followed for: 10 minutes for a protocol agent, and for Claude Code
    /// (item 76) its run limit on the Mac and one more minute, so its chat never looks stuck.
    var followPolls: Int {
        usesClaudeCode ? (ClaudeCodeCommand.runLimit + 60) * 2 / 3 : 400
    }

    /// Polls the turn every 1.5 seconds until it is done or failed, for at most `followPolls` polls.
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

/// The public Chat tab. Shell.swift shows it in place of the setup card.
struct AgentChatView: View {
    @Environment(AppStore.self) private var store
    @State private var model = AgentChatModel()
    @State private var draft = ""
    @State private var settingsOpen = false
    @State private var claudeOpen = false
    /// The message on its way out. Its send runs in a task tied to this view, so it is cancelled
    /// when the view goes away.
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
            // A message that did not go out goes back in the field, so nothing is lost.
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

/// One message. The user's text sits right in a bubble; the agent's text sits left. Both are
/// verbatim: no markdown and no links, so nothing in a reply can open anything.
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

/// One line while the agent works: a spinner and the client's own word for the activity label.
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

/// Quick-reply chips under the agent's newest message. A tap sends the chip's text as the user's
/// own message. A chip never approves anything, and looks like a reply, not like a button that acts.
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
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Theme.stroke))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Reply: \(choice)")
        }
    }
}
