import AppKit

// AX handles are immutable references. Only the worker performs blocking AX reads.
struct SelectionAnchor: @unchecked Sendable, Equatable {
    let pid: pid_t
    let window: AXUIElement
    let control: AXUIElement
    let title: String
    let range: CFRange

    static func == (a: Self, b: Self) -> Bool {
        a.pid == b.pid && CFEqual(a.window, b.window) && CFEqual(a.control, b.control) &&
        a.title.utf8.elementsEqual(b.title.utf8) && a.range.location == b.range.location &&
        a.range.length == b.range.length
    }

    func sample(matching prior: SelectedText?, read: () -> String?) -> SelectedText? {
        guard !Task.isCancelled, prior == nil || self == prior?.anchor,
              let text = read(), !Task.isCancelled, text.utf16.count == range.length,
              !text.trimmed.isEmpty, text.utf8.count <= 48000,
              prior.map({ $0.text.utf8.elementsEqual(text.utf8) }) ?? true else { return nil }
        return SelectedText(anchor: self, text: text)
    }
}

struct SelectedText: Sendable {
    let anchor: SelectionAnchor
    let text: String

    static func allowed(_ app: Product, role: String, subrole: String?) -> Bool {
        guard subrole == nil || subrole == "AXUnknown" else { return false }
        return (app == .terminal && role == "AXTextArea") || (app == .browser && role == "AXStaticText")
    }

    static func capture(_ pid: pid_t, _ app: Product, matching prior: Self?) -> Self? {
        func read(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
            guard !Task.isCancelled, AXIsProcessTrusted(), AXUIElementSetMessagingTimeout(element, 0.10) == .success else { return nil }
            var value: CFTypeRef?
            guard !Task.isCancelled, AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success else { return nil }
            return value
        }
        func element(_ parent: AXUIElement, _ key: String) -> AXUIElement? {
            guard let raw = read(parent, key), CFGetTypeID(raw) == AXUIElementGetTypeID() else { return nil }
            let item = raw as! AXUIElement
            var owner: pid_t = 0
            guard !Task.isCancelled, AXUIElementGetPid(item, &owner) == .success, owner == pid else { return nil }
            return item
        }
        let owner = AXUIElementCreateApplication(pid)
        var range = CFRange()
        guard let window = element(owner, kAXFocusedWindowAttribute),
              let title = read(window, kAXTitleAttribute) as? String, !title.isEmpty,
              let control = element(owner, kAXFocusedUIElementAttribute),
              let parent = element(control, kAXWindowAttribute), CFEqual(window, parent),
              let role = read(control, kAXRoleAttribute) as? String,
              allowed(app, role: role, subrole: read(control, kAXSubroleAttribute) as? String),
              let raw = read(control, kAXSelectedTextRangeAttribute), CFGetTypeID(raw) == AXValueGetTypeID(),
              AXValueGetValue(raw as! AXValue, .cfRange, &range),
              range.location >= 0, (1...16000).contains(range.length) else { return nil }
        let anchor = SelectionAnchor(pid: pid, window: window, control: control, title: title, range: range)
        let sample = anchor.sample(matching: prior) {
            read(control, kAXSelectedTextAttribute) as? String
        }
        guard let sample, let current = element(owner, kAXFocusedUIElementAttribute), CFEqual(current, control),
              let front = element(owner, kAXFocusedWindowAttribute), CFEqual(front, window),
              AXIsProcessTrusted() else { return nil }
        return sample
    }
}

@MainActor
struct SelectionReview {
    let id = UUID()
    let owner: NSRunningApplication
    let app: Product
    let sample: SelectedText
    let question: String?
}
