import SwiftUI

/// The sharing rules of About me, apart from the view so they test with a fake bridge.
/// - Only Zach's tap calls `prefs-add`. Editing a fact never shares its new text.
/// - After a call whose result is unknown (it threw), the list is read again before any other call,
///   so the switch shows the truth and a second `prefs-add` never follows an unknown first one.
/// - `message` is the calm sentence of the last sharing problem. Reading the list never clears it;
///   the next share or unshare that works does.
@MainActor
@Observable
final class FactSharing {
    static let mayStillBeShared = "The old text may still be shared with Claude. Check the Claude section when it shows again."
    static let unreadable = "Shared facts cannot be read now. Pull to try again."
    static let needsLogin = "Log in on Sessions to share facts with Claude."

    /// The shareable preferences, or nil while unknown (`note` says why).
    private(set) var shared: Bridge.Shared?
    private(set) var note: String?
    private(set) var message: String?
    /// Texts and preference ids with a call in flight.
    private(set) var busy: Set<String> = []
    @ObservationIgnored var describe: (Error) -> String = { $0.localizedDescription }

    var prefs: [Bridge.Preference]? {
        if case .list(let list) = shared { return list }
        return nil
    }

    func preference(for fact: Assistant.Fact) -> Bridge.Preference? {
        prefs.flatMap { Bridge.preference(for: fact, in: $0) }
    }

    /// For screenshots on a simulator with no Mac (Debug builds only).
    func show(_ list: [Bridge.Preference]) {
        shared = .list(list)
        note = nil
    }

    func load(via bridge: PreferenceBridge) async {
        do {
            let result = try await bridge.preferences()
            if result == .unreadable {
                shared = nil
                note = Self.unreadable
            } else {
                shared = result
                note = nil
            }
        } catch is MacLink.NeedsLogin {
            shared = nil
            note = Self.needsLogin
        } catch {
            shared = nil
            note = describe(error)
        }
    }

    /// Shares the fact's text. Only while the list is known and no call for this text runs.
    func share(_ fact: Assistant.Fact, via bridge: PreferenceBridge) async {
        guard let list = prefs, let text = Bridge.shareableText(fact.text), !busy.contains(text),
              !list.contains(where: { $0.text == text }) else { return }
        busy.insert(text)
        defer { busy.remove(text) }
        do {
            let id = try await bridge.share(text)
            if case .list(let now) = shared { shared = .list(now + [Bridge.Preference(id: id, text: text)]) }
            message = nil
        } catch {
            message = describe(error)
            await reload(via: bridge)
        }
    }

    /// Stops sharing one line. False when the bridge refused or the result is unknown; the list is
    /// then read again, so a line that is still shared keeps its switch on.
    @discardableResult
    func unshare(_ pref: Bridge.Preference, via bridge: PreferenceBridge) async -> Bool {
        guard !busy.contains(pref.id) else { return false }
        busy.insert(pref.id)
        defer { busy.remove(pref.id) }
        do {
            try await bridge.unshare(pref)
            if case .list(let list) = shared { shared = .list(list.filter { $0.id != pref.id }) }
            message = nil
            return true
        } catch {
            message = describe(error)
            await reload(via: bridge)
            return false
        }
    }

    /// After a fact was edited (`newText`) or deleted (`newText` nil): its old line stops being shared,
    /// unless another fact still has that text. The new text is never shared here. When the list is
    /// unknown, the person is told that the old line may still be shared.
    func afterChange(old: Assistant.Fact, newText: String?, remaining: [Assistant.Fact], via bridge: PreferenceBridge) async {
        let changed = newText.map { Bridge.shareableText($0) != Bridge.shareableText(old.text) } ?? true
        guard changed else { return }
        guard prefs != nil else {
            message = Self.mayStillBeShared
            return
        }
        guard let pref = preference(for: old),
              !remaining.contains(where: { Bridge.shareableText($0.text) == pref.text }) else { return }
        await unshare(pref, via: bridge)
    }

    /// Hides the switches until the list is read again.
    private func reload(via bridge: PreferenceBridge) async {
        shared = nil
        note = nil
        await load(via: bridge)
    }
}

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
    @State private var reading = false
    @State private var error: String?
    @State private var editing: FactDraft?
    @State private var sharing = FactSharing()
    @State private var confirmShare: Assistant.Fact?
    @State private var showKey = false
    /// The optional page check uses a separate authentication context.
    @State private var gate = PageGate(reason: "Open About me", required: AppLock.aboutMeEnabled())

    struct FactDraft: Identifiable {
        var id: Int?
        var text: String
        var topic: String
    }

    private var bridge: BridgeLink { BridgeLink(link: link) }

    private var topics: [(String, [Assistant.Fact])] {
        Dictionary(grouping: facts) { $0.topic.isEmpty ? "General" : $0.topic.capitalized }
            .sorted { $0.key < $1.key }
    }

    private var sentence: String {
        let count = facts.count == 1 ? "1 fact." : "\(facts.count) facts."
        return "\(count) Only the model on your Mac reads them, unless you share one with Claude."
    }

    /// With the page lock on, no fact is read or shown until Face ID passes. A failed or canceled check shows a locked state
    /// with a retry. Each new open asks again.
    var body: some View {
        Group {
            if gate.showsContent {
                factList
            } else {
                VStack {
                    Spacer()
                    CalmState(gate.state == .checking
                              ? .loading("Checking Face ID...")
                              : .error("About me is locked. Face ID opens it.",
                                       CalmAction("Try again") { Task { await gate.check() } }))
                    Spacer()
                }
                .frame(maxWidth: .infinity)
                .background(Theme.background)
                .navigationTitle("About me")
            }
        }
        .task { await gate.check() }
        .onDisappear { gate.close() }
        // A lock of the app closes About me too; the unlock that follows asks for it again.
        .onChange(of: AppLock.shared.isLocked) { _, locked in Task { await gate.appLockChanged(locked: locked) } }
    }

    private var factList: some View {
        List {
            Group {
                if let problem = error ?? sharing.message {
                    Section {
                        Text(verbatim: problem)
                            .font(.appFootnote)
                            .foregroundStyle(Theme.warning)
                    }
                } else if facts.isEmpty {
                    ListPlaceholder(loading: !loaded || reading, name: "facts",
                                    empty: .init(symbol: "person.crop.circle", title: "No facts yet",
                                                 detail: "Tap the plus button or tell the assistant what to remember."))
                        .plainRow()
                } else {
                    Section {
                        Text(verbatim: sentence)
                            .font(.appFootnote)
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
        // No pull to refresh in a sheet: a pull down closes it (owner, 2026-12-11). It loads on open.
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
            Button("Share with Claude") { Task { await sharing.share(fact, via: bridge) } }
        } message: { _ in
            Text("Claude reads shared facts when it answers a question for you. You can stop sharing at any time.")
        }
    }

    private func row(_ fact: Assistant.Fact) -> some View {
        let pref = sharing.preference(for: fact)
        let text = Bridge.shareableText(fact.text)
        return VStack(alignment: .leading, spacing: Theme.Space.s) {
            Button { editing = FactDraft(id: fact.id, text: fact.text, topic: fact.topic) } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: fact.text)
                        .foregroundStyle(Theme.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(verbatim: subtitle(fact, shareable: text != nil))
                        .font(.appCaption)
                        .foregroundStyle(Theme.textTertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if sharing.prefs != nil, let text {
                // One line says the state: "Shared with Claude" when on, "Share with Claude" when off.
                Toggle(isOn: Binding(
                    get: { pref != nil },
                    set: { on in
                        if on { confirmShare = fact } else if let pref { Task { await sharing.unshare(pref, via: bridge) } }
                    }
                )) {
                    Text(pref != nil ? "Shared with Claude" : "Share with Claude")
                        .font(.appSubheadline)
                        .foregroundStyle(Theme.textSecondary)
                }
                .disabled(sharing.busy.contains(text) || pref.map { sharing.busy.contains($0.id) } == true)
            }
        }
        .swipeActions {
            Button("Delete", role: .destructive) { Task { await delete(fact) } }
        }
    }

    private func subtitle(_ fact: Assistant.Fact, shareable: Bool) -> String {
        if sharing.prefs != nil, !shareable { return "Shorten it to one line to share it with Claude" }
        let when = Assistant.shortTime(fact.updatedAt)
        return fact.source == "chat" ? "From a chat · \(when)" : "Added by you · \(when)"
    }

    /// Shared lines that match no fact, the sharing state when it is unknown, and the approval key.
    @ViewBuilder private var claudeSection: some View {
        Section {
            if let prefs = sharing.prefs {
                ForEach(Bridge.unmatched(prefs, facts: facts), id: \.id) { pref in
                    Toggle(isOn: Binding(get: { true }, set: { if !$0 { Task { await sharing.unshare(pref, via: bridge) } } })) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: pref.text).foregroundStyle(Theme.textPrimary)
                            Text("Shared, not in About me").font(.appCaption).foregroundStyle(Theme.textTertiary)
                        }
                    }
                    .disabled(sharing.busy.contains(pref.id))
                }
            } else if let note = sharing.note {
                Text(verbatim: note)
                    .font(.appFootnote)
                    .foregroundStyle(Theme.textSecondary)
            }
            Button { showKey = true } label: {
                HStack(spacing: Theme.Space.m) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Approval key").foregroundStyle(Theme.textPrimary)
                        Text(ApprovalKey.exists ? "Made on this iPhone" : "Not made yet")
                            .font(.appCaption)
                            .foregroundStyle(Theme.textTertiary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.right")
                        .font(.appFootnote.weight(.semibold))
                        .foregroundStyle(Theme.textQuaternary)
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
        // A locked page must pass its own check before reading any fact.
        guard gate.showsContent else { return }
        reading = true
        defer { reading = false }
        #if DEBUG
        // Synthetic facts for simulator screenshots, where no Mac answers. Debug builds only.
        if SampleFlag.on("-KessikSampleFacts") {
            let t = "2026-12-10T09:00:00-05:00"
            facts = [
                Assistant.Fact(id: 1, text: "Prefers SwiftUI over UIKit", topic: "work", source: "manual", updatedAt: t),
                Assistant.Fact(id: 2, text: "Likes short replies with the answer first", topic: "work", source: "chat", updatedAt: t),
                Assistant.Fact(id: 3, text: "My gym closes at 10 pm", topic: "home", source: "manual", updatedAt: t),
            ]
            sharing.show([Bridge.Preference(id: "p1", text: "Prefers SwiftUI over UIKit"),
                          Bridge.Preference(id: "p2", text: "Uses metric units")])
            loaded = true
            return
        }
        #endif
        guard let mac = store.activeMac else {
            error = "Choose a Mac in Settings to see your facts."
            return
        }
        sharing.describe = { BridgeLink.message(for: $0, host: mac) }
        do {
            facts = try await assistant.call(AssistantReply.Facts.self, to: mac, user: user, "facts").facts
            error = nil
        } catch {
            self.error = BridgeLink.message(for: error, host: AssistantLink.host(for: mac, user: user))
        }
        loaded = true
        await sharing.load(via: bridge)
    }

    private func save(_ draft: FactDraft) async {
        guard let mac = store.activeMac else { return }
        let payload: [String: Any] = ["text": draft.text, "topic": draft.topic]
        let old = draft.id.flatMap { id in facts.first { $0.id == id } }
        do {
            if let id = draft.id {
                _ = try await assistant.call(AssistantReply.Empty.self, to: mac, user: user, "fact-edit", [id], payload: payload)
            } else {
                _ = try await assistant.call(AssistantReply.Added.self, to: mac, user: user, "fact-add", payload: payload)
            }
            if let old {
                await sharing.afterChange(old: old, newText: draft.text, remaining: facts.filter { $0.id != old.id }, via: bridge)
            }
            await load()
        } catch {
            self.error = BridgeLink.message(for: error, host: AssistantLink.host(for: mac, user: user))
        }
    }

    private func delete(_ fact: Assistant.Fact) async {
        guard let mac = store.activeMac else { return }
        do {
            _ = try await assistant.call(AssistantReply.Empty.self, to: mac, user: user, "fact-del", [fact.id])
            facts.removeAll { $0.id == fact.id }
            await sharing.afterChange(old: fact, newText: nil, remaining: facts, via: bridge)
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

/// Makes the approval key once and shows the one line Zach adds to `approval-keys.txt` himself.
/// Kessik never writes the library file: a key is trusted only after Zach pushes it. When the Mac
/// reported a new host id, the sheet also offers to trust it, with one tap.
struct ApprovalKeySheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppStore.self) private var store
    @State private var lines: [String]? = ApprovalKey.lines()
    @State private var note: String?
    @State private var confirmNew = false
    @State private var pending: String?

    var body: some View {
        Group {
            if !ApprovalKey.isAvailable {
                SheetScaffold(title: "Approval key", context: "This iPhone has no Secure Enclave, so it cannot sign approvals.",
                              primary: CalmAction("Close") { dismiss() }) { EmptyView() }
            } else if let lines {
                SheetScaffold(title: "Approval key",
                              context: "Add this line to approval-keys.txt in your library, then push it. Kessik signs your approvals with this key after Face ID, and the key stays on this iPhone.",
                              primary: CalmAction("Copy line") {
                                  UIPasteboard.general.string = lines.joined(separator: "\n")
                                  note = "Copied."
                              },
                              secondary: CalmAction("Make a new key", role: .plain) { confirmNew = true }) {
                    VStack(alignment: .leading, spacing: Theme.Space.m) {
                        InsetQuote(text: lines.joined(separator: "\n"), mono: true)
                        pinNotice
                        noteText
                    }
                }
            } else {
                SheetScaffold(title: "Approval key",
                              context: "Kessik signs the approvals that need you with a key made on this iPhone, after Face ID. It is apart from your login key.",
                              primary: CalmAction("Make key") { make() }) {
                    VStack(alignment: .leading, spacing: Theme.Space.m) {
                        pinNotice
                        noteText
                    }
                }
            }
        }
        .onAppear { pending = store.activeMac.flatMap { Approval.HostPin().pending(for: $0.id) } }
        .confirmationDialog("Make a new key?", isPresented: $confirmNew, titleVisibility: .visible) {
            Button("Make a new key", role: .destructive) { make() }
        } message: {
            Text("The old key stops working. Replace its line in approval-keys.txt with the new one.")
        }
    }

    @ViewBuilder private var pinNotice: some View {
        if pending != nil, let mac = store.activeMac {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                Text("This Mac reports a new id. Trust it only if you reset or replaced the Mac.")
                    .font(.appFootnote)
                    .foregroundStyle(Theme.warning)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Trust this Mac's new id") {
                    Approval.HostPin().trustPending(for: mac.id)
                    pending = nil
                    note = "Kessik signs for this Mac again."
                }
                .buttonStyle(.calmPlain)
            }
        }
    }

    @ViewBuilder private var noteText: some View {
        if let note {
            Text(verbatim: note)
                .font(.appFootnote)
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
