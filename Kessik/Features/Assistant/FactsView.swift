import SwiftUI

/// "About me": every fact the assistant keeps, grouped by topic. Add, edit and delete them here.
/// They live only on the Mac, and only the local model reads them, except the facts Zach shares
/// with Claude: the "Share with Claude" switch copies a fact's text to the shareable preferences
/// through the bridge (design 2.5). Nothing else about Zach goes to a cloud model.
struct FactsView: View {
    @Environment(AppStore.self) private var store
    @Environment(AssistantLink.self) private var assistant
    @Environment(MacLink.self) private var link
    @AppStorage(SettingsKey.assistantUser) private var user = "agent"
    @State private var facts: [Assistant.Fact] = []
    @State private var loaded = false
    @State private var error: String?
    @State private var editing: FactDraft?
    /// The shareable preferences, or nil while they are unknown (`sharingNote` says why).
    @State private var shared: Bridge.Shared?
    @State private var sharingNote: String?
    /// Texts and preference ids with a bridge call in flight.
    @State private var busy: Set<String> = []
    @State private var confirmShare: Assistant.Fact?
    @State private var showKey = false

    struct FactDraft: Identifiable {
        var id: Int?
        var text: String
        var topic: String
    }

    private var topics: [(String, [Assistant.Fact])] {
        Dictionary(grouping: facts) { $0.topic.isEmpty ? "General" : $0.topic.capitalized }
            .sorted { $0.key < $1.key }
    }

    private var prefs: [Bridge.Preference]? {
        if case .list(let list) = shared { return list }
        return nil
    }

    private var sentence: String {
        let count = facts.count == 1 ? "1 fact." : "\(facts.count) facts."
        return "\(count) Only the model on your Mac reads them, unless you share one with Claude."
    }

    var body: some View {
        List {
            Group {
                if let error {
                    Section {
                        Text(verbatim: error)
                            .font(.footnote)
                            .foregroundStyle(Theme.warning)
                    }
                } else if loaded {
                    Section {
                        Text(verbatim: facts.isEmpty
                             ? "No facts yet. Tell the assistant something to remember, or add one here."
                             : sentence)
                            .font(.footnote)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                ForEach(topics, id: \.0) { topic, items in
                    Section(topic) {
                        ForEach(items) { fact in row(fact) }
                    }
                }
                if loaded, error == nil { claudeSection }
            }
            .listRowBackground(Theme.surface)
        }
        // The accent is for the primary action only (design 6.1), so an on switch is green.
        .tint(Theme.online)
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("About me")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { editing = FactDraft(id: nil, text: "", topic: "") } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Add a fact")
            }
        }
        .refreshable { await load() }
        .task { await load() }
        .sheet(item: $editing) { draft in
            FactEditSheet(draft: draft) { saved in
                editing = nil
                Task { await save(saved) }
            }
        }
        .sheet(isPresented: $showKey) { ApprovalKeySheet() }
        .confirmationDialog("Share this fact with Claude?", isPresented: Binding(
            get: { confirmShare != nil }, set: { if !$0 { confirmShare = nil } }
        ), titleVisibility: .visible, presenting: confirmShare) { fact in
            Button("Share with Claude") { Task { await share(fact) } }
        } message: { _ in
            Text("Claude reads shared facts when it answers a question for you. You can stop sharing at any time.")
        }
    }

    private func row(_ fact: Assistant.Fact) -> some View {
        let pref = prefs.flatMap { Bridge.preference(for: fact, in: $0) }
        let text = Bridge.shareableText(fact.text)
        return VStack(alignment: .leading, spacing: Theme.Space.s) {
            Button { editing = FactDraft(id: fact.id, text: fact.text, topic: fact.topic) } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: fact.text)
                        .foregroundStyle(Theme.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(verbatim: subtitle(fact, shared: pref != nil, shareable: text != nil))
                        .font(.caption)
                        .foregroundStyle(Theme.textTertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if prefs != nil, let text {
                Toggle(isOn: Binding(
                    get: { pref != nil },
                    set: { on in
                        if on { confirmShare = fact } else if let pref { Task { await unshare(pref) } }
                    }
                )) {
                    Text("Share with Claude")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                }
                .disabled(busy.contains(text) || pref.map { busy.contains($0.id) } == true)
            }
        }
        .swipeActions {
            Button("Delete", role: .destructive) { Task { await delete(fact) } }
        }
    }

    private func subtitle(_ fact: Assistant.Fact, shared: Bool, shareable: Bool) -> String {
        if shared { return "Shared with Claude" }
        if prefs != nil, !shareable { return "Shorten it to one line to share it with Claude" }
        let when = Assistant.shortTime(fact.updatedAt)
        return fact.source == "chat" ? "From a chat · \(when)" : "Added by you · \(when)"
    }

    /// Shared lines that match no fact, the sharing state when it is unknown, and the approval key.
    @ViewBuilder private var claudeSection: some View {
        Section {
            if let prefs {
                ForEach(Bridge.unmatched(prefs, facts: facts), id: \.id) { pref in
                    Toggle(isOn: Binding(get: { true }, set: { if !$0 { Task { await unshare(pref) } } })) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: pref.text).foregroundStyle(Theme.textPrimary)
                            Text("Shared, not in About me").font(.caption).foregroundStyle(Theme.textTertiary)
                        }
                    }
                    .disabled(busy.contains(pref.id))
                }
            } else if let sharingNote {
                Text(verbatim: sharingNote)
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
            }
            Button { showKey = true } label: {
                HStack(spacing: Theme.Space.m) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Approval key").foregroundStyle(Theme.textPrimary)
                        Text(ApprovalKey.exists ? "Made on this iPhone" : "Not made yet")
                            .font(.caption)
                            .foregroundStyle(Theme.textTertiary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.textTertiary)
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        } header: {
            Text("Claude")
        }
    }

    private func load() async {
        #if DEBUG
        // Synthetic facts for simulator screenshots, where no Mac answers. Debug builds only.
        if ProcessInfo.processInfo.arguments.contains("-KessikSampleFacts") {
            let t = "2026-12-10T09:00:00-05:00"
            facts = [
                Assistant.Fact(id: 1, text: "Prefers SwiftUI over UIKit", topic: "work", source: "manual", updatedAt: t),
                Assistant.Fact(id: 2, text: "Likes short replies with the answer first", topic: "work", source: "chat", updatedAt: t),
                Assistant.Fact(id: 3, text: "My gym closes at 10 pm", topic: "home", source: "manual", updatedAt: t),
            ]
            shared = .list([Bridge.Preference(id: "p1", text: "Prefers SwiftUI over UIKit"),
                            Bridge.Preference(id: "p2", text: "Uses metric units")])
            loaded = true
            return
        }
        #endif
        guard let mac = store.activeMac else { return }
        do {
            facts = try await assistant.call(AssistantReply.Facts.self, to: mac, user: user, "facts").facts
            error = nil
        } catch {
            self.error = BridgeLink.message(for: error, host: AssistantLink.host(for: mac, user: user))
        }
        loaded = true
        await loadShared(mac: mac)
    }

    private func loadShared(mac: Host) async {
        do {
            let result = try await BridgeLink(link: link).preferences()
            shared = result
            sharingNote = nil
            if result == .unreadable {
                shared = nil
                sharingNote = "Shared facts cannot be read now. Pull to try again."
            }
        } catch is MacLink.NeedsLogin {
            shared = nil
            sharingNote = "Log in on Sessions to share facts with Claude."
        } catch {
            shared = nil
            sharingNote = BridgeLink.message(for: error, host: mac)
        }
    }

    private func share(_ fact: Assistant.Fact) async {
        guard let mac = store.activeMac, let text = Bridge.shareableText(fact.text) else { return }
        busy.insert(text)
        defer { busy.remove(text) }
        do {
            let id = try await BridgeLink(link: link).share(text)
            if case .list(var list) = shared {
                list.append(Bridge.Preference(id: id, text: text))
                shared = .list(list)
            }
            error = nil
        } catch {
            self.error = BridgeLink.message(for: error, host: mac)
        }
    }

    private func unshare(_ pref: Bridge.Preference) async {
        guard let mac = store.activeMac else { return }
        busy.insert(pref.id)
        defer { busy.remove(pref.id) }
        do {
            try await BridgeLink(link: link).unshare(pref.id)
            if case .list(let list) = shared { shared = .list(list.filter { $0.id != pref.id }) }
            error = nil
        } catch {
            self.error = BridgeLink.message(for: error, host: mac)
        }
    }

    /// After a shared fact changes or goes, its old text stops being shared, so Claude never reads
    /// a line that About me no longer shows. Sharing the new text is Zach's own tap.
    private func unshareStale(_ pref: Bridge.Preference?, keeping remaining: [Assistant.Fact]) async {
        guard let pref, !remaining.contains(where: { Bridge.shareableText($0.text) == pref.text }) else { return }
        await unshare(pref)
    }

    private func save(_ draft: FactDraft) async {
        guard let mac = store.activeMac else { return }
        let payload: [String: Any] = ["text": draft.text, "topic": draft.topic]
        let old = draft.id.flatMap { id in facts.first { $0.id == id } }
        let oldPref = old.flatMap { fact in prefs.flatMap { Bridge.preference(for: fact, in: $0) } }
        do {
            if let id = draft.id {
                _ = try await assistant.call(AssistantReply.Empty.self, to: mac, user: user, "fact-edit", [id], payload: payload)
            } else {
                _ = try await assistant.call(AssistantReply.Added.self, to: mac, user: user, "fact-add", payload: payload)
            }
            if let oldPref, Bridge.shareableText(draft.text) != oldPref.text {
                await unshareStale(oldPref, keeping: facts.filter { $0.id != draft.id })
            }
            await load()
        } catch {
            self.error = BridgeLink.message(for: error, host: AssistantLink.host(for: mac, user: user))
        }
    }

    private func delete(_ fact: Assistant.Fact) async {
        guard let mac = store.activeMac else { return }
        let pref = prefs.flatMap { Bridge.preference(for: fact, in: $0) }
        do {
            _ = try await assistant.call(AssistantReply.Empty.self, to: mac, user: user, "fact-del", [fact.id])
            facts.removeAll { $0.id == fact.id }
            await unshareStale(pref, keeping: facts)
        } catch {
            self.error = BridgeLink.message(for: error, host: AssistantLink.host(for: mac, user: user))
        }
    }
}

struct FactEditSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State var draft: FactsView.FactDraft
    var onSave: (FactsView.FactDraft) -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("My gym closes at 10 pm", text: $draft.text, axis: .vertical)
                        .lineLimit(2...6)
                } header: {
                    Text("Fact")
                } footer: {
                    Text("One short sentence. Do not store passwords, card numbers or codes.")
                }
                Section("Topic") {
                    TextField("car, home, health, work", text: $draft.topic)
                        .textInputAutocapitalization(.never)
                }
            }
            .navigationTitle(draft.id == nil ? "New fact" : "Edit fact")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { onSave(draft) }
                        .disabled(draft.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

/// Makes the approval keys once and shows the lines Zach adds to `approval-keys.txt` himself.
/// Kessik never writes the library file: a key is trusted only after Zach pushes it.
struct ApprovalKeySheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var lines: [String]? = ApprovalKey.lines()
    @State private var note: String?
    @State private var confirmNew = false

    var body: some View {
        Group {
            if !ApprovalKey.isAvailable {
                SheetScaffold(title: "Approval key", context: "This iPhone has no Secure Enclave, so it cannot sign approvals.",
                              primary: CalmAction("Close") { dismiss() }) { EmptyView() }
            } else if let lines {
                SheetScaffold(title: "Approval key",
                              context: "Add these two lines to approval-keys.txt in your library, then push it. Kessik signs your approvals with these keys, and the keys stay on this iPhone.",
                              primary: CalmAction("Copy lines") {
                                  UIPasteboard.general.string = lines.joined(separator: "\n")
                                  note = "Copied."
                              },
                              secondary: CalmAction("Make new keys", role: .plain) { confirmNew = true }) {
                    VStack(alignment: .leading, spacing: Theme.Space.m) {
                        InsetQuote(text: lines.joined(separator: "\n"), mono: true)
                        noteText
                    }
                }
            } else {
                SheetScaffold(title: "Approval key",
                              context: "Kessik signs the approvals that need you with keys made on this iPhone. They are apart from your login key.",
                              primary: CalmAction("Make keys") { make() }) { noteText }
            }
        }
        .confirmationDialog("Make new keys?", isPresented: $confirmNew, titleVisibility: .visible) {
            Button("Make new keys", role: .destructive) { make() }
        } message: {
            Text("The old keys stop working. Replace the lines in approval-keys.txt with the new ones.")
        }
    }

    @ViewBuilder private var noteText: some View {
        if let note {
            Text(verbatim: note)
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func make() {
        do {
            lines = try ApprovalKey.generate()
            note = nil
        } catch {
            note = error.localizedDescription
        }
    }
}
