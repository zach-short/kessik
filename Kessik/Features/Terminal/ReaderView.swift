import SwiftUI
import UIKit

extension SettingsKey {
    /// A Claude Code session opens as the reader. Off opens the terminal.
    static let readerView = "readerView"
}

/// A Claude Code session as a conversation: what you typed, what Claude said and each tool call,
/// in a list that scrolls like any other. Claude's open menu shows as full-width buttons, and a
/// text field sends a reply. The terminal runs under it the whole time.
struct ReaderView: View {
    let feed: ReaderFeed
    let menu: ClaudeMenu?
    let replies: [Snippet]
    let choose: @MainActor (ClaudeMenu.Option) -> Void
    /// Types the text and Return into the session.
    let send: @MainActor (String) -> Void
    /// Sends Escape, which stops Claude's turn.
    let stop: @MainActor () -> Void

    var showingSetup = false
    var dismissSetup: () -> Void = {}
    @State private var expandedTools = Set<String>()

    @AppStorage(SettingsKey.hapticsEnabled) private var hapticsEnabled = true
    @State private var draft = ""
    @State private var opened: Set<String> = []
    @State private var atLatest = true
    @State private var sent = 0
    @FocusState private var typing: Bool

    private static let latest = "latest"

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                conversation
                    .overlay(alignment: .bottomTrailing) {
                        if !atLatest {
                            LatestOutputButton { withAnimation { proxy.scrollTo(Self.latest, anchor: .bottom) } }
                        }
                    }
                    .onChange(of: feed.blocks.count) {
                        if atLatest { proxy.scrollTo(Self.latest, anchor: .bottom) }
                    }
                    .onChange(of: sent) { proxy.scrollTo(Self.latest, anchor: .bottom) }
            }
            Divider().overlay(Theme.stroke)
            if showingSetup {
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    Label("Claude Code setup", systemImage: "lock.shield").font(.appHeadline)
                    Text("Setup asks to scan shell history and other projects. Skip setup to return to the task.")
                        .font(.appSubheadline).foregroundStyle(Theme.textSecondary)
                    Button("Skip setup", action: dismissSetup).buttonStyle(.bordered)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
            } else if let menu {
                menuCards(menu)
            } else {
                composer
            }
        }
        .background(Theme.background)
        .sensoryFeedback(trigger: sent) { _, _ in hapticsEnabled ? .impact(weight: .light) : nil }
    }

    // MARK: Conversation

    private var conversation: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Theme.Space.m) {
                if feed.blocks.isEmpty {
                    Text(feed.phase == .loading ? "Reading the conversation…" : "Nothing yet. Send Claude a message.")
                        .font(.appSubheadline)
                        .foregroundStyle(Theme.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.top, Theme.Space.xl)
                }
                ForEach(ReaderGroup.make(feed.blocks)) { group in
                    if group.blocks.count > 1 {
                        let open = expandedTools.contains(group.id)
                        Button {
                            if open { expandedTools.remove(group.id) } else { expandedTools.insert(group.id) }
                        } label: {
                            Label("\(group.blocks.count) tool calls", systemImage: open ? "chevron.down" : "chevron.right")
                                .font(.appSubheadline).foregroundStyle(Theme.textSecondary).frame(minHeight: 44)
                        }
                        if open { ForEach(group.blocks) { row($0) } }
                    } else if let block = group.blocks.first { row(block) }
                }
                if feed.busy, menu == nil { workingRow }
                if feed.stale {
                    Text("Could not read the newest messages. Kessik will try again.")
                        .font(.appFootnote)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                // Lazy rows appear and disappear as they scroll, so this row tells whether the
                // newest message is in view.
                Color.clear
                    .frame(height: 1)
                    .id(Self.latest)
                    .onAppear { atLatest = true }
                    .onDisappear { atLatest = false }
            }
            .padding(Theme.Space.l)
        }
        .defaultScrollAnchor(.bottom)
        .scrollDismissesKeyboard(.interactively)
    }

    @ViewBuilder
    private func row(_ block: ReaderBlock) -> some View {
        switch block.kind {
        case .prompt:
            Text(verbatim: block.text)
                .font(.appBody)
                .foregroundStyle(Theme.textPrimary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Theme.Space.m)
                .padding(.vertical, Theme.Space.s + 2)
                .background(Theme.surfaceRaised, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
                .padding(.leading, Theme.Space.xl * 2)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .accessibilityLabel("You: \(block.text)")
        case .reply:
            ReaderReply(text: block.text)
        case .tool:
            toolRow(block)
        case .note:
            Text(verbatim: block.text)
                .font(.appFootnote)
                .foregroundStyle(Theme.textSecondary)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    /// One line per tool call. A tap opens the input and the output.
    private func toolRow(_ block: ReaderBlock) -> some View {
        let open = opened.contains(block.id)
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                if open { opened.remove(block.id) } else { opened.insert(block.id) }
            } label: {
                HStack(spacing: Theme.Space.s) {
                    Image(systemName: block.failed ? "exclamationmark.triangle" : "terminal")
                        .font(.appFootnote.weight(.semibold))
                        .foregroundStyle(block.failed ? Theme.warning : Theme.textSecondary)
                        .accessibilityHidden(true)
                    Text(verbatim: block.text)
                        .font(.appSubheadline.weight(.medium))
                        .foregroundStyle(Theme.textPrimary)
                        .multilineTextAlignment(.leading)
                        .lineLimit(open ? nil : 2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if block.result == nil {
                        ProgressView().controlSize(.small)
                    }
                    Image(systemName: open ? "chevron.up" : "chevron.down")
                        .font(.appCaption.weight(.semibold))
                        .foregroundStyle(Theme.textQuaternary)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, Theme.Space.m)
                .padding(.vertical, Theme.Space.s)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(open ? "Hides the details" : "Shows the details")
            if open {
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    if !block.detail.isEmpty { toolText(block.detail, color: Theme.textPrimary) }
                    if let result = block.result, !result.isEmpty { toolText(result, color: Theme.textSecondary) }
                }
                .padding([.horizontal, .bottom], Theme.Space.m)
            }
        }
        .card()
    }

    private func toolText(_ text: String, color: Color) -> some View {
        Text(verbatim: text)
            .font(Theme.mono)
            .foregroundStyle(color)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var workingRow: some View {
        HStack(spacing: Theme.Space.s) {
            ProgressView().controlSize(.small)
            Text("Claude is working")
                .font(.appSubheadline)
                .foregroundStyle(Theme.textSecondary)
            Spacer(minLength: Theme.Space.s)
            Button("Stop", action: stop)
                .font(.appSubheadline.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
                .padding(.horizontal, Theme.Space.m)
                .frame(minHeight: 44)
                .accessibilityHint("Sends Escape to Claude")
        }
        .accessibilityElement(children: .contain)
    }

    // MARK: Claude's menu

    /// Each option at full width with its whole label. The cards scroll when there are many.
    private func menuCards(_ menu: ClaudeMenu) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                Label("Claude needs your answer", systemImage: "hand.raised.fill")
                    .font(.appFootnote.weight(.semibold))
                    .foregroundStyle(Theme.warning)
                if let question = menu.question {
                    Text(verbatim: question)
                        .font(.appHeadline)
                        .foregroundStyle(Theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ForEach(menu.options) { option in
                    Button {
                        // The cards go away on this tap, so sensoryFeedback on them would not fire.
                        if hapticsEnabled { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
                        choose(option)
                    } label: {
                        HStack(spacing: Theme.Space.m) {
                            Text("\(option.number)")
                                .font(.appFootnote.weight(.bold).monospacedDigit())
                                .foregroundStyle(Theme.background)
                                .frame(width: 24, height: 24)
                                .background(Theme.accent, in: Circle())
                            Text(verbatim: option.label)
                                .font(.appBody.weight(.medium))
                                .foregroundStyle(Theme.textPrimary)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.horizontal, Theme.Space.m)
                        .padding(.vertical, Theme.Space.s)
                        .frame(minHeight: 52)
                        .card()
                        .contentShape(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
                    }
                    .buttonStyle(ReaderPressStyle())
                    .accessibilityLabel("Option \(option.number), \(option.label)")
                }
            }
            .padding(Theme.Space.l)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxHeight: 360)
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Reply

    private var composer: some View {
        VStack(spacing: Theme.Space.s) {
            if !replies.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Theme.Space.s) {
                        ForEach(replies) { snippet in
                            Button { submit(snippet.text) } label: {
                                Text(snippet.label)
                                    .font(.appSubheadline.weight(.medium))
                                    .foregroundStyle(Theme.textPrimary)
                                    .lineLimit(1)
                                    .padding(.horizontal, Theme.Space.l)
                                    .frame(minHeight: 44)
                                    .background(Theme.surfaceRaised, in: Capsule())
                            }
                            .buttonStyle(ReaderPressStyle())
                            .accessibilityHint("Sends \(snippet.text) to Claude")
                        }
                    }
                    .padding(.horizontal, Theme.Space.l)
                }
            }
            HStack(alignment: .bottom, spacing: Theme.Space.s) {
                TextField("Reply to Claude", text: $draft, axis: .vertical)
                    .lineLimit(1...6)
                    .font(.appBody)
                    .focused($typing)
                    .padding(.horizontal, Theme.Space.m)
                    .padding(.vertical, Theme.Space.m)
                    .frame(minHeight: 48)
                    .card()
                Button { submit(draft) } label: {
                    Image(systemName: "arrow.up")
                        .font(.appBody.weight(.bold))
                        .foregroundStyle(canSend ? Color.white : Theme.textTertiary)
                        .frame(width: 48, height: 48)
                        .background(canSend ? Theme.accent : Theme.surfaceRaised, in: Circle())
                }
                .buttonStyle(ReaderPressStyle())
                .disabled(!canSend)
                .accessibilityLabel("Send")
            }
            .padding(.horizontal, Theme.Space.l)
        }
        .padding(.vertical, Theme.Space.m)
    }

    private var canSend: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func submit(_ text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        send(text)
        if text == draft.trimmingCharacters(in: .whitespacesAndNewlines) { draft = "" }
        sent += 1
    }
}

/// A button that shrinks and dims while a finger is on it, so a tap is seen at once.
struct ReaderPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }
}

/// Leave failed calls in the open. Collapse only consecutive successful tool rows.
struct ReaderGroup: Identifiable {
    let id: String
    var blocks: [ReaderBlock]

    static func make(_ rows: [ReaderBlock]) -> [Self] {
        var result: [Self] = []
        var grouping = false
        for row in rows {
            let compact = row.kind == .tool && !row.failed
            if grouping && compact {
                result[result.count - 1].blocks.append(row)
            } else {
                result.append(Self(id: row.id, blocks: [row]))
            }
            grouping = compact
        }
        return result
    }
}
