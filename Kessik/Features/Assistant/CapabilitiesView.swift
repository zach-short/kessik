import SwiftUI

/// The agent page (item 131): the agent's mark and name, one status line, then one rounded group of
/// what the agent has access to. Every "can" line is a fixed string from the capabilities verb on the
/// Mac mini, shown as received. The levels are advisory: they come from the bridge's export of its
/// policy, so the detail page labels them "as the bridge reports them" and never as a guarantee.
/// Kessik Home only.
struct CapabilitiesView: View {
    @Environment(ChatProfiles.self) private var profiles
    @State private var showAppearance = false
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
    /// The fixed row whose reason shows, after a tap.
    @State private var openReason: String?

    /// The agent's name under the mark and in the section title.
    private var agentName: String { profiles.name(nil) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.l) {
                    header
                    statusLine
                    if let error {
                        Notice(error, icon: "exclamationmark.triangle", tone: .warning,
                               actionTitle: "Try again") { Task { await load() } }
                    }
                    if let table {
                        if table.policy != "export" {
                            Notice("The bridge did not share its levels, so levels show the safe fallback.",
                                   icon: "info.circle", tone: .info)
                        }
                        SectionLabel("What \(agentName) has access to")
                        accessCard(table)
                        SectionLabel("What runs proactively")
                            .padding(.top, Theme.Space.s)
                        proactiveCard(table)
                    } else if error == nil {
                        HStack { Spacer(); ProgressView(); Spacer() }
                            .padding(.top, Theme.Space.xl)
                    }
                }
                .padding(Theme.Space.l)
            }
            .background(Theme.background)
            // No pull to refresh in a sheet: a pull down closes it (owner, 2026-12-11). It loads on open.
            // The bar stays on this page too, with no title (the header names the agent). A hidden
            // bar here and a shown bar on each detail page moved the top down on every push.
            .navigationTitle("")
            .modifier(PageBack())
            .navigationBarTitleDisplayMode(.inline)
            .task { await load() }
        }
    }

    // MARK: Header

    /// The agent mark large in a round surface, centred, and the name under it.
    private var header: some View {
        VStack(spacing: Theme.Space.s) {
            let profile = profiles.profile()
            Button { showAppearance = true } label: {
                AgentMark(style: profile.style, state: .idle, size: 58, colorOverride: profile.accent)
                    .adornment(profiles.accessory(nil), color: profile.accent)
                    .frame(width: 96, height: 96)
                    .background(profile.accent.opacity(0.12), in: Circle())
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: "pencil")
                            .font(.body.weight(.medium)).dynamicTypeSize(...DynamicTypeSize.large)
                            .foregroundStyle(Theme.textPrimary)
                            .frame(width: 30, height: 30)
                            .background(.regularMaterial, in: Circle())
                    }
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Edit chat appearance")
            .accessibilityValue("\(profile.style.name), \(profile.tone.rawValue)")
            .sheet(isPresented: $showAppearance) { ChatAppearance() }
            Text(agentName)
                .font(.appTitle2)
                .foregroundStyle(Theme.textPrimary)
                .accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Status

    /// The connection sentence. The status line starts with it, in every state.
    static func connectionText(_ status: ConnectionStatus) -> String {
        status.sentence ?? "The Mac answers."
    }

    /// The two local models from the `health` verb in a few words. Never an address.
    static func modelsText(primary: Bool, router: Bool) -> String {
        switch (primary, router) {
        case (true, true): "Local models ready."
        case (false, false): "Local models down."
        case (true, false): "Local router model down."
        case (false, true): "Local primary model down."
        }
    }

    /// The one quiet line under the header: the connection, then the local models when known.
    static func statusText(_ status: ConnectionStatus, health: Assistant.Health?) -> String {
        let sentence = connectionText(status)
        guard let health else { return sentence }
        return sentence + " " + modelsText(primary: health.primaryModel, router: health.routerModel)
    }

    private var statusLine: some View {
        let status = connection.status
        let tone = ShellStatusTone(status)
        return VStack(spacing: Theme.Space.s) {
            HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
                Circle().fill(tone.color).frame(width: 8, height: 8)
                    .accessibilityHidden(true)
                Text(Self.statusText(status, health: health))
                    .font(.appFootnote)
                    .foregroundStyle(status.isProblem ? tone.color : Theme.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if status.isProblem {
                Button("Open Sessions", action: onOpenSessions)
                    .buttonStyle(.calmPlain)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    // MARK: Access


    private func accessCard(_ table: Assistant.Capabilities) -> some View {
        CalmCard {
            ForEach(Self.visibleRows(table.capabilities)) { item in
                NavigationLink {
                    CapabilityDetail(item: item, policy: table.policy)
                } label: {
                    CapabilityRow(item: item)
                }
                .buttonStyle(.plain)
            }
            ForEach(Self.neverRows) { row in
                NeverRow(row: row,
                         reason: Self.reason(for: row, in: table.capabilities),
                         open: openReason == row.id) {
                    withAnimation(Theme.Motion.quick) {
                        openReason = openReason == row.id ? nil : row.id
                    }
                }
            }
        }
    }

    /// A fixed phone row for what the agent never does. It cannot be connected.
    struct Never: Identifiable, Equatable {
        /// The id of the matching row the mini sends.
        var id: String
        var title: String
        var line: String
        var symbol: String
    }

    static let neverRows: [Never] = [
        Never(id: "payments", title: "Payments", line: "Never pays for you", symbol: "creditcard"),
        Never(id: "sign-in", title: "Passwords", line: "Never signs in for you", symbol: "key"),
    ]

    /// The mini's rows minus the two the fixed rows stand for. A fixed row's mini row still shows
    /// when it reports drift, so a change in the code is never hidden.
    static func visibleRows(_ rows: [Assistant.Capability]) -> [Assistant.Capability] {
        let fixed = Set(neverRows.map(\.id))
        return rows.filter { !fixed.contains($0.id) || !$0.drift.isEmpty }
    }

    /// The one-line reason a fixed row shows after a tap: the mini's own line when it sends one.
    static func reason(for row: Never, in rows: [Assistant.Capability]) -> String {
        if let mini = rows.first(where: { $0.id == row.id }), !mini.line.isEmpty { return mini.line }
        return "No tool for this exists."
    }

    // MARK: Sources

    /// One small source icon at the trailing side of a row.
    struct Source: Equatable {
        var symbol: String
        var color: Color
        var name: String
    }

    /// The ids of the rows whose accounts are projects.
    static let projectRows: Set<String> = ["boards", "code-jobs"]

    static func isProjects(_ item: Assistant.Capability) -> Bool {
        projectRows.contains(item.id) && !item.accounts.isEmpty
    }

    static func projectCount(_ n: Int) -> String {
        n == 1 ? "1 project" : "\(n) projects"
    }

    /// The source icons of a row, at most three. Mail sources are envelopes, an iCloud account is a
    /// cloud, the calendar is a calendar and code is a terminal. An unknown id gets a generic icon.
    static func sources(for item: Assistant.Capability) -> [Source] {
        let palette = RepoLook.palette
        func mail(_ account: Assistant.Capability.Account) -> Source {
            let key = (account.id + " " + account.name).lowercased()
            if key.contains("icloud") { return Source(symbol: "icloud.fill", color: palette[3], name: account.name) }
            return Source(symbol: "envelope.fill", color: RepoLook(repo: account.id).color, name: account.name)
        }
        let all: [Source]
        switch item.id {
        case "mail", "inbox-cleanup":
            all = item.accounts.isEmpty
                ? [Source(symbol: "envelope.fill", color: palette[0], name: "Mail")]
                : item.accounts.map(mail)
        case "calendar":
            all = [Source(symbol: "calendar", color: palette[2], name: "Calendar")]
        case "code-jobs", "boards":
            all = [Source(symbol: "apple.terminal.fill", color: palette[1], name: "Code")]
        case "facts":
            all = [Source(symbol: "person.text.rectangle.fill", color: palette[4], name: "Facts")]
        case "messages":
            all = [Source(symbol: "message.fill", color: palette[3], name: "Messages")]
        case "files":
            all = [Source(symbol: "photo.fill", color: palette[4], name: "Photos and files")]
        case "payments":
            all = [Source(symbol: "creditcard.fill", color: palette[0], name: "Payments")]
        case "sign-in":
            all = [Source(symbol: "key.fill", color: palette[4], name: "Passwords")]
        default:
            all = [Source(symbol: "square.grid.2x2.fill", color: Theme.textTertiary, name: item.title)]
        }
        return Array(all.prefix(3))
    }

    /// The icon of one account on the detail page: the same icon the row shows for it.
    static func source(of account: Assistant.Capability.Account, in item: Assistant.Capability) -> Source? {
        var one = item
        one.accounts = [account]
        return sources(for: one).first
    }

    /// What VoiceOver reads on a row, in order: the title, the line, then the sources.
    static func spoken(_ item: Assistant.Capability) -> String {
        var parts = [item.title, item.line]
        if isProjects(item) {
            parts.append(projectCount(item.accounts.count))
        } else if !item.isBuilt {
            parts.append("Not built yet")
        } else {
            parts.append("Sources: " + sources(for: item).map(\.name).joined(separator: ", "))
        }
        return parts.filter { !$0.isEmpty }
            .map { $0.hasSuffix(".") ? String($0.dropLast()) : $0 }
            .joined(separator: ". ")
    }

    // MARK: Proactive

    private func proactiveCard(_ table: Assistant.Capabilities) -> some View {
        CalmCard {
            ForEach(Assistant.proactiveParts, id: \.kind) { part in
                Toggle(isOn: binding(part.kind, table: table)) {
                    Text(part.title)
                        .font(.appHeadline)
                        .foregroundStyle(Theme.textPrimary)
                }
                .disabled(!saving.isEmpty)
                .padding(.vertical, Theme.Space.m)
                .padding(.horizontal, Theme.Space.l)
                .frame(minHeight: 44)
            }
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
        #if DEBUG
        // A synthetic table for simulator screenshots, where no Mac answers. Debug builds only.
        if SampleFlag.on("-KessikSampleCapabilities") {
            table = try? Assistant.decoder().decode(Assistant.Capabilities.self, from: Data(Self.sample.utf8))
            error = nil
            return
        }
        #endif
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

    #if DEBUG
    /// The screenshot table. Generic names only.
    static let sample: String = {
        let repos = ["notes-app", "home-lab", "photo-tools", "sandbox", "web-site", "recipes", "garden-log",
                     "budget-sheet", "trail-map", "reading-list", "music-tags", "weather-bot", "chess-clock", "dotfiles"]
            .map { #"{"id": "\#($0)", "name": "\#($0)"}"# }.joined(separator: ", ")
        let read = #"{"action": "read", "kind": null, "floor": null, "level": null, "note": "no approval needed"}"#
        return """
        {"line": "", "tier": "personal", "policy": "export", "drift": 0,
         "proactive": {"brief": true, "suggestions": false, "profile": true},
         "capabilities": [
          {"id": "mail", "title": "Mail", "line": "Reads your mail. Writes drafts for you to review. Never sends.",
           "state": "available", "accounts": [{"id": "gmail", "name": "Gmail"}, {"id": "icloud", "name": "iCloud"},
           {"id": "work", "name": "Work"}], "actions": [\(read)], "source": ["agent/tools/mail.py"], "drift": []},
          {"id": "calendar", "title": "Calendar", "line": "Sees your schedule. Proposes events. Never changes one.",
           "state": "available", "accounts": [], "actions": [\(read)], "source": [], "drift": []},
          {"id": "facts", "title": "Facts", "line": "Keeps facts you tell it.", "state": "available",
           "accounts": [], "actions": [], "source": [], "drift": []},
          {"id": "code-jobs", "title": "Code jobs", "line": "Starts Claude Code on your Macs after you tap.",
           "state": "available", "accounts": [], "actions": [], "source": [], "drift": []},
          {"id": "boards", "title": "Boards and repos", "line": "Reads your boards. Starts a row after you tap.",
           "state": "available", "accounts": [\(repos)], "actions": [], "source": [], "drift": []},
          {"id": "messages", "title": "Messages", "line": "Cannot read your messages yet.", "state": "not built yet",
           "accounts": [], "actions": [], "source": [], "drift": []},
          {"id": "payments", "title": "Payments", "line": "Cannot spend money.", "state": "not built yet",
           "accounts": [], "actions": [], "source": [], "drift": []},
          {"id": "sign-in", "title": "Sign-in", "line": "Cannot sign in for you.", "state": "not built yet",
           "accounts": [], "actions": [], "source": [], "drift": []}
         ]}
        """
    }()
    #endif
}

// MARK: - Rows

/// The shared row of the access group and the detail page: a title, one short line, trailing
/// content and a chevron. At accessibility sizes the trailing content moves under the text.
private struct AccessRowLayout<Trailing: View>: View {
    var title: String
    var line: String
    var dimmed = false
    var chevron = true
    @ViewBuilder var trailing: () -> Trailing
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.appHeadline)
                    .foregroundStyle(dimmed ? Theme.textSecondary : Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                if !line.isEmpty {
                    Text(line)
                        .font(.appSubheadline)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                        .fixedSize(horizontal: false, vertical: typeSize.isAccessibilitySize)
                }
                if typeSize.isAccessibilitySize {
                    trailing().padding(.top, Theme.Space.xs)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !typeSize.isAccessibilitySize {
                trailing()
            }
            // A row with no chevron keeps its slot, so the trailing icons line up in one column.
            Image(systemName: "chevron.right")
                .font(.appFootnote.weight(.semibold))
                .foregroundStyle(Theme.textTertiary)
                .opacity(chevron ? 1 : 0)
                .accessibilityHidden(true)
        }
        .padding(.vertical, Theme.Space.m)
        .padding(.horizontal, Theme.Space.l)
        .frame(minHeight: 56)
        .contentShape(Rectangle())
    }
}

/// One capability in the access group.
private struct CapabilityRow: View {
    var item: Assistant.Capability

    var body: some View {
        AccessRowLayout(title: item.title, line: item.line, dimmed: !item.isBuilt) {
            HStack(spacing: Theme.Space.s) {
                if CapabilitiesView.isProjects(item) {
                    Text(CapabilitiesView.projectCount(item.accounts.count))
                        .font(.appFootnote.weight(.semibold))
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize()
                }
                if item.isBuilt {
                    SourceStack(sources: CapabilitiesView.sources(for: item))
                } else {
                    DashedPlus()
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(CapabilitiesView.spoken(item))
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Shows the details and levels")
    }
}

/// A fixed row for what the agent never does. A tap shows the one-line reason; nothing connects.
private struct NeverRow: View {
    var row: CapabilitiesView.Never
    var reason: String
    var open: Bool
    var onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 0) {
                AccessRowLayout(title: row.title, line: row.line, dimmed: true, chevron: false) {
                    DashedPlus()
                }
                if open {
                    Text(reason)
                        .font(.appFootnote)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, Theme.Space.l)
                        .padding(.bottom, Theme.Space.m)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(row.title). \(row.line)" + (open ? ". \(reason)" : ""))
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(open ? "" : "Shows the reason")
    }
}

/// Up to three overlapping round source icons.
private struct SourceStack: View {
    var sources: [CapabilitiesView.Source]
    @ScaledMetric(relativeTo: .footnote) private var size: CGFloat = 26

    var body: some View {
        HStack(spacing: -size * 0.35) {
            ForEach(Array(sources.enumerated()), id: \.offset) { index, source in
                SourceIcon(source: source, size: size)
                    .zIndex(Double(sources.count - index))
            }
        }
        .accessibilityHidden(true)
    }
}

/// One round source icon: an SF Symbol in white on its color, with a ring in the card color so
/// overlapping icons stay apart.
private struct SourceIcon: View {
    var source: CapabilitiesView.Source
    var size: CGFloat

    var body: some View {
        Image(systemName: source.symbol)
            .font(.system(size: size * 0.46, weight: .semibold))
            .foregroundStyle(Color.white)
            .frame(width: size, height: size)
            .background(source.color, in: Circle())
            .overlay(Circle().strokeBorder(Theme.background, lineWidth: 2).padding(-2))
            .accessibilityHidden(true)
    }
}

/// The dashed circle with a plus: something the agent cannot do.
private struct DashedPlus: View {
    @ScaledMetric(relativeTo: .footnote) private var size: CGFloat = 26

    var body: some View {
        Image(systemName: "plus")
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(Theme.textSecondary)
            .frame(width: size, height: size)
            .overlay(Circle().strokeBorder(Theme.textTertiary, style: StrokeStyle(lineWidth: 1.5, dash: [3, 3])))
            .accessibilityHidden(true)
    }
}

// MARK: - Detail

/// The detail page of one capability: the accounts or projects, the level of each action and the
/// code that sets the limit.
private struct CapabilityDetail: View {
    var item: Assistant.Capability
    var policy: String
    @State private var query = ""

    private var isProjects: Bool { CapabilitiesView.isProjects(item) }

    private var projects: [Assistant.Capability.Account] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return item.accounts }
        return item.accounts.filter { $0.name.localizedCaseInsensitiveContains(q) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.l) {
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    if !isProjects {
                        Text(item.title)
                            .font(.appTitle2)
                            .foregroundStyle(Theme.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                    }
                    Text(item.line)
                        .font(.appBody)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !item.drift.isEmpty {
                    Notice(item.drift.joined(separator: " "), icon: "exclamationmark.triangle", tone: .warning)
                }
                if isProjects {
                    SectionLabel(CapabilitiesView.projectCount(item.accounts.count).capitalizedFirst)
                    if projects.isEmpty {
                        Text("No project matches.")
                            .font(.appSubheadline)
                            .foregroundStyle(Theme.textSecondary)
                    } else {
                        CalmCard {
                            ForEach(projects) { project in
                                ProjectRow(name: project.name)
                            }
                        }
                    }
                } else if !item.accounts.isEmpty {
                    SectionLabel("Accounts")
                    CalmCard {
                        ForEach(item.accounts) { account in
                            DetailRow(title: account.name,
                                      icon: CapabilitiesView.source(of: account, in: item))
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
                        .foregroundStyle(Theme.textSecondary)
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
        .modifier(ProjectSearch(on: isProjects, query: $query))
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

/// The search field of the projects list. Other detail pages have none.
private struct ProjectSearch: ViewModifier {
    var on: Bool
    @Binding var query: String

    func body(content: Content) -> some View {
        if on {
            content.searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                               prompt: "Search projects")
        } else {
            content
        }
    }
}

/// A project can have its own appearance before it has any tasks.
private struct ProjectRow: View {
    @Environment(ChatProfiles.self) private var profiles
    @State private var showAppearance = false
    var name: String

    var body: some View {
        let profile = profiles.profile(name)
        Button { showAppearance = true } label: {
            HStack(spacing: Theme.Space.m) {
                AgentMark(style: profile.style, state: .idle, size: 22, colorOverride: profile.accent,
                          isActive: false)
                    .frame(width: 34, height: 34)
                    .background(profile.accent.opacity(0.14), in: Circle())
                Text(verbatim: name)
                    .font(.appHeadline)
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "pencil")
                    .foregroundStyle(Theme.textSecondary)
            }
            .padding(.vertical, Theme.Space.s)
            .padding(.horizontal, Theme.Space.l)
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Edit appearance for \(name)")
        .accessibilityValue("\(profile.style.name), \(profile.tone.rawValue)")
        .sheet(isPresented: $showAppearance) { ChatAppearance(repo: name) }
    }
}

/// A row of the detail page, in the style of the access group. The text wraps in full, so no line
/// clips at any text size.
private struct DetailRow: View {
    var title: String
    var subtitle: String?
    var mono = false
    var icon: CapabilitiesView.Source?

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            if let icon {
                SourceIcon(source: icon, size: 30)
            }
            VStack(alignment: .leading, spacing: 2) {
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
        }
        .padding(.vertical, Theme.Space.m)
        .padding(.horizontal, Theme.Space.l)
        .frame(minHeight: 52)
        .accessibilityElement(children: .combine)
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
