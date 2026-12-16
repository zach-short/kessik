import Foundation

private typealias Object = [String: Any]

private struct End: Error {
    let status: String
    let text: String
    init(_ status: String, _ text: String) { self.status = status; self.text = text }
}

// Only the wire format lives here. The product decides which snapshot it needs,
// what to search for, whether to ask, and what a local preview contains.
@main
private enum Operator {
    static func receive() throws -> Object {
        guard let line = readLine(), line.utf8.count <= 2_000_000,
              let json = try JSONSerialization.jsonObject(with: Data(line.utf8)) as? Object else {
            throw End("blocked", "Missing or invalid desktop reply.")
        }
        return json
    }

    static func send(_ packet: Object) throws {
        var data = try JSONSerialization.data(withJSONObject: packet)
        data.append(10)
        FileHandle.standardOutput.write(data)
    }

    static func present(_ value: Any?) -> Bool {
        switch value {
        case nil, is NSNull: return false
        case let flag as Bool: return flag
        case let text as String: return !["", "none", "idle", "false"].contains(text.key)
        case let array as [Any]: return !array.isEmpty
        case let dict as Object: return !dict.isEmpty
        default: return true
        }
    }

    static func call(_ packet: Object) throws -> Object {
        try send(packet)
        let result = try receive()
        if present(result["stop_requested"]) || present(result["user_activity"]) {
            throw End("stopped", "Stopped. No desktop changes or pending input.")
        }
        if result["ok"] as? Bool == false || present(result["error"]) {
            throw End("blocked", "The desktop declined the request. Nothing changed.")
        }
        if let permissions = result["permissions"] as? Object,
           permissions.values.contains(where: { ($0 as? Bool) == false }) {
            throw End("stopped", "A permission is unavailable. Nothing changed.")
        }
        if present(result["overlays"]) {
            throw End("blocked", "A window is covered. Nothing changed.")
        }
        return result
    }

    static func observe() throws -> Object {
        let reply = try call(["op": "observe"])
        if present(reply["messages"]) || present(reply["user_messages"]) {
            throw End("stopped", "New input arrived. No desktop changes. Please restate the request.")
        }
        return reply
    }

    static func say(_ text: String, level: String) throws {
        _ = try call(["op": "say", "level": level, "text": text])
    }

    static func label(_ window: Object) -> String {
        let title = window["title"] as? String ?? ""
        return "\(title) [\(window["id"] ?? "?")]"
    }

    static func choose(_ app: Product, in observation: Object) throws -> Object {
        let windows = (observation["windows"] as? [Object] ?? []).filter {
            ($0["app"] as? String)?.key == app.rawValue.key
        }
        guard let window = windows.first, window["id"] != nil else {
            throw End("blocked", "No designated \(app.rawValue) window.")
        }
        guard windows.count == 1 else {
            throw End("asked", "Which \(app.rawValue) window, " + windows.map(label).joined(separator: " or ") + "?")
        }
        return window
    }

    static func checkStable(_ initial: Object) throws {
        let next = try observe()
        for key in ["windows", "permissions", "focus"] {
            if !NSDictionary(dictionary: [key: initial[key] ?? NSNull()]).isEqual(to: [key: next[key] ?? NSNull()]) {
                throw End("stopped", "The desktop changed. Nothing was entered.")
            }
        }
    }

    static func snapshot(_ app: Product, _ desktop: Object) throws -> Source {
        let window = try choose(app, in: desktop)
        let title = label(window)
        let active = window["active_item"] ?? window["active"]
        let item = (active as? Object)?["id"] ?? active
        var packet: Object = ["op": "read", "window": window["id"]!]
        if let item, item is String || item is Int { packet["item"] = item }
        else if let items = window["items"] as? [Object], items.count > 1 {
            throw End("asked", "Which item in \(title), " + items.map(label).joined(separator: " or ") + "?")
        }
        try say("Read the selected item in \(app.rawValue) / \(title).", level: "intent")
        try checkStable(desktop)
        let reply = try call(packet)
        try checkStable(desktop)
        let content = reply["content"] as? Object ?? reply
        var lines = [String]()
        func append(_ value: Any?) {
            if let text = value as? String {
                lines += text.split(whereSeparator: \.isNewline).map(String.init)
            } else if let texts = value as? [String] {
                for text in texts { append(text) }
            }
        }
        if app == .terminal {
            append(content["output"])
        } else if let sections = content["sections"] as? [Object] {
            for section in sections {
                append(section["heading"] ?? section["title"])
                append(section["text"] ?? section["body"])
            }
        } else {
            append(content["sections"])
        }
        guard !lines.isEmpty, lines.count <= 2000, lines.allSatisfy({ $0.utf8.count <= 1200 }) else {
            throw End("blocked", "The selected snapshot is missing or outside the supported size.")
        }
        return Source(app: app, title: title, lines: lines)
    }

    static func run() throws -> Object {
        let start = try receive()
        guard start["type"] as? String == "start", let request = start["request"] as? String else {
            throw End("blocked", "Expected one request.")
        }
        let desktop = try observe()
        var project = Project(name: "Desktop")
        var turn = Conversation([project])
        // Replay the same turn after supplying a missing source, as in the desktop import flow.
        for _ in 0...2 {
            turn = Conversation([project])
            turn.ask(request)
            guard let missing = [Product.terminal, .browser].first(where: {
                project.sources[$0] == nil && turn.status.hasSuffix("\($0.rawValue) snapshot.")
            }) else { break }
            project.sources[missing] = try snapshot(missing, desktop)
        }
        if let app = turn.show {
            let candidate = try choose(app, in: desktop)
            try say("Proposed window: " + label(candidate), level: "preview")
            try checkStable(desktop)
            throw End("asked", "Raise \(label(candidate)) in \(app.rawValue)? No window changed.")
        }
        if !turn.choices.isEmpty {
            throw End("asked", turn.status + " " + turn.choices.joined(separator: " or "))
        }
        guard let answer = turn.answer else {
            if turn.status.hasPrefix("Stopped.") { throw End("stopped", turn.status) }
            throw End("blocked", turn.status)
        }
        if let destination = answer.destination {
            try say("Local preview for \(destination)\n" + answer.body, level: "preview")
            try checkStable(desktop)
            throw End("blocked", "The preview requires a manual transfer. No text entered.")
        }
        try checkStable(desktop)
        return ["op": "finish", "status": "answered", "text": answer.body, "answer": answer.body]
    }

    static func main() {
        var result: Object
        do { result = try run() }
        catch let end as End { result = ["op": "finish", "status": end.status, "text": end.text] }
        catch { result = ["op": "finish", "status": "blocked", "text": "Invalid desktop response."] }
        result["pending_action"] = "none"
        try? send(result)
        _ = try? receive()
    }
}
