// Accessibility helper executable for Reach's MacAX backend.
// Speaks JSON lines over stdin/stdout. Checks AXIsProcessTrusted() before every
// AX operation and never triggers a system permission prompt.
import AppKit
import ApplicationServices
import Foundation

typealias Object = [String: Any]

private let permissionMessage =
    "Accessibility permission needed. Grant Accessibility access in System Settings > Privacy & Security > Accessibility."

private func emit(_ packet: Object) {
    var data = (try? JSONSerialization.data(withJSONObject: packet)) ?? Data("{}".utf8)
    data.append(10)
    FileHandle.standardOutput.write(data)
    fflush(stdout)
}

// MARK: - AX attribute helpers

private func axCopy(_ el: AXUIElement, _ attr: String) -> CFTypeRef? {
    var value: CFTypeRef?
    let err = AXUIElementCopyAttributeValue(el, attr as CFString, &value)
    return err == .success ? value : nil
}

private func axString(_ el: AXUIElement, _ attr: String) -> String? {
    guard let ref = axCopy(el, attr) else { return nil }
    if let s = ref as? String { return s }
    if let n = ref as? NSNumber { return n.stringValue }
    return nil
}

private func axBool(_ el: AXUIElement, _ attr: String) -> Bool? {
    guard let ref = axCopy(el, attr) else { return nil }
    if let b = ref as? Bool { return b }
    if let n = ref as? NSNumber { return n.boolValue }
    return nil
}

private func axActions(_ el: AXUIElement) -> [String] {
    var names: CFArray?
    guard AXUIElementCopyActionNames(el, &names) == .success,
          let list = names as? [String] else { return [] }
    return list
}

private func axSettable(_ el: AXUIElement, _ attr: String) -> Bool {
    var settable: DarwinBoolean = false
    guard AXUIElementIsAttributeSettable(el, attr as CFString, &settable) == .success else {
        return false
    }
    return settable.boolValue
}

private func axFrame(_ el: AXUIElement) -> Object? {
    if let frameRef = axCopy(el, "AXFrame"), CFGetTypeID(frameRef) == AXValueGetTypeID() {
        let axVal = frameRef as! AXValue
        var rect = CGRect.zero
        if AXValueGetType(axVal) == .cgRect, AXValueGetValue(axVal, .cgRect, &rect) {
            return ["x": Double(rect.origin.x), "y": Double(rect.origin.y),
                    "w": Double(rect.size.width), "h": Double(rect.size.height)]
        }
    }
    guard let posRef = axCopy(el, kAXPositionAttribute),
          let sizeRef = axCopy(el, kAXSizeAttribute),
          CFGetTypeID(posRef) == AXValueGetTypeID(),
          CFGetTypeID(sizeRef) == AXValueGetTypeID() else { return nil }
    let posVal = posRef as! AXValue
    let sizeVal = sizeRef as! AXValue
    var pt = CGPoint.zero
    var sz = CGSize.zero
    guard AXValueGetType(posVal) == .cgPoint, AXValueGetValue(posVal, .cgPoint, &pt),
          AXValueGetType(sizeVal) == .cgSize, AXValueGetValue(sizeVal, .cgSize, &sz) else { return nil }
    return ["x": Double(pt.x), "y": Double(pt.y), "w": Double(sz.width), "h": Double(sz.height)]
}

private func axScalarValue(_ el: AXUIElement, isSecure: Bool) -> Any? {
    if isSecure { return nil }
    guard let ref = axCopy(el, kAXValueAttribute) else { return nil }
    if let s = ref as? String {
        return s.count > 500 ? String(s.prefix(500)) : s
    }
    if let b = ref as? Bool { return b }
    if let n = ref as? NSNumber { return n }
    return nil
}

private func axChildren(_ el: AXUIElement) -> [AXUIElement] {
    if let visible = axCopy(el, kAXVisibleChildrenAttribute) as? [AXUIElement], !visible.isEmpty {
        return visible
    }
    return (axCopy(el, kAXChildrenAttribute) as? [AXUIElement]) ?? []
}

private func axTitleUIText(_ el: AXUIElement) -> String? {
    guard let ref = axCopy(el, kAXTitleUIElementAttribute),
          CFGetTypeID(ref) == AXUIElementGetTypeID() else { return nil }
    let titleEl = ref as! AXUIElement
    if let s = axString(titleEl, kAXValueAttribute), !s.isEmpty { return s }
    if let s = axString(titleEl, kAXTitleAttribute), !s.isEmpty { return s }
    return nil
}

private func axElementLabel(_ el: AXUIElement) -> String {
    for attr in [kAXTitleAttribute, kAXDescriptionAttribute, kAXPlaceholderValueAttribute, kAXHelpAttribute] {
        if let s = axString(el, attr)?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty {
            return String(s.prefix(120))
        }
    }
    if let t = axTitleUIText(el)?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty {
        return String(t.prefix(120))
    }
    return axString(el, kAXRoleAttribute) ?? "element"
}

private func axSignature(_ el: AXUIElement) -> String {
    let role = axString(el, kAXRoleAttribute) ?? ""
    let sub = axString(el, kAXSubroleAttribute) ?? ""
    let label = axElementLabel(el)
    if let f = axFrame(el) {
        let x = Int((f["x"] as? Double ?? 0).rounded())
        let y = Int((f["y"] as? Double ?? 0).rounded())
        let w = Int((f["w"] as? Double ?? 0).rounded())
        let h = Int((f["h"] as? Double ?? 0).rounded())
        return "\(role)|\(sub)|\(label)|\(x),\(y),\(w),\(h)"
    }
    return "\(role)|\(sub)|\(label)"
}

private func axValueString(_ el: AXUIElement) -> String {
    let sub = axString(el, kAXSubroleAttribute) ?? ""
    if sub == "AXSecureTextField" { return "" }
    guard let v = axScalarValue(el, isSecure: false) else { return "" }
    return "\(v)"
}

// MARK: - Key code mapping for keyboard input

private let keyCodes: [String: CGKeyCode] = [
    "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9,
    "b": 11, "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17,
    "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23, "=": 24, "9": 25, "7": 26,
    "-": 27, "8": 28, "0": 29, "]": 30, "o": 31, "u": 32, "[": 33, "i": 34, "p": 35,
    "return": 36, "enter": 36, "l": 37, "j": 38, "'": 39, "k": 40, ";": 41, "\\": 42,
    ",": 43, "/": 44, "n": 45, "m": 46, ".": 47,
    "tab": 48, "space": 49, "`": 50,
    "delete": 51, "backspace": 51, "escape": 53, "esc": 53,
    "f1": 122, "f2": 120, "f3": 99, "f4": 118, "f5": 96, "f6": 97,
    "f7": 98, "f8": 100, "f9": 101, "f10": 109, "f11": 103, "f12": 111,
    "home": 115, "pageup": 116, "forwarddelete": 117, "end": 119, "pagedown": 121,
    "left": 123, "right": 124, "down": 125, "up": 126
]

private func parseKeyCombo(_ spec: String) -> (CGKeyCode, CGEventFlags)? {
    let parts = spec.lowercased().split(separator: "+").map { String($0).trimmingCharacters(in: .whitespaces) }
    guard let keyPart = parts.last, let code = keyCodes[keyPart] else { return nil }
    var flags: CGEventFlags = []
    for mod in parts.dropLast() {
        switch mod {
        case "cmd", "command", "meta": flags.insert(.maskCommand)
        case "shift": flags.insert(.maskShift)
        case "alt", "opt", "option": flags.insert(.maskAlternate)
        case "ctrl", "control": flags.insert(.maskControl)
        default: break
        }
    }
    return (code, flags)
}

private func postKeyCombo(_ spec: String, to pid: pid_t) -> Bool {
    guard let (code, flags) = parseKeyCombo(spec),
          let down = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true),
          let up = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: false) else {
        return false
    }
    down.flags = flags
    up.flags = flags
    down.postToPid(pid)
    up.postToPid(pid)
    return true
}

private func postUnicodeText(_ text: String, to pid: pid_t) -> Bool {
    let units = Array(text.utf16)
    guard !units.isEmpty else { return true }
    // Post in small chunks so CGEvent unicode buffer limits are never exceeded.
    let chunkSize = 16
    var offset = 0
    while offset < units.count {
        let end = min(offset + chunkSize, units.count)
        let slice = Array(units[offset..<end])
        guard let down = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true),
              let up = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: false) else {
            return false
        }
        slice.withUnsafeBufferPointer { buf in
            if let base = buf.baseAddress {
                down.keyboardSetUnicodeString(stringLength: buf.count, unicodeString: base)
                up.keyboardSetUnicodeString(stringLength: buf.count, unicodeString: base)
            }
        }
        down.postToPid(pid)
        up.postToPid(pid)
        offset = end
    }
    return true
}

// MARK: - Snapshot & Server

private final class Snapshot {
    let obsId: Int
    let pid: pid_t
    let appName: String
    let wasFrontmost: Bool
    let appElement: AXUIElement
    let windowElement: AXUIElement
    let windowTitle: String
    var nodes: [Int: AXUIElement] = [:]
    var labels: [Int: String] = [:]
    var editableNodeIds: [Int] = []
    var expectedFocusedElement: AXUIElement?
    var expectedFocusedSignature: String?
    var trackedValues: [Int: String] = [:]

    init(obsId: Int, pid: pid_t, appName: String, wasFrontmost: Bool,
         appElement: AXUIElement, windowElement: AXUIElement, windowTitle: String) {
        self.obsId = obsId
        self.pid = pid
        self.appName = appName
        self.wasFrontmost = wasFrontmost
        self.appElement = appElement
        self.windowElement = windowElement
        self.windowTitle = windowTitle
    }
}

private final class AXServer {
    private var nextObsId = 0
    private var snapshot: Snapshot?

    private func frontmostApp() -> (pid: pid_t, name: String)? {
        let system = AXUIElementCreateSystemWide()
        if let ref = axCopy(system, kAXFocusedApplicationAttribute),
           CFGetTypeID(ref) == AXUIElementGetTypeID() {
            let appEl = ref as! AXUIElement
            var pid: pid_t = 0
            if AXUIElementGetPid(appEl, &pid) == .success, pid > 0 {
                let name = NSRunningApplication(processIdentifier: pid)?.localizedName
                    ?? axString(appEl, kAXTitleAttribute) ?? "Unknown"
                return (pid, name)
            }
        }
        if let app = NSWorkspace.shared.frontmostApplication {
            return (app.processIdentifier, app.localizedName ?? "Unknown")
        }
        return nil
    }

    private func resolveApp(named requested: String?) -> (pid: pid_t, name: String, frontmost: Bool)? {
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.002))
        let front = frontmostApp()
        if let requested, !requested.isEmpty {
            let lower = requested.lowercased()
            if let match = NSWorkspace.shared.runningApplications.first(where: {
                ($0.localizedName?.lowercased() == lower) || ($0.bundleIdentifier?.lowercased() == lower)
            }) {
                let pid = match.processIdentifier
                return (pid, match.localizedName ?? requested, front?.pid == pid)
            }
            return nil
        }
        guard let front else { return nil }
        return (front.pid, front.name, true)
    }

    private func focusedElement(of appEl: AXUIElement) -> AXUIElement? {
        guard let ref = axCopy(appEl, kAXFocusedUIElementAttribute),
              CFGetTypeID(ref) == AXUIElementGetTypeID() else { return nil }
        return (ref as! AXUIElement)
    }

    private func primaryWindow(of appEl: AXUIElement) -> AXUIElement? {
        for attr in [kAXFocusedWindowAttribute, kAXMainWindowAttribute] {
            if let ref = axCopy(appEl, attr), CFGetTypeID(ref) == AXUIElementGetTypeID() {
                return (ref as! AXUIElement)
            }
        }
        if let windows = axCopy(appEl, kAXWindowsAttribute) as? [AXUIElement], let first = windows.first {
            return first
        }
        return nil
    }

    private func captureNode(
        _ el: AXUIElement,
        focusedEl: AXUIElement?,
        snap: Snapshot,
        depth: Int,
        maxDepth: Int,
        maxNodes: Int,
        counter: inout Int,
        focusedNodeId: inout Int?,
        foundURL: inout String?
    ) -> Object? {
        guard counter < maxNodes else { return nil }
        if axBool(el, "AXHidden") == true { return nil }

        counter += 1
        let nid = counter
        snap.nodes[nid] = el

        let role = axString(el, kAXRoleAttribute) ?? "AXUnknown"
        let subrole = axString(el, kAXSubroleAttribute)
        let isSecure = (subrole == "AXSecureTextField")
        let title = axString(el, kAXTitleAttribute)
        let desc = axString(el, kAXDescriptionAttribute)
        let help = axString(el, kAXHelpAttribute)
        let placeholder = axString(el, kAXPlaceholderValueAttribute)
        let titleUIText = axTitleUIText(el)
        let value = axScalarValue(el, isSecure: isSecure)
        let enabled = axBool(el, kAXEnabledAttribute) ?? true
        let actions = axActions(el)
        let valueSettable = !isSecure && axSettable(el, kAXValueAttribute)
        let frame = axFrame(el)

        let isFocused: Bool = {
            if let f = focusedEl, CFEqual(el, f) { return true }
            return axBool(el, kAXFocusedAttribute) == true
        }()
        if isFocused {
            focusedNodeId = nid
        }

        if foundURL == nil {
            if let urlStr = axString(el, kAXURLAttribute), !urlStr.isEmpty {
                foundURL = urlStr
            } else if role == "AXWebArea", let urlStr = axString(el, "AXURL"), !urlStr.isEmpty {
                foundURL = urlStr
            }
        }

        let label = [title, desc, placeholder, titleUIText, help]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first(where: { !$0.isEmpty }) ?? role
        snap.labels[nid] = label

        let editableRoles: Set<String> = ["AXTextField", "AXTextArea", "AXComboBox", "AXSearchField", "AXCheckBox", "AXRadioButton", "AXSlider"]
        if !isSecure && (editableRoles.contains(role) || valueSettable) {
            snap.editableNodeIds.append(nid)
            snap.trackedValues[nid] = value.map { "\($0)" } ?? ""
        }

        var obj: Object = [
            "node_id": nid,
            "ax_role": role,
            "enabled": enabled,
            "focused": isFocused,
            "value_settable": valueSettable,
            "actions": actions
        ]
        if let subrole, !subrole.isEmpty { obj["ax_subrole"] = subrole }
        if let title, !title.isEmpty { obj["title"] = title }
        if let desc, !desc.isEmpty { obj["description"] = desc }
        if let help, !help.isEmpty { obj["help"] = help }
        if let placeholder, !placeholder.isEmpty { obj["placeholder"] = placeholder }
        if let titleUIText, !titleUIText.isEmpty { obj["title_ui_text"] = titleUIText }
        if let value { obj["value"] = value }
        if isSecure { obj["secure"] = true }
        if let frame { obj["frame"] = frame }

        if depth < maxDepth {
            var childObjs: [Object] = []
            for child in axChildren(el) {
                if counter >= maxNodes { break }
                if let childObj = captureNode(
                    child, focusedEl: focusedEl, snap: snap, depth: depth + 1,
                    maxDepth: maxDepth, maxNodes: maxNodes, counter: &counter,
                    focusedNodeId: &focusedNodeId, foundURL: &foundURL
                ) {
                    childObjs.append(childObj)
                }
            }
            if !childObjs.isEmpty {
                obj["children"] = childObjs
            }
        }
        return obj
    }

    private func detectTakeover(_ snap: Snapshot) -> (detail: String, changedNodes: [Int])? {
        if snap.wasFrontmost, let front = frontmostApp(), front.pid != snap.pid {
            return ("switched app to \(front.name)", [])
        }
        if let liveWin = primaryWindow(of: snap.appElement), !CFEqual(liveWin, snap.windowElement) {
            let liveTitle = axString(liveWin, kAXTitleAttribute) ?? "another window"
            return ("window changed to \(liveTitle)", [])
        }
        var changed: [Int] = []
        for nid in snap.editableNodeIds {
            guard let el = snap.nodes[nid], let expected = snap.trackedValues[nid] else { continue }
            let live = axValueString(el)
            if live != expected {
                changed.append(nid)
            }
        }
        if !changed.isEmpty {
            let names = changed.compactMap { snap.labels[$0] }.prefix(3).joined(separator: ", ")
            return ("value changed in \(names)", changed)
        }
        let liveFocused = focusedElement(of: snap.appElement)
        if let expectedEl = snap.expectedFocusedElement {
            if let liveFocused {
                if !CFEqual(expectedEl, liveFocused) && axSignature(liveFocused) != snap.expectedFocusedSignature {
                    return ("focus moved to \(axElementLabel(liveFocused))", [])
                }
            } else {
                return ("focus left \(axElementLabel(expectedEl))", [])
            }
        } else if let liveFocused {
            return ("focus moved to \(axElementLabel(liveFocused))", [])
        }
        return nil
    }

    private func refreshBaseline(_ snap: Snapshot) {
        let liveFocused = focusedElement(of: snap.appElement)
        snap.expectedFocusedElement = liveFocused
        snap.expectedFocusedSignature = liveFocused.map(axSignature)
        for nid in snap.editableNodeIds {
            if let el = snap.nodes[nid] {
                snap.trackedValues[nid] = axValueString(el)
            }
        }
    }

    private func findScrollArea(from el: AXUIElement) -> AXUIElement? {
        var cur: AXUIElement? = el
        for _ in 0..<8 {
            guard let node = cur else { break }
            if axString(node, kAXRoleAttribute) == "AXScrollArea" {
                return node
            }
            if let parentRef = axCopy(node, kAXParentAttribute),
               CFGetTypeID(parentRef) == AXUIElementGetTypeID() {
                cur = (parentRef as! AXUIElement)
            } else {
                break
            }
        }
        return nil
    }

    private func performScroll(_ el: AXUIElement, direction: String, amount: Int, pid: pid_t) -> (Bool, String?) {
        let dir = direction.lowercased()
        if dir.isEmpty || dir == "visible" {
            let err = AXUIElementPerformAction(el, "AXScrollToVisible" as CFString)
            return (err == .success, err == .success ? nil : "AXScrollToVisible failed (\(err.rawValue))")
        }
        let steps = max(1, min(amount, 20))
        let vertical = (dir == "up" || dir == "down")
        let area = findScrollArea(from: el) ?? el
        let barAttr = vertical ? kAXVerticalScrollBarAttribute : kAXHorizontalScrollBarAttribute
        if let barRef = axCopy(area, barAttr), CFGetTypeID(barRef) == AXUIElementGetTypeID() {
            let bar = barRef as! AXUIElement
            let actions = axActions(bar)
            let preferredAction: String
            switch dir {
            case "down": preferredAction = actions.contains("AXScrollDownByPage") ? "AXScrollDownByPage" : kAXIncrementAction
            case "up": preferredAction = actions.contains("AXScrollUpByPage") ? "AXScrollUpByPage" : kAXDecrementAction
            case "right": preferredAction = actions.contains("AXScrollRightByPage") ? "AXScrollRightByPage" : kAXIncrementAction
            case "left": preferredAction = actions.contains("AXScrollLeftByPage") ? "AXScrollLeftByPage" : kAXDecrementAction
            default: preferredAction = kAXIncrementAction
            }
            if actions.contains(preferredAction) {
                var anyOK = false
                for _ in 0..<steps {
                    if AXUIElementPerformAction(bar, preferredAction as CFString) == .success {
                        anyOK = true
                    }
                }
                if anyOK { return (true, nil) }
            }
            if axSettable(bar, kAXValueAttribute),
               let cur = (axCopy(bar, kAXValueAttribute) as? NSNumber)?.doubleValue {
                let delta = Double(steps) * 0.1 * ((dir == "down" || dir == "right") ? 1.0 : -1.0)
                let next = max(0.0, min(1.0, cur + delta))
                if AXUIElementSetAttributeValue(bar, kAXValueAttribute as CFString, NSNumber(value: next)) == .success {
                    return (true, nil)
                }
            }
        }
        // Fallback: post scroll wheel event targeted to the allowed app's PID.
        let dy: Int32 = dir == "down" ? Int32(-steps * 3) : (dir == "up" ? Int32(steps * 3) : 0)
        let dx: Int32 = dir == "right" ? Int32(-steps * 3) : (dir == "left" ? Int32(steps * 3) : 0)
        if let ev = CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 2, wheel1: dy, wheel2: dx, wheel3: 0) {
            ev.postToPid(pid)
            return (true, nil)
        }
        return (false, "Could not scroll element in direction \(dir).")
    }

    func handle(_ json: Object) -> Object {
        let cmd = json["cmd"] as? String ?? ""
        if cmd == "quit" {
            return ["ok": true, "quit": true]
        }
        let trusted = AXIsProcessTrusted()
        if cmd == "check_permission" {
            var res: Object = ["ok": true, "trusted": trusted]
            if !trusted {
                res["error_code"] = "permission_needed"
                res["error"] = permissionMessage
            }
            return res
        }
        if !trusted {
            return ["ok": false, "trusted": false, "error_code": "permission_needed", "error": permissionMessage]
        }
        switch cmd {
        case "observe":
            return handleObserve(json)
        case "act":
            return handleAct(json)
        default:
            return ["ok": false, "error": "unknown command \(cmd)"]
        }
    }

    private func handleObserve(_ json: Object) -> Object {
        let requestedApp = json["app"] as? String
        let maxDepth = json["max_depth"] as? Int ?? 14
        let maxNodes = json["max_nodes"] as? Int ?? 1500
        guard let target = resolveApp(named: requestedApp) else {
            let msg = requestedApp.map { "App '\($0)' is not running." } ?? "No frontmost application found."
            return ["ok": false, "trusted": true, "error_code": "app_not_running", "error": msg]
        }
        if let allowed = json["allowed_apps"] as? [String] {
            let allowedSet = Set(allowed.map { $0.lowercased() })
            if !allowedSet.contains(target.name.lowercased()) {
                return ["ok": false, "trusted": true, "error_code": "app_not_allowed",
                        "app": target.name, "error": "\(target.name) is not on the owner's allow list."]
            }
        }
        let appEl = AXUIElementCreateApplication(target.pid)
        guard let winEl = primaryWindow(of: appEl) else {
            return ["ok": true, "trusted": true, "obs_id": nextObsId, "app": target.name,
                    "pid": Int(target.pid), "window": NSNull(), "tree": NSNull(),
                    "note": "No open window in \(target.name)."]
        }
        nextObsId += 1
        let winTitle = axString(winEl, kAXTitleAttribute) ?? ""
        let snap = Snapshot(obsId: nextObsId, pid: target.pid, appName: target.name,
                            wasFrontmost: target.frontmost, appElement: appEl,
                            windowElement: winEl, windowTitle: winTitle)
        let focusedEl = focusedElement(of: appEl)
        snap.expectedFocusedElement = focusedEl
        snap.expectedFocusedSignature = focusedEl.map(axSignature)

        var counter = 0
        var focusedNodeId: Int? = nil
        var foundURL: String? = axString(winEl, kAXDocumentAttribute)
        let tree = captureNode(winEl, focusedEl: focusedEl, snap: snap, depth: 0,
                               maxDepth: maxDepth, maxNodes: maxNodes, counter: &counter,
                               focusedNodeId: &focusedNodeId, foundURL: &foundURL)
        self.snapshot = snap
        var res: Object = [
            "ok": true,
            "trusted": true,
            "obs_id": snap.obsId,
            "app": snap.appName,
            "pid": Int(snap.pid),
            "window": winTitle,
            "node_count": counter,
            "tree": tree ?? NSNull()
        ]
        if let focusedNodeId { res["focused_node_id"] = focusedNodeId }
        if let foundURL { res["url"] = foundURL }
        return res
    }

    private func handleAct(_ json: Object) -> Object {
        guard let snap = self.snapshot else {
            return ["ok": false, "error_code": "no_observation", "error": "Observe a window before acting."]
        }
        let obsId = json["obs_id"] as? Int ?? -1
        if obsId != snap.obsId {
            return ["ok": false, "error_code": "stale_observation", "error": "Observation is stale; observe again."]
        }
        if let expectedApp = json["expected_app"] as? String, !expectedApp.isEmpty,
           expectedApp.lowercased() != snap.appName.lowercased() {
            return ["ok": false, "error_code": "app_mismatch", "error": "Observed app \(snap.appName) does not match \(expectedApp)."]
        }
        if (json["check_takeover"] as? Bool) ?? true, let takeover = detectTakeover(snap) {
            return ["ok": false, "takeover": true, "detail": takeover.detail, "changed_nodes": takeover.changedNodes]
        }

        let action = (json["action"] as? String ?? "").lowercased()
        let nodeId = json["node_id"] as? Int
        let el: AXUIElement? = nodeId.flatMap { snap.nodes[$0] }

        switch action {
        case "press", "click":
            guard let el else { return ["ok": false, "error": "Unknown element node_id."] }
            if axBool(el, kAXEnabledAttribute) == false {
                return ["ok": false, "error": "Element is disabled."]
            }
            let supported = axActions(el)
            let candidates = [kAXPressAction, kAXConfirmAction, kAXShowMenuAction, kAXRaiseAction]
            let chosen = candidates.first(where: { supported.contains($0) }) ?? kAXPressAction
            let err = AXUIElementPerformAction(el, chosen as CFString)
            if err != .success {
                return ["ok": false, "error": "AX \(chosen) failed (\(err.rawValue))."]
            }
            refreshBaseline(snap)
            return ["ok": true, "action": "press", "ax_action": chosen]

        case "focus":
            guard let el else { return ["ok": false, "error": "Unknown element node_id."] }
            let err = AXUIElementSetAttributeValue(el, kAXFocusedAttribute as CFString, kCFBooleanTrue)
            if err != .success {
                return ["ok": false, "error": "AX focus failed (\(err.rawValue))."]
            }
            refreshBaseline(snap)
            return ["ok": true, "action": "focus"]

        case "set_value":
            guard let el else { return ["ok": false, "error": "Unknown element node_id."] }
            if axBool(el, kAXEnabledAttribute) == false {
                return ["ok": false, "error": "Element is disabled."]
            }
            let value = json["value"] ?? json["text"] ?? ""
            if axSettable(el, kAXFocusedAttribute) {
                _ = AXUIElementSetAttributeValue(el, kAXFocusedAttribute as CFString, kCFBooleanTrue)
            }
            guard axSettable(el, kAXValueAttribute) else {
                return ["ok": false, "error": "Element value is not settable via Accessibility."]
            }
            let err = AXUIElementSetAttributeValue(el, kAXValueAttribute as CFString, value as CFTypeRef)
            if err != .success {
                return ["ok": false, "error": "AX set_value failed (\(err.rawValue))."]
            }
            refreshBaseline(snap)
            return ["ok": true, "action": "set_value", "new_value": axValueString(el)]

        case "type":
            let text = json["text"] as? String ?? (json["value"] as? String ?? "")
            if let el {
                if axBool(el, kAXEnabledAttribute) == false {
                    return ["ok": false, "error": "Element is disabled."]
                }
                if axSettable(el, kAXFocusedAttribute) {
                    _ = AXUIElementSetAttributeValue(el, kAXFocusedAttribute as CFString, kCFBooleanTrue)
                }
                if axSettable(el, kAXSelectedTextAttribute),
                   AXUIElementSetAttributeValue(el, kAXSelectedTextAttribute as CFString, text as CFTypeRef) == .success {
                    refreshBaseline(snap)
                    return ["ok": true, "action": "type", "via": "AXSelectedText", "new_value": axValueString(el)]
                }
                if axSettable(el, kAXValueAttribute) {
                    let cur = axValueString(el)
                    let next = cur + text
                    if AXUIElementSetAttributeValue(el, kAXValueAttribute as CFString, next as CFTypeRef) == .success {
                        refreshBaseline(snap)
                        return ["ok": true, "action": "type", "via": "AXValue", "new_value": axValueString(el)]
                    }
                }
            }
            let ok = postUnicodeText(text, to: snap.pid)
            refreshBaseline(snap)
            var out: Object = ["ok": ok, "action": "type", "via": "CGEvent"]
            if let el { out["new_value"] = axValueString(el) }
            if !ok { out["error"] = "Failed to post keyboard text." }
            return out

        case "scroll":
            guard let el else { return ["ok": false, "error": "Unknown element node_id."] }
            let dir = json["direction"] as? String ?? "down"
            let amount = json["amount"] as? Int ?? 3
            let (ok, errMsg) = performScroll(el, direction: dir, amount: amount, pid: snap.pid)
            refreshBaseline(snap)
            if !ok { return ["ok": false, "error": errMsg ?? "Scroll failed."] }
            return ["ok": true, "action": "scroll", "direction": dir, "amount": amount]

        case "key":
            if let el, axSettable(el, kAXFocusedAttribute) {
                _ = AXUIElementSetAttributeValue(el, kAXFocusedAttribute as CFString, kCFBooleanTrue)
            }
            let keys = json["keys"] as? String ?? ""
            guard !keys.isEmpty else { return ["ok": false, "error": "Missing keys."] }
            let ok = postKeyCombo(keys, to: snap.pid)
            refreshBaseline(snap)
            return ok ? ["ok": true, "action": "key", "keys": keys]
                      : ["ok": false, "error": "Unknown key combo '\(keys)'."]

        default:
            return ["ok": false, "error": "Unknown AX action '\(action)'."]
        }
    }
}

@main
struct AXHelperMain {
    static func main() {
        let args = CommandLine.arguments
        if args.contains("--check-permission") {
            let trusted = AXIsProcessTrusted()
            var out: Object = ["ok": true, "trusted": trusted]
            if !trusted {
                out["error_code"] = "permission_needed"
                out["error"] = permissionMessage
            }
            emit(out)
            exit(0)
        }
        let server = AXServer()
        emit(["event": "ready", "trusted": AXIsProcessTrusted()])
        while let line = readLine() {
            guard let data = line.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: data) as? Object else {
                continue
            }
            let id = json["id"]
            var reply = server.handle(json)
            reply["reply"] = id ?? NSNull()
            emit(reply)
            if reply["quit"] as? Bool == true {
                break
            }
        }
    }
}
