import Foundation

/// A numbered choice menu that Claude Code shows at the bottom of the screen, such as a permission
/// prompt or a question with options, read from the screen text:
///
///     ❯ 1. Yes
///       2. Yes, and always allow access to …
///       3. No
///
///     Esc to cancel · Tab to amend
///
/// Only numbered menus count. The digit picks that option at once, wherever the `❯` is. A menu
/// without numbers, such as the folder trust prompt, needs arrow keys, and a label that wraps
/// onto two lines would look like two options there.
struct ClaudeMenu: Equatable {
    struct Option: Identifiable, Equatable {
        let number: Int
        let label: String
        var id: Int { number }
    }

    let options: [Option]
    let cursor: Int
    let question: String?

    /// Keys that choose `option`. Claude Code takes the digits 1 to 9; past 9 the arrow keys move
    /// to it and Return chooses it.
    func keys(for option: Option) -> [UInt8] {
        if option.number <= 9 {
            return Array(String(option.number).utf8)
        }
        let delta = option.number - cursor
        let arrow: [UInt8] = delta < 0 ? [0x1b, 0x5b, 0x41] : [0x1b, 0x5b, 0x42]
        return Array([[UInt8]](repeating: arrow, count: abs(delta)).joined()) + [0x0d]
    }
}

extension ClaudeMenu {
    /// Every menu in Claude Code 2.1 ends with a hint such as "Enter to select · ↑/↓ to navigate ·
    /// Esc to cancel". The input box also starts with `❯`, so a typed numbered list would look like
    /// a menu without this check. Newer versions write the hint in lower case ("tab to amend · esc
    /// to cancel", item 122), so case does not count, and "esc to interrupt", which shows while
    /// Claude works, is not a menu hint.
    private static func isHint(_ line: String) -> Bool {
        let line = line.lowercased()
        if line.contains("enter to") { return true }
        return line.contains("esc to") && !line.contains("esc to interrupt")
    }
    private static let maxGap = 4

    init?(screen: [String]) {
        guard let row = screen.lastIndex(where: { Self.unboxed($0).first == "❯" }),
              let marked = Self.option(in: screen[row]), marked.marked,
              screen[(row + 1)...].contains(where: Self.isHint)
        else { return nil }

        var options = [Option(number: marked.number, label: marked.label)]
        var gap = 0
        var index = row - 1
        while let first = options.first, first.number > 1, index >= 0, gap <= Self.maxGap {
            if let found = Self.option(in: screen[index]) {
                guard found.number == first.number - 1 else { return nil }
                options.insert(Option(number: found.number, label: found.label), at: 0)
                gap = 0
            } else {
                gap += 1
            }
            index -= 1
        }
        guard options.first?.number == 1 else { return nil }
        gap = 0
        index = row + 1
        while let last = options.last, index < screen.count, gap <= Self.maxGap,
              !Self.isHint(screen[index]) {
            if let found = Self.option(in: screen[index]) {
                guard found.number == last.number + 1 else { break }
                options.append(Option(number: found.number, label: found.label))
                gap = 0
            } else {
                gap += 1
            }
            index += 1
        }
        guard options.count >= 2 else { return nil }
        self.options = options
        self.cursor = marked.number
        var first = row
        while first >= 0, Self.option(in: screen[first])?.number != 1 { first -= 1 }
        self.question = Self.question(above: first, in: screen)
    }

    private static let optionPattern = #/^\s*(?<marker>❯\s*)?(?<number>\d{1,2})\.\s+(?<label>\S.*?)\s*$/#

    private static func option(in line: String) -> (marked: Bool, number: Int, label: String)? {
        guard let match = unboxed(line).wholeMatch(of: optionPattern), let number = Int(match.number) else { return nil }
        return (match.marker != nil, number, String(match.label))
    }

    private static func question(above first: Int, in screen: [String]) -> String? {
        var lines: [String] = []
        var index = first - 1
        while index >= 0, lines.count < 4 {
            let line = unboxed(screen[index])
            guard !line.isEmpty, !line.allSatisfy({ "─━═╌-".contains($0) }) else { break }
            lines.insert(line, at: 0)
            index -= 1
        }
        return lines.isEmpty ? nil : lines.joined(separator: " ")
    }

    private static func unboxed(_ line: String) -> String {
        line.trimmingCharacters(in: CharacterSet(charactersIn: "│ "))
    }
}


enum ClaudeSetup {
    static let title = "Teach auto mode about your environment?"

    static func visible(_ lines: [String]) -> Bool {
        let rows = lines.suffix(30).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard let first = rows.lastIndex(of: title),
              let footer = rows.lastIndex(where: {
                  $0.lowercased().contains("space to toggle") && $0.lowercased().contains("esc to cancel")
              }), first < footer, rows.count - footer <= 2 else { return false }
        let body = rows[first..<footer]
        return body.contains { $0.contains("Also scan shell history") }
            && body.contains { $0.contains("Also scan your other repos") }
            && body.contains { $0.hasPrefix("❯") }
            && body.contains { $0.hasSuffix("Continue") }
    }
}
