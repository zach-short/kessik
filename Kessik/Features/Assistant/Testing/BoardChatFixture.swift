#if DEBUG && targetEnvironment(simulator) && KESSIK_HOME
import Foundation

/// The app resolves the request. This fixture supplies only project names, past messages and board data.
@MainActor
enum BoardChatFixture: String {
    case request, legacy

    static var active: Self? {
        let args = ProcessInfo.processInfo.arguments
        guard UITestMode.isOn, UITestMode.fixtureName == "emptyChat",
              let index = args.firstIndex(of: "-KessikBoardChat"), args.indices.contains(index + 1)
        else { return nil }
        return Self(rawValue: args[index + 1])
    }

    var repos: [String] { ["atlas", "kessik", "kitchen"] }

    var messages: [Assistant.Message] {
        guard self == .legacy else { return [] }
        return [
            Assistant.Message(id: 1, role: "user", text: "Can I see the open work in kessik?",
                              createdAt: "2026-01-15T09:00:00+00:00", tainted: false, topicId: 1),
            Assistant.Message(id: 2, role: "assistant", text: "Type Show the board in Chat and choose kessik.",
                              createdAt: "2026-01-15T09:00:01+00:00", tainted: false, topicId: 1),
        ]
    }

    func board(for request: BoardRequest) -> BoardRequest.Board? {
        guard repos.contains(request.project), request.number == nil || request.number == 17 else { return nil }
        let title = request.project == "kessik" ? "Keep unsent questions after a disconnect" : "Sort the inventory list"
        return request.decode("""
        {"source":"PASSOFF.md","rows":[
            {"id":17,"title":"\(title)","status":"OPEN","model":"Default","lane":"A","waits":"-",
             "files":"Chat.swift","tier":"Default","stamp":"\(String(repeating: "b", count: 64))"}
        ]}
        """)
    }
}
#endif
