import Foundation

@main
struct WorkflowLocalChecks {
    static func main() async throws {
        let prompt = "Summarize the proposed change.\nKeep \"quoted\" words."
        let catalog = Data(#"{"data":[{"id":"trial"}]}"#.utf8)
        let complete = Data(#"{"choices":[{"message":{"role":"assistant","content":" Ready "},"finish_reason":"stop"}]}"#.utf8)
        let result = try await WorkflowLocal.draft(prompt) { request in
            if request.httpMethod == "GET" {
                precondition(request.url?.absoluteString == "http://127.0.0.1:8080/v1/models")
                precondition(request.httpBody == nil)
                return (200, catalog)
            }
            precondition(request.url?.absoluteString == "http://127.0.0.1:8080/v1/chat/completions")
            precondition(request.httpMethod == "POST")
            let body = try JSONSerialization.jsonObject(with: request.httpBody!) as! [String: Any]
            let messages = body["messages"] as! [[String: String]]
            precondition(body["model"] as? String == "trial" && messages.count == 2)
            precondition(messages.last == ["role": "user", "content": prompt])
            return (200, complete)
        }
        precondition(result == "Ready")
        typealias Failure = WorkflowLocal.Failure
        for (input, status, response, expected) in [
            (" ", 0, "", Failure.empty),
            (String(repeating: "x", count: 32769), 0, "", .tooLong),
            (prompt, 307, "", .unavailable),
            (prompt, 503, "", .busy),
            (prompt, 200, "{}", .invalid),
            (prompt, 200, #"{"choices":[{"finish_reason":"length"}]}"#, .incomplete),
            (prompt, 200, #"{"choices":[{"finish_reason":"stop","message":{"role":"assistant","content":"  "}}]}"#, .invalid),
            (prompt, 200, #"{"choices":[{"finish_reason":"stop","message":{"role":"assistant","content":"a","tool_calls":[{}]}}]}"#, .invalid)
        ] {
            do {
                _ = try await WorkflowLocal.draft(input) { req in
                    precondition(status != 0)
                    return req.httpMethod == "GET" ? (200, catalog) : (status, Data(response.utf8))
                }
                preconditionFailure("Accepted unusable output")
            } catch let error as Failure { precondition(error == expected) }
        }
        do {
            _ = try await WorkflowLocal.draft(prompt) { request in
                precondition(request.httpMethod == "GET")
                return (200, Data(#"{"data":[{"id":"a"},{"id":"b"}]}"#.utf8))
            }
            preconditionFailure("Picked an ambiguous model")
        } catch Failure.ambiguous {}
        let cancelled = Task {
            try await WorkflowLocal.draft(prompt) { request in
                precondition(request.httpMethod == "GET")
                withUnsafeCurrentTask { $0?.cancel() }
                return (200, catalog)
            }
        }
        do {
            _ = try await cancelled.value
            preconditionFailure("Ignored cancellation")
        } catch is CancellationError {}
        print("Local draft checks passed.")
        if CommandLine.arguments.contains("--live") {
            let answer = try await WorkflowLocal.ask("Return exactly this word with no punctuation: READY")
            guard answer == "READY" else { throw Failure.invalid }
            print("The local model returned READY.")
        }
    }
}
