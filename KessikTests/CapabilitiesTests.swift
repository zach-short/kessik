import XCTest
import SwiftUI
@testable import Kessik

/// The agent page (item 131): the rows, the source icons, the fixed rows and the status line.
final class CapabilitiesTests: XCTestCase {
    private func row(_ id: String, state: String = "available", line: String = "A line.",
                     accounts: [String] = [], drift: [String] = []) -> Assistant.Capability {
        Assistant.Capability(id: id, title: id.capitalized, line: line, state: state,
                             accounts: accounts.map { .init(id: $0, name: $0) },
                             actions: [], source: [], drift: drift)
    }

    func testMailSourcesAreEnvelopesAndICloudIsACloudAtMostThree() {
        let mail = row("mail", accounts: ["gmail", "icloud", "work", "school"])
        let symbols = CapabilitiesView.sources(for: mail).map(\.symbol)
        XCTAssertEqual(symbols, ["envelope.fill", "icloud.fill", "envelope.fill"])
    }

    func testKnownRowsGetTheirIconAndUnknownIdsAGenericOne() {
        XCTAssertEqual(CapabilitiesView.sources(for: row("calendar")).map(\.symbol), ["calendar"])
        XCTAssertEqual(CapabilitiesView.sources(for: row("code-jobs")).map(\.symbol), ["apple.terminal.fill"])
        XCTAssertEqual(CapabilitiesView.sources(for: row("something-new")).map(\.symbol), ["square.grid.2x2.fill"])
    }

    func testTheRowWithReposShowsACountNotChips() {
        let boards = row("boards", accounts: (1...14).map { "repo-\($0)" })
        XCTAssertTrue(CapabilitiesView.isProjects(boards))
        XCTAssertFalse(CapabilitiesView.isProjects(row("code-jobs")))
        XCTAssertFalse(CapabilitiesView.isProjects(row("mail", accounts: ["gmail"])))
        XCTAssertEqual(CapabilitiesView.projectCount(14), "14 projects")
        XCTAssertEqual(CapabilitiesView.projectCount(1), "1 project")
        XCTAssertTrue(CapabilitiesView.spoken(boards).contains("14 projects"))
    }

    func testFixedRowsHideTheMinisRowsUnlessTheyReportDrift() {
        let rows = [row("mail"), row("payments", state: "not built yet", line: "Cannot spend money."),
                    row("sign-in", state: "not built yet", drift: ["a tool may sign in"]), row("unknown-id")]
        XCTAssertEqual(CapabilitiesView.visibleRows(rows).map(\.id), ["mail", "sign-in", "unknown-id"])
        XCTAssertEqual(CapabilitiesView.neverRows.map(\.title), ["Payments", "Passwords"])
        let payments = CapabilitiesView.neverRows[0]
        XCTAssertEqual(CapabilitiesView.reason(for: payments, in: rows), "Cannot spend money.")
        XCTAssertEqual(CapabilitiesView.reason(for: payments, in: []), "No tool for this exists.")
    }

    func testVoiceOverReadsTitleLineThenSources() {
        let mail = row("mail", line: "Reads your mail.", accounts: ["gmail", "icloud"])
        XCTAssertEqual(CapabilitiesView.spoken(mail), "Mail. Reads your mail. Sources: gmail, icloud")
        let later = row("messages", state: "not built yet", line: "Cannot read your messages yet.")
        XCTAssertTrue(CapabilitiesView.spoken(later).hasSuffix("Not built yet"))
    }

    func testStatusLineMergesTheConnectionAndTheModels() {
        XCTAssertEqual(CapabilitiesView.statusText(.connected, health: nil), "The Mac answers.")
        XCTAssertEqual(CapabilitiesView.modelsText(primary: true, router: true), "Local models ready.")
        XCTAssertEqual(CapabilitiesView.modelsText(primary: true, router: false), "Local router model down.")
        XCTAssertEqual(CapabilitiesView.modelsText(primary: false, router: false), "Local models down.")
    }

    func testTheTasksBadgeCountsOnlyJobsThatWaitAndOnlyOnTasks() {
        let jobs = TaskSamples.jobs
        // A waiting job that only finished its turn (last event stop) does not need the owner.
        let waiting = jobs.filter { $0.status == "waiting" && $0.lastEvent != "stop" }.count
        XCTAssertLessThan(waiting, jobs.filter { $0.status == "waiting" }.count)
        XCTAssertGreaterThan(waiting, 0)
        XCTAssertEqual(ShellTaskBadge.waiting(jobs), waiting)
        XCTAssertEqual(ShellTaskBadge.waiting([]), 0)
        XCTAssertEqual(ShellTaskBadge.count(for: .tasks, waiting: 3), 3)
        XCTAssertEqual(ShellTaskBadge.count(for: .chat, waiting: 3), 0)
    }

    func testTheCentreButtonNamesTheAgentAndKeepsTheConnectionState() {
        XCTAssertEqual(ShellStatusTone.centreLabel(.connected), "Kessik, Connected to your Mac")
        XCTAssertEqual(ShellStatusTone.centreLabel(.needsLogin), "Kessik, Your Mac needs a login")
        XCTAssertEqual(ShellStatusTone.centreLabel(.macNotAnswering), "Kessik, Mac offline")
    }
}

@MainActor
final class ChatProfileTests: XCTestCase {
    func testEachProjectAndMarkKeepsItsChoiceAfterRelaunch() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let profiles = ChatProfiles(defaults: defaults)
        XCTAssertEqual(profiles.profile(), ChatProfile(style: .prompt, tone: .coral))
        profiles.select(.orb, tone: .teal)
        profiles.select(.pixel, repo: "everything", tone: .moss)
        profiles.select(.orbit)
        let fresh = ChatProfiles(defaults: try XCTUnwrap(UserDefaults(suiteName: suite)))
        XCTAssertEqual(fresh.profile(), ChatProfile(style: .orbit, tone: .blue))
        XCTAssertEqual(fresh.profile("everything"), ChatProfile(style: .pixel, tone: .moss))
        fresh.select(.orb)
        XCTAssertEqual(fresh.profile(), ChatProfile(style: .orb, tone: .teal))
        XCTAssertEqual(fresh.profile("other").style, AgentMarkStyle.forRepo("other"))
    }

    func testHomeScenePersistsIndependentlyOfTheAvatar() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("old scene", forKey: TideScene.key)
        XCTAssertEqual(ChatProfiles(defaults: defaults).scene, .harbor)
        for choice in TideScene.allCases {
            let profiles = ChatProfiles(defaults: defaults)
            profiles.scene = choice
            profiles.select(.tern)
            XCTAssertEqual(ChatProfiles(defaults: defaults).scene, choice)
        }
    }

    func testReadabilityOfAllNineColors() {
        func channels(_ color: UIColor, _ traits: UITraitCollection) -> [Double] {
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            XCTAssertTrue(color.resolvedColor(with: traits).getRed(&r, green: &g, blue: &b, alpha: &a))
            return [r, g, b, a].map(Double.init)
        }
        func blend(_ top: [Double], _ bottom: [Double], _ opacity: Double) -> [Double] {
            (0..<3).map { top[$0] * opacity + bottom[$0] * (1 - opacity) }
        }
        func luminance(_ rgb: [Double]) -> Double {
            let l = rgb.prefix(3).map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
            return 0.2126 * l[0] + 0.7152 * l[1] + 0.0722 * l[2] + 0.05
        }
        XCTAssertEqual(ChatTone.allCases.count, 9)
        for style in [UIUserInterfaceStyle.dark, .light] {
            let traits = UITraitCollection(userInterfaceStyle: style)
            let bg = channels(Theme.uiBackground, traits)
            let ink = channels(Theme.uiTextPrimary, traits)
            for tone in ChatTone.allCases {
                let accent = channels(UIColor(tone.color), traits)
                let bubble = blend(accent, bg, style == .dark ? 0.30 : 0.16)
                let text = blend(ink, bubble, ink[3])
                let ratio = luminance(text) / luminance(bubble)
                XCTAssertGreaterThanOrEqual(max(ratio, 1 / ratio), 4.5, tone.rawValue)
                let arrow = style == .dark ? luminance(accent) / 0.05 : 1.05 / luminance(accent)
                XCTAssertGreaterThanOrEqual(arrow, 3.0, tone.rawValue)
            }
        }
    }
}

@MainActor
final class TideSceneTests: XCTestCase {
    func testLightingFollowsLocalTimeAndWrapsAtMidnight() throws {
        let hour = Date(timeIntervalSince1970: 12 * 3600)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        XCTAssertEqual(TideLight(date: hour, calendar: calendar).day, 1)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: -10 * 3600))
        XCTAssertEqual(TideLight(date: hour, calendar: calendar).night, 1)
        XCTAssertEqual(TideLight(hour: 0), TideLight(hour: 24))
        XCTAssertEqual(TideLight(hour: 6.5).dawn, 1)
        XCTAssertEqual(TideLight(hour: 18.5).dawn, 0)
        for minute in 1...1440 {
            let hour = Double(minute)/60
            let a = TideLight(hour: hour - 1/60)
            let b = TideLight(hour: hour)
            XCTAssertLessThan(abs(a.day-b.day) + abs(a.night-b.night) + abs(a.dawn-b.dawn), 0.04)
        }
    }

    func testHarborSailStaysInFrontOfBank() throws {
        // At the left end of the drift the bank crosses the middle of the mainsail.
        for time in [10.0, 11.0, 12.0] {
            let view = TideFrame(scene: .harbor, light: TideLight(hour: 22), time: time)
                .frame(width: 400, height: 345)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 3
            let image = try XCTUnwrap(renderer.cgImage)
            let strip = try XCTUnwrap(image.cropping(to: CGRect(x: 199*3, y: 251*3, width: 12*3, height: 14*3)))
            let gray = try XCTUnwrap(CGContext(data: nil, width: strip.width, height: strip.height,
                                              bitsPerComponent: 8, bytesPerRow: strip.width,
                                              space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0))
            gray.draw(strip, in: CGRect(x: 0, y: 0, width: strip.width, height: strip.height))
            let pixels = try XCTUnwrap(gray.data).assumingMemoryBound(to: UInt8.self)
            for row in 0..<strip.height {
                let line = UnsafeBufferPointer(start: pixels + row*strip.width, count: strip.width)
                XCTAssertTrue(line.contains { $0 > 195 }, "Missing sail at time \(time), row \(row)")
            }
        }
    }

    func testFlocksClearBothEdgesBeforeChangingSize() {
        var sizes = [Int]()
        for pass in 0..<4 {
            let time = Double(pass)*26
            let current = TideFlight(time: time)
            sizes.append(current.count)
            XCTAssertGreaterThan(current.lead, 100)
            XCTAssertLessThan(current.lead, 300)
            XCTAssertGreaterThan(TideFlight(time: time+1).lead, current.lead)
            let departing = TideFlight(time: time+17.99)
            // Allow 25 points per row and 10 for wing span and drift.
            let tail = departing.lead - Double(departing.count/2)*25 - 10
            XCTAssertGreaterThan(tail, 400)
            let arriving = TideFlight(time: time+18)
            XCTAssertLessThan(arriving.lead+10, 0)
            XCTAssertNotEqual(arriving.count, departing.count)
        }
        XCTAssertEqual(Set(sizes).count, 4)
    }

    func testManualWeatherFramesAndNoScene() throws {
        func frame(_ scene: TideScene, _ weather: SceneWeather, _ time: Double) throws -> Data {
            let view = TideFrame(scene: scene, light: TideLight(hour: 10), time: time, weather: weather)
                .frame(width: 400, height: 345)
            return try XCTUnwrap(ImageRenderer(content: view).uiImage?.pngData())
        }
        let empty = try frame(.plain, .clear, 0)
        let clear = try frame(.harbor, .clear, 0)
        for effect in [SceneWeather.rain, .clouds, .snow] {
            XCTAssertEqual(try frame(.plain, effect, 0), empty)
            let still = try frame(.harbor, effect, 0)
            XCTAssertEqual(try frame(.harbor, effect, 0), still)
            XCTAssertNotEqual(still, clear)
            XCTAssertNotEqual(try frame(.harbor, effect, 2), still)
        }
    }

    func testEverySceneMovesAndRelightsExceptNone() throws {
        for scene in TideScene.allCases {
            func frame(_ hour: Double, _ time: Double) throws -> Data {
                let view = TideFrame(scene: scene, light: TideLight(hour: hour), time: time)
                    .frame(width: 400, height: 345)
                let shot = try XCTUnwrap(ImageRenderer(content: view).uiImage)
                return try XCTUnwrap(shot.pngData())
            }
            let night = try frame(22, 0)
            XCTAssertEqual(night, try frame(22, 0), scene.rawValue)
            XCTAssertEqual(night != (try frame(22, 2)), scene != .plain, scene.rawValue)
            XCTAssertEqual(night != (try frame(12, 0)), scene != .plain, scene.rawValue)
        }
    }

    func testExpandedScenes() throws {
        let scenes = TideScene.allCases.filter { $0 != .plain }
        for scene in scenes {
            func render(_ time: Double) throws -> Data {
                let view = TideFrame(scene: scene, light: TideLight(hour: 22), time: time, headerHeight: 345)
                    .frame(width: 400, height: 805)
                return try XCTUnwrap(ImageRenderer(content: view).uiImage?.pngData())
            }
            let still = try render(17)
            XCTAssertEqual(still, try render(17), scene.rawValue)
            XCTAssertNotEqual(still, try render(19), scene.rawValue)
        }
        let sheet = VStack(spacing: 2) {
            ForEach([22.0, 18.5, 12], id: \.self) { hour in
                HStack(spacing: 2) {
                    ForEach(scenes, id: \.self) { scene in
                        TideFrame(scene: scene, light: TideLight(hour: hour), time: 17, headerHeight: 172.5)
                            .frame(width: 200, height: 402)
                    }
                }
            }
        }
        let attachment = XCTAttachment(image: try XCTUnwrap(ImageRenderer(content: sheet).uiImage))
        attachment.name = "expanded-scenes"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testLightingContactSheet() throws {
        let sheet = VStack(spacing: 1) {
            ForEach(TideScene.allCases.filter { $0 != .plain }, id: \.self) { scene in
                HStack(spacing: 1) {
                    ForEach([6.5, 12, 18.5, 22], id: \.self) { hour in
                        TideFrame(scene: scene, light: TideLight(hour: hour), time: 0)
                            .frame(width: 260, height: 224)
                    }
                }
            }
        }
        let attachment = XCTAttachment(image: try XCTUnwrap(ImageRenderer(content: sheet).uiImage))
        attachment.name = "profile-lighting"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
