import Foundation

#if DEBUG
enum SampleFlag {
    static var implied: Set<String> = []

    static func on(_ flag: String) -> Bool {
        implied.contains(flag) || ProcessInfo.processInfo.arguments.contains(flag)
    }
}
#endif

#if DEBUG && targetEnvironment(simulator)
struct UITestFixture {
    var name: String
    var flags: Set<String> = []
    var settings: [String: Any] = [:]
    var tab: ShellTab? = nil
    var open: AgentTarget? = nil
    var connected = false
    var apply: @MainActor () -> Void = {}
}

/// The test mode of the UI tests, on with the launch argument `-KessikUITest`
/// (docs/design/ui-verification-2026-12-11.md section 3.2). The app lock is off, the splash is
/// skipped and onboarding counts as done for this launch, no saved Mac is loaded and the fake
/// agent is on, so nothing connects to a Mac. The settings the screens read are set for this
/// launch only, so the simulator's saved settings are not read or changed.
///
/// It is only in Debug builds for the simulator. A phone gets a Debug build too
/// (`scripts/kessik phone`), and that build must not have this way past its lock.
enum UITestMode {
    static var isOn: Bool { ProcessInfo.processInfo.arguments.contains("-KessikUITest") }

    static var fixtureName: String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let flag = arguments.firstIndex(of: "-KessikFixture") else { return nil }
        let next = arguments.index(after: flag)
        return next < arguments.endIndex ? arguments[next] : nil
    }

    private(set) static var fixture: UITestFixture?

    #if DEBUG && targetEnvironment(simulator) && KESSIK_HOME
    @MainActor static func recordListStage(_ stage: String) {
        precondition(ListReadFixture.active != nil)
        fixture?.name = stage
    }

    @MainActor static func heldListRead(_ number: Int) {
        guard let name = fixture?.name else { preconditionFailure("Missing list fixture") }
        fixture?.name = String(name.prefix { $0 != "-" }) + "-held-" + String(number)
    }
    #endif
    static var fixtures: [UITestFixture] {
        var all = [
            UITestFixture(name: "sampleMinimized", flags: ["-KessikSampleMinimized"]),
            UITestFixture(name: "sampleSessions", flags: ["-KessikSampleSessions"]),
        ]
        #if KESSIK_HOME
        all += UITestFixtures.all
        #else
        all += [agentChat(name: "agentChat"), agentChat(name: "chipsChat", choices: [
            "Show me the whole list", "Water the plants at six", "Read the draft again", "Not now, thank you",
        ])]
        #endif
        return all
    }

    #if !KESSIK_HOME
    private static func agentChat(name: String, choices: [String]? = nil) -> UITestFixture {
        let config = AgentConfig(macID: FakeAgentTransport.mac.id, user: "agent",
                                 seenNote: FakeAgentTransport.note, confirmedLeaves: false)
        return UITestFixture(name: name, settings: [AgentConfig.defaultsKey: (try? JSONEncoder().encode(config)) ?? Data()],
                             tab: .chat, apply: { FakeAgentTransport.choices = choices })
    }
    #endif

    @MainActor
    static func prepare() {
        // Keep this line long. It is what scripts/check-public.sh finds if this file ever reaches a
        // Release build: the short argument names are not readable in an optimized binary.
        NSLog("KessikUITest mode is on: the app lock is off for this launch")
        if let fixtureName { fixture = fixtures.first { $0.name == fixtureName } }
        #if DEBUG && targetEnvironment(simulator) && KESSIK_HOME
        if let list = ListReadFixture.start() { fixture = list }
        #endif
        var settings = pinned
        if let fixture {
            SampleFlag.implied = fixture.flags
            #if KESSIK_HOME
            settings[SettingsKey.assistantEnabled] = true
            #endif
            settings.merge(fixture.settings) { _, new in new }
            fixture.apply()
        }
        let defaults = UserDefaults.standard
        var arguments = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
        arguments.merge(settings) { given, _ in given }
        arguments[SettingsKey.hasSeenSplash] = true
        arguments[SettingsKey.onboardingDone] = true
        defaults.removeVolatileDomain(forName: UserDefaults.argumentDomain)
        defaults.setVolatileDomain(arguments, forName: UserDefaults.argumentDomain)
    }

    private static var pinned: [String: Any] {
        [
            SettingsKey.terminalFontSize: 13.0,
            SettingsKey.monoFont: MonoFont.defaultFamily,
            SettingsKey.hapticsEnabled: true,
            SettingsKey.rememberPasswords: true,
            SettingsKey.appearance: AppAppearance.dark.rawValue,
            SettingsKey.terminalPalette: TerminalPalette.defaultID,
            SettingsKey.cursorShape: CursorShape.block.rawValue,
            SettingsKey.cursorBlink: CursorShape.defaultBlink,
            SettingsKey.assistantEnabled: false,
            SettingsKey.assistantUser: "agent",
            SettingsKey.remoteEnabled: false,
            SettingsKey.readerView: true,
            AgentConfig.defaultsKey: Data(),
            ClaudeCodeStore.defaultsKey: Data(),
            CustomPalettes.key: Data(),
            AgentMarkStore.defaultKey: "",
            "chatSeenAt": [String: Any](),
            "taskSeen": [String: Any](),
            "taskSeenAt": [String: Any](),
            "tailscaleOfferDismissed": "",
            StoredSessions.key: (try? JSONEncoder().encode(StoredSessions())) ?? Data(),
        ]
    }
}
#endif
