import SwiftTerm

enum CursorShape: String, CaseIterable, Identifiable {
    case block, bar, underline

    static let defaultBlink = true

    var id: String { rawValue }

    var label: String {
        switch self {
        case .block: "Block"
        case .bar: "Bar"
        case .underline: "Underline"
        }
    }

    static func style(stored: String, blink: Bool) -> CursorStyle {
        (CursorShape(rawValue: stored) ?? .block).style(blink: blink)
    }

    func style(blink: Bool) -> CursorStyle {
        switch self {
        case .block: blink ? .blinkBlock : .steadyBlock
        case .bar: blink ? .blinkBar : .steadyBar
        case .underline: blink ? .blinkUnderline : .steadyUnderline
        }
    }
}
