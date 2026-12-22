import Foundation

extension TerminalPalette {
    static func available(defaults: UserDefaults = .standard) -> [TerminalPalette] {
        all + CustomPalettes(defaults: defaults).palettes
    }

    static func resolve(host: Host?, global: String, available: [TerminalPalette]) -> TerminalPalette {
        if let id = host?.paletteID, let own = available.first(where: { $0.id == id }) { return own }
        return available.first { $0.id == global } ?? .standard
    }
}
