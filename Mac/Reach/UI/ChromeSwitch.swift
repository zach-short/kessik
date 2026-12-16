import AppKit

// A named window or project needs a pin. An app-only request can use macOS
// cooperative activation without enumerating windows, titles, tabs or content.
@MainActor
struct ChromeSwitch {
    #if SWITCH_FIXTURE
    static let bundle = "local.kessik.reach.switchfixture"
    #else
    static let bundle = "com.google.Chrome"
    #endif

    let target: NSRunningApplication?
    let detail: String

    static func matches(_ words: String) -> Bool {
        words.matches(#"^(?:please[, ]+)?(?:bring (?:google )?chrome (?:forward|to (?:the )?front)|(?:focus|switch to|raise) (?:google )?chrome)(?: please)?$"#)
    }

    static var candidates: [NSRunningApplication] {
        NSRunningApplication.runningApplications(withBundleIdentifier: bundle).filter {
            $0.activationPolicy == .regular && $0.isFinishedLaunching && !$0.isTerminated
        }
    }

    static func proposal(_ apps: [NSRunningApplication]) -> Self {
        guard apps.count == 1 else {
            return Self(target: nil, detail: apps.isEmpty
                ? "Chrome is not running or is still starting. Open Chrome and ask again."
                : "More than one Chrome app is running. Pin the window you want in the workspace.")
        }
        return Self(target: apps[0], detail: "Switch to the running Chrome app. Chrome chooses which window to show.")
    }
}
