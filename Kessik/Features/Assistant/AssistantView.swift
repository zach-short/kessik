import SwiftUI

/// Screens the Chat tab pushes over its chat.
enum AssistantRoute: Hashable {
    case chat(ChatTarget)
    case jobs
    case drafts
    case facts
    case deleted

    /// A page with its own text field, or an earlier chat (item 127), which takes no send: the
    /// shell's chat box steps aside while it is on top.
    var hidesSharedBox: Bool {
        switch self {
        case .drafts, .facts, .chat: true
        case .jobs, .deleted: false
        }
    }
}

extension AssistantRoute {
    /// The kind of page a route pushes, without its value, so the registry can list them all.
    enum Page: String, CaseIterable {
        case chat, jobs, drafts, facts, deleted

        var agentSource: AgentSurfaceSource {
            switch self {
            case .chat: .covered(by: "chat")
            case .jobs:
                // Old cards use "work". Keep the wire id and route it to the same list.
                .entry(.place("work", "Tasks", "Project tasks and personal reminders",
                              symbol: "checklist", path: "Tasks", target: .tab(.tasks)))
            case .drafts: .covered(by: "drafts")
            case .facts: .covered(by: "about-me")
            case .deleted:
                // Chats have no archive (answer 5): "archived chats" means this page.
                .entry(.place("chat.deleted", "Recently deleted",
                              "Deleted chats, kept on the Mac for 30 days. Chats have no archive: archived chats are here",
                              symbol: "trash", path: "Menu > Recently deleted", target: .chatPage(.deleted)))
            }
        }
    }

    var page: Page {
        switch self {
        case .chat: .chat
        case .jobs: .jobs
        case .drafts: .drafts
        case .facts: .facts
        case .deleted: .deleted
        }
    }
}

/// The Chat tab of Kessik Home: Everything, the one primary thread (item 127). Its root is the chat
/// `ChatList` says is on screen: Everything by the id the mini names, or, with a mini older than
/// home-server item 218, the stand-in of item 130. It has no title, no menu and no pen. An earlier
/// chat from the drawer is pushed over it, read only. A card in the chat can push its page over the
/// chat; a send closes that page and lands in Everything under it.
struct AssistantView: View {
    @Environment(AppStore.self) private var store
    @Environment(MacLink.self) private var link
    @Environment(AssistantLink.self) private var assistant
    @Environment(ChatOutbox.self) private var outbox
    @Environment(ChatList.self) private var chats
    @AppStorage(SettingsKey.assistantUser) private var user = "agent"

    /// Aims the pending message at the chat on screen. A message that no screen takes goes back
    /// into the box a moment later.
    private func handOff(_ id: UUID) {
        outbox.route(to: chats.state.aimSend(activeMac: store.activeMac?.id))
        Task {
            try? await Task.sleep(for: .seconds(1))
            outbox.expire(id)
        }
    }

    var body: some View {
        @Bindable var chats = chats
        NavigationStack(path: $chats.state.path) {
            ChatView(target: chats.state.shown, root: true)
                // A new chat on screen is a new screen, so nothing of the old one stays.
                .id(chats.state.shown.instance)
                .shellPagePushed(!chats.state.path.isEmpty)
                .navigationDestination(for: AssistantRoute.self) { route in
                    switch route {
                    case .chat(let target): ChatView(target: target, earlier: true)
                    case .jobs: JobsView()
                    case .drafts: DraftsView()
                    case .facts: FactsView()
                    case .deleted: DeletedChatsView()
                    }
                }
        }
        .task {
            if chats.state.shown.mac != store.activeMac?.id, !chats.state.touched {
                chats.state = ChatTabState(mac: store.activeMac?.id)
            }
            // A send made before this page was drawn (from another tab) is handed off now.
            if let now = outbox.pending, now.target == nil { handOff(now.id) }
            await chats.refresh(mac: store.activeMac, assistant: assistant, link: link, user: user)
        }
        // A message from the shell's chat box goes to the chat on screen. Nothing else takes it.
        .onChange(of: outbox.pending) { _, now in
            if let now, now.target == nil { handOff(now.id) }
        }
        .onChange(of: chats.state.path) { _, now in outbox.boxHidden = now.last?.hidesSharedBox ?? false }
        // A chat belongs to one Mac: another Mac shows a new chat and its own chats.
        .onChange(of: AssistantListAccount(store.activeMac, user)) { _, now in
            chats.state.newChat(mac: now.id)
            Task { await chats.refresh(mac: store.activeMac, assistant: assistant, link: link, user: user) }
        }
        .onChange(of: link.state) {
            guard link.state == .connected, chats.reposSent == false, let mac = store.activeMac else { return }
            Task { await chats.syncRepos(mac: mac, assistant: assistant, link: link, user: user) }
        }
        .overlay(alignment: .bottom) {
            if let toast = chats.toast {
                ChatToast(text: toast, canUndo: !chats.undoIDs.isEmpty) {
                    let ids = chats.undoIDs
                    Task { await chats.restore(ids, mac: store.activeMac, assistant: assistant, user: user) }
                }
                .padding(.bottom, Theme.Space.l)
            }
        }
    }
}

struct ConversationRow: View {
    var conv: Assistant.Conversation
    var chevron = true
    /// The time shown on the right: when the chat changed, or when it was deleted.
    var time: String?

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            VStack(alignment: .leading, spacing: 2) {
                Text(conv.title.isEmpty ? "Chat" : conv.title)
                    .font(.appSubheadline.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                if let last = conv.last, !last.isEmpty {
                    Text(last)
                        .font(.appFootnote)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: Theme.Space.s)
            Text(time ?? Assistant.shortTime(conv.updatedAt))
                .font(.appCaption)
                .foregroundStyle(Theme.textTertiary)
            if chevron {
                Image(systemName: "chevron.right")
                    .font(.appCaption.weight(.semibold))
                    .foregroundStyle(Theme.textTertiary)
            }
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, Theme.Space.m)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}

extension View {
    /// A List row that keeps the view's own look: no inset, no background, no separator.
    func plainRow() -> some View {
        listRowInsets(EdgeInsets(top: Theme.Space.s, leading: Theme.Space.l, bottom: Theme.Space.s, trailing: Theme.Space.l))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }
}
