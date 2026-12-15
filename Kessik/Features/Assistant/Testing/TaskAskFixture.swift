#if DEBUG && targetEnvironment(simulator) && KESSIK_HOME
import Foundation

/// A disposable mini for the jobsList fixture. Accept only the real encoded task request.
@MainActor
final class TaskAskFixture {
    static let active: TaskAskFixture? = UITestMode.isOn ? TaskAskFixture() : nil
    private var history = [
        4: [["request_id": UUID().uuidString, "question": "Do I need to help?",
             "answer": "Task 4 needs your input."]]
    ]
    private var loseReply = ProcessInfo.processInfo.arguments.contains("-KessikAskLostReply")
    private enum Failure: Error { case lostReply, invalidRequest }

    func output(for line: String) async throws -> String {
        let words = line.components(separatedBy: " ")
        guard words.count == 2, words[0] == "task-ask" else { throw Failure.invalidRequest }
        let body = words[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        let padding = String(repeating: "=", count: (4 - body.utf8.count % 4) % 4)
        guard let bytes = Data(base64Encoded: body + padding),
              let request = try JSONSerialization.jsonObject(with: bytes) as? [String: Any],
              let job = request["job"] as? Int, (1...4).contains(job),
              let repo = request["repo"] as? String, repo == (job == 3 ? "sample-site" : "sample-app")
        else { throw Failure.invalidRequest }

        var turns = history[job] ?? []
        if request.count != 2 {
            guard request.count == 4, let question = request["question"] as? String, !question.isEmpty,
                  let id = request["request_id"] as? String, UUID(uuidString: id) != nil
            else { throw Failure.invalidRequest }
            if let previous = turns.first(where: { $0["request_id"] == id }) {
                guard previous["question"] == question else { throw Failure.invalidRequest }
            } else {
                let answer = turns.isEmpty ? "Task \(job) is in progress." : "Task \(job) now needs a decision."
                turns.append(["request_id": id, "question": question, "answer": answer])
                history[job] = turns
                // The server saved the turn, but the first response never reached the phone.
                if loseReply {
                    loseReply = false
                    throw Failure.lostReply
                }
            }
        }
        let response: [String: Any] = ["ok": true, "job": job, "repo": repo, "turns": Array(turns.suffix(20))]
        return String(decoding: try JSONSerialization.data(withJSONObject: response), as: UTF8.self)
    }
}
#endif
