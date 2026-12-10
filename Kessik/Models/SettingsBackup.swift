import Foundation
import Security

/// Keeps a copy of the app's settings in the Keychain, so deleting and installing Kessik again does
/// not mean doing the setup again. iOS removes an app's UserDefaults with the app, but keeps its
/// Keychain items, which is also where the login keys and passwords already are. The copy holds the
/// Mac list, the assistant switch and user, the key kind and the other choices. It holds no secret,
/// and it stays on this phone (ThisDeviceOnly), so it never goes to iCloud.
enum SettingsBackup {
    private static let keychain = Keychain(service: "Kessik.backup")
    private static let account = "userDefaults"
    private static var observer: NSObjectProtocol?
    private static var pending: DispatchWorkItem?

    /// Puts the saved settings back when this install has none. Call it before anything reads them.
    static func restoreIfNeeded(_ defaults: UserDefaults = .standard) {
        guard defaults.object(forKey: SavedMacs.listKey) == nil,
              let data = keychain.data(for: account),
              let values = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { return }
        for (key, value) in values { defaults.set(value, forKey: key) }
    }

    /// Writes the copy now, and again a second after each change to the settings.
    static func start(_ defaults: UserDefaults = .standard) {
        save(defaults)
        guard observer == nil else { return }
        observer = NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification,
                                                          object: defaults, queue: .main) { _ in
            pending?.cancel()
            let work = DispatchWorkItem { save(defaults) }
            pending = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: work)
        }
    }

    static func save(_ defaults: UserDefaults = .standard) {
        guard let id = Bundle.main.bundleIdentifier,
              let values = defaults.persistentDomain(forName: id), values[SavedMacs.listKey] != nil,
              let data = try? PropertyListSerialization.data(fromPropertyList: values, format: .binary, options: 0)
        else { return }
        try? keychain.set(data, for: account, accessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly)
    }
}
