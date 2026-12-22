import SwiftUI

enum AppSetting: String, CaseIterable {
    case appearance, haptics, terminalColors, cursor, cursorBlink, textSize, font, remoteTab

    static let paramName = "value"
    static let textSizeRange = 9...24
    static let textSizeDefault = 13

    var entryID: String {
        switch self {
        case .appearance: "appearance"
        case .haptics: "haptics"
        case .terminalColors: "terminal.colors"
        case .cursor: "cursor"
        case .cursorBlink: "cursor.blink"
        case .textSize: "text.size"
        case .font: "font"
        case .remoteTab: "tab.remote"
        }
    }

    init?(entryID: String) {
        guard let found = Self.allCases.first(where: { $0.entryID == entryID }) else { return nil }
        self = found
    }

    var title: String {
        switch self {
        case .appearance: "Theme"
        case .haptics: "Haptics"
        case .terminalColors: "Terminal colors"
        case .cursor: "Cursor"
        case .cursorBlink: "Blink cursor"
        case .textSize: "Text size"
        case .font: "Font"
        case .remoteTab: "Remote tab"
        }
    }

    var page: SettingsPage {
        switch self {
        case .appearance, .haptics, .terminalColors, .cursor, .cursorBlink, .textSize, .font: .appearance
        case .remoteTab: .tabs
        }
    }

    private var symbol: String {
        switch self {
        case .appearance: "circle.lefthalf.filled"
        case .haptics: "iphone.radiowaves.left.and.right"
        case .terminalColors: "paintpalette"
        case .cursor, .cursorBlink: "character.cursor.ibeam"
        case .textSize: "textformat.size"
        case .font: "textformat"
        case .remoteTab: "dot.radiowaves.left.and.right"
        }
    }

    private var summary: String {
        switch self {
        case .appearance: "The app theme: dark, light or system. Use it for dark mode and light mode"
        case .haptics: "Turns the taps and buzzes on or off"
        case .terminalColors: "The color theme of the terminal"
        case .cursor: "The terminal cursor shape"
        case .cursorBlink: "Turns the terminal cursor blink on or off"
        case .textSize: "The terminal text size in points, 9 to 24"
        case .font: "The terminal font"
        case .remoteTab: "Shows or hides the Remote tab. The Assistant tab stays yours to change"
        }
    }

    private static var fonts: [MonoFont] { MonoFont.builtIn + MonoFont.bundled }

    private static func slug(_ family: String) -> String {
        family.lowercased().replacingOccurrences(of: " ", with: "-")
    }

    var param: AgentSurfaceParam {
        switch self {
        case .appearance: .values(AppAppearance.allCases.map(\.rawValue))
        case .haptics, .cursorBlink, .remoteTab: .values(["on", "off"])
        case .terminalColors: .values(TerminalPalette.all.map(\.id))
        case .cursor: .values(CursorShape.allCases.map(\.rawValue))
        case .textSize: .range(Self.textSizeRange.lowerBound, Self.textSizeRange.upperBound)
        case .font: .values(Self.fonts.map { Self.slug($0.family) })
        }
    }

    var entry: AgentSurfaceEntry {
        AgentSurfaceEntry(id: entryID, kind: .setting, title: title, summary: summary, safety: .change,
                          symbol: symbol, path: "Settings > \(page.title)", params: [Self.paramName: param],
                          target: .settings(page.chain))
    }

    func isValid(_ value: String) -> Bool {
        switch param {
        case .values(let values): values.contains(value)
        case .range(let low, let high): Int(value).map { (low...high).contains($0) } ?? false
        case .entity: false
        }
    }

    func label(_ value: String) -> String {
        switch self {
        case .appearance: AppAppearance(rawValue: value)?.label ?? value
        case .haptics, .cursorBlink, .remoteTab: value == "on" ? "On" : "Off"
        case .terminalColors: TerminalPalette.all.first { $0.id == value }?.name ?? value
        case .cursor: CursorShape(rawValue: value)?.label ?? value
        case .textSize: "\(value) pt"
        case .font: Self.fonts.first { Self.slug($0.family) == value }?.family ?? value
        }
    }

    func note(from old: String, to new: String) -> String? {
        guard self == .appearance, old == AppAppearance.system.rawValue else { return nil }
        return "System follows the phone; \(label(new)) stays \(label(new).lowercased())."
    }

    // MARK: Storage

    func read(_ defaults: UserDefaults = .standard) -> String {
        switch self {
        case .appearance:
            AppAppearance(rawValue: defaults.string(forKey: SettingsKey.appearance) ?? "")?.rawValue ?? AppAppearance.dark.rawValue
        case .haptics: Self.onOff(defaults, SettingsKey.hapticsEnabled, default: true)
        case .cursorBlink: Self.onOff(defaults, SettingsKey.cursorBlink, default: CursorShape.defaultBlink)
        case .remoteTab: Self.onOff(defaults, SettingsKey.remoteEnabled, default: false)
        case .terminalColors:
            defaults.string(forKey: SettingsKey.terminalPalette) ?? TerminalPalette.defaultID
        case .cursor:
            CursorShape(rawValue: defaults.string(forKey: SettingsKey.cursorShape) ?? "")?.rawValue ?? CursorShape.block.rawValue
        case .textSize:
            String(defaults.object(forKey: SettingsKey.terminalFontSize) == nil
                   ? Self.textSizeDefault : Int(defaults.double(forKey: SettingsKey.terminalFontSize).rounded()))
        case .font:
            Self.slug(defaults.string(forKey: SettingsKey.monoFont) ?? MonoFont.defaultFamily)
        }
    }

    @discardableResult
    func write(_ value: String, _ defaults: UserDefaults = .standard) -> Bool {
        guard isValid(value) else { return false }
        switch self {
        case .appearance: defaults.set(value, forKey: SettingsKey.appearance)
        case .haptics: defaults.set(value == "on", forKey: SettingsKey.hapticsEnabled)
        case .cursorBlink: defaults.set(value == "on", forKey: SettingsKey.cursorBlink)
        case .remoteTab: defaults.set(value == "on", forKey: SettingsKey.remoteEnabled)
        case .terminalColors: defaults.set(value, forKey: SettingsKey.terminalPalette)
        case .cursor: defaults.set(value, forKey: SettingsKey.cursorShape)
        case .textSize: defaults.set(Double(value) ?? 0, forKey: SettingsKey.terminalFontSize)
        case .font:
            guard let family = Self.fonts.first(where: { Self.slug($0.family) == value })?.family else { return false }
            defaults.set(family, forKey: SettingsKey.monoFont)
        }
        return true
    }

    var storageKey: String {
        switch self {
        case .appearance: SettingsKey.appearance
        case .haptics: SettingsKey.hapticsEnabled
        case .cursorBlink: SettingsKey.cursorBlink
        case .remoteTab: SettingsKey.remoteEnabled
        case .terminalColors: SettingsKey.terminalPalette
        case .cursor: SettingsKey.cursorShape
        case .textSize: SettingsKey.terminalFontSize
        case .font: SettingsKey.monoFont
        }
    }

    func snapshot(_ defaults: UserDefaults = .standard) -> Any? { defaults.object(forKey: storageKey) }

    func restore(_ raw: Any?, _ defaults: UserDefaults = .standard) -> Bool {
        guard let raw else {
            defaults.removeObject(forKey: storageKey)
            return defaults.object(forKey: storageKey) == nil
        }
        defaults.set(raw, forKey: storageKey)
        return (defaults.object(forKey: storageKey) as? NSObject)?.isEqual(raw) == true
    }

    private static func onOff(_ defaults: UserDefaults, _ key: String, default fallback: Bool) -> String {
        (defaults.object(forKey: key) == nil ? fallback : defaults.bool(forKey: key)) ? "on" : "off"
    }
}

struct SettingChange: Hashable {
    var setting: AppSetting
    var new: String

    func line(old: String) -> String { "\(setting.title): \(setting.label(old)) > \(setting.label(new))" }
}

struct AppCard: Equatable {
    var entry: AgentSurfaceEntry
    var target: AgentTarget?
    var change: SettingChange?
    var path: String
    var reason: String?

    static func make(_ proposal: Assistant.SurfaceProposal, remote: Bool) -> AppCard? {
        let entries = AgentSurface.entries(remote: remote)
        if let entry = entries.first(where: { $0.id == proposal.id }), entry.safety == .change {
            guard let setting = AppSetting(entryID: entry.id), Set(proposal.params.keys) == [AppSetting.paramName],
                  let value = proposal.params[AppSetting.paramName], setting.isValid(value) else { return nil }
            return AppCard(entry: entry, target: nil, change: SettingChange(setting: setting, new: value),
                           path: entry.path, reason: proposal.reason)
        }
        guard let target = AgentRouter.resolve(id: proposal.id, params: proposal.params, in: entries),
              let entry = entries.first(where: { $0.id == proposal.id }) else { return nil }
        var path = entry.path
        if case .job(let job) = target { path = "Work > Job \(job) > Terminal" }
        return AppCard(entry: entry, target: target, change: nil, path: path, reason: proposal.reason)
    }
}

struct AppCardView: View {
    var card: AppCard
    var newerMessageExists = false
    var openJob: (Int) async throws -> Void

    @Environment(\.openAgentTarget) private var openTarget
    @State private var busy = false
    @State private var failure: String?

    static func listKind(for proposal: Assistant.SurfaceProposal,
                         remote: Bool = UserDefaults.standard.bool(forKey: SettingsKey.remoteEnabled)) -> ChatCardKind? {
        guard AgentRouter.resolve(id: proposal.id, params: proposal.params, remote: remote) != nil else { return nil }
        return listKind(for: proposal.id)
    }

    static func listKind(for id: String) -> ChatCardKind? {
        switch id {
        case "work": .jobs
        case "drafts": .drafts
        case "about-me": .facts
        case "health": .health
        default: nil
        }
    }

    var body: some View {
        if let change = card.change {
            SettingCardView(card: card, change: change, newerMessageExists: newerMessageExists)
                .id(change)
        } else {
            placeCard
        }
    }

    private var placeCard: some View {
        CalmCard(header: CardHeaderRow(icon: card.entry.symbol, title: card.entry.title, subtitle: card.path)) {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                if let reason = card.reason {
                    Text(verbatim: reason)
                        .font(.appFootnote)
                        .foregroundStyle(Theme.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button(action: open) {
                    ZStack {
                        Text("Open").opacity(busy ? 0 : 1)
                        if busy { ProgressView().tint(.white) }
                    }
                }
                .buttonStyle(.calmPrimary)
                .disabled(busy)
                .accessibilityLabel("Open \(card.entry.title)")
                if let failure {
                    Text(failure)
                        .font(.appFootnote)
                        .foregroundStyle(Theme.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, Theme.Space.l)
            .padding(.vertical, Theme.Space.m)
        }
        .accessibilityElement(children: .contain)
    }

    private func open() {
        failure = nil
        guard let target = card.target else { return }
        if case .job(let job) = target {
            busy = true
            Task {
                do {
                    try await openJob(job)
                } catch {
                    failure = "Could not find job \(job). Pull down to try again."
                }
                busy = false
            }
            return
        }
        openTarget(target)
    }
}

struct SettingCardView: View {
    var card: AppCard
    var change: SettingChange
    var defaults: UserDefaults = .standard
    var newerMessageExists = false

    @Environment(\.openAgentTarget) private var openTarget
    @State private var old: String
    @State private var run = ChatCardActionModel()
    @State private var dismissed = false
    @State private var box = SettingSnapshotBox()

    init(card: AppCard, change: SettingChange, defaults: UserDefaults = .standard, newerMessageExists: Bool = false) {
        self.card = card
        self.change = change
        self.defaults = defaults
        self.newerMessageExists = newerMessageExists
        _old = State(initialValue: change.setting.read(defaults))
    }

    private var setting: AppSetting { change.setting }
    private var alreadySet: Bool { old == change.new && run.phase == .idle }
    private var passed: Bool { Self.isPassed(newerMessageExists: newerMessageExists, phase: run.phase) }

    static func isPassed(newerMessageExists: Bool, phase: ChatCardActionModel.Phase) -> Bool {
        newerMessageExists && phase == .idle
    }

    var body: some View {
        CalmCard(header: CardHeaderRow(icon: card.entry.symbol, title: card.entry.title, subtitle: card.path)) {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    Text(verbatim: alreadySet ? "\(setting.title) is already \(setting.label(change.new))"
                                              : change.line(old: old))
                        .font(.appSubheadline.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let note = setting.note(from: old, to: change.new), !alreadySet {
                        Text(verbatim: note)
                            .font(.appFootnote)
                            .foregroundStyle(Theme.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let reason = card.reason {
                        Text(verbatim: reason)
                            .font(.appFootnote)
                            .foregroundStyle(Theme.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, Theme.Space.l)
                .padding(.top, Theme.Space.m)
                if alreadySet {
                    Button("Open \(setting.page.title)") { openTarget(.settings(setting.page.chain)) }
                        .buttonStyle(.calmPlain)
                        .padding(.horizontal, Theme.Space.l)
                        .padding(.vertical, Theme.Space.s)
                } else if (dismissed || passed) && run.phase == .idle {
                    Text("Not changed")
                        .font(.appFootnote)
                        .foregroundStyle(Theme.textSecondary)
                        .padding(.horizontal, Theme.Space.l)
                        .padding(.vertical, Theme.Space.m)
                } else {
                    ChatCardActionBar(actions: actions, model: run)
                }
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var actions: ChatCardActions {
        Self.makeActions(setting: setting, new: change.new, defaults: defaults, shownOld: old, box: box,
                         newerMessageExists: newerMessageExists, changed: { old = $0 }, dismiss: { dismissed = true })
    }

    /// check. Undo restores the raw stored value that Change replaced (an imported palette or font
    static func makeActions(setting: AppSetting, new: String, defaults: UserDefaults, shownOld: String, box: SettingSnapshotBox,
                            newerMessageExists: Bool = false,
                            changed: @escaping (String) -> Void, dismiss: @escaping () -> Void) -> ChatCardActions {
        var out = ChatCardActions(
            primary: ChatCardAction(title: "Change", failureText: "Could not change \(setting.title.lowercased()).") {
                let current = setting.read(defaults)
                box.raw = setting.snapshot(defaults)
                guard setting.write(new, defaults) else { throw SettingChangeError.notAllowed }
                box.taken = true
                changed(current)
            },
            secondary: CalmAction("Not now", role: .plain, run: dismiss))
        out.newerMessageExists = newerMessageExists
        out.doneLine = "\(setting.title) is \(setting.label(new))"
        out.undo = ChatCardAction(title: "Undo", failureText: "Could not undo.") {
            guard box.taken, setting.restore(box.raw, defaults) else { throw SettingChangeError.notRestored }
        }
        out.undoneLine = "\(setting.title) is \(setting.label(shownOld))"
        return out
    }
}

final class SettingSnapshotBox {
    var raw: Any?
    var taken = false
}

enum SettingChangeError: Error { case notAllowed, notRestored }

#Preview {
    VStack(spacing: Theme.Space.l) {
        if let card = AppCard.make(.init(id: "settings.appearance", reason: "Theme is on this page"), remote: false) {
            AppCardView(card: card) { _ in }
        }
        if let card = AppCard.make(.init(id: "chat.deleted"), remote: false) {
            AppCardView(card: card) { _ in }
        }
        if let card = AppCard.make(.init(id: "appearance", params: ["value": "light"], reason: "You asked for light mode"),
                                   remote: false) {
            AppCardView(card: card) { _ in }
        }
        if let card = AppCard.make(.init(id: "text.size", params: ["value": "16"]), remote: false) {
            AppCardView(card: card) { _ in }
        }
    }
    .padding()
    .background(Theme.background)
    .preferredColorScheme(.dark)
}
