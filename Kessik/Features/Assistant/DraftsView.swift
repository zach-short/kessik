import SwiftUI

/// The mail loop's shadow drafts: what it would have saved in your mailbox. Mark each one good or bad.
/// A note on a review becomes a note about that sender, which the router and the drafter read for
/// every later email from them; drafts marked good become examples of Zach's voice.
struct DraftsView: View {
    @Environment(AppStore.self) private var store
    @AppStorage(SettingsKey.assistantUser) private var user = "agent"

    var body: some View {
        DraftsPage()
            .id(AssistantListAccount(store.activeMac, user))
    }
}

private struct DraftsPage: View {
    @Environment(AppStore.self) private var store
    @Environment(AssistantLink.self) private var assistant
    @AppStorage(SettingsKey.assistantUser) private var user = "agent"
    @State private var drafts: [Assistant.Draft] = []
    @State private var loaded = false
    @State private var reading = false
    @State private var failure: String?
    @State private var source: AssistantListAccount?
    @State private var request = UUID()
    private var readHost: Host? {
        #if DEBUG && targetEnvironment(simulator) && KESSIK_HOME
        if let fixture = ListReadFixture.active { return fixture.host }
        #endif
        return store.activeMac
    }
    @State private var error: String?
    @State private var open: Assistant.Draft?
    @State private var saving = false
    @State private var pendingReviews = Set<Int>()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The note the last review saved, shown at the top so Zach sees what the loop took from it.
    @State private var learned: Assistant.SenderNote?

    private var toReview: Int { drafts.filter { $0.review == nil }.count }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                if failure != nil || (reading && !drafts.isEmpty) {
                    ListReadStatus(name: "drafts", loaded: loaded, reading: reading, failure: failure,
                                   saved: !pendingReviews.isEmpty) {
                        Task { await load() }
                    }
                } else if drafts.isEmpty {
                    ListPlaceholder(loading: !loaded || reading, name: "drafts",
                                    empty: .init(symbol: "envelope", title: "No shadow drafts yet.",
                                                 detail: "When an email needs a reply, the assistant saves a draft here."))
                }
                if let error { Notice.failure(error) }
                if let learned {
                    Notice(DraftsView.learnedText(learned), icon: "brain", tone: .info)
                }
                if loaded, !drafts.isEmpty {
                    VStack(alignment: .leading, spacing: Theme.Space.xs) {
                        Text("\(toReview)")
                            .font(.appLargeTitle.weight(.bold))
                            .foregroundStyle(Theme.textPrimary)
                        Text(toReview == 1 ? "draft to review" : "drafts to review")
                            .font(.appSubheadline)
                            .foregroundStyle(Theme.textSecondary)
                    }
                    .padding(.vertical, Theme.Space.xs)
                }
                if !drafts.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(Array(drafts.enumerated()), id: \.element.id) { index, draft in
                            if index > 0 {
                                Divider().overlay(Theme.stroke).padding(.leading, Theme.Space.l + 40 + Theme.Space.m)
                            }
                            Button { open = draft } label: { DraftRow(draft: draft) }
                                .buttonStyle(.plain)
                                .disabled(saving || reading || pendingReviews.contains(draft.id))
                        }
                    }
                    .card()
                }
            }
            .padding(.horizontal, Theme.Space.l)
            .padding(.vertical, Theme.Space.m)
        }
        .background(Theme.background)
        .navigationTitle("Shadow drafts")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu("More", systemImage: "ellipsis.circle") {
                    NavigationLink { SenderNotesView() } label: { Label("What it learned", systemImage: "brain") }
                    NavigationLink { MailAccountsView() } label: { Label("Name accounts", systemImage: "tray.2") }
                }
            }
        }
        // No pull to refresh in a sheet: a pull down closes it (owner, 2026-12-11). It loads on open.
        .task { await load() }
        .transaction { if reduceMotion { $0.disablesAnimations = true } }
        .sheet(item: $open) { draft in
            DraftReviewSheet(draft: draft) { verdict, classOK, note in
                open = nil
                Task { await mark(draft, verdict: verdict, classOK: classOK, note: note) }
            }
        }
    }

    private func load() async {
        let account = AssistantListAccount(readHost, user)
        if source != account {
            source = account
            loaded = false
            drafts = []
            learned = nil; open = nil; pendingReviews.removeAll()
            error = nil
        } else if reading {
            return
        }
        let token = UUID()
        request = token
        failure = nil
        guard let mac = readHost else {
            reading = false
            failure = "Select a Mac in Settings to connect."
            return
        }
        reading = true
        defer { if request == token { reading = false } }
        do {
            let result = try await assistant.call(AssistantReply.Drafts.self, to: mac, user: user, "drafts", [50]).drafts
            guard request == token, account == AssistantListAccount(readHost, user) else { return }
            drafts = result
            loaded = true
            pendingReviews.removeAll()
        } catch {
            guard request == token, account == AssistantListAccount(readHost, user) else { return }
            failure = SSHSession.message(for: error, host: AssistantLink.host(for: mac, user: user))
        }
        reading = false
        #if DEBUG && targetEnvironment(simulator) && KESSIK_HOME
        await ListReadFixture.active?.didLoad("drafts 50") { await load() }
        #endif
    }

    private func mark(_ draft: Assistant.Draft, verdict: String, classOK: Bool?, note: String) async {
        guard let mac = readHost, !saving, !reading, !pendingReviews.contains(draft.id),
              source == AssistantListAccount(mac, user) else { return }
        let account = source
        saving = true
        defer { saving = false }
        self.error = nil
        var payload: [String: Any] = ["verdict": verdict, "note": note]
        payload["class_ok"] = classOK.map { $0 as Any } ?? NSNull()
        do {
            let reply = try await assistant.call(AssistantReply.Learned.self, to: mac, user: user, "draft-mark", [draft.id], payload: payload)
            guard account == AssistantListAccount(readHost, user) else { return }
            pendingReviews.insert(draft.id)
            withAnimation(reduceMotion ? nil : .default) { learned = reply.learned }
            await load()
        } catch {
            guard account == AssistantListAccount(readHost, user) else { return }
            self.error = SSHSession.message(for: error, host: AssistantLink.host(for: mac, user: user))
        }
    }
}

extension DraftsView {
    static func learnedText(_ note: Assistant.SenderNote) -> String {
        var parts: [String] = []
        if !note.text.isEmpty { parts.append(note.text) }
        if let cls = note.wrongClass { parts.append("Not \(cls).") }
        return "Saved for \(note.sender): " + parts.joined(separator: " ") + " Later drafts for this sender use it."
    }
}

/// What the mail loop learned, one note per sender per review. A swipe deletes a note, and the loop
/// stops using it on the next email.
struct SenderNotesView: View {
    @Environment(AppStore.self) private var store
    @Environment(AssistantLink.self) private var assistant
    @AppStorage(SettingsKey.assistantUser) private var user = "agent"
    @State private var notes: [Assistant.SenderNote] = []
    @State private var loading = true
    @State private var error: String?

    var body: some View {
        List {
            if let error {
                Text(verbatim: error).font(.appFootnote).foregroundStyle(Theme.warning)
            } else if notes.isEmpty {
                ListPlaceholder(loading: loading, name: "sender notes",
                                empty: .init(symbol: "note.text", title: "No sender notes yet",
                                             detail: "Write a note when you review a draft to guide future replies."))
                    .plainRow()
            }
            ForEach(notes) { note in
                VStack(alignment: .leading, spacing: 2) {
                    Text(note.sender).font(.appSubheadline.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                    if !note.text.isEmpty { Text(note.text).font(.appSubheadline).foregroundStyle(Theme.textSecondary) }
                    if let cls = note.wrongClass {
                        Text("Not \(cls)").font(.appCaption).foregroundStyle(Theme.textTertiary)
                    }
                }
                .listRowBackground(Theme.surface)
                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                    Button(role: .destructive) { Task { await delete(note) } } label: { Label("Delete", systemImage: "trash") }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("What it learned")
        .navigationBarTitleDisplayMode(.inline)
        // No pull to refresh in a sheet: a pull down closes it (owner, 2026-12-11). It loads on open.
        .task { await load() }
    }

    private func load() async {
        loading = true
        defer { loading = false }
        guard let mac = store.activeMac else {
            error = "Select a Mac in Settings to connect."
            return
        }
        do {
            notes = try await assistant.call(AssistantReply.SenderNotes.self, to: mac, user: user, "sender-notes").notes
            error = nil
        } catch {
            self.error = SSHSession.message(for: error, host: AssistantLink.host(for: mac, user: user))
        }
    }

    private func delete(_ note: Assistant.SenderNote) async {
        guard let mac = store.activeMac else { return }
        loading = true
        withAnimation { notes.removeAll { $0.id == note.id } }
        _ = try? await assistant.call(AssistantReply.Empty.self, to: mac, user: user, "sender-note-del", [note.id])
        await load()
    }
}

/// Zach's own names for his mail accounts. The name shows on every draft in place of the key.
struct MailAccountsView: View {
    @Environment(AppStore.self) private var store
    @Environment(AssistantLink.self) private var assistant
    @AppStorage(SettingsKey.assistantUser) private var user = "agent"
    @State private var loading = true
    @State private var accounts: [Assistant.MailAccount] = []
    @State private var names: [String: String] = [:]
    @State private var error: String?

    var body: some View {
        Form {
            if let error {
                Text(verbatim: error).font(.appFootnote).foregroundStyle(Theme.warning)
            } else if accounts.isEmpty {
                ListPlaceholder(loading: loading, name: "mail accounts",
                                empty: .init(symbol: "tray.2", title: "No mail accounts",
                                             detail: "When your Mac lists an account, you can give it a name here."))
                    .plainRow()
            }
            ForEach(accounts) { account in
                Section {
                    TextField("Name, such as Work", text: Binding(
                        get: { names[account.id] ?? account.name },
                        set: { names[account.id] = $0 }))
                        .submitLabel(.done)
                        .onSubmit { Task { await save(account) } }
                } header: {
                    Text(account.address.isEmpty ? account.id : "\(account.id) · \(account.address)")
                }
                .listRowBackground(Theme.surface)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Name accounts")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .onDisappear {
            let changed = accounts.filter { names[$0.id] != nil && names[$0.id] != $0.name }
            Task { for account in changed { await save(account) } }
        }
    }

    private func load() async {
        loading = true
        defer { loading = false }
        guard let mac = store.activeMac else {
            error = "Select a Mac in Settings to connect."
            return
        }
        do {
            accounts = try await assistant.call(AssistantReply.Accounts.self, to: mac, user: user, "accounts").accounts
            error = nil
        } catch {
            self.error = SSHSession.message(for: error, host: AssistantLink.host(for: mac, user: user))
        }
    }

    private func save(_ account: Assistant.MailAccount) async {
        guard let mac = store.activeMac, let name = names[account.id] else { return }
        do {
            _ = try await assistant.call(AssistantReply.Empty.self, to: mac, user: user, "account-name",
                                         payload: ["account": account.id, "name": name])
        } catch {
            self.error = SSHSession.message(for: error, host: AssistantLink.host(for: mac, user: user))
        }
    }
}

struct DraftRow: View {
    var draft: Assistant.Draft

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Space.m) {
            Image(systemName: draft.isEvent ? "calendar.badge.clock" : "envelope")
                .font(.appBody.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 40, height: 40)
                .background(Theme.surfaceRaised, in: RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(draft.subject.isEmpty ? "(no subject)" : draft.subject)
                    .font(.appHeadline)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                Text(Self.name(draft.sender))
                    .font(.appFootnote)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                Text(draft.isEvent ? (draft.event?["title"] ?? "Held time") : draft.body)
                    .font(.appFootnote)
                    .foregroundStyle(Theme.textTertiary)
                    .lineLimit(2)
            }
            Spacer(minLength: Theme.Space.xs)
            VStack(alignment: .trailing, spacing: Theme.Space.xs) {
                Text(Assistant.shortTime(draft.createdAt))
                    .font(.appCaption)
                    .foregroundStyle(Theme.textTertiary)
                if let review = draft.review {
                    Image(systemName: review.verdict == "good" ? "hand.thumbsup.fill" : "hand.thumbsdown.fill")
                        .foregroundStyle(review.verdict == "good" ? Theme.online : Theme.warning)
                        .accessibilityLabel(review.verdict == "good" ? "Marked good" : "Marked bad")
                } else if draft.urgent {
                    Chip(text: "Urgent", color: Theme.warning)
                }
            }
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, Theme.Space.m)
        .contentShape(Rectangle())
    }

    /// `"Pat Lee" <pat@x.com>` → `Pat Lee`.
    static func name(_ sender: String) -> String {
        let trimmed = sender.components(separatedBy: "<").first?.trimmingCharacters(in: .whitespaces) ?? sender
        let name = trimmed.trimmingCharacters(in: CharacterSet(charactersIn: "\""))
        return name.isEmpty ? sender : name
    }
}

/// One draft in full, with the mail it answers, and the review controls.
struct DraftReviewSheet: View {
    @Environment(\.dismiss) private var dismiss
    var draft: Assistant.Draft
    var onMark: (_ verdict: String, _ classOK: Bool?, _ note: String) -> Void
    @State private var note: String
    @State private var classWrong: Bool

    init(draft: Assistant.Draft, onMark: @escaping (_ verdict: String, _ classOK: Bool?, _ note: String) -> Void) {
        self.draft = draft
        self.onMark = onMark
        _note = State(initialValue: draft.review?.note ?? "")
        _classWrong = State(initialValue: draft.review?.classOk == 0)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.xl) {
                    VStack(alignment: .leading, spacing: Theme.Space.xs) {
                        Text(draft.subject.isEmpty ? "(no subject)" : draft.subject)
                            .font(.appTitle3.weight(.semibold))
                            .foregroundStyle(Theme.textPrimary)
                        Text(draft.sender)
                            .font(.appFootnote)
                            .foregroundStyle(Theme.textSecondary)
                        ChipRow {
                            if let account = draft.accountLabel { Chip(text: account, icon: "tray") }
                            if let cls = draft.classification { Chip(text: cls, icon: "tag") }
                        }
                        .padding(.top, Theme.Space.xs)
                        if !draft.reason.isEmpty {
                            Text("Router: \(draft.reason)")
                                .font(.appFootnote)
                                .foregroundStyle(Theme.textTertiary)
                                .padding(.top, Theme.Space.xs)
                        }
                    }

                    VStack(alignment: .leading, spacing: Theme.Space.s) {
                        SectionLabel(draft.isEvent ? "Held time" : "Draft reply")
                        Text(draft.isEvent ? eventText : draft.body)
                            .font(.appBody)
                            .foregroundStyle(Theme.textPrimary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(Theme.Space.l)
                            .card()
                        if !draft.isEvent, draft.body.contains("[ZACH:") {
                            Label("Has a [ZACH: …] marker for you to fill in", systemImage: "info.circle")
                                .font(.appFootnote)
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }

                    VStack(alignment: .leading, spacing: Theme.Space.s) {
                        SectionLabel("Teach the assistant")
                        if let review = draft.review {
                            Label("Sent as \(review.verdict). Send again to change it.", systemImage: "checkmark.circle")
                                .font(.appFootnote)
                                .foregroundStyle(Theme.textSecondary)
                        }
                        VStack(spacing: 0) {
                            Toggle("The class was wrong", isOn: $classWrong)
                                .padding(.horizontal, Theme.Space.l)
                                .padding(.vertical, Theme.Space.m)
                            Divider().overlay(Theme.stroke).padding(.leading, Theme.Space.l)
                            TextField("What should it do next time? Saved for this sender.", text: $note, axis: .vertical)
                                .lineLimit(2...5)
                                .padding(.horizontal, Theme.Space.l)
                                .padding(.vertical, Theme.Space.m)
                        }
                        .card()
                    }

                    // Both buttons send: the score, the class switch and the note go to the assistant.
                    Text("Tap one to send. Good drafts become examples of how you write. Your note is used for every later email from this sender.")
                        .font(.appFootnote)
                        .foregroundStyle(Theme.textSecondary)
                    HStack(spacing: Theme.Space.s) {
                        Button { onMark("bad", !classWrong, note) } label: {
                            Label("Send as bad", systemImage: "hand.thumbsdown").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .tint(Theme.textPrimary)
                        Button { onMark("good", !classWrong, note) } label: {
                            Label("Send as good", systemImage: "hand.thumbsup").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .controlSize(.large)
                }
                .padding(Theme.Space.l)
            }
            .background(Theme.background)
            .navigationBarTitleDisplayMode(.inline)
            // A solid bar, so Close does not float over the text when it scrolls.
            .toolbarBackground(Theme.background, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
        }
    }

    private var eventText: String {
        let e = draft.event ?? [:]
        return [e["title"], e["start"], e["end"]].compactMap { $0 }.joined(separator: "\n")
    }
}
