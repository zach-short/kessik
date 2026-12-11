import SwiftUI

// Item 105 (design 2.4): the place card. A reply that proposes an app place carries only its id
// and parameters; the icon, title and path come from the phone's own registry, never from the
// model. One button, Open. A card that is passed keeps its button. An id the registry does not
// know, an entry that is not available or not of class `open`, or a bad parameter draws nothing,
// and the reply text shows alone.

// Item 106 (design 2.4, row K-B): the setting card. A setting is a `change` entry of the registry:
// one tap writes one value, the card shows the old and the new value and the reason line, and the
// done state offers one Undo that writes the old value back. The old value is read from the
// phone's own storage, never from the model. A `deny` entry never draws a card.

/// The phone settings the agent may change by card (design 4.2). One case per setting, each with
/// its entry, allowed values and storage in exhaustive switches: a new case does not compile
/// without them. Security settings are `AgentDenied`, never here.
enum AppSetting: String, CaseIterable {
    case appearance, haptics, terminalColors, cursor, cursorBlink, textSize, font, remoteTab

    /// The one parameter every setting takes.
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

    /// The Settings page that holds the control, for the card's path and its link.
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

    /// The font choices: the built-in and bundled families. Imported fonts have owner-typed names,
    /// so they stay out. The wire value is the family in lower case with hyphens.
    private static var fonts: [MonoFont] { MonoFont.builtIn + MonoFont.bundled }

    private static func slug(_ family: String) -> String {
        family.lowercased().replacingOccurrences(of: " ", with: "-")
    }

    /// The values the mini may propose, as wire text.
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

    /// The words the card shows for a wire value: "Dark", "On", "14 pt".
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

    /// A short line under the values when the change needs one.
    func note(from old: String, to new: String) -> String? {
        guard self == .appearance, old == AppAppearance.system.rawValue else { return nil }
        return "System follows the phone; \(label(new)) stays \(label(new).lowercased())."
    }

    // MARK: Storage

    /// The value now, as wire text, read from the phone's own storage.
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

    /// Writes one value, as the Settings control does. A value outside the allowed set writes nothing.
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

    /// The raw stored value now, or nil when nothing is stored. Used only by Undo.
    func snapshot(_ defaults: UserDefaults = .standard) -> Any? { defaults.object(forKey: storageKey) }

    /// Puts a raw stored value back without the allowed-list check (the old value may be an imported
    /// palette or font). Nil removes the key, so the default shows again. False when it did not hold.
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

/// One proposed setting change, as plain values so it tests without the app.
struct SettingChange: Hashable {
    var setting: AppSetting
    var new: String

    /// The card's values line: "Theme: System > Dark".
    func line(old: String) -> String { "\(setting.title): \(setting.label(old)) > \(setting.label(new))" }
}

/// One place card or setting card, as plain values so it tests without the app.
struct AppCard: Equatable {
    var entry: AgentSurfaceEntry
    /// Where an Open card goes. Nil for a setting card.
    var target: AgentTarget?
    /// The change a setting card makes. Nil for a place card.
    var change: SettingChange?
    /// The path line: the entry's path, with the job's number for a job's terminal.
    var path: String
    /// The model's one-line reason, at most 120 characters. The mini keeps it only in a clean topic.
    var reason: String?

    /// The card for a proposal, or nil when the phone draws none.
    static func make(_ proposal: Assistant.SurfaceProposal, remote: Bool) -> AppCard? {
        let entries = AgentSurface.entries(remote: remote)
        // A setting: the registry says `change`, the value is one the setting allows, and nothing
        // else rides along. A `deny` entry is never a setting, so it ends in no card.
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
    /// A newer message exists in the chat: an old setting proposal shows its passed state (item 133).
    var newerMessageExists = false
    /// Opens a job's activity sheet; the chat holds that sheet. Throws when the job is not found.
    var openJob: (Int) async throws -> Void

    @Environment(\.openAgentTarget) private var openTarget
    @State private var busy = false
    @State private var failure: String?

    /// A place with a short list shows that list as the chat card of item 187, with its See all,
    /// in place of a bare Open card (the owner's direction for item 105). The proposal must pass
    /// the router first, as every card does: a wrong parameter draws nothing.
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

/// The setting card (item 106). It shows the old and the new value, the reason line and a Change
/// button; the owner's tap writes the value and the done state offers one Undo. A value that
/// already matches draws no Change button, only a link to the page. The old value is read from
/// the phone's own storage when the card first draws, never from the model.
struct SettingCardView: View {
    var card: AppCard
    var change: SettingChange
    var defaults: UserDefaults = .standard
    var newerMessageExists = false

    @Environment(\.openAgentTarget) private var openTarget
    @State private var old: String
    @State private var run = ChatCardActionModel()
    @State private var dismissed = false
    /// What Change replaced. It lives as long as the card, so a redraw between Change and Undo keeps it.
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

    /// An old proposal, never acted on, draws no live Change button. A run that started or finished
    /// keeps its state, so Undo stays.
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

    /// The card's actions, apart from the view so a test can run them. Change keeps the allowed-list
    /// check. Undo restores the raw stored value that Change replaced (an imported palette or font
    /// is not on the allowed list), and throws when the restore did not hold.
    static func makeActions(setting: AppSetting, new: String, defaults: UserDefaults, shownOld: String, box: SettingSnapshotBox,
                            newerMessageExists: Bool = false,
                            changed: @escaping (String) -> Void, dismiss: @escaping () -> Void) -> ChatCardActions {
        var out = ChatCardActions(
            primary: ChatCardAction(title: "Change", failureText: "Could not change \(setting.title.lowercased()).") {
                // Read again at the tap, so Undo restores what was there at that moment.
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

/// What a Change replaced, as stored: a string, a Bool, a number or nothing.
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
