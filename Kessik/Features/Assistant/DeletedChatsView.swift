import SwiftUI

/// Recently deleted: chats Zach deleted, kept on the Mac for 30 days. A swipe restores one or
/// deletes it for good; Select restores or deletes several at once. Only "delete for good" asks
/// first, because it is the one step that cannot be undone.
struct DeletedChatsView: View {
    @Environment(AppStore.self) private var store
    @Environment(AssistantLink.self) private var assistant
    @AppStorage(SettingsKey.assistantUser) private var user = "agent"
    @State private var convs: [Assistant.Conversation] = []
    @State private var loading = true
    @State private var error: String?
    @State private var editMode: EditMode = .inactive
    @State private var selection = Set<Int>()
    @State private var confirmPurge: [Int]?

    private var selecting: Bool { editMode.isEditing }

    var body: some View {
        List(selection: $selection) {
            Section {
                if let error {
                    Text(verbatim: error).font(.appFootnote).foregroundStyle(Theme.warning).plainRow()
                } else if convs.isEmpty {
                    ListPlaceholder(loading: loading, name: "deleted chats",
                                    empty: .init(symbol: "trash", title: "No deleted chats.",
                                                 detail: "You can restore a deleted chat here for 30 days."))
                        .plainRow()
                } else {
                    Text("Deleted chats stay here for 30 days, then the Mac removes them.")
                        .font(.appFootnote)
                        .foregroundStyle(Theme.textSecondary)
                        .plainRow()
                }
            }
            Section {
                ForEach(convs) { conv in
                    ConversationRow(conv: conv, chevron: false, time: conv.deletedAt.map(Assistant.shortTime))
                        .tag(conv.id)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Theme.surface)
                        .listRowSeparatorTint(Theme.stroke)
                        .swipeActions(edge: .leading, allowsFullSwipe: true) {
                            Button { Task { await restore([conv.id]) } } label: {
                                Label("Restore", systemImage: "arrow.uturn.backward")
                            }
                            .tint(Theme.online)
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) { confirmPurge = [conv.id] } label: {
                                Label("Delete for good", systemImage: "trash")
                            }
                        }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .environment(\.editMode, $editMode)
        .navigationTitle(selecting ? (selection.isEmpty ? "Select chats" : "\(selection.count) selected") : "Recently deleted")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if !convs.isEmpty {
                    Button(selecting ? "Done" : "Select") {
                        withAnimation { editMode = selecting ? .inactive : .active; selection = [] }
                    }
                }
            }
            ToolbarItemGroup(placement: .bottomBar) {
                if selecting {
                    Button("Restore") {
                        let ids = Array(selection)
                        withAnimation { editMode = .inactive; selection = [] }
                        Task { await restore(ids) }
                    }
                    .disabled(selection.isEmpty)
                    Spacer()
                    Button("Delete for good", role: .destructive) { confirmPurge = Array(selection) }
                        .disabled(selection.isEmpty)
                }
            }
        }
        .toolbar(.hidden, for: .tabBar)
        .refreshable { await load() }
        .task { await load() }
        .confirmationDialog(purgeQuestion, isPresented: Binding(
            get: { confirmPurge != nil }, set: { if !$0 { confirmPurge = nil } }
        ), titleVisibility: .visible, presenting: confirmPurge) { ids in
            Button("Delete for good", role: .destructive) {
                withAnimation { editMode = .inactive; selection = [] }
                Task { await purge(ids) }
            }
        } message: { _ in
            Text("This cannot be undone. Facts the assistant saved stay in About me.")
        }
    }

    private var purgeQuestion: String {
        (confirmPurge?.count ?? 1) == 1 ? "Delete this chat for good?" : "Delete \(confirmPurge?.count ?? 0) chats for good?"
    }

    private func load() async {
        loading = true
        defer { loading = false }
        guard let mac = store.activeMac else {
            error = "Select a Mac in Settings to connect."
            return
        }
        do {
            convs = try await assistant.call(AssistantReply.Convs.self, to: mac, user: user, "deleted-convs").convs
            error = nil
        } catch {
            self.error = SSHSession.message(for: error, host: AssistantLink.host(for: mac, user: user))
        }
    }

    private func restore(_ ids: [Int]) async { await act("restore-conv", ids) }
    private func purge(_ ids: [Int]) async { await act("purge-conv", ids) }

    /// Takes the rows out at once, then tells the Mac, then reloads, so a failure shows the truth.
    private func act(_ verb: String, _ ids: [Int]) async {
        guard let mac = store.activeMac, !ids.isEmpty else { return }
        loading = true
        withAnimation { convs.removeAll { ids.contains($0.id) } }
        do {
            _ = try await assistant.call(AssistantReply.Empty.self, to: mac, user: user, verb, ids)
        } catch {
            self.error = SSHSession.message(for: error, host: AssistantLink.host(for: mac, user: user))
        }
        await load()
    }
}
