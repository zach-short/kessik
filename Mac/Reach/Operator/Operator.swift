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

    static func say(_ text: String, level: String) throws {
        _ = try call(["op": "say", "level": level, "text": text])
    }

    static func label(_ window: Object) -> String {
        let title = window["title"] as? String ?? ""
        return "\(title) [\(window["id"] ?? "?")]"
    }

    private struct Revision: Error {
        let desktop: Object
        let messages: [String]
    }

    static func messages(_ desktop: Object) throws -> [String] {
        let value = desktop["messages"] ?? desktop["user_messages"]
        guard present(value) else { return [] }
        let list = value as? [Any] ?? [value as Any]
        return try list.map { entry in
            let object = entry as? Object
            guard let text = (entry as? String) ?? (object?["text"] as? String) ?? (object?["message"] as? String),
                  !text.trimmed.isEmpty, text.utf8.count <= 512 else {
                throw End("stopped", "New input could not be read. Nothing changed.")
            }
            return text
        }
    }

    static func checkStable(_ initial: Object, _ received: [String]) throws {
        let next = try call(["op": "observe"])
        for key in ["windows", "permissions", "focus"] {
            if !NSDictionary(dictionary: [key: initial[key] ?? NSNull()]).isEqual(to: [key: next[key] ?? NSNull()]) {
                throw End("stopped", "The desktop changed. Nothing was entered.")
            }
        }
        let updates = try messages(next)
        if !updates.isEmpty && updates != received && !received.suffix(updates.count).elementsEqual(updates) {
            let new = updates.starts(with: received) ? updates : received + updates
            throw Revision(desktop: next, messages: new)
        }
    }

    static func visibleNames(_ object: Object) -> [String] {
        ["title", "name", "project", "label", "path", "cwd"].compactMap { object[$0] as? String }
    }

    static func candidates(_ choices: [Object], _ requests: [String]) -> [Object] {
        for request in requests.reversed() {
            let words = Set(Question(request.key).topic)
            let matching = choices.filter { object in
                let names = visibleNames(object) + ((object["items"] as? [Object]) ?? []).flatMap(visibleNames)
                let labels = Set(names.flatMap(\.terms))
                return !labels.isDisjoint(with: words) ||
                    ((object["id"] as? String).map { words.contains($0.key) } ?? false)
            }
            if !matching.isEmpty { return matching }
        }
        return choices
    }

    static func choose(_ app: Product, in observation: Object, for requests: [String]) throws -> Object {
        let available = (observation["windows"] as? [Object] ?? []).filter {
            guard let label = ($0["app"] as? String)?.key else { return false }
            return label == app.rawValue.key || (app == .terminal && ["iterm", "terminal"].contains(label)) ||
                (app == .browser && label == "google chrome")
        }
        let windows = candidates(available, requests)
        guard let window = windows.first, window["id"] != nil else {
            throw End("blocked", "No designated \(app.rawValue) window.")
        }
        guard windows.count == 1 else {
            throw End("asked", "Which \(app.rawValue) window, " + windows.map(label).joined(separator: " or ") + "?")
        }
        return window
    }

    static func snapshot(_ app: Product, _ desktop: Object, _ requests: [String], _ received: [String]) throws -> Source {
        let window = try choose(app, in: desktop, for: requests)
        let title = label(window)
        let active = window["active_item"] ?? window["active"]
        var item = (active as? Object)?["id"] ?? active
        var packet: Object = ["op": "read", "window": window["id"]!]
        if let items = window["items"] as? [Object], !items.isEmpty {
            let options = candidates(items, requests)
            if options.count == 1 {
                item = options[0]["id"]
            } else if options.count != items.count || item == nil {
                throw End("asked", "Which item in \(title), " + options.map(label).joined(separator: " or ") + "?")
            }
            guard let item, options.contains(where: { ($0["id"] as? NSObject)?.isEqual(item) == true }) else {
                throw End("blocked", "The selected item in \(title) is unavailable.")
            }
        }
        if let item, item is String || item is Int { packet["item"] = item }
        try say("Read \(app.rawValue) / \(title).", level: "intent")
        try checkStable(desktop, received)
        let reply = try call(packet)
        try checkStable(desktop, received)
        if let target = reply["target"] as? Object {
            for key in ["window", "item"] {
                if let expected = packet[key] as? NSObject, let actual = target[key], !expected.isEqual(actual) {
                    throw End("stopped", "The reply came from another item. Nothing changed.")
                }
            }
        }
        let content = reply["content"] as? Object ?? reply
        var lines = [String]()
        var details: [Int: String]?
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
            details = [:]
            for section in sections {
                let heading = lines.count
                append(section["heading"] ?? section["title"])
                let start = lines.count
                append(section["text"] ?? section["body"] ?? section["lines"])
                if start > heading { details?[heading] = lines[start...].joined(separator: "\n") }
            }
        } else if let sections = content["sections"] as? [String: String] {
            details = [:]
            for name in sections.keys.sorted() {
                details?[lines.count] = sections[name]
                append(name)
                append(sections[name])
            }
        } else {
            append(content["sections"])
        }
        guard lines.count <= 2000, lines.allSatisfy({ $0.utf8.count <= 1200 }) else {
            throw End("blocked", "The \(app.rawValue) snapshot is outside the supported size.")
        }
        return Source(app: app, title: title, lines: lines, sectionDetails: details)
    }

    static func evaluate(_ requests: [String], _ desktop: Object, _ received: [String]) throws -> Object {
        var turn = Conversation([Project(name: "Desktop")])
        let windows = (desktop["windows"] as? [Object] ?? []).filter {
            guard let app = ($0["app"] as? String)?.key else { return false }
            return ["iterm2", "iterm", "terminal", "chrome", "google chrome"].contains(app)
        }
        for window in windows {
            let names = visibleNames(window) + ((window["items"] as? [Object]) ?? []).flatMap(visibleNames)
            turn.sourceLabels.formUnion(names.flatMap(\.terms))
            if let id = window["id"] as? String { turn.sourceLabels.insert(id.key) }
        }
        for (index, request) in requests.enumerated() {
            if index > 0 {
                let correction = Question(request.key)
                if !correction.unsafe && !correction.draft && !correction.failure && !correction.guide &&
                    !correction.topic.isEmpty && Set(correction.topic).isSubset(of: turn.sourceLabels) { continue }
            }
            var next = turn
            next.ask(request)
            while let missing = next.missingSource {
                guard turn.project.sources[missing] == nil else {
                    throw End("blocked", "The selected \(missing.rawValue) source is unavailable.")
                }
                turn.projects[0].sources[missing] = try snapshot(missing, desktop, requests, received)
                next = turn
                next.ask(request)
            }
            turn = next
        }
        if let app = turn.show {
            let candidate = try choose(app, in: desktop, for: requests)
            try say("Proposed window: " + label(candidate), level: "preview")
            try checkStable(desktop, received)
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
            try checkStable(desktop, received)
            throw End("blocked", "The preview requires a manual transfer. No text entered.")
        }
        if answer.literal != nil {
            throw End("blocked", "Notes require the standalone Reach app. Nothing was saved.")
        }
        try checkStable(desktop, received)
        return ["op": "finish", "status": "answered", "text": answer.body, "answer": answer.body]
    }

    static func run() throws -> Object {
        let start = try receive()
        guard start["type"] as? String == "start", let request = start["request"] as? String else {
            throw End("blocked", "Expected one request.")
        }
        var desktop = try call(["op": "observe"])
        var received = try messages(desktop)
        for _ in 0..<5 {
            let requests = [request] + received
            if requests.contains(where: { ["stop", "stop recording", "cancel", "never mind", "please stop"].contains($0.terms.joined(separator: " ")) }) {
                throw End("stopped", "Stopped. Nothing changed.")
            }
            guard requests.count <= 8 else { break }
            do { return try evaluate(requests, desktop, received) }
            catch let revision as Revision {
                desktop = revision.desktop
                received = revision.messages
            }
        }
        throw End("stopped", "The request kept changing. Nothing changed.")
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
