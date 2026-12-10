import SwiftUI

/// "What the assistant can do": the honest page. Every "can" line is a fixed string from the
/// capabilities verb on the Mac mini, shown as received. The levels are advisory: they come from the
/// bridge's export of its policy, so the page labels them "as the bridge reports them" and never as a
/// guarantee. Kessik Home only.
struct CapabilitiesView: View {
    @Environment(AppStore.self) private var store
    @Environment(AssistantLink.self) private var assistant
    @AppStorage(SettingsKey.assistantUser) private var user = "agent"
    @Environment(ConnectionState.self) private var connection
    /// Opens the Sessions screen, the way out when the Mac does not answer.
    var onOpenSessions: () -> Void = {}
    @State private var table: Assistant.Capabilities?
    @State private var health: Assistant.Health?
    @State private var error: String?
    @State private var saving: Set<String> = []

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.l) {
                    header
                    connectionLine
                    if let error {
                        Notice(error, icon: "exclamationmark.triangle", tone: .warning,
                               actionTitle: "Try again") { Task { await load() } }
                    }
                    if let table {
                        if table.policy != "export" {
                            Notice("The bridge did not share its levels, so levels show the safe fallback.",
                                   icon: "info.circle", tone: .info)
                        }
                        capabilityCard(table)
                        SectionLabel("What runs proactively")
                        proactiveCard(table)
                        Text(table.policy == "export"
                             ? "Levels are as the bridge reports them. They are advisory. The bridge decides each action itself."
                             : "The bridge did not share its levels. These show the safe fallback, and the bridge decides each action itself.")
                            .font(.appFootnote)
                            .foregroundStyle(Theme.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else if error == nil {
                        HStack { Spacer(); ProgressView(); Spacer() }
                            .padding(.top, Theme.Space.xl)
                    }
                }
                .padding(Theme.Space.l)
            }
            .background(Theme.background)
            .refreshable { await load() }
            .navigationTitle("What the assistant can do")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
            .task { await load() }
        }
    }

    // MARK: Connection

    /// The sentence the old connection sheet showed, from the same status source, always on top and in
    /// the status tint. With a problem it carries the same action the sheet had.
    static func connectionText(_ status: ConnectionStatus) -> String {
        status.sentence ?? "The Mac answers."
    }

    private var connectionLine: some View {
        let status = connection.status
        let tone = ShellStatusTone(status)
        return VStack(alignment: .leading, spacing: Theme.Space.s) {
            HStack(alignment: .top, spacing: Theme.Space.s) {
                Circle().fill(tone.color).frame(width: 10, height: 10).padding(.top, 6)
                    .accessibilityHidden(true)
                Text(Self.connectionText(status))
                    .font(.appBody)
                    .foregroundStyle(tone.color)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if status.isProblem {
                Button("Open Sessions", action: onOpenSessions)
                    .buttonStyle(.calmPlain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            Image("AppMark")
                .resizable()
                .frame(width: 40, height: 40)
                .clipShape(RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous))
                .accessibilityHidden(true)
            Text("What the assistant can do")
                .font(.appLargeTitle.weight(.bold))
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(table?.line ?? Self.sharedLine)
                .font(.appBody)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if let models = modelsLine {
                Text(models)
                    .font(.appFootnote)
                    .foregroundStyle(Theme.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The sentence before the verb answers, and the one the verb sends after.
    static let sharedLine = "Mail, calendar, messages and facts stay on your Mac mini. Only the local models there read them."

    /// The two local models from the `health` verb, by role and state. Never an address.
    private var modelsLine: String? {
        guard let health else { return nil }
        func state(_ ok: Bool) -> String { ok ? "ready" : "down" }
        return "Local models: primary \(state(health.primaryModel)), router \(state(health.routerModel))."
    }

    // MARK: Cards

    private func capabilityCard(_ table: Assistant.Capabilities) -> some View {
        CalmCard {
            ForEach(table.capabilities) { item in
                NavigationLink {
                    CapabilityDetail(item: item, policy: table.policy)
                } label: {
                    CapabilityRow(item: item)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func proactiveCard(_ table: Assistant.Capabilities) -> some View {
        CalmCard {
            ForEach(Assistant.proactiveParts, id: \.kind) { part in
                Toggle(isOn: binding(part.kind, table: table)) {
                    Text(part.title)
                        .font(.appHeadline)
                        .foregroundStyle(Theme.textPrimary)
                }
                .disabled(!saving.isEmpty)
                .tint(Theme.accent)
                .padding(.vertical, Theme.Space.m)
                .padding(.horizontal, Theme.Space.l)
                .frame(minHeight: 44)
            }
            Text("A switch that is off removes that source from the proactive parts only. A question in the chat still works.")
                .font(.appFootnote)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, Theme.Space.m)
                .padding(.horizontal, Theme.Space.l)
        }
    }

    private func binding(_ kind: String, table: Assistant.Capabilities) -> Binding<Bool> {
        Binding {
            self.table?.proactive[kind] ?? table.proactive[kind] ?? false
        } set: { on in
            Task { await set(kind, on: on) }
        }
    }

    // MARK: Calls

    private func load() async {
        guard let mac = store.activeMac else {
            error = "No Mac is chosen."
            return
        }
        do {
            table = try await assistant.call(Assistant.Capabilities.self, to: mac, user: user, "capabilities")
            error = nil
        } catch {
            self.error = SSHSession.message(for: error, host: AssistantLink.host(for: mac, user: user))
        }
        health = try? await assistant.call(AssistantReply.HealthReply.self, to: mac, user: user, "health").health
    }

    /// Stores one switch through the verb, then shows what the Mac stored, not what was asked.
    private func set(_ kind: String, on: Bool) async {
        guard let mac = store.activeMac else { return }
        saving.insert(kind)
        defer { saving.remove(kind) }
        do {
            let reply = try await assistant.call(Assistant.ProactiveReply.self, to: mac, user: user,
                                                 "proactive-set", payload: ["kind": kind, "on": on])
            table?.proactive = reply.proactive
            error = nil
        } catch {
            self.error = SSHSession.message(for: error, host: AssistantLink.host(for: mac, user: user))
        }
    }
}

/// One capability on the card: the title, the fixed line, account capsules and a chevron.
private struct CapabilityRow: View {
    var item: Assistant.Capability
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                Text(item.title)
                    .font(.appHeadline)
                    .foregroundStyle(item.isBuilt ? Theme.textPrimary : Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(item.line)
                    .font(.appSubheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if typeSize.isAccessibilitySize, !item.accounts.isEmpty {
                    AccountCapsules(accounts: item.accounts)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !typeSize.isAccessibilitySize, !item.accounts.isEmpty {
                AccountCapsules(accounts: item.accounts)
                    .frame(maxWidth: 120, alignment: .trailing)
            }
            Image(systemName: "chevron.right")
                .font(.appFootnote.weight(.semibold))
                .foregroundStyle(Theme.textQuaternary)
                .accessibilityHidden(true)
        }
        .padding(.vertical, Theme.Space.m)
        .padding(.horizontal, Theme.Space.l)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Shows the accounts and levels")
    }
}

/// Small capsules with the account names the verb returns. They wrap, so a long name never clips.
private struct AccountCapsules: View {
    var accounts: [Assistant.Capability.Account]

    var body: some View {
        VStack(alignment: .trailing, spacing: Theme.Space.xs) {
            ForEach(accounts) { account in
                Text(account.name)
                    .font(.appCaption.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.horizontal, Theme.Space.s)
                    .padding(.vertical, 2)
                    .background(Theme.surfaceRaised, in: Capsule())
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// The detail page of one capability: the accounts, the level of each action and the code that
/// sets the limit.
private struct CapabilityDetail: View {
    var item: Assistant.Capability
    var policy: String

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.l) {
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    Text(item.title)
                        .font(.appLargeTitle.weight(.bold))
                        .foregroundStyle(Theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Text(item.line)
                        .font(.appBody)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !item.drift.isEmpty {
                    Notice(item.drift.joined(separator: " "), icon: "exclamationmark.triangle", tone: .warning)
                }
                if !item.accounts.isEmpty {
                    SectionLabel("Accounts")
                    CalmCard {
                        ForEach(item.accounts) { account in
                            DetailRow(title: account.name)
                        }
                    }
                }
                if !item.actions.isEmpty {
                    SectionLabel("Level of each action")
                    CalmCard {
                        ForEach(Array(item.actions.enumerated()), id: \.offset) { _, action in
                            DetailRow(title: action.action.prefix(1).uppercased() + action.action.dropFirst(),
                                      subtitle: Self.detail(action, policy: policy))
                        }
                    }
                    Text(policy == "export"
                         ? "Levels are as the bridge reports them. They are advisory. The bridge decides each action itself."
                         : "The bridge did not share its levels. These show the safe fallback, and the bridge decides each action itself.")
                        .font(.appFootnote)
                        .foregroundStyle(Theme.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !item.source.isEmpty {
                    SectionLabel("What sets the limit")
                    CalmCard {
                        ForEach(item.source, id: \.self) { entry in
                            DetailRow(title: entry, mono: true)
                        }
                    }
                }
            }
            .padding(Theme.Space.l)
        }
        .background(Theme.background)
        .navigationTitle(item.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    /// One action line: its level as the bridge reports it, the floor, and the fixed note.
    static func detail(_ action: Assistant.Capability.Action, policy: String) -> String {
        var parts: [String] = []
        switch action.level {
        case .number(let n):
            parts.append(policy == "export" ? "Level \(n), as the bridge reports it" : "Level \(n), safe fallback")
        case .unknown: parts.append("Level unknown")
        case .word(let w): parts.append("Mode: \(w)")
        case nil: break
        }
        if let floor = action.floor { parts.append("Floor \(floor) in code") }
        if !action.note.isEmpty { parts.append(action.note) }
        return parts.joined(separator: ". ")
    }
}

/// A row of the detail page. The text wraps in full, so no line clips at any text size.
private struct DetailRow: View {
    var title: String
    var subtitle: String?
    var mono = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            Text(title)
                .font(mono ? Theme.mono : .appHeadline)
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(.appSubheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, Theme.Space.m)
        .padding(.horizontal, Theme.Space.l)
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }
}
