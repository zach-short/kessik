import SwiftUI

/// Earlier chats (item 130, scope section 3.3 (a)): the old plain chats, newest first, with a
/// search of their titles. It opens from More in the drawer. The list comes from `earlier-convs`
/// (home-server item 218), so Everything and the channels are never in it; a mini older than that
/// refuses the verb, and the list is then the drawer's chats, as item 130 built it. A tap pushes the
/// chat over Everything, read only (item 127). A swipe or the context menu deletes one chat through
/// `ChatList.delete`, so the guards of item 110 (`beginDelete`, `endDelete`, and a chat being
/// deleted never takes a send) still hold.
struct EarlierChatsView: View {
    @Environment(AppStore.self) private var store
    @Environment(AssistantLink.self) private var assistant
    @Environment(ChatList.self) private var chats
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.assistantUser) private var user = "agent"

    /// Shows the chat with this id in the Chat tab, read only.
    var onOpen: (Int) -> Void

    @State private var query = ""
    /// The earlier chats as `earlier-convs` gave them. Nil until they came, or from an old mini.
    @State private var earlier: [Assistant.Conversation]?
    @State private var reading = true
    @State private var failure: String?

    private var rows: [Assistant.Conversation] { ChatList.recents(earlier ?? chats.convs, query: query) }

    var body: some View {
        NavigationStack {
            List {
                if rows.isEmpty {
                    if let failure {
                        Text(verbatim: failure).font(.appFootnote).foregroundStyle(Theme.warning).plainRow()
                    } else {
                        ListPlaceholder(loading: reading || (earlier == nil && chats.loading), name: "earlier chats",
                                        empty: emptyState).plainRow()
                    }
                } else {
                    ForEach(rows) { conv in chatRow(conv) }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .searchable(text: $query, prompt: "Search titles")
            .navigationTitle("Earlier chats")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Back", systemImage: "chevron.left") { dismiss() }.labelStyle(.iconOnly)
                }
            }
            .overlay(alignment: .bottom) {
                if let toast = chats.toast {
                    ChatToast(text: toast, canUndo: !chats.undoIDs.isEmpty) {
                        let ids = chats.undoIDs
                        Task {
                            await chats.restore(ids, mac: store.activeMac, assistant: assistant, user: user)
                            await readEarlier()
                        }
                    }
                    .padding(.bottom, Theme.Space.l)
                }
            }
        }
        .tint(Theme.accent)
        .task { await readEarlier() }
    }

    /// Reads the earlier chats. A refusal (a mini older than home-server item 218) keeps the
    /// drawer's chats; any other failure keeps what is shown.
    private func readEarlier() async {
        reading = true
        failure = nil
        defer { reading = false }
        guard let mac = store.activeMac else {
            failure = "Add your Mac in Settings to see your chats."
            return
        }
        do {
            earlier = try await assistant.call(AssistantReply.ConvList.self, to: mac, user: user, "earlier-convs").convs
        } catch is AssistantLink.Refused {
            earlier = nil
        } catch {
            failure = SSHSession.message(for: error, host: AssistantLink.host(for: mac, user: user))
        }
    }

    private var emptyState: ListPlaceholder.Message {
        if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return .init(symbol: "magnifyingglass", title: "No matching chats", detail: "Try another word from the chat title.")
        }
        return .init(symbol: "bubble.left.and.bubble.right", title: "No earlier chats.",
                     detail: "Your earlier conversations will appear here.")
    }

    private func chatRow(_ conv: Assistant.Conversation) -> some View {
        let mark = chats.mark(for: conv)
        return Button {
            onOpen(conv.id)
        } label: {
            HStack(spacing: 0) {
                ConversationRow(conv: conv, chevron: false)
                switch mark {
                case .writing:
                    ProgressView().controlSize(.small).tint(Theme.textSecondary)
                        .padding(.trailing, Theme.Space.l)
                case .unread:
                    Circle().fill(Theme.accent).frame(width: 8, height: 8)
                        .padding(.trailing, Theme.Space.l)
                case .none:
                    EmptyView()
                }
            }
        }
        .buttonStyle(.plain)
        .listRowInsets(EdgeInsets())
        .listRowBackground(Theme.surface)
        .listRowSeparatorTint(Theme.stroke)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) { delete(conv.id) } label: {
                Label("Delete chat", systemImage: "trash")
            }
        }
        .contextMenu {
            Button("Delete chat", systemImage: "trash", role: .destructive) { delete(conv.id) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(accessibilityValue(mark: mark, shown: conv.id == chats.state.shown.convID))
        .accessibilityAction(named: "Delete chat") { delete(conv.id) }
    }

    private func accessibilityValue(mark: ChatMark, shown: Bool) -> String {
        var parts: [String] = []
        if shown { parts.append("On screen") }
        switch mark {
        case .writing: parts.append("Reply being written")
        case .unread: parts.append("New messages")
        case .none: break
        }
        return parts.joined(separator: ", ")
    }

    private func delete(_ id: Int) {
        let before = earlier
        withAnimation { earlier?.removeAll { $0.id == id } }
        Task {
            await chats.delete([id], mac: store.activeMac, assistant: assistant, user: user)
            // A failed delete shows its line and puts the row back.
            if chats.undoIDs != [id] { withAnimation { earlier = before } }
        }
    }
}
