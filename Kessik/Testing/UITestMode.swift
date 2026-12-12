#if DEBUG && targetEnvironment(simulator)
import Foundation

/// The test mode of the UI tests, on with the launch argument `-KessikUITest`
/// (docs/design/ui-verification-2026-12-11.md section 3.2). The app lock is off, the splash is
/// skipped and onboarding counts as done for this launch, and no saved Mac is loaded, so nothing
/// connects to a Mac. The simulator's saved settings are not changed.
///
/// It is only in Debug builds for the simulator. A phone gets a Debug build too
/// (`scripts/kessik phone`), and that build must not have this way past its lock.
///
/// The fake agent is read from its own argument, `-KessikFakeAgent`, which the test helper passes
/// together with `-KessikUITest`.
enum UITestMode {
    static var isOn: Bool { ProcessInfo.processInfo.arguments.contains("-KessikUITest") }

    /// The name after `-KessikFixture`, or nil.
    static var fixtureName: String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let flag = arguments.firstIndex(of: "-KessikFixture") else { return nil }
        let next = arguments.index(after: flag)
        return next < arguments.endIndex ? arguments[next] : nil
    }

    /// Call before anything reads the settings. The argument domain wins over saved values and is
    /// never written to disk.
    static func prepare() {
        // Keep this line long. It is what scripts/check-public.sh finds if this file ever reaches a
        // Release build: the short argument names are not readable in an optimized binary.
        NSLog("KessikUITest mode is on: the app lock is off for this launch")
        let defaults = UserDefaults.standard
        var arguments = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
        arguments[SettingsKey.hasSeenSplash] = true
        arguments[SettingsKey.onboardingDone] = true
        defaults.removeVolatileDomain(forName: UserDefaults.argumentDomain)
        defaults.setVolatileDomain(arguments, forName: UserDefaults.argumentDomain)
        if let fixtureName { load(fixture: fixtureName) }
    }

    /// Accepts the name and loads nothing. The fixtures come with board row 147.
    private static func load(fixture name: String) {}
}
#endif
