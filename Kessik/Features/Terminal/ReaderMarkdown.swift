import SwiftUI

/// Claude's reply cut into the few shapes the reader draws: paragraphs, headings, list items and
/// code. Bold, italic, links and inline code inside a line go through `AttributedString`.
enum ReaderMarkdown {
    enum Piece: Equatable {
        case paragraph(String)
        case heading(String)
        /// `marker` is "•" or a number such as "2.". `depth` counts indent steps.
        case item(marker: String, text: String, depth: Int)
        /// A fenced block, or a table, which needs its columns kept in line.
        case code(String)
    }

    private static let numbered = #/^(\d{1,3})[.)]\s+(.*)$/#

    static func pieces(_ text: String) -> [Piece] {
        var pieces: [Piece] = []
        var paragraph: [String] = []
        var code: [String]?
        var table: [String] = []

        func flush() {
            if !paragraph.isEmpty { pieces.append(.paragraph(paragraph.joined(separator: "\n"))) }
            if !table.isEmpty { pieces.append(.code(table.joined(separator: "\n"))) }
            paragraph = []
            table = []
        }

        for raw in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = String(raw)
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") {
                if let open = code {
                    pieces.append(.code(open.joined(separator: "\n")))
                    code = nil
                } else {
                    flush()
                    code = []
                }
                continue
            }
            if code != nil {
                code?.append(line)
                continue
            }
            if trimmed.hasPrefix("|") {
                if !paragraph.isEmpty { flush() }
                table.append(trimmed)
                continue
            }
            if !table.isEmpty { flush() }
            let depth = line.prefix { $0 == " " }.count / 2
            if trimmed.isEmpty {
                flush()
            } else if trimmed.hasPrefix("#") {
                flush()
                pieces.append(.heading(trimmed.drop { $0 == "#" }.trimmingCharacters(in: .whitespaces)))
            } else if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
                flush()
                pieces.append(.item(marker: "•", text: String(trimmed.dropFirst(2)), depth: depth))
            } else if let match = trimmed.wholeMatch(of: numbered) {
                flush()
                pieces.append(.item(marker: "\(match.1).", text: String(match.2), depth: depth))
            } else if case .item(let marker, let text, let itemDepth)? = pieces.last, paragraph.isEmpty, line.hasPrefix("  ") {
                // An indented line right under a list item continues that item.
                pieces[pieces.count - 1] = .item(marker: marker, text: text + " " + trimmed, depth: itemDepth)
            } else {
                paragraph.append(trimmed)
            }
        }
        // A fence that never closes is a reply still being written.
        if let code { pieces.append(.code(code.joined(separator: "\n"))) }
        flush()
        return pieces
    }

    /// Text that is not valid markdown shows as it is.
    static func inline(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
    }
}

/// One reply of Claude's in the app font, with selectable text.
struct ReaderReply: View {
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            ForEach(Array(ReaderMarkdown.pieces(text).enumerated()), id: \.offset) { _, piece in
                view(for: piece)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .textSelection(.enabled)
    }

    @ViewBuilder
    private func view(for piece: ReaderMarkdown.Piece) -> some View {
        switch piece {
        case .paragraph(let text):
            Text(ReaderMarkdown.inline(text))
                .font(.appBody)
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        case .heading(let text):
            Text(ReaderMarkdown.inline(text))
                .font(.appHeadline)
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
        case .item(let marker, let text, let depth):
            HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
                Text(marker)
                    .font(.appBody.monospacedDigit())
                    .foregroundStyle(Theme.textSecondary)
                Text(ReaderMarkdown.inline(text))
                    .font(.appBody)
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, CGFloat(min(depth, 3)) * Theme.Space.l)
        case .code(let text):
            ReaderCode(text: text)
        }
    }
}

/// Mono text that keeps its lines. It scrolls sideways, so a long line does not wrap into noise.
struct ReaderCode: View {
    let text: String

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            Text(verbatim: text)
                .font(Theme.mono)
                .foregroundStyle(Theme.textPrimary)
                .padding(Theme.Space.m)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}
