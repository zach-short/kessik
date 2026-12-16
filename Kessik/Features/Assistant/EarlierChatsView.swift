import SwiftUI

/// Earlier chats (item 130, scope section 3.3 (a)): the old plain chats, newest first, with a
/// search. It opens from More in the drawer. The list comes from `earlier-convs`
/// (home-server item 218), so Everything and the channels are never in it; a mini older than that
/// refuses the verb, and the list is then the drawer's chats, as item 130 built it. A tap pushes the
/// chat over Everything, read only (item 127). A swipe or the context menu deletes one chat through
/// `ChatList.delete`, so the guards of item 110 (`beginDelete`, `endDelete`, and a chat being
/// deleted never takes a send) still hold.
///
/// Item 176: the search reads the titles and, once a word is typed, the messages of each listed
/// chat, newest chat first, through the same `conv` pages the chat itself reads. Each result shows
/// the line that matched, its date and any spelling it matched loosely. Everything the page holds
/// belongs to one Mac and login (`EarlierChatsModel`), so a switch clears it.
struct EarlierChatsView: View {
    @Environment(AppStore.self) private var store
    @Environment(AssistantLink.self) private var assistant
    @Environment(ChatList.self) private var chats
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.assistantUser) private var user = "agent"

    /// Shows the chat with this id in the Chat tab, read only.
    var onOpen: (Int) -> Void

    @State private var query = ""
    @State private var model = EarlierChatsModel(account: AssistantListAccount(nil, ""))
    @State private var reading = true
    @State private var failure: String?

    private var account: AssistantListAccount { AssistantListAccount(store.activeMac, user) }
    private var listed: [Assistant.Conversation] {
        model.list(fallback: chats.convs, fallbackAccount: chats.repoAccount)
    }
    private var searching: Bool { !ChatRecall.terms(query).isEmpty }

    /// What the message reader waits on: it reads one chat, and the next one starts it again.
    private struct ReadKey: Hashable {
        var account: AssistantListAccount
        var searching: Bool
        var next: Int?
        var updatedAt: String?
    }

    var body: some View {
        let convs = listed
        let next = searching ? model.nextToRead(convs) : nil
        return NavigationStack {
            List {
                if searching {
                    searchRows(convs)
                } else if convs.isEmpty {
                    placeholder
                } else {
                    ForEach(convs) { conv in chatRow(conv, hit: nil) }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .searchable(text: $query, prompt: "Search titles and messages")
            .navigationTitle("Earlier chats")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Back", systemImage: "chevron.left") { dismiss() }.labelStyle(.iconOnly)
                }
            }
            .overlay(alignment: .bottom) { toastOverlay }
        }
        .task(id: account) {
            model.switchTo(account)
            await readEarlier()
        }
        .task(id: ReadKey(account: account, searching: searching, next: next?.id, updatedAt: next?.updatedAt)) {
            if let next { await readMessages(of: next) }
        }
    }

    @ViewBuilder private var toastOverlay: some View {
        if let toast = chats.toast {
            ChatToast(text: toast, canUndo: !chats.undoIDs.isEmpty) { undo() }
                .padding(.bottom, Theme.Space.l)
        }
    }

    @ViewBuilder private var placeholder: some View {
        if let failure {
            Text(verbatim: failure).font(.appFootnote).foregroundStyle(Theme.warning).plainRow()
        } else {
            ListPlaceholder(loading: reading || (model.earlier == nil && chats.loading), name: "earlier chats",
                            empty: .init(symbol: "bubble.left.and.bubble.right", title: "No earlier chats.",
                                         detail: "Your earlier conversations will appear here.")).plainRow()
        }
    }

    @ViewBuilder private func searchRows(_ convs: [Assistant.Conversation]) -> some View {
        let hits = model.results(convs, query: query)
        let read = model.fresh(convs).count
        let unreadable = convs.filter { model.unreadable.contains($0.id) }.count
        let pending = convs.count - read - unreadable
        ForEach(hits) { hit in chatRow(hit.conv, hit: hit) }
        if hits.isEmpty, pending <= 0 {
            if let failure {
                Text(verbatim: failure).font(.appFootnote).foregroundStyle(Theme.warning).plainRow()
            } else {
                ListPlaceholder(loading: reading, name: "earlier chats",
                                empty: .init(symbol: "magnifyingglass", title: "No chat holds these words",
                                             detail: "Searched the titles and messages of \(convs.count) chats. Try fewer words.")).plainRow()
            }
        }
        Text(verbatim: Self.searchStatus(chats: convs.count, read: read, pending: pending, unreadable: unreadable))
            .font(.appFootnote).foregroundStyle(Theme.textSecondary).plainRow()
    }

    /// The line under the results: how much of the history the search has read.
    nonisolated static func searchStatus(chats: Int, read: Int, pending: Int, unreadable: Int) -> String {
        if pending > 0 { return "Reading messages: \(read) of \(chats) chats so far. Titles of all \(chats) are searched." }
        if unreadable > 0 { return "Searched the messages of \(read) chats. \(unreadable) could not be read; their titles were searched." }
        return "Searched the titles and messages of \(chats) chats."
    }

    /// Reads the earlier chats. A refusal (a mini older than home-server item 218) keeps the
    /// drawer's chats; any other failure keeps what is shown.
    private func readEarlier() async {
        let account = account, user = user
        reading = true
        failure = nil
        defer { if account == self.account { reading = false } }
        guard let mac = store.activeMac else {
            failure = "Add your Mac in Settings to see your chats."
            return
        }
        do {
            let convs = try await assistant.call(AssistantReply.ConvList.self, to: mac, user: user, "earlier-convs").convs
            model.accept(list: convs, from: account)
        } catch is AssistantLink.Refused {
            model.accept(list: nil, from: account)
        } catch {
            guard account == self.account else { return }
            failure = SSHSession.message(for: error, host: AssistantLink.host(for: mac, user: user))
        }
    }

    /// Reads one chat's messages for the search: the newest pages, as the chat reads them.
    private func readMessages(of conv: Assistant.Conversation) async {
        let account = account, user = user
        guard let mac = store.activeMac else { return }
        var lines: [ChatRecall.Line] = []
        var cursor: Int?
        var pages = 0
        do {
            repeat {
                let request = ChatPaging.older(conv: conv.id, cursor: cursor) ?? ChatPaging.first(conv: conv.id)
                let page: AssistantReply.ConvPage
                do {
                    page = try await assistant.call(AssistantReply.ConvPage.self, to: mac, user: user, "conv",
                                                    request.numbers, payload: request.payload)
                } catch is AssistantLink.Refused where pages == 0 {
                    page = try await assistant.call(AssistantReply.ConvPage.self, to: mac, user: user, "conv", [conv.id])
                }
                lines = page.messages.map(ChatRecall.Line.init) + lines
                cursor = page.older
                pages += 1
            } while cursor != nil && pages < ChatRecall.pageLimit
            try Task.checkCancellation()
            model.accept(lines: lines, conv: conv.id, updatedAt: conv.updatedAt, from: account)
        } catch is CancellationError {
        } catch {
            if !Task.isCancelled { model.failedToRead(conv.id, from: account) }
        }
    }

    private func chatRow(_ conv: Assistant.Conversation, hit: ChatRecall.Hit?) -> some View {
        let mark = chats.mark(for: conv)
        return Button {
            onOpen(conv.id)
        } label: {
            HStack(spacing: 0) {
                if let hit {
                    RecallRow(hit: hit)
                } else {
                    ConversationRow(conv: conv, chevron: false)
                }
                switch mark {
                case .writing:
                    ProgressView().controlSize(.small).tint(Theme.textSecondary)
                        .padding(.trailing, Theme.Space.l)
                case .unread:
                    Circle().fill(.tint).frame(width: 8, height: 8)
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

    /// The row leaves at once. Only a delete the mini confirmed keeps it out; a failed one comes back.
    private func delete(_ id: Int) {
        let account = account
        withAnimation { model.beginDelete(id, from: account) }
        Task {
            await chats.delete([id], mac: store.activeMac, assistant: assistant, user: user)
            let deleted = chats.undoIDs == [id]
            withAnimation { model.endDelete(id, deleted: deleted, from: account) }
        }
    }

    private func undo() {
        let ids = chats.undoIDs, account = account
        Task {
            await chats.restore(ids, mac: store.activeMac, assistant: assistant, user: user)
            model.restored(ids, from: account)
            await readEarlier()
        }
    }
}

/// One search result (item 176): the title and date, then the line that matched with the found
/// words in bold, where it was said, and any word matched by a near spelling or not found.
struct RecallRow: View {
    var hit: ChatRecall.Hit

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: Theme.Space.m) {
                Text(ChatList.title(of: hit.conv))
                    .font(.appSubheadline.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                Spacer(minLength: Theme.Space.s)
                Text(Assistant.shortTime(hit.conv.updatedAt))
                    .font(.appCaption)
                    .foregroundStyle(Theme.textTertiary)
            }
            Text(verbatim: Self.place(hit.place))
                .font(.appCaption)
                .foregroundStyle(Theme.textTertiary)
            Text(Self.marked(hit.excerpt, words: hit.words))
                .font(.appFootnote)
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(3)
            if let note = Self.note(hit) {
                Text(verbatim: note)
                    .font(.appCaption)
                    .foregroundStyle(Theme.textTertiary)
            }
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, Theme.Space.m)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }

    /// Where the words were found.
    nonisolated static func place(_ place: ChatRecall.Place) -> String {
        switch place {
        case .title: "Found in the title"
        case .preview: "Found in the last message"
        case let .message(_, mine, at):
            (mine ? "You said" : "Reply") + (Assistant.shortTime(at).isEmpty ? "" : ", \(Assistant.shortTime(at))")
        }
    }

    /// Near spellings and missing words, said plainly.
    nonisolated static func note(_ hit: ChatRecall.Hit) -> String? {
        var parts = hit.near.map { "\"\($0.typed)\" matched \"\($0.found)\"" }
        if !hit.missing.isEmpty { parts.append("Not found: " + hit.missing.joined(separator: ", ")) }
        return parts.isEmpty ? nil : parts.joined(separator: ". ")
    }

    /// The excerpt with each matched word in bold.
    nonisolated static func marked(_ text: String, words: [String]) -> AttributedString {
        var out = AttributedString(text)
        for word in words {
            var from = out.startIndex
            while from < out.endIndex,
                  let range = out[from...].range(of: word, options: [.caseInsensitive, .diacriticInsensitive]) {
                out[range].inlinePresentationIntent = .stronglyEmphasized
                from = range.upperBound
            }
        }
        return out
    }
}

// MARK: - Finding an earlier chat (item 176)

/// The search of Earlier chats (item 176). The owner remembers a few words of a decision, perhaps
/// misspelled, and not the title. Every typed word that is not a filler word must appear in the
/// chat's title or messages, as typed, as the start of a word or, for a word of five letters or
/// more, within one slip (two from eight letters). With three or more words, one may be missing.
/// The chat whose single message holds the most of the words comes first, so duplicated titles
/// and shared opening words do not decide the order. Each hit carries the line that matched.
/// A typed number (item 190) matches the same number written as digits or as words, cardinal or
/// ordinal, as a whole word only: 4 is "four", never the 4 in "v4.2", "24" or "fourteen".
enum ChatRecall {
    /// The most pages of one chat the search reads: 4 pages of 150, the newest 600 messages.
    static let pageLimit = 4

    /// One message, as the search reads it. Its words are folded once, when it is read.
    struct Line: Equatable {
        var id: Int
        var mine: Bool
        var text: String
        var at: String
        var words: [String]

        init(id: Int, mine: Bool, text: String, at: String) {
            self.id = id
            self.mine = mine
            self.text = text
            self.at = at
            words = ChatRecall.words(text)
        }

        init(_ message: Assistant.Message) {
            self.init(id: message.id, mine: message.isUser, text: message.text, at: message.createdAt)
        }
    }

    /// Where the words matched.
    enum Place: Equatable {
        case title
        /// The last message, as the list gives it, before the messages are read.
        case preview
        case message(id: Int, mine: Bool, at: String)
    }

    /// A typed word that matched a different spelling in the chat.
    struct Near: Equatable {
        var typed: String
        var found: String
    }

    struct Hit: Identifiable, Equatable {
        var conv: Assistant.Conversation
        var place: Place
        /// The matching line, cut to the part around the words.
        var excerpt: String
        /// The chat's own words that matched, folded, to mark in the excerpt.
        var words: [String]
        var near: [Near]
        /// Typed words the chat does not hold.
        var missing: [String]
        var id: Int { conv.id }
    }

    private static let fillers: Set<String> = [
        "a", "an", "the", "and", "or", "of", "to", "in", "on", "at", "for", "with", "about", "from", "by", "is",
        "was", "were", "be", "it", "its", "that", "this", "we", "i", "you", "me", "my", "our", "what", "when",
        "where", "which", "who", "how", "did", "do", "does", "decide", "decided", "decision", "chat", "said",
        "talk", "talked",
    ]

    /// Lowercased, accents removed, split at anything that is not a letter or a digit.
    /// A point, comma or colon between two digits stays inside the word ("4.2", "1,200", "15:30"), so a
    /// version, a decimal or a time is one token and its digits are not numbers of their own. "twenty one" is one word.
    static func words(_ text: String) -> [String] {
        let chars = Array(text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased())
        var out: [String] = []
        var token = ""
        for (i, c) in chars.enumerated() {
            if c.isLetter || c.isNumber {
                token.append(c)
            } else if (c == "." || c == "," || c == ":"), let last = token.last, last.isNumber, i + 1 < chars.count, chars[i + 1].isNumber {
                token.append(c)
            } else if !token.isEmpty {
                out.append(token)
                token = ""
            }
        }
        if !token.isEmpty { out.append(token) }
        return joinNumbers(out)
    }

    // MARK: Numbers (item 190)

    /// Every spelling of the numbers a remembered word can stand for: cardinals 0 to 100 and the
    /// ordinals first to thirty-first, as words, as digits and as "1st" forms. The key tells the
    /// number and whether it is a cardinal ("c4") or an ordinal ("o4"), so "4" meets "four" and
    /// "4th" meets "fourth", and "4" never meets "fourth".
    private static let numberKeys: [String: String] = {
        let units = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven",
                     "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen"]
        let unitOrdinals = ["zeroth", "first", "second", "third", "fourth", "fifth", "sixth", "seventh", "eighth", "ninth",
                            "tenth", "eleventh", "twelfth", "thirteenth", "fourteenth", "fifteenth", "sixteenth",
                            "seventeenth", "eighteenth", "nineteenth"]
        let tens = ["twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety"]
        let tensOrdinals = ["twentieth", "thirtieth"]
        var table: [String: String] = [:]
        for (n, w) in units.enumerated() { table[w] = "c\(n)" }
        for (n, w) in unitOrdinals.enumerated() where n > 0 { table[w] = "o\(n)" }
        for (i, w) in tens.enumerated() {
            table[w] = "c\((i + 2) * 10)"
            for u in 1...9 {
                table[w + units[u]] = "c\((i + 2) * 10 + u)"
                if i < 2, (i + 2) * 10 + u <= 31 { table[w + unitOrdinals[u]] = "o\((i + 2) * 10 + u)" }
            }
        }
        for (i, w) in tensOrdinals.enumerated() { table[w] = "o\((i + 2) * 10)" }
        table["onehundred"] = "c100"
        return table
    }()

    /// Words that may be the first half of a two-word number.
    private static let numberStarts: Set<String> = ["twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety", "one"]

    private static func joinNumbers(_ words: [String]) -> [String] {
        guard words.count > 1, words.contains(where: numberStarts.contains) else { return words }
        var out: [String] = []
        var i = 0
        while i < words.count {
            if numberStarts.contains(words[i]), i + 1 < words.count, numberKeys[words[i] + words[i + 1]] != nil {
                out.append(words[i] + words[i + 1])
                i += 2
            } else {
                out.append(words[i])
                i += 1
            }
        }
        return out
    }

    /// The number a whole word stands for, or nil. "4", "four", "4th" and "fourth" are numbers;
    /// "v4.2", "2026", "24" (as 2 or 4), "fourteen" (as 4) and "007" are not what they contain.
    static func numberKey(_ word: String) -> String? {
        if let key = numberKeys[word] { return key }
        guard let first = word.first, first.isASCII, first.isNumber else { return nil }
        let digits = word.prefix { $0.isASCII && $0.isNumber }
        guard digits.count <= 3, digits.count == 1 || digits.first != "0", let n = Int(digits) else { return nil }
        let rest = word.dropFirst(digits.count)
        if rest.isEmpty { return n <= 100 ? "c\(n)" : nil }
        guard (1...31).contains(n) else { return nil }
        let suffix = (11...13).contains(n % 100) ? "th" : ["th", "st", "nd", "rd"][n % 10 < 4 ? n % 10 : 0]
        return rest == suffix ? "o\(n)" : nil
    }

    /// What a typed word means as a number: itself, or one near spelling of one number word
    /// ("fouth" is fourth). A word of under five letters is never read as a near number, so "for"
    /// stays "for".
    private enum Number: Equatable {
        case exact(String)
        case near(String)
    }

    private static func number(of term: String) -> Number? {
        if let key = numberKey(term) { return .exact(key) }
        let budget = slips(for: term)
        guard budget > 0, term.allSatisfy(\.isLetter) else { return nil }
        var keys: [String: Int] = [:]
        for (word, key) in numberKeys where word.first == term.first && abs(word.count - term.count) <= budget {
            let d = distance(Array(term), Array(word), limit: budget)
            if d <= budget { keys[key] = min(keys[key] ?? d, d) }
        }
        guard let best = keys.values.min() else { return nil }
        let nearest = keys.filter { $0.value == best }.keys
        return nearest.count == 1 ? nearest.first.map { .near($0) } : nil
    }

    /// The typed words the search looks for: filler words dropped, unless nothing else was typed.
    static func terms(_ query: String) -> [String] {
        var seen = Set<String>()
        let all = words(query).filter { seen.insert($0).inserted }
        let kept = all.filter { !fillers.contains($0) }
        return kept.isEmpty ? all : kept
    }

    private enum Kind: Int, Comparable {
        case near = 1, prefix = 2, exact = 3
        static func < (a: Kind, b: Kind) -> Bool { a.rawValue < b.rawValue }
    }

    private static func slips(for term: String) -> Int {
        term.count >= 8 ? 2 : term.count >= 5 ? 1 : 0
    }

    private static func kind(_ term: String, _ word: String, _ number: Number?) -> Kind? {
        switch number {
        case .exact(let key)?:
            // A number matches the whole number, written either way, and nothing longer.
            return word == term || numberKey(word) == key ? .exact : nil
        case .near(let key)?:
            if numberKey(word) == key { return .near }
        case nil:
            break
        }
        return kind(term, word)
    }

    private static func kind(_ term: String, _ word: String) -> Kind? {
        if word == term { return .exact }
        if term.count >= 3, word.hasPrefix(term) { return .prefix }
        let budget = slips(for: term)
        guard budget > 0, word.first == term.first, abs(word.count - term.count) <= budget else { return nil }
        return distance(Array(term), Array(word), limit: budget) <= budget ? .near : nil
    }

    /// Edit distance with swaps of neighbors counted once; stops early past `limit`.
    static func distance(_ a: [Character], _ b: [Character], limit: Int) -> Int {
        if a.isEmpty || b.isEmpty { return max(a.count, b.count) }
        var before = [Int](repeating: 0, count: b.count + 1)
        var previous = Array(0...b.count)
        var current = [Int](repeating: 0, count: b.count + 1)
        for i in 1...a.count {
            current[0] = i
            var best = i
            for j in 1...b.count {
                let cost = a[i - 1] == b[j - 1] ? 0 : 1
                var value = min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + cost)
                if i > 1, j > 1, a[i - 1] == b[j - 2], a[i - 2] == b[j - 1] { value = min(value, before[j - 2] + 1) }
                current[j] = value
                best = min(best, value)
            }
            if best > limit { return best }
            (before, previous, current) = (previous, current, before)
        }
        return previous[b.count]
    }

    /// One place's match: per term, the best kind and the word it matched.
    private struct Unit {
        var place: Place
        var text: String
        var found: [Int: (Kind, String)]
        var quality: Int { found.values.reduce(0) { $0 + $1.0.rawValue } }
    }

    private static func unit(_ place: Place, _ text: String, _ words: [String], _ terms: [String], _ numbers: [Number?]) -> Unit {
        var found: [Int: (Kind, String)] = [:]
        for (t, term) in terms.enumerated() {
            for word in words {
                guard let k = kind(term, word, numbers[t]) else { continue }
                if let have = found[t], have.0 >= k { continue }
                found[t] = (k, word)
                if k == .exact { break }
            }
        }
        return Unit(place: place, text: text, found: found)
    }

    /// The chats that hold the typed words, best first. `bodies` holds the messages read so far, by
    /// chat; a chat without them is searched by its title and last message.
    static func search(_ convs: [Assistant.Conversation], bodies: [Int: [Line]], query: String) -> [Hit] {
        let terms = terms(query)
        guard !terms.isEmpty else { return [] }
        let numbers = terms.map(number(of:))
        let dates = ISO8601DateFormatter()
        struct Ranked { var hit: Hit; var key: [Int]; var date: Date?; var stamp: String }
        var ranked: [Ranked] = []
        for conv in convs {
            var units = [unit(.title, ChatList.title(of: conv), words(conv.title), terms, numbers)]
            if let lines = bodies[conv.id] {
                units += lines.map { unit(.message(id: $0.id, mine: $0.mine, at: $0.at), $0.text, $0.words, terms, numbers) }
            } else if let last = conv.last, !last.isEmpty {
                units.append(unit(.preview, last, words(last), terms, numbers))
            }
            var best: [Int: (Kind, String)] = [:]
            for u in units {
                for (t, f) in u.found where best[t].map({ $0.0 < f.0 }) ?? true { best[t] = f }
            }
            let covered = best.count
            guard covered == terms.count || (terms.count >= 3 && covered >= terms.count - 1) else { continue }
            // The single place holding the most words, then the best spelled; a message wins a tie
            // with the title, since titles repeat; the newer message wins among messages.
            let lead = units.enumerated().max { a, b in
                (a.element.found.count, a.element.quality, a.offset) < (b.element.found.count, b.element.quality, b.offset)
            }!.element
            let together = units.reduce(0) { $0 + $1.found.count * $1.found.count }
            let nearCount = best.values.filter { $0.0 == .near }.count
            let near = terms.enumerated().compactMap { t, term -> Near? in
                guard let f = best[t], f.0 == .near else { return nil }
                return Near(typed: term, found: f.1)
            }
            let missing = terms.enumerated().filter { best[$0.offset] == nil }.map(\.element)
            let marked = Array(Set(units.flatMap { $0.found.values.map(\.1) }))
            let hit = Hit(conv: conv, place: lead.place, excerpt: excerpt(lead.text, around: lead.found.values.map(\.1)),
                          words: marked.sorted(), near: near, missing: missing)
            ranked.append(Ranked(hit: hit, key: [covered, lead.found.count, together, -nearCount, lead.quality],
                                 date: dates.date(from: conv.updatedAt), stamp: conv.updatedAt))
        }
        ranked.sort { a, b in
            if a.key != b.key { return a.key.lexicographicallyPrecedes(b.key) == false }
            if let da = a.date, let db = b.date, da != db { return da > db }
            if a.stamp != b.stamp { return a.stamp > b.stamp }
            return a.hit.conv.id > b.hit.conv.id
        }
        return ranked.map(\.hit)
    }

    /// The part of a line around its first matched word: up to 40 characters before and 160 in all.
    static func excerpt(_ text: String, around words: [String]) -> String {
        let flat = text.replacingOccurrences(of: "\n", with: " ")
        let first = words.compactMap { flat.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) }
            .min { $0.lowerBound < $1.lowerBound }
        guard let first, flat.count > 160 else { return String(flat.prefix(160)) }
        var start = flat.index(first.lowerBound, offsetBy: -40, limitedBy: flat.startIndex) ?? flat.startIndex
        if start != flat.startIndex, let space = flat[start..<first.lowerBound].firstIndex(of: " ") {
            start = flat.index(after: space)
        }
        let end = flat.index(start, offsetBy: 160, limitedBy: flat.endIndex) ?? flat.endIndex
        return (start == flat.startIndex ? "" : "…") + flat[start..<end] + (end == flat.endIndex ? "" : "…")
    }
}

/// What Earlier chats holds for one account (item 176). The list, the messages read for the
/// search and the chats being deleted all belong to the account they were read for: a reply that
/// arrives after a switch is dropped, a deleted chat never shows again, and a chat whose messages
/// changed since they were read is searched by its title and last message until it is read again.
struct EarlierChatsModel {
    private struct Body {
        var updatedAt: String
        var lines: [ChatRecall.Line]
    }

    private(set) var account: AssistantListAccount
    /// The list `earlier-convs` gave. Nil until it came, or from a mini older than item 218.
    private(set) var earlier: [Assistant.Conversation]?
    private var deleting: Set<Int> = []
    private var gone: Set<Int> = []
    private var bodies: [Int: Body] = [:]
    private(set) var unreadable: Set<Int> = []

    init(account: AssistantListAccount) { self.account = account }

    /// A different Mac or login: nothing of the last one is kept.
    mutating func switchTo(_ account: AssistantListAccount) {
        guard account != self.account else { return }
        self = EarlierChatsModel(account: account)
    }

    /// The list for `account`; nil when the mini refused the verb.
    mutating func accept(list: [Assistant.Conversation]?, from account: AssistantListAccount) {
        guard account == self.account else { return }
        earlier = list
    }

    mutating func accept(lines: [ChatRecall.Line], conv: Int, updatedAt: String, from account: AssistantListAccount) {
        guard account == self.account, !gone.contains(conv) else { return }
        bodies[conv] = Body(updatedAt: updatedAt, lines: lines)
        unreadable.remove(conv)
    }

    mutating func failedToRead(_ conv: Int, from account: AssistantListAccount) {
        guard account == self.account else { return }
        unreadable.insert(conv)
    }

    mutating func beginDelete(_ id: Int, from account: AssistantListAccount) {
        guard account == self.account else { return }
        deleting.insert(id)
    }

    /// The mini answered: a deleted chat stays out of view until Undo; a failed one comes back.
    mutating func endDelete(_ id: Int, deleted: Bool, from account: AssistantListAccount) {
        guard account == self.account else { return }
        deleting.remove(id)
        if deleted {
            gone.insert(id)
            bodies[id] = nil
        }
    }

    mutating func restored(_ ids: [Int], from account: AssistantListAccount) {
        guard account == self.account else { return }
        gone.subtract(ids)
    }

    /// The chats on screen, newest first. `fallback` is the drawer's list, used only from a mini that
    /// refused `earlier-convs`, and only when it was read for this account.
    func list(fallback: [Assistant.Conversation], fallbackAccount: AssistantListAccount?) -> [Assistant.Conversation] {
        let source = earlier ?? (fallbackAccount == account ? fallback : [])
        return ChatRecall.newestFirst(source.filter { $0.deletedAt == nil && !deleting.contains($0.id) && !gone.contains($0.id) })
    }

    /// The messages read for each listed chat that has not changed since.
    func fresh(_ convs: [Assistant.Conversation]) -> [Int: [ChatRecall.Line]] {
        var out: [Int: [ChatRecall.Line]] = [:]
        for conv in convs {
            if let body = bodies[conv.id], body.updatedAt == conv.updatedAt { out[conv.id] = body.lines }
        }
        return out
    }

    /// The next listed chat whose messages the search still needs, newest first.
    func nextToRead(_ convs: [Assistant.Conversation]) -> Assistant.Conversation? {
        convs.first { bodies[$0.id]?.updatedAt != $0.updatedAt && !unreadable.contains($0.id) }
    }

    func results(_ convs: [Assistant.Conversation], query: String) -> [ChatRecall.Hit] {
        ChatRecall.search(convs, bodies: fresh(convs), query: query)
    }
}

extension ChatRecall {
    /// Newest first, each date read once (`ChatList.recents` reads the dates at every comparison).
    static func newestFirst(_ convs: [Assistant.Conversation]) -> [Assistant.Conversation] {
        let f = ISO8601DateFormatter()
        return convs.map { ($0, f.date(from: $0.updatedAt)) }.sorted { a, b in
            if let da = a.1, let db = b.1, da != db { return da > db }
            if a.0.updatedAt != b.0.updatedAt { return a.0.updatedAt > b.0.updatedAt }
            return a.0.id > b.0.id
        }.map(\.0)
    }
}
