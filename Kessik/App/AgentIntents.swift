import AppIntents
import Observation
import SwiftUI

enum AgentIntentCatalog {
    static let exposed: Set<AgentSurfaceClass> = [.open, .change]

    struct Place: Equatable {
        var id: String
        var title: String
        var path: String
        var summary: String
    }

    struct Choice: Equatable {
        var id: String
        var settingID: String
        var value: String
        var title: String
        var path: String
        var summary: String
    }

    static let separator = "="

    static func places(in entries: [AgentSurfaceEntry], classes: Set<AgentSurfaceClass> = exposed) -> [Place] {
        entries.filter { classes.contains($0.safety) && $0.kind == .place && $0.params.isEmpty }
            .filter { AgentRouter.resolve(id: $0.id, in: entries) != nil }
            .map { Place(id: $0.id, title: $0.title, path: $0.path, summary: $0.summary) }
    }

    static func values(of entry: AgentSurfaceEntry) -> [String] {
        switch entry.params[AppSettingParam.name] {
        case .values(let values): values
        case .range(let low, let high): (low...high).map(String.init)
        case .entity, nil: []
        }
    }

    static func choices(in entries: [AgentSurfaceEntry], classes: Set<AgentSurfaceClass> = exposed) -> [Choice] {
        entries.filter { classes.contains($0.safety) && $0.safety == .change && $0.kind == .setting }
            .flatMap { entry in
                values(of: entry).map { value in
                    Choice(id: entry.id + separator + value, settingID: entry.id, value: value,
                           title: "\(entry.title): \(value)", path: entry.path, summary: entry.summary)
                }
            }
    }

    static func split(_ id: String) -> (setting: String, value: String)? {
        let parts = id.split(separator: Character(separator), maxSplits: 1).map(String.init)
        return parts.count == 2 ? (parts[0], parts[1]) : nil
    }

    static var remoteOn: Bool { UserDefaults.standard.bool(forKey: SettingsKey.remoteEnabled) }

    static var currentEntries: [AgentSurfaceEntry] { AgentSurface.entries(remote: remoteOn) }
}

enum AppSettingParam { static let name = "value" }

@MainActor @Observable
final class AgentIntentInbox {
    static let shared = AgentIntentInbox()
    var pending: AgentTarget?

    func take() -> AgentTarget? {
        defer { pending = nil }
        return pending
    }
}

struct AgentIntentRouting: ViewModifier {
    var go: (AgentTarget) -> Void
    private let inbox = AgentIntentInbox.shared

    func body(content: Content) -> some View {
        content.onChange(of: inbox.pending, initial: true) { _, _ in
            if let target = inbox.take() { go(target) }
        }
    }
}

extension View {
    func agentIntentRouting(_ go: @escaping (AgentTarget) -> Void) -> some View {
        modifier(AgentIntentRouting(go: go))
    }
}

enum AgentIntentError: Error, CustomLocalizedStringResourceConvertible {
    case unknown, notAvailable, notAllowed

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .unknown: "Kessik does not know that."
        case .notAvailable: "That is not available now."
        case .notAllowed: "That value is not allowed."
        }
    }
}

private func resource(_ text: String) -> LocalizedStringResource {
    LocalizedStringResource(String.LocalizationValue(text))
}

// MARK: - Open a place

struct PlaceEntity: AppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Place")
    static let defaultQuery = PlaceQuery()

    var id: String
    var title: String
    var path: String
    var summary: String

    init(_ place: AgentIntentCatalog.Place) {
        id = place.id
        title = place.title
        path = place.path
        summary = place.summary
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: resource(title), subtitle: resource(path), synonyms: [resource(summary)])
    }
}

struct PlaceQuery: EntityStringQuery, EnumerableEntityQuery {
    @MainActor private func all() -> [PlaceEntity] {
        AgentIntentCatalog.places(in: AgentIntentCatalog.currentEntries).map(PlaceEntity.init)
    }

    @MainActor func entities(for identifiers: [String]) async throws -> [PlaceEntity] {
        all().filter { identifiers.contains($0.id) }
    }

    @MainActor func entities(matching string: String) async throws -> [PlaceEntity] {
        let words = string.lowercased().split(separator: " ").map(String.init)
        return all().filter { place in
            let text = "\(place.title) \(place.path) \(place.summary)".lowercased()
            return words.allSatisfy(text.contains)
        }
    }

    @MainActor func allEntities() async throws -> [PlaceEntity] { all() }
    @MainActor func suggestedEntities() async throws -> [PlaceEntity] { all() }
}

struct OpenPlaceIntent: AppIntent {
    static let title: LocalizedStringResource = "Open in Kessik"
    static let description = IntentDescription("Opens a place in Kessik, such as Recently deleted chats, a Settings page or a guide.")
    static let openAppWhenRun = true

    @Parameter(title: "Place") var place: PlaceEntity

    static var parameterSummary: some ParameterSummary { Summary("Open \(\.$place) in Kessik") }

    @MainActor func perform() async throws -> some IntentResult {
        guard let target = AgentRouter.resolve(id: place.id, remote: AgentIntentCatalog.remoteOn) else {
            throw AgentIntentError.notAvailable
        }
        AgentIntentInbox.shared.pending = target
        return .result()
    }
}

#if KESSIK_HOME
// MARK: - Change a setting

struct SettingChoiceEntity: AppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Setting")
    static let defaultQuery = SettingChoiceQuery()

    var id: String
    var title: String
    var path: String
    var summary: String

    init(_ choice: AgentIntentCatalog.Choice) {
        id = choice.id
        title = choice.title
        path = choice.path
        summary = choice.summary
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: resource(title), subtitle: resource(path), synonyms: [resource(summary)])
    }
}

struct SettingChoiceQuery: EntityStringQuery, EnumerableEntityQuery {
    @MainActor private func all() -> [SettingChoiceEntity] {
        AgentIntentCatalog.choices(in: AgentIntentCatalog.currentEntries).map(SettingChoiceEntity.init)
    }

    @MainActor func entities(for identifiers: [String]) async throws -> [SettingChoiceEntity] {
        all().filter { identifiers.contains($0.id) }
    }

    @MainActor func entities(matching string: String) async throws -> [SettingChoiceEntity] {
        let words = string.lowercased().split(separator: " ").map(String.init)
        return all().filter { choice in
            let text = "\(choice.title) \(choice.path) \(choice.summary)".lowercased()
            return words.allSatisfy(text.contains)
        }
    }

    @MainActor func allEntities() async throws -> [SettingChoiceEntity] { all() }
    @MainActor func suggestedEntities() async throws -> [SettingChoiceEntity] { all() }
}

@available(iOS 26.0, *)
struct ChangeSettingIntent: AppIntent, UndoableIntent {
    static let title: LocalizedStringResource = "Change a Kessik setting"
    static let description = IntentDescription("Changes one Kessik setting, such as the theme. You confirm first, and you can undo it.")
    static let openAppWhenRun = false

    @Parameter(title: "Setting") var choice: SettingChoiceEntity

    static var parameterSummary: some ParameterSummary { Summary("Change \(\.$choice) in Kessik") }

    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let split = AgentIntentCatalog.split(choice.id),
              let entry = AgentIntentCatalog.currentEntries.first(where: { $0.id == split.setting }),
              AgentIntentCatalog.exposed.contains(entry.safety), entry.safety == .change,
              let setting = AppSetting(entryID: entry.id) else { throw AgentIntentError.unknown }
        guard setting.isValid(split.value) else { throw AgentIntentError.notAllowed }
        let defaults = UserDefaults.standard
        let old = setting.read(defaults)
        if old == split.value {
            return .result(dialog: IntentDialog(resource("\(setting.title) is already \(setting.label(old))")))
        }
        let line = SettingChange(setting: setting, new: split.value).line(old: old)
        try await requestConfirmation(actionName: .set, dialog: IntentDialog(resource(line)))
        let box = SettingSnapshotBox()
        let actions = SettingCardView.makeActions(setting: setting, new: split.value, defaults: defaults,
                                                  shownOld: old, box: box, changed: { _ in }, dismiss: {})
        try await actions.primary.perform()
        if let undo = actions.undo {
            undoManager?.registerUndo(withTarget: box) { _ in
                Task { @MainActor in try? await undo.perform() }
            }
        }
        return .result(dialog: IntentDialog(resource(actions.doneLine)))
    }
}
#endif

// MARK: - Siri phrases

struct KessikShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: OpenPlaceIntent(), phrases: ["Open \(\.$place) in \(.applicationName)"],
                    shortTitle: "Open a place", systemImageName: "arrow.up.forward.app")
    }
}
