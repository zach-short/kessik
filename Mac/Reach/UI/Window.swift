import AppKit
import ScreenCaptureKit

extension Product {
    init?(bundle: String) {
        switch bundle {
        case "com.openai.codex", "com.openai.chat": self = .gpt
        case "com.anthropic.claudefordesktop": self = .claude
        case "com.googlecode.iterm2": self = .terminal
        case "com.google.Chrome": self = .browser
        default: return nil
        }
    }
}

// Hold only the specific window obtained at a user click. Never enumerate titles,
// fall back to a different app window, post input or ask for Accessibility access.
@MainActor
struct Pin {
    let app: Product
    let owner: NSRunningApplication
    let window: AXUIElement
    let title: String

    private static func read(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
        guard AXUIElementSetMessagingTimeout(element, 0.12) == .success else { return nil }
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success else { return nil }
        return value
    }

    static func front() -> Pin? {
        guard AXIsProcessTrusted(), let owner = NSWorkspace.shared.frontmostApplication,
              let app = Product(bundle: owner.bundleIdentifier ?? ""),
              let raw = read(AXUIElementCreateApplication(owner.processIdentifier), kAXFocusedWindowAttribute),
              CFGetTypeID(raw) == AXUIElementGetTypeID() else { return nil }
        let window = raw as! AXUIElement
        guard let title = read(window, kAXTitleAttribute) as? String, !title.trimmed.isEmpty,
              owner.isActive else { return nil }
        return Pin(app: app, owner: owner, window: window, title: title)
    }

    var isOnlyWindow: Bool {
        guard AXIsProcessTrusted(), owner.isActive, !owner.isTerminated,
              let windows = Self.read(AXUIElementCreateApplication(owner.processIdentifier),
                                      kAXWindowsAttribute) as? [AXUIElement] else { return false }
        return windows.count == 1 && windows[0] == window
    }

    func raise() -> String {
        guard AXIsProcessTrusted(), !owner.isTerminated,
              Self.read(window, kAXTitleAttribute) as? String == title,
              Self.read(window, kAXMinimizedAttribute) as? Bool == false,
              NSApp.isActive, NSApp.keyWindow != nil else { return "Window unavailable or changed. Pin it again." }
        guard AXUIElementPerformAction(window, kAXRaiseAction as CFString) == .success else {
            return "Could not raise the pinned window."
        }
        guard let current = Self.front(), CFEqual(current.window, window), current.title == title else {
            return "Raise requested. Foreground focus is unverified."
        }
        return "Verified the pinned window in front."
    }
}

final class OneWindow: NSObject, SCContentSharingPickerObserver {
    let finish: @MainActor (SCContentFilter?) -> Void
    init(_ finish: @escaping @MainActor (SCContentFilter?) -> Void) { self.finish = finish }
    @MainActor func start() {
        let picker = SCContentSharingPicker.shared
        var config = SCContentSharingPickerConfiguration()
        config.allowedPickerModes = [.singleWindow]
        config.allowsChangingSelectedContent = false
        picker.defaultConfiguration = config
        picker.add(self)
        picker.isActive = true
        picker.present(using: .window)
    }
    @MainActor func end() {
        SCContentSharingPicker.shared.remove(self)
        SCContentSharingPicker.shared.isActive = false
    }
    func contentSharingPicker(_ picker: SCContentSharingPicker, didCancelFor stream: SCStream?) {
        Task { @MainActor in finish(nil) }
    }
    func contentSharingPickerStartDidFailWithError(_ error: Error) {
        Task { @MainActor in finish(nil) }
    }
    func contentSharingPicker(_ picker: SCContentSharingPicker, didUpdateWith filter: SCContentFilter, for stream: SCStream?) {
        Task { @MainActor in finish(filter) }
    }
}

struct Reading: Sendable {
    let snapshot: WindowSnapshot
    let rows: [WindowLine]

    static func decode(_ image: CGImage) throws -> Reading {
        let snapshot = WindowSnapshot(image)
        return Reading(snapshot: snapshot, rows: try WindowSearch.read(snapshot))
    }

    func source(_ app: Product, _ title: String) -> Source {
        Source(app: app, title: title, lines: rows.map(\.text))
    }
}
