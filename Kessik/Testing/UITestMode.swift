import Foundation

#if DEBUG
/// The `-KessikSample*` and `-KessikFakeAgent` launch arguments (screenshots and manual checks).
/// Debug builds only. A UI test fixture turns some of them on by name, in the simulator only.
enum SampleFlag {
    /// The flags the loaded fixture stands for. Only the test mode writes it.
    static var implied: Set<String> = []

    static func on(_ flag: String) -> Bool {
        implied.contains(flag) || ProcessInfo.processInfo.arguments.contains(flag)
    }
}
#endif

#if DEBUG && targetEnvironment(simulator)
/// One named state for the UI tests, loaded by `-KessikFixture <name>`
/// (docs/design/ui-verification-2026-12-11.md section 3.3). All its content is made up. A fixture
/// never logs in and never connects: it holds no saved Mac.
struct UITestFixture {
    var name: String
    /// The sample flags it stands for.
    var flags: Set<String> = []
    /// Saved settings for this launch only.
    var settings: [String: Any] = [:]
    /// The tab to show at launch, when it is not the start tab.
    var tab: ShellTab? = nil
    /// The sheet or page to open at launch.
    var open: AgentTarget? = nil
    /// The shell shows the Mac as answering, with no login.
    var connected = false
    /// Fills the made-up data.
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

    /// The name after `-KessikFixture`, or nil.
    static var fixtureName: String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let flag = arguments.firstIndex(of: "-KessikFixture") else { return nil }
        let next = arguments.index(after: flag)
        return next < arguments.endIndex ? arguments[next] : nil
    }

    /// The fixture loaded for this launch, or nil.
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
    /// Every state of this edition that has a name.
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
    /// The public Chat with the fake agent already added and agreed to.
    private static func agentChat(name: String, choices: [String]? = nil) -> UITestFixture {
        let config = AgentConfig(macID: FakeAgentTransport.mac.id, user: "agent",
                                 seenNote: FakeAgentTransport.note, confirmedLeaves: false)
        return UITestFixture(name: name, settings: [AgentConfig.defaultsKey: (try? JSONEncoder().encode(config)) ?? Data()],
                             tab: .chat, apply: { FakeAgentTransport.choices = choices })
    }
    #endif

    /// Call before anything reads the settings. The argument domain wins over saved values and is
    /// never written to disk.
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
        // A value given on the command line stays.
        arguments.merge(settings) { given, _ in given }
        arguments[SettingsKey.hasSeenSplash] = true
        arguments[SettingsKey.onboardingDone] = true
        defaults.removeVolatileDomain(forName: UserDefaults.argumentDomain)
        defaults.setVolatileDomain(arguments, forName: UserDefaults.argumentDomain)
    }

    /// The settings a screen of a fixture reads, at the values of a fresh install. A saved value
    /// the simulator holds under one of these keys is not read.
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
            // Equal to what an app with no Mac would save, so the Sessions page writes nothing.
            StoredSessions.key: (try? JSONEncoder().encode(StoredSessions())) ?? Data(),
        ]
    }
}
#endif
