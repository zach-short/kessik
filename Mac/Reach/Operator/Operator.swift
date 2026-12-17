import Foundation

private typealias Object = [String: Any]

private struct End: Error {
    let status: String
    let text: String
    init(_ status: String, _ text: String) { self.status = status; self.text = text }
}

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
                do {
                    turn.projects[0].sources[missing] = try snapshot(missing, desktop, requests, received)
                } catch let end as End {
                    if let partial = next.partial, end.status != "stopped" {
                        throw End(end.status, partial + " " + end.text)
                    }
                    throw end
                }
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
        if let review = turn.review {
            do {
                if let field = try field(for: review, desktop: desktop, requests: requests) {
                    return try reviewField(field, review, turn.project, desktop, requests, received)
                }
            } catch let end as End {
                guard end.status != "stopped" else { throw end }
                throw End(end.status, end.text + "\nUnsent preview for " + review.destination.rawValue + "\n" + review.text)
            }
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
            let requests = [request] + received.filter { $0.key != DraftReview.confirmation.key }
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
        if result["pending_action"] == nil { result["pending_action"] = "none" }
        try? send(result)
        _ = try? receive()
    }
}

private extension Operator {
    struct Field {
        let window: String
        let item: String
        let identity: String
        let name: String

        func matches(_ target: Object?) -> Bool {
            target?["window"] as? String == window && target?["item"] as? String == item
        }

        func read() throws -> Object {
            let reply = try Operator.call(["op": "read", "window": window, "item": item])
            if let target = reply["target"] as? Object, !matches(target) {
                throw End("stopped", "The draft reply belongs to another field.")
            }
            let content = reply["content"] as? Object ?? reply
            guard let draft = content["draft"] as? String,
                  let sent = (content["sent"] ?? content["sent_messages"]) as? [Any],
                  content["editable"] as? Bool != false, content["read_only"] as? Bool != true else {
                throw End("blocked", "Cannot verify an editable test draft in \(name).")
            }
            return ["draft": draft, "sent": sent]
        }
    }

    static func field(for review: DraftReview, desktop: Object, requests: [String]) throws -> Field? {
        let app = review.destination
        guard app.chat, let windows = desktop["windows"] as? [Object],
              windows.contains(where: { ($0["app"] as? String)?.key == app.rawValue.key }) else { return nil }
        let window = try choose(app, in: desktop, for: requests)
        let active = window["active_item"] ?? window["active"]
        guard let id = window["id"] as? String, !id.isEmpty,
              windows.filter({ $0["id"] as? String == id }).count == 1,
              let identity = window["identity"] as? String, !identity.isEmpty,
              let item = ((active as? Object)?["id"] ?? active) as? String, !item.isEmpty else { return nil }
        if let items = window["items"] as? [Object], !items.isEmpty {
            let options = candidates(items, requests)
            guard options.count == 1, options[0]["id"] as? String == item else {
                throw End("asked", "Select the intended \(app.rawValue) test field in \(label(window)). " +
                          options.map(label).joined(separator: " or ") + "?")
            }
        }
        return Field(window: id, item: item, identity: identity, name: "\(app.rawValue) / \(label(window)) / \(item)")
    }

    static func reviewField(_ field: Field, _ review: DraftReview, _ project: Project, _ desktop: Object,
                            _ requests: [String], _ received: [String]) throws -> Object {
        try checkStable(desktop, received)
        let before = try field.read()
        try checkStable(desktop, received)
        let focused = (desktop["focus"] as? Object)?["window"] ?? desktop["focus"]
        let empty = before["draft"] as? String == ""
        let ready = focused as? String == field.window && empty
        let instruction = ready ? "Confirm with \"\(DraftReview.confirmation)\" to place this unsent draft." :
            (empty ? "This field lacks focus. Entry is disabled." : "Existing draft preserved. Entry is disabled.")
        try say("Preview for \(field.name)\n\(review.text)\n\(instruction)", level: "preview")
        let confirmed: [String]
        do {
            try checkStable(desktop, received)
            if !ready { throw End("blocked", instruction) }
            throw End("asked", "Place the reviewed draft in \(field.name)? No text entered.")
        } catch let revision as Revision {
            let changes = revision.messages.dropFirst(received.count)
            guard changes.count == 1, changes.first?.key == DraftReview.confirmation.key else { throw revision }
            guard ready else { throw End("blocked", instruction) }
            confirmed = revision.messages
        }
        for app in [Product.terminal, .browser] {
            guard let source = project.sources[app] else { continue }
            let current = try snapshot(app, desktop, requests, confirmed)
            guard source.title == current.title, source.lines == current.lines,
                  source.sectionDetails == current.sectionDetails else {
                throw End("stopped", "The evidence changed. Review it again. No text entered.")
            }
        }
        try say("Place the reviewed text in \(field.name). No submission.", level: "intent")
        try checkStable(desktop, confirmed)
        guard NSDictionary(dictionary: before).isEqual(to: try field.read()) else {
            throw End("stopped", "The test draft changed. No text entered.")
        }
        try checkStable(desktop, confirmed)
        return try place(field, review.text, before, desktop, confirmed)
    }

    static func place(_ field: Field, _ text: String, _ before: Object, _ desktop: Object,
                      _ confirmed: [String]) throws -> Object {
        guard let originalSent = before["sent"] as? [Any] else {
            throw End("blocked", "The sent list is unavailable.")
        }
        var handle: Any?
        do {
            try send(["op": "act", "kind": "type_text", "args": ["text": text, "expect_identity": field.identity]])
            var receipt = try receive()
            handle = receipt["handle"]
            for _ in 0..<8 {
                guard receipt["ok"] as? Bool == true, !present(receipt["error"]),
                      !present(receipt["stop_requested"]), !present(receipt["user_activity"]),
                      field.matches(receipt["target"] as? Object) else {
                    throw End("stopped", "Unverified action.")
                }
                let status = (receipt["status"] as? String)?.key ?? ""
                if !["pending", "typing", "in_progress", "running"].contains(status) {
                    guard ["done", "completed", "landed", "ok", "success"].contains(status) else {
                        throw End("stopped", "Unverified action.")
                    }
                    handle = nil
                    try checkStable(desktop, confirmed)
                    let after = try field.read()
                    try checkStable(desktop, confirmed)
                    guard NSDictionary(dictionary: after).isEqual(to: ["draft": text, "sent": originalSent]) else {
                        throw End("blocked", "The draft does not match.")
                    }
                    return ["op": "finish", "status": "done", "pending_action": "landed",
                            "text": "Verified the unsent draft in \(field.name).", "answer": text]
                }
                guard let pending = handle else { throw End("stopped", "Unknown action.") }
                try checkStable(desktop, confirmed)
                try send(["op": "act", "kind": "poll", "args": ["handle": pending]])
                receipt = try receive()
            }
        } catch {}
        if let handle {
            try send(["op": "act", "kind": "cancel", "args": ["handle": handle]])
            let receipt = try receive()
            if receipt["ok"] as? Bool == true && receipt["status"] as? String == "cancelled" {
                return ["op": "finish", "status": "stopped", "pending_action": "cancelled",
                        "text": "Cancelled pending entry. Check \(field.name) for partial text."]
            }
        }
        throw End("stopped", "Entry could not be verified. Inspect \(field.name) for partial text. No retry.")
    }
}
