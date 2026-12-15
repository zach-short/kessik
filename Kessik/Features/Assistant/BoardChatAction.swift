import SwiftUI

/// A reply can offer navigation. Only the owner and the current project list can name its destination.
struct BoardChatAction {
    let project: String
    let caption: String?

    static func isChoice(_ text: String) -> Bool {
        ["show board rows", "show the board"].contains(text.lowercased())
    }

    static func previous(in messages: [Assistant.Message], names: [String]) -> String? {
        guard let last = messages.last, last.tainted != true, !names.isEmpty else { return nil }
        var previous: String?
        // Stop at a topic boundary. An unrelated turn or an ambiguous name clears the choice.
        let recent = messages.reversed().prefix(8).prefix {
            $0.topicId == last.topicId && $0.tainted != true && $0.card == nil
        }
        for message in recent.reversed() where message.isUser {
            if let read = ProjectReadIntent.resolve(message.text, names: names, previous: previous) {
                previous = read.project.isEmpty ? nil : read.project
            } else {
                previous = ProjectInspection.resolve(message.text, names: names)
            }
        }
        return previous
    }

    static func offer(in messages: [Assistant.Message], names: [String]) -> Self? {
        guard let reply = messages.last, reply.role == "assistant", reply.tainted != true,
              reply.card == nil, reply.cardKind == nil, reply.proposal == nil else { return nil }
        let choice = reply.replies.count == 1 && reply.replies.allSatisfy(isChoice)
        guard choice || reply.replies.isEmpty else { return nil }
        // Older replies instructed the owner to retype the command. Never run the reply as chat text.
        let text = reply.text.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let directive = #"(?:^|[.!?] )(?:you (?:must |can )?)?type [*"'\x{201c}]*(?:show the board|show board rows)\b"#
        let legacy = text.contains("in chat") || text.contains("in the chat")
        let asksToType = legacy && text.range(of: directive, options: .regularExpression) != nil
        guard choice || asksToType else { return nil }
        let project = previous(in: messages, names: names) ?? ""
        return Self(project: project, caption: asksToType ? nil : reply.text)
    }
}

struct BoardOpenButton: View {
    let project: String
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: Theme.Space.m) {
                Image(systemName: "list.number").foregroundStyle(Theme.accent)
                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                    Text(project.isEmpty ? "Choose a project" : "Open board")
                        .font(.appBody.weight(.semibold))
                    Text(verbatim: project.isEmpty ? "See open work" : project)
                        .font(.appFootnote).foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.appFootnote).foregroundStyle(Theme.textSecondary)
            }
            .padding(Theme.Space.m)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .card()
        .accessibilityLabel(project.isEmpty ? "Choose a project" : "Open board for \(project)")
        .accessibilityIdentifier("chat.board.open")
    }
}
