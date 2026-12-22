import Foundation

struct ExtraKey: Hashable, Identifiable {
    let id: String
    let title: String
    let label: String
    let normal: [UInt8]
    let app: [UInt8]

    func bytes(applicationCursor: Bool) -> [UInt8] {
        applicationCursor ? app : normal
    }

    private static func symbol(_ text: String, _ label: String) -> ExtraKey {
        ExtraKey(id: text, title: text, label: label, normal: Array(text.utf8), app: Array(text.utf8))
    }

    private static func named(_ id: String, _ title: String, _ label: String,
                              _ normal: [UInt8], app: [UInt8]? = nil) -> ExtraKey {
        ExtraKey(id: id, title: title, label: label, normal: normal, app: app ?? normal)
    }

    static let symbols: [ExtraKey] = [
        symbol("|", "Pipe"), symbol("~", "Tilde"), symbol("/", "Slash"), symbol("-", "Hyphen"),
        symbol("`", "Backtick"), symbol("$", "Dollar"), symbol("&", "Ampersand"), symbol("*", "Asterisk"),
        symbol("\\", "Backslash"), symbol("_", "Underscore"), symbol(":", "Colon"), symbol(";", "Semicolon"),
        symbol("\"", "Double quote"), symbol("'", "Single quote"), symbol("<", "Less than"),
        symbol(">", "Greater than"), symbol("{", "Left brace"), symbol("}", "Right brace"),
        symbol("[", "Left bracket"), symbol("]", "Right bracket"), symbol("(", "Left parenthesis"),
        symbol(")", "Right parenthesis"), symbol("=", "Equals"), symbol("+", "Plus"), symbol("#", "Hash"),
        symbol("%", "Percent"), symbol("@", "At"), symbol("!", "Exclamation mark"),
        symbol("?", "Question mark"), symbol("^", "Caret"),
    ]

    static let namedKeys: [ExtraKey] = [
        named("home", "home", "Home", [0x1b, 0x5b, 0x48], app: [0x1b, 0x4f, 0x48]),
        named("end", "end", "End", [0x1b, 0x5b, 0x46], app: [0x1b, 0x4f, 0x46]),
        named("pageUp", "pgup", "Page Up", [0x1b, 0x5b, 0x35, 0x7e]),
        named("pageDown", "pgdn", "Page Down", [0x1b, 0x5b, 0x36, 0x7e]),
        named("delete", "del", "Delete", [0x1b, 0x5b, 0x33, 0x7e]),
    ]

    static let all = symbols + namedKeys

    static func with(id: String) -> ExtraKey? {
        all.first { $0.id == id }
    }
}

enum KeyBarKeys {
    static let defaultsKey = "keyBarKeys"
    static let maxCount = 16
    static let defaultIDs = ["|", "~", "/", "-", "`", "$", "&", "*", "\\"]
    static var defaults: [ExtraKey] { defaultIDs.compactMap(ExtraKey.with(id:)) }

    static func validated(_ ids: [String]) -> [ExtraKey]? {
        var seen = Set<String>()
        let keys = ids
            .filter { seen.insert($0).inserted }
            .compactMap(ExtraKey.with(id:))
            .prefix(maxCount)
        return keys.isEmpty ? nil : Array(keys)
    }

    static func load(from store: UserDefaults = .standard) -> [ExtraKey] {
        guard let ids = store.object(forKey: defaultsKey) as? [String] else { return defaults }
        return validated(ids) ?? defaults
    }

    static func save(_ keys: [ExtraKey], to store: UserDefaults = .standard) {
        guard let valid = validated(keys.map(\.id)) else { return }
        store.set(valid.map(\.id), forKey: defaultsKey)
        NotificationCenter.default.post(name: .keyBarKeysChanged, object: nil)
    }

    static func reset(in store: UserDefaults = .standard) {
        store.removeObject(forKey: defaultsKey)
        NotificationCenter.default.post(name: .keyBarKeysChanged, object: nil)
    }
}

extension Notification.Name {
    static let keyBarKeysChanged = Notification.Name("keyBarKeysChanged")
}
