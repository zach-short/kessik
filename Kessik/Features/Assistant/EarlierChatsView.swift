import SwiftUI

/// Earlier chats (item 130, scope section 3.3 (a)): the old plain chats, newest first, with a
/// search of their titles. It opens from More in the drawer. A tap shows the chat in the Chat tab;
/// a swipe or the context menu deletes one chat through `ChatList.delete`, so the guards of item
/// 110 (`beginDelete`, `endDelete`, and a chat being deleted never takes a send) still hold.
struct EarlierChatsView: View {
    @Environment(AppStore.self) private var store
    @Environment(AssistantLink.self) private var assistant
    @Environment(ChatList.self) private var chats
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.assistantUser) private var user = "agent"

    /// Shows the chat with this id in the Chat tab.
    var onOpen: (Int) -> Void

    @State private var query = ""

    private var rows: [Assistant.Conversation] { ChatList.recents(chats.convs, query: query) }

    var body: some View {
        NavigationStack {
            List {
                if rows.isEmpty {
                    Text(emptyText)
                        .font(.appFootnote)
                        .foregroundStyle(Theme.textSecondary)
                        .plainRow()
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
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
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
        .tint(Theme.accent)
    }

    private var emptyText: String {
        if store.activeMac == nil { return "Add your Mac in Settings to see your chats." }
        if chats.loading { return "Loading…" }
        if !query.isEmpty { return "No chat has that title." }
        return "No earlier chats."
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
        Task { await chats.delete([id], mac: store.activeMac, assistant: assistant, user: user) }
    }
}
