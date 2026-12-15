import SwiftUI
import UIKit
import XCTest
@testable import Kessik

/// The agent marks (polish audit 7): the state mapping and its priority order, the labels, the
/// haptics, the phone storage, and a render pass of every mark in every state. Set
/// `TEST_RUNNER_KESSIK_SHOT_DIR` on the `xcodebuild test` line to save each render as a PNG.
@MainActor
final class AgentMarkTests: XCTestCase {

    // MARK: AgentMood.resolve, one state at a time

    private let now = Date(timeIntervalSinceReferenceDate: 1_000_000)

    private func mood(_ change: (inout AgentSignals) -> Void = { _ in }) -> AgentMood {
        var signals = AgentSignals(now: now)
        change(&signals)
        return AgentMood.resolve(signals)
    }

    func testEachStateFromItsOwnSignal() {
        XCTAssertEqual(mood(), .idle)
        XCTAssertEqual(mood { $0.primaryModelReady = true }, .idle)
        XCTAssertEqual(mood { $0.primaryModelReady = false }, .warmingUp)
        XCTAssertEqual(mood { $0.link = .connecting }, .connecting)
        XCTAssertEqual(mood { $0.working = true }, .working)
        XCTAssertEqual(mood { $0.needsYou = true }, .waiting)
        XCTAssertEqual(mood { $0.link = .needsLogin }, .waiting)
        XCTAssertEqual(mood { $0.link = .offline }, .notConnected)
        XCTAssertEqual(mood { $0.errorAt = self.now }, .error)
        XCTAssertEqual(mood { $0.voice = .listening }, .listening)
        XCTAssertEqual(mood { $0.voice = .speaking }, .speaking)
    }

    func testErrorHoldsForFourSecondsThenFallsBack() {
        XCTAssertEqual(mood { $0.errorAt = self.now.addingTimeInterval(-3.9) }, .error)
        XCTAssertEqual(mood { $0.errorAt = self.now.addingTimeInterval(-4) }, .idle)
        XCTAssertEqual(mood {
            $0.errorAt = self.now.addingTimeInterval(-5)
            $0.working = true
        }, .working)
        // An error stamped later than now (a clock step) does not show.
        XCTAssertEqual(mood { $0.errorAt = self.now.addingTimeInterval(1) }, .idle)
    }

    // MARK: AgentMood.resolve, the priority order

    func testPriorityOrderWhenTwoApply() {
        // voice, not connected, error, waiting for you, working, connecting, warming up, idle
        let steps: [(AgentMood, (inout AgentSignals) -> Void)] = [
            (.speaking, { $0.voice = .speaking }),
            (.notConnected, { $0.link = .offline }),
            (.error, { $0.errorAt = self.now }),
            (.waiting, { $0.needsYou = true }),
            (.working, { $0.working = true }),
            (.connecting, { $0.link = .connecting }),
            (.warmingUp, { $0.primaryModelReady = false }),
        ]
        // Each state wins over every state after it in the order.
        for (i, winner) in steps.enumerated() {
            for loser in steps[(i + 1)...] {
                var signals = AgentSignals(now: now)
                loser.1(&signals)
                winner.1(&signals)
                XCTAssertEqual(AgentMood.resolve(signals), winner.0, "\(winner.0) over \(loser.0)")
            }
        }
    }

    func testEverySignalAtOnceIsVoice() {
        let signals = AgentSignals(link: .offline, needsYou: true, working: true, errorAt: now,
                                   primaryModelReady: false, voice: .listening, now: now)
        XCTAssertEqual(AgentMood.resolve(signals), .listening)
    }

    func testConnectionStatusMapsToLink() {
        XCTAssertEqual(AgentSignals.Link(.connected), .connected)
        XCTAssertEqual(AgentSignals.Link(.connecting), .connecting)
        XCTAssertEqual(AgentSignals.Link(.needsLogin), .needsLogin)
        XCTAssertEqual(AgentSignals.Link(.phoneOffline), .offline)
        XCTAssertEqual(AgentSignals.Link(.macNotAnswering), .offline)
    }

    // MARK: Labels, announcements, haptics

    func testLabels() {
        XCTAssertEqual(AgentMood.idle.label(), "Connected")
        XCTAssertEqual(AgentMood.warmingUp.label(), "Connected. The model is loading")
        XCTAssertEqual(AgentMood.connecting.label(), "Connecting")
        XCTAssertEqual(AgentMood.working.label(), "Working")
        XCTAssertEqual(AgentMood.working.label(activity: "Reading files"), "Working. Reading files")
        XCTAssertEqual(AgentMood.working.label(activity: "  "), "Working")
        XCTAssertEqual(AgentMood.idle.label(activity: "Reading files"), "Connected")
        XCTAssertEqual(AgentMood.waiting.label(), "Needs you")
        XCTAssertEqual(AgentMood.notConnected.label(), "Not connected")
        XCTAssertEqual(AgentMood.error.label(), "Something went wrong")
        XCTAssertEqual(AgentMood.listening.label(), "Listening")
        XCTAssertEqual(AgentMood.speaking.label(), "Speaking")
    }

    func testOnlyWaitingAndErrorAnnounce() {
        XCTAssertEqual(AgentMood.allCases.filter(\.announces), [.waiting, .error])
    }

    /// Plays a run of states through `AgentMark.buzz`, as the view does, and returns each haptic.
    private func buzzes(_ moods: [AgentMood]) -> [AgentMark.Buzz?] {
        var lostLink = moods.first == .notConnected
        var out: [AgentMark.Buzz?] = []
        for (old, new) in zip(moods, moods.dropFirst()) {
            let result = AgentMark.buzz(from: old, to: new, lostLink: lostLink)
            lostLink = result.lostLink
            out.append(result.buzz)
        }
        return out
    }

    func testHapticsGoWithTwoChangesOnly() {
        XCTAssertEqual(buzzes([.working, .waiting]), [.warning])
        XCTAssertEqual(buzzes([.notConnected, .idle]), [.success])
        XCTAssertEqual(buzzes([.notConnected, .warmingUp]), [.success])
        XCTAssertEqual(buzzes([.idle, .working, .idle]), [nil, nil])
        XCTAssertEqual(buzzes([.idle, .notConnected]), [nil])
        XCTAssertEqual(buzzes([.waiting, .waiting]), [nil])
    }

    func testReconnectHapticFiresThroughConnecting() {
        // Not connected, then connecting, then connected: the success comes on connected, once.
        XCTAssertEqual(buzzes([.notConnected, .connecting, .idle, .working, .idle]), [nil, .success, nil, nil])
        XCTAssertEqual(buzzes([.idle, .notConnected, .connecting, .connecting, .warmingUp]), [nil, nil, nil, .success])
        // A needed login between keeps the lost link; the success waits for connected.
        XCTAssertEqual(buzzes([.notConnected, .waiting, .connecting, .idle]), [.warning, nil, .success])
        // Connecting alone, with no lost link before it, is quiet.
        XCTAssertEqual(buzzes([.connecting, .idle]), [nil])
    }

    func testErrorHoldEndsAndTheMarkResolvesAgain() {
        let signals = AgentSignals(working: true, errorAt: now, now: now)
        XCTAssertEqual(AgentMark.resolve(signals, clock: now), .error)
        let end = AgentMark.errorHoldEnds(signals)
        XCTAssertEqual(end, now.addingTimeInterval(4))
        // At the moment the view's task wakes, the same signals resolve to the next state.
        XCTAssertEqual(AgentMark.resolve(signals, clock: now.addingTimeInterval(4.05)), .working)
        // The clock never moves the signals back in time.
        XCTAssertEqual(AgentMark.resolve(signals, clock: now.addingTimeInterval(-10)), .error)
        XCTAssertNil(AgentMark.errorHoldEnds(AgentSignals(now: now)))
        XCTAssertNil(AgentMark.errorHoldEnds(nil))
    }

    // MARK: Loops

    func testStillPoseHasNoMotion() {
        for mood in AgentMood.allCases {
            let loops = AgentMarkLoops(mood: mood, time: 1.7, sinceChange: 0.1, animated: false)
            XCTAssertEqual(loops.breath, 1)
            XCTAssertEqual(loops.blink, 0)
            XCTAssertEqual(loops.hop, 0)
            XCTAssertEqual(loops.shake, 0)
            XCTAssertEqual(loops.lookX, 0)
        }
    }

    func testBreathStaysBetweenOneAndOnePointZeroThree() {
        for step in 0..<200 {
            let scale = AgentMarkLoops.breath(Double(step) * 0.05, period: 3.2)
            XCTAssertGreaterThanOrEqual(scale, 1)
            XCTAssertLessThanOrEqual(scale, 1.0301)
        }
    }

    func testBlinksAreFourToSevenSecondsApart() {
        var starts: [Double] = []
        var wasOpen = true
        var t = 0.0
        while t < 120 {
            let closed = AgentMarkLoops.blink(t) > 0
            if closed, wasOpen { starts.append(t) }
            wasOpen = !closed
            t += 0.01
        }
        XCTAssertGreaterThan(starts.count, 15)
        for (a, b) in zip(starts, starts.dropFirst()) {
            XCTAssertGreaterThanOrEqual(b - a, 3.98)
            XCTAssertLessThanOrEqual(b - a, 7.02)
        }
    }

    func testErrorShakesOnceThenIsStill() {
        let during = AgentMarkLoops(mood: .error, time: 0, sinceChange: 0.05, animated: true)
        XCTAssertNotEqual(during.shake, 0)
        let after = AgentMarkLoops(mood: .error, time: 0, sinceChange: 0.4, animated: true)
        XCTAssertEqual(after.shake, 0)
    }

    func testPixelLooksWhileConnecting() throws {
        // The look cycle is 1.2 s: at 0.3 s the eyes are right, at 0.9 s left, at 0 s centered.
        func image(at time: TimeInterval) throws -> Data {
            let frame = AgentMarkFrame(style: .pixel, mood: .connecting,
                                       vector: AgentPoseVector(.connecting, color: .white, in: EnvironmentValues()),
                                       level: 0, size: 40, time: time, sinceChange: 10, animated: true, badge: false)
            return try XCTUnwrap(ImageRenderer(content: frame).uiImage?.pngData())
        }
        let right = try image(at: 0.3)
        let left = try image(at: 0.9)
        let center = try image(at: 0)
        XCTAssertNotEqual(right, left)
        XCTAssertNotEqual(right, center)
        XCTAssertNotEqual(left, center)
    }

    func testStateColorsResolveFromTheColorSchemeAlone() {
        // The mark builds an environment that holds only the color scheme; the adaptive colors
        // must still differ between dark and light in it.
        var dark = EnvironmentValues()
        dark.colorScheme = .dark
        var light = EnvironmentValues()
        light.colorScheme = .light
        for mood in [AgentMood.idle, .notConnected, .error, .working] {
            let color = AgentMarkColor.color(for: mood, channel: Theme.accent)
            XCTAssertNotEqual(AgentPoseVector(mood, color: color, in: dark),
                              AgentPoseVector(mood, color: color, in: light), "\(mood)")
        }
    }

    // MARK: Storage

    func testStoredChoiceSurvivesARelaunch() throws {
        let suite = "AgentMarkTests.\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let first = try XCTUnwrap(UserDefaults(suiteName: suite))
        AgentMarkStore.set(.orbit, for: "channel-7", defaults: first)
        AgentMarkStore.set(.pixel, for: nil, defaults: first)

        // A new defaults object for the same suite reads what the store wrote, as a relaunch does.
        let second = try XCTUnwrap(UserDefaults(suiteName: suite))
        XCTAssertEqual(second.string(forKey: "agentMark.channel-7"), "orbit")
        XCTAssertEqual(second.string(forKey: "agentMark:everything"), "pixel")
        XCTAssertEqual(AgentMarkStore.style(for: "channel-7", defaults: second), .orbit)
        XCTAssertEqual(AgentMarkStore.style(for: nil, defaults: second), .pixel)
        XCTAssertEqual(AgentMarkStore.style(for: "", defaults: second), .pixel)
    }

    func testEverythingKeyIsReservedAndTheOldKeyIsReadOnce() throws {
        let suite = "AgentMarkTests.\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        // A channel whose id is "default" or "everything" cannot take Everything's key.
        XCTAssertNotEqual(AgentMarkStore.key(for: "default"), AgentMarkStore.key(for: nil))
        XCTAssertNotEqual(AgentMarkStore.key(for: "everything"), AgentMarkStore.key(for: nil))
        XCTAssertNotEqual(AgentMarkStore.key(for: ":everything"), AgentMarkStore.key(for: nil))

        // A choice stored under the first key moves to the new key on the first read.
        defaults.set("orbit", forKey: "agentMark.default")
        XCTAssertEqual(AgentMarkStore.style(for: nil, defaults: defaults), .orbit)
        XCTAssertEqual(defaults.string(forKey: "agentMark:everything"), "orbit")
        XCTAssertNil(defaults.string(forKey: "agentMark.default"))
        // A later choice wins, and the old key is not read again.
        AgentMarkStore.set(.pulse, for: nil, defaults: defaults)
        defaults.set("orb", forKey: "agentMark.default")
        XCTAssertEqual(AgentMarkStore.style(for: nil, defaults: defaults), .pulse)
    }

    func testDefaultsWithNothingStored() throws {
        let suite = "AgentMarkTests.\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        XCTAssertEqual(AgentMarkStore.style(for: nil, defaults: defaults), .prompt)
        XCTAssertEqual(AgentMarkStore.style(for: "channel-1", defaults: defaults), .prompt)
        XCTAssertEqual(AgentMarkStore.style(for: "channel-1", repo: "sample-repo", defaults: defaults),
                       .forRepo("sample-repo"))
        // A stored choice wins over the repo hash.
        AgentMarkStore.set(.orb, for: "channel-1", defaults: defaults)
        XCTAssertEqual(AgentMarkStore.style(for: "channel-1", repo: "sample-repo", defaults: defaults), .orb)
        // A value that is not a mark falls back.
        defaults.set("spark", forKey: "agentMark.channel-2")
        XCTAssertEqual(AgentMarkStore.style(for: "channel-2", defaults: defaults), .prompt)
    }

    func testRepoMarkIsStableAndSpread() {
        XCTAssertEqual(AgentMarkStyle.forRepo("Sample-Repo"), AgentMarkStyle.forRepo("sample-repo"))
        // The same hash as RepoLook: 31 * sum of scalars, masked to 16 bits.
        let name = "abc"
        let sum = name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
        let original: [AgentMarkStyle] = [.prompt, .orb, .pulse, .orbit, .pixel]
        XCTAssertEqual(AgentMarkStyle.forRepo(name), original[sum % original.count])
        let picked = Set((0..<40).map { AgentMarkStyle.forRepo("repo-\($0)") })
        XCTAssertEqual(picked, Set(original))
    }

    #if KESSIK_HOME
    func testPersonalChoicesStayLocalToTheirChannel() throws {
        let suite = "AgentMarkTests.\(UUID().uuidString)"
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let profiles = ChatProfiles(defaults: defaults)
        profiles.names[profiles.key(nil)] = "Scout"
        profiles.names[profiles.key("primary")] = " Garden "
        profiles.accessories[profiles.key("primary")] = "star.fill"
        let original = profiles.profile("primary")
        profiles.shuffle("primary")
        let fresh = ChatProfiles(defaults: defaults)
        XCTAssertEqual(fresh.name(nil), "Scout")
        XCTAssertEqual(fresh.name("primary"), "Garden")
        XCTAssertEqual(fresh.name("other"), "other")
        XCTAssertEqual(fresh.accessory("primary"), "star.fill")
        XCTAssertNil(fresh.accessory(nil))
        XCTAssertNotEqual(fresh.profile("primary").style, original.style)
        XCTAssertNotEqual(fresh.profile("primary").tone, original.tone)
        fresh.names[fresh.key(nil)] = nil
        XCTAssertEqual(fresh.name(nil), "Kessik")
        profiles.scene = .plain
        profiles.rotateDaily = true
        let daily = ChatProfiles(defaults: defaults)
        let first = daily.displayScene
        XCTAssertNotEqual(first, .plain)
        daily.today = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: 1, to: daily.today))
        XCTAssertNotEqual(first, daily.displayScene)
        daily.rotateDaily = false
        XCTAssertEqual(daily.displayScene, .plain)
    }

    func testCompletionRequiresAnActiveJobOnTheSameAccount() throws {
        var tracker = CompletionTracker()
        let account = AssistantListAccount(nil, "first")
        var job = try XCTUnwrap(TaskSamples.jobs.first)
        job.status = "finished"
        XCTAssertNil(tracker.observe([job], account: account))
        job.status = "started"
        XCTAssertNil(tracker.observe([job], account: account))
        job.status = "finished"
        XCTAssertEqual(tracker.observe([job], account: account), job.repo)
        XCTAssertNil(tracker.observe([job], account: account))
        job.status = "started"
        XCTAssertNil(tracker.observe([job], account: account))
        job.status = "finished"
        XCTAssertNil(tracker.observe([job], account: AssistantListAccount(nil, "other")))
        for sound in FinishSound.allCases where sound != .off {
            XCTAssertNotNil(Bundle.main.url(forResource: sound.rawValue, withExtension: "wav"))
        }
    }

    func testNewMarksKeepTheirColorAndMoveOnlyWhenEnabled() throws {
        let suite = "AgentMarkTests.\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let choices: [(AgentMarkStyle, ChatTone)] = [(.tern, .sky), (.sprig, .moss), (.bloom, .plum)]
        let profiles = ChatProfiles(defaults: defaults)
        var images = Set<Data>()
        for (style, tone) in choices {
            profiles.select(style, repo: style.id)
            let fresh = ChatProfiles(defaults: defaults)
            XCTAssertEqual(fresh.profile(style.id), ChatProfile(style: style, tone: tone))

            func frame(at time: Double, moving: Bool) throws -> Data {
                let frame = AgentMarkFrame(style: style, mood: .working,
                                           vector: AgentPoseVector(.working, color: .white, in: EnvironmentValues()),
                                           level: 0, size: 28, time: time, sinceChange: 10, animated: moving, badge: false)
                return try XCTUnwrap(ImageRenderer(content: frame).uiImage?.pngData())
            }
            XCTAssertNotEqual(try frame(at: 0, moving: true), try frame(at: 0.23, moving: true), style.name)
            let still = try frame(at: 0, moving: false)
            XCTAssertEqual(still, try frame(at: 0.23, moving: false), style.name)
            XCTAssertTrue(images.insert(still).inserted, style.name)
        }
    }
    #endif

    // MARK: Render

    /// Draws every mark in every state, in dark and light, moving (a frame of its loop) and still
    /// (Reduce Motion), at 20, 28 and 160 pt, and the picker at the default text size and at AX5.
    /// It checks each render is not blank.
    func testRenderEveryMarkInEveryState() throws {
        let dir = ProcessInfo.processInfo.environment["KESSIK_SHOT_DIR"].flatMap { $0.isEmpty ? nil : $0 }
        for scheme in [ColorScheme.dark, .light] {
            for still in [false, true] {
                let sheet = sheetView(scheme: scheme, still: still)
                let image = try render(sheet, scheme: scheme, size: .large)
                XCTAssertGreaterThan(image.size.width, 100)
                XCTAssertTrue(hasInk(image), "blank sheet")
                if let dir {
                    let name = "agentmarks-\(scheme == .dark ? "dark" : "light")-\(still ? "still" : "moving").png"
                    try image.pngData()?.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name))
                }
            }
            for type in [DynamicTypeSize.large, .accessibility5] {
                let picker = AnyView(AgentMarkPicker(selection: .constant(.orb), tint: Color(red: 0.65, green: 0.59, blue: 0.84))
                    .padding(.vertical, Theme.Space.l)
                    .frame(width: 402))
                let image = try render(picker, scheme: scheme, size: type)
                XCTAssertTrue(hasInk(image), "blank picker")
                if let dir {
                    let name = "agentmark-picker-\(scheme == .dark ? "dark" : "light")-\(type == .large ? "default" : "ax5").png"
                    try image.pngData()?.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name))
                }
            }
        }
    }

    /// A grid: one row per state, one column per mark, then the sizes.
    private func sheetView(scheme: ColorScheme, still: Bool) -> AnyView {
        AnyView(SheetView(still: still))
    }

    private struct SheetView: View {
        var still: Bool
        @Environment(\.self) private var environment

        private func frame(_ style: AgentMarkStyle, _ mood: AgentMood, size: CGFloat) -> some View {
            // A moving frame at a time that shows each loop part way, with no blink.
            AgentMarkFrame(style: style, mood: mood,
                           vector: AgentPoseVector(mood, color: AgentMarkColor.color(for: mood, channel: Theme.accent),
                                                   in: environment),
                           level: 0.7, size: size, time: still ? 0 : 0.3, sinceChange: still ? 10 : 0.06,
                           animated: !still, badge: false, workingDots: still)
        }

        var body: some View {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text("").frame(width: 110)
                    ForEach(AgentMarkStyle.allCases) { style in
                        Text(style.name).font(.caption).foregroundStyle(Theme.textSecondary).frame(width: 56)
                    }
                }
                ForEach(AgentMood.allCases, id: \.self) { mood in
                    HStack(spacing: 8) {
                        Text(mood.label()).font(.caption).foregroundStyle(Theme.textPrimary)
                            .frame(width: 110, alignment: .leading)
                        ForEach(AgentMarkStyle.allCases) { style in
                            frame(style, mood, size: 48).frame(width: 56)
                        }
                    }
                }
                Text("20, 28 and 160 pt; waiting with the Differentiate Without Color badge")
                    .font(.caption).foregroundStyle(Theme.textSecondary)
                ForEach(AgentMarkStyle.allCases) { style in
                    HStack(alignment: .bottom, spacing: 12) {
                        frame(style, .idle, size: 20)
                        frame(style, .notConnected, size: 20)
                        frame(style, .idle, size: 28)
                        frame(style, .notConnected, size: 28)
                        AgentMarkFrame(style: style, mood: .waiting,
                                       vector: AgentPoseVector(.waiting, color: Theme.warning, in: environment),
                                       level: 0, size: 28, time: 0, sinceChange: 10, animated: false, badge: true)
                        frame(style, .idle, size: 160)
                    }
                }
            }
            .padding(16)
            .frame(minWidth: 520, alignment: .leading)
            .background(Theme.background)
        }
    }

    /// Draws in a real window of the app, as `CalmComponentTests` does, so the picker's scroll
    /// row draws too.
    private func render(_ view: AnyView, scheme: ColorScheme, size: DynamicTypeSize) throws -> UIImage {
        let root = AnyView(view
            .background(Theme.background)
            .environment(\.dynamicTypeSize, size)
            .preferredColorScheme(scheme))
        let host = UIHostingController(rootView: root)
        host.safeAreaRegions = []
        let fit = host.sizeThatFits(in: CGSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude))
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.overrideUserInterfaceStyle = scheme == .dark ? .dark : .light
        window.frame = CGRect(x: 0, y: 0, width: max(fit.width, 1), height: max(fit.height, 1))
        window.rootViewController = host
        window.isHidden = false
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.4))
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            _ = window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        window.isHidden = true
        window.rootViewController = nil
        return image
    }

    private func hasInk(_ image: UIImage) -> Bool {
        guard let cg = image.cgImage, let data = cg.dataProvider?.data,
              let bytes = CFDataGetBytePtr(data) else { return false }
        let length = CFDataGetLength(data)
        let first = Array(UnsafeBufferPointer(start: bytes, count: min(4, length)))
        var i = 0
        while i + 4 <= length {
            if Array(UnsafeBufferPointer(start: bytes + i, count: 4)) != first { return true }
            i += 4 * 97
        }
        return false
    }
}
