import SwiftUI

// Item 196: the question card for a job the bridge started (item 195). It opens only from the owner's tap on
// Answer (item 128's rule) and is built from `bridge pending`, never from the pane. A job started the old way
// keeps item 113's pane path and item 128's pill: it never reads `pending` and never sends `reply`.

/// Where the owner's tap on Answer goes.
enum AnswerTapRoute: Equatable {
    /// The bridge's question card for this job.
    case card(Int)
    /// Item 128's pill, for item 113's checked send through the pane.
    case pill(Int)
    case none

    /// `bridgeJobs`: the live jobs this phone started through the bridge. `bridgeWaiting`: those with an open
    /// request in the last `pending` read. `paneAnswerable`: item 128's answerable jobs (a plain question read
    /// from the pane). A bridge job never takes the pill, and an old-path job never opens the card.
    static func at(_ id: Int, bridgeJobs: Set<Int>, bridgeWaiting: Set<Int>, paneAnswerable: Set<Int>) -> Self {
        if bridgeJobs.contains(id) {
            return bridgeWaiting.contains(id) || paneAnswerable.contains(id) ? .card(id) : .none
        }
        return paneAnswerable.contains(id) ? .pill(id) : .none
    }

    /// The jobs whose line offers Answer.
    static func offers(bridgeJobs: Set<Int>, bridgeWaiting: Set<Int>, paneAnswerable: Set<Int>) -> Set<Int> {
        Set((paneAnswerable.union(bridgeWaiting)).filter {
            at($0, bridgeJobs: bridgeJobs, bridgeWaiting: bridgeWaiting, paneAnswerable: paneAnswerable) != .none
        })
    }

    /// The chat reads `pending` only while it has a live bridge job. With only old-path jobs it never does.
    static func readsPending(bridgeJobs: Set<Int>) -> Bool { !bridgeJobs.isEmpty }
}

/// What the card sends, and the line it shows after. Every answer is sent once; nothing is retried.
enum QuestionCardSend {
    enum Answer: Equatable {
        case choice([Int: Set<Int>])
        case text(String)
        case release
        case allow
        case deny
        /// A plain reply to a bridge job that stopped with a question in its text (no request id).
        case plain(String)
    }

    /// `word` is the bridge's result in one word: Answered, Allowed, Denied, Released, Sent, Refused, Too late,
    /// Not sent (nothing left the phone) or Not confirmed (the Mac's reply did not say). `line` says the rest.
    struct Outcome: Equatable {
        var word: String
        var line: String
        /// True when the bridge confirmed the answer.
        var done: Bool
    }

    static func notSent(_ line: String) -> Outcome { Outcome(word: "Not sent", line: line, done: false) }

    /// `Bridge.allowRefusal`, and fix round 4 (N2): the tool name too must be printable ASCII and not empty, since the
    /// card draws it and the owner signs for it. This is the first layer; `Bridge.allowRefusal` (so `Bridge.mayAllow`
    /// and `Bridge.permissionPayload`) holds the same rule as the second.
    static func allowRefusal(_ r: Bridge.PendingRequest) -> String? {
        if let why = Bridge.allowRefusal(r) { return why }
        guard let tool = r.tool, !tool.isEmpty else { return Bridge.noToolLine }
        if !tool.unicodeScalars.allSatisfy(Bridge.printableASCII) { return Bridge.toolCharactersLine }
        return nil
    }

    /// Builds the payload for exactly the request on the card, signs a permission decision for that request only,
    /// sends it once, and reads the bridge's reply.
    @MainActor
    static func send(_ answer: Answer, request: Bridge.PendingRequest?, job: Int, calls: any QuestionCalls) async -> Outcome {
        let payload: [String: Any]
        switch answer {
        case .plain(let text):
            guard request == nil else { return notSent("This task waits on a request. Nothing was sent.") }
            switch JobReply.check(text) {
            case .failure(let problem): return notSent(problem.message + " Nothing was sent.")
            case .success: break
            }
            guard let built = try? Bridge.plainPayload(job: job, text: text) else { return notSent("Nothing was sent.") }
            payload = built
        case .choice(let picks):
            guard let request, request.job == job,
                  let built = try? Bridge.choicePayload(request, picks: picks) else {
                return notSent("Pick a choice for each question. Nothing was sent.")
            }
            payload = built
        case .text(let text):
            guard let request, request.job == job, request.kind == "question" else { return notSent("Nothing was sent.") }
            guard let built = try? Bridge.freeTextPayload(request, text: text) else {
                return notSent("A reply here is one line of 1 to \(Bridge.freeTextMax) characters. Nothing was sent.")
            }
            payload = built
        case .release:
            guard let request, request.job == job else { return notSent("Nothing was sent.") }
            payload = Bridge.releasePayload(request)
        case .allow, .deny:
            let allow = answer == .allow
            guard let request, request.job == job, request.isPermission else { return notSent("Nothing was sent.") }
            if allow, let why = allowRefusal(request) { return notSent(why) }
            let kind = allow ? Bridge.permissionAllowKind : Bridge.permissionDenyKind
            let target = Bridge.permissionTarget(job: request.job, requestID: request.requestId)
            let approval: [String: Any]
            do {
                approval = try await calls.sign(kind: kind, target: target, job: request.job, tool: request.tool ?? "the tool")
            } catch {
                return notSent("Not signed: \(error.localizedDescription) Nothing was sent.")
            }
            guard let built = try? Bridge.permissionPayload(request, allow: allow, approval: approval) else {
                return notSent("The signature is not for this request. Nothing was sent.")
            }
            payload = built
        }
        let reply: Bridge.ReplyResult
        do {
            reply = try await calls.reply(payload)
        } catch let refused as Bridge.Refused {
            let reason = Bridge.replyReason(refused.detail)
            if Bridge.replyTooLate(reason) { return Outcome(word: "Too late", line: "The bridge says \(reason).", done: false) }
            return Outcome(word: "Refused", line: reason.isEmpty ? "The bridge refused it." : "The bridge refused it: \(reason).",
                           done: false)
        } catch is Bridge.NotInstalled {
            return notSent("The bridge is not set up on the Mac.")
        } catch {
            return Outcome(word: "Not confirmed",
                           line: "The Mac did not answer, so Kessik cannot tell whether it went. Read the card again before you answer.",
                           done: false)
        }
        return outcome(answer, request: request, job: job, reply: reply)
    }

    /// The line for the bridge's confirmed reply. A reply for another request or job, or with another decision
    /// than the one sent, is not taken as done.
    static func outcome(_ answer: Answer, request: Bridge.PendingRequest?, job: Int, reply: Bridge.ReplyResult) -> Outcome {
        let unsure = Outcome(word: "Not confirmed", line: "The bridge's reply does not match this answer. Look at the task on the Mac.",
                             done: false)
        if case .plain = answer {
            guard reply.job == job, let result = reply.result else { return unsure }
            if result == "sent" { return Outcome(word: "Sent", line: "Your reply went to task #\(job).", done: true) }
            return Outcome(word: "Not confirmed", line: "The bridge says \(result). Look at the task before you send again.", done: false)
        }
        guard let request, reply.job == request.job, reply.requestId == request.requestId else { return unsure }
        let expected: String
        let good: Outcome
        switch answer {
        case .choice(let picks):
            expected = "allow"
            let labels = (request.questions ?? []).enumerated().compactMap { i, q in
                picks[i].map { $0.sorted().compactMap { q.options.indices.contains($0) ? q.options[$0].label : nil }.joined(separator: ", ") }
            }
            good = Outcome(word: "Answered", line: "Answered: \(labels.joined(separator: "; ")).", done: true)
        case .text:
            expected = "deny"
            good = Outcome(word: "Answered", line: "Your words went to task #\(request.job).", done: true)
        case .release:
            expected = "none"
            good = Outcome(word: "Released", line: "Answer it on the Mac: the dialog shows there now.", done: true)
        case .allow:
            expected = "allow"
            good = Outcome(word: "Allowed", line: "Allowed \(PermissionInputDrawing.text(request.tool ?? "the tool")) for task #\(request.job).", done: true)
        case .deny:
            expected = "deny"
            good = Outcome(word: "Denied", line: "Denied \(PermissionInputDrawing.text(request.tool ?? "the tool")) for task #\(request.job).", done: true)
        case .plain:
            return unsure
        }
        return reply.decision == expected ? good : unsure
    }
}

/// How the card draws a permission input and its tool name.
///
/// Fix round 3 (B2): a space at a wrap point draws as nothing, so `rm -rf ~/ aaaa...` (two arguments) and
/// `rm -rf ~/aaaa...` (one) drew alike. Every space is drawn as a dimmed open box "␣" (U+2423), which is not printable
/// ASCII, so it can never be read as a character of an input that can be allowed (Allow is offered only for printable
/// ASCII). Every other scalar outside printable ASCII is drawn as `<U+XXXX>` (`Bridge.visibleInput`), so a real "␣" in
/// an input draws as `<U+2423>`.
///
/// Fix round 4 (B3): a wrapping Text hyphenates inside a word, and the added "-" is the same glyph as a real one. The
/// card now cuts the drawn text into rows itself, by character count (the font is monospaced), and draws each row as
/// one Text that cannot wrap, hyphenate or truncate. A row that would not fit scrolls sideways instead of changing.
/// So every drawn row is a run of the drawn text, the rows joined are the drawn text, and nothing else is drawn.
enum PermissionInputDrawing {
    static let space: Character = "\u{2423}"

    /// The characters the card draws.
    static func text(_ input: String) -> String {
        String(Bridge.visibleInput(input).map { $0 == " " ? space : $0 })
    }

    /// `text`, with each space mark dimmed so it reads as a mark and not as part of a word.
    static func attributed(_ drawn: String) -> AttributedString {
        var out = AttributedString()
        for (i, part) in drawn.split(separator: space, omittingEmptySubsequences: false).enumerated() {
            if i > 0 {
                var mark = AttributedString(String(space))
                mark.foregroundColor = Theme.textTertiary
                out += mark
            }
            out += AttributedString(String(part))
        }
        return out
    }

    /// The card's monospaced font for a text style at a Dynamic Type size.
    static func font(_ style: UIFont.TextStyle, weight: UIFont.Weight = .regular, size: DynamicTypeSize) -> UIFont {
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(size))
        return UIFont.monospacedSystemFont(ofSize: UIFont.preferredFont(forTextStyle: style, compatibleWith: traits).pointSize,
                                           weight: weight)
    }

    /// The widest advance of any character the card can draw: printable ASCII (one width, monospaced) and the space
    /// mark (which may come from a fallback font).
    static func advance(_ font: UIFont) -> CGFloat {
        ["M", "W", "_", String(space)].map { ($0 as NSString).size(withAttributes: [.font: font]).width }.max() ?? font.pointSize
    }

    /// Characters per row for a width: at least 1.
    static func perRow(width: CGFloat, font: UIFont) -> Int {
        max(1, Int((width / advance(font)).rounded(.down)))
    }

    /// The drawn text cut into rows of `perRow` characters; joined, they are the drawn text.
    static func rows(_ drawn: String, perRow: Int) -> [String] {
        let chars = Array(drawn), n = max(1, perRow)
        guard !chars.isEmpty else { return [""] }
        return stride(from: 0, to: chars.count, by: n).map { String(chars[$0..<min($0 + n, chars.count)]) }
    }
}

/// Drawn text (`PermissionInputDrawing.text`) in rows the card controls: each row one Text that never wraps,
/// hyphenates or truncates, inside a sideways scroll so a row that does not fit scrolls rather than changes.
struct PermissionRowsView: View {
    let drawn: String
    var style: UIFont.TextStyle = .footnote
    var weight: UIFont.Weight = .regular

    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var width: CGFloat = 0

    var body: some View {
        let font = PermissionInputDrawing.font(style, weight: weight, size: typeSize)
        VStack(alignment: .leading, spacing: 0) {
            if width > 0 {
                ScrollView(.horizontal, showsIndicators: true) {
                    VStack(alignment: .leading, spacing: 0) {
                        let rows = PermissionInputDrawing.rows(drawn, perRow: PermissionInputDrawing.perRow(width: width, font: font))
                        ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                            Text(PermissionInputDrawing.attributed(row))
                                .font(Font(font))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                    .textSelection(.enabled)
                }
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: drawn))
    }
}

/// The task the card is for, from the tapped line.
struct QuestionCardTarget: Identifiable, Equatable {
    var job: Int
    var title: String
    /// Item 128's plain question read from the pane, when the job stopped with one. Shown only when the bridge
    /// lists no request for the job, for a plain reply.
    var plainQuestion: String?

    var id: Int { job }
}

/// One card: the task, its oldest open request, and the controls for that request only.
/// What the owner has picked or typed on the card, and the result of the last send. "Read again" (and the first
/// read) clears all of it, so a reply typed for one request is never sent to the next.
struct QuestionCardDraft: Equatable {
    var picks: [Int: Set<Int>] = [:]
    var text = ""
    var outcome: QuestionCardSend.Outcome?

    mutating func readAgain() {
        self = QuestionCardDraft()
    }
}

struct QuestionCardView: View {
    let target: QuestionCardTarget
    let calls: any QuestionCalls

    private enum Phase: Equatable {
        case reading
        case failed(String)
        case nothing
        case request(Bridge.PendingRequest)
        case plain(String)

        var isRequest: Bool { if case .request = self { true } else { false } }
    }

    @Environment(\.dismiss) private var dismiss
    @State private var phase = Phase.reading
    @State private var draft = QuestionCardDraft()
    @State private var sending = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.m) {
                    Text(verbatim: "Task #\(target.job) · \(target.title)")
                        .font(.appFootnote)
                        .foregroundStyle(Theme.textSecondary)
                    content
                    if let outcome = draft.outcome { outcomeView(outcome) }
                }
                .padding(Theme.Space.m)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Theme.background)
            .navigationTitle("Answer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }.disabled(sending)
                }
            }
        }
        .task { await read() }
        .interactiveDismissDisabled(sending)
    }

    @ViewBuilder private var content: some View {
        switch phase {
        case .reading:
            ProgressView("Reading the question")
                .font(.appSubheadline)
                .frame(maxWidth: .infinity)
        case .failed(let line):
            Text(verbatim: line).font(.appSubheadline).foregroundStyle(Theme.textSecondary)
            Button("Read again") { Task { await read() } }.buttonStyle(.bordered)
        case .nothing:
            Text("Nothing waits for your answer from this task now.")
                .font(.appSubheadline).foregroundStyle(Theme.textSecondary)
        case .request(let request):
            if request.isPermission { permission(request) } else { question(request) }
        case .plain(let question):
            plain(question)
        }
    }

    private var open: Bool { !sending && draft.outcome == nil }

    // MARK: A choice question

    @ViewBuilder private func question(_ request: Bridge.PendingRequest) -> some View {
        let qs = request.questions ?? []
        ForEach(qs.indices, id: \.self) { i in
            let q = qs[i]
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                if let header = q.header, !header.isEmpty {
                    Text(verbatim: header).font(.appFootnote.weight(.semibold)).foregroundStyle(Theme.textSecondary)
                }
                Text(verbatim: q.question).font(.appHeadline)
                ForEach(q.options.indices, id: \.self) { j in
                    choiceRow(q.options[j], picked: draft.picks[i]?.contains(j) == true) {
                        var set = draft.picks[i] ?? []
                        if q.multi { if set.contains(j) { set.remove(j) } else { set.insert(j) } } else { set = [j] }
                        draft.picks[i] = set.isEmpty ? nil : set
                    }
                }
            }
        }
        if open {
            Button {
                Task { await send(.choice(draft.picks), request) }
            } label: {
                Text("Send answer").frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .disabled((try? Bridge.choicePayload(request, picks: draft.picks)) == nil)
            replyField(limit: Bridge.freeTextMax, prompt: "Or answer in your own words") { await send(.text(draft.text), request) }
            macButton(request)
        }
    }

    private func choiceRow(_ option: Bridge.PendingOption, picked: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(alignment: .firstTextBaseline, spacing: Theme.Space.m) {
                Image(systemName: picked ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(picked ? Theme.textPrimary : Theme.textSecondary)
                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                    Text(verbatim: option.label).font(.appBody)
                    if let d = option.description, !d.isEmpty {
                        Text(verbatim: d).font(.appFootnote).foregroundStyle(Theme.textSecondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .multilineTextAlignment(.leading)
            }
            .padding(Theme.Space.m)
            .frame(minHeight: 44)
            .background(Theme.surfaceRaised, in: RoundedRectangle(cornerRadius: 14))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!open)
        .accessibilityAddTraits(picked ? .isSelected : [])
    }

    // MARK: A permission request

    @ViewBuilder private func permission(_ request: Bridge.PendingRequest) -> some View {
        let refusal = QuestionCardSend.allowRefusal(request)
        Text(verbatim: "Task #\(request.job) asks to use").font(.appHeadline)
        PermissionRowsView(drawn: PermissionInputDrawing.text(request.tool ?? "a tool"), style: .headline, weight: .semibold)
        Text(verbatim: (request.inputCut == false ? "Input, in full" : "Start of the input")
             + ((request.input ?? "").contains(" ") ? ", \(PermissionInputDrawing.space) marks a space" : ""))
            .font(.appFootnote).foregroundStyle(Theme.textSecondary)
        PermissionRowsView(drawn: PermissionInputDrawing.text(request.input ?? ""))
            .padding(Theme.Space.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surfaceRaised, in: RoundedRectangle(cornerRadius: 14))
        if let refusal {
            Text(verbatim: refusal).font(.appSubheadline).foregroundStyle(Theme.warning)
        }
        if open {
            HStack(spacing: Theme.Space.s) {
                if refusal == nil {
                    Button { Task { await send(.allow, request) } } label: {
                        Text("Allow").frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("question.allow")
                }
                Button(role: .destructive) { Task { await send(.deny, request) } } label: {
                    Text("Deny").frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("question.deny")
            }
            macButton(request)
        }
    }

    private func macButton(_ request: Bridge.PendingRequest) -> some View {
        Button("Answer on the Mac") { Task { await send(.release, request) } }
            .buttonStyle(.bordered)
            .frame(minHeight: 44)
            .accessibilityIdentifier("question.release")
    }

    // MARK: A plain reply

    @ViewBuilder private func plain(_ question: String) -> some View {
        Text(verbatim: question).font(.appHeadline)
        if open {
            replyField(limit: Bridge.plainMax, prompt: "Reply to task \(target.job)") { await send(.plain(draft.text), nil) }
        }
    }

    private func replyField(limit: Int, prompt: String, action: @escaping () async -> Void) -> some View {
        let count = draft.text.trimmingCharacters(in: .whitespacesAndNewlines).unicodeScalars.count
        return VStack(alignment: .leading, spacing: Theme.Space.xs) {
            HStack(alignment: .bottom, spacing: Theme.Space.s) {
                TextField(prompt, text: $draft.text)
                    .font(.appBody)
                    .submitLabel(.send)
                    .onSubmit { if count > 0 && count <= limit { Task { await action() } } }
                    .padding(.horizontal, Theme.Space.m)
                    .padding(.vertical, Theme.Space.s)
                    .frame(minHeight: 44)
                    .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.control))
                Button { Task { await action() } } label: {
                    Image(systemName: "arrow.up.circle.fill").font(.appTitle3).frame(width: 44, height: 44)
                }
                .disabled(count == 0 || count > limit)
                .accessibilityLabel("Send the reply to task \(target.job)")
            }
            if count > limit {
                Text("At most \(limit) characters.").font(.appCaption).foregroundStyle(Theme.warning)
            }
        }
    }

    // MARK: The outcome

    private func outcomeView(_ outcome: QuestionCardSend.Outcome) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            Text(verbatim: outcome.word)
                .font(.appSubheadline.weight(.semibold))
                .foregroundStyle(outcome.done ? Theme.textPrimary : Theme.warning)
            Text(verbatim: outcome.line).font(.appSubheadline).foregroundStyle(Theme.textSecondary)
            if !outcome.done || phase.isRequest {
                Button("Read again") { Task { await read() } }.buttonStyle(.bordered)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("question.outcome")
    }

    // MARK: Calls

    private func read() async {
        draft.readAgain()
        phase = .reading
        do {
            let list = Bridge.requests(try await calls.pending(), job: target.job)
            if let first = list.first {
                phase = .request(first)
            } else if let plain = target.plainQuestion {
                phase = .plain(plain)
            } else {
                phase = .nothing
            }
        } catch is Bridge.NotInstalled {
            phase = .failed("The bridge is not set up on the Mac.")
        } catch let refused as Bridge.Refused {
            phase = .failed("The bridge did not list its questions: \(Bridge.replyReason(refused.detail)).")
        } catch {
            phase = .failed("Kessik could not read the question from the Mac.")
        }
    }

    private func send(_ answer: QuestionCardSend.Answer, _ request: Bridge.PendingRequest?) async {
        guard open else { return }
        sending = true
        draft.outcome = await QuestionCardSend.send(answer, request: request, job: target.job, calls: calls)
        sending = false
    }
}
