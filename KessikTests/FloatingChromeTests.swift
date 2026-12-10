import SwiftUI
import UIKit
import XCTest
@testable import Kessik

/// The floating chrome (Duet gap design 5.1, row 59): the round button, the pill tab bar, the pill
/// composer and the drawer. Logic tests for each part, and a render pass at the default text size
/// and at AX5. Set `TEST_RUNNER_KESSIK_SHOT_DIR` on the `xcodebuild test` line to save each render
/// as a PNG. All text here is synthetic.
@MainActor
final class FloatingChromeTests: XCTestCase {
    private let width: CGFloat = 402

    /// A value that a `Binding` can read and write outside a view.
    private final class Box<Value> {
        var value: Value
        init(_ value: Value) { self.value = value }
        var binding: Binding<Value> { Binding(get: { self.value }, set: { self.value = $0 }) }
    }

    // MARK: Composer

    func testTrailingIsVoiceWhenEmptyAndSendWithText() {
        XCTAssertEqual(PillComposer.trailing(text: "", hasVoice: true), .voice)
        XCTAssertEqual(PillComposer.trailing(text: "  \n ", hasVoice: true), .voice)
        XCTAssertEqual(PillComposer.trailing(text: "Hi", hasVoice: true), .send(enabled: true))
    }

    func testTrailingWithoutVoiceIsADisabledSendWhenEmpty() {
        XCTAssertEqual(PillComposer.trailing(text: "", hasVoice: false), .send(enabled: false))
        XCTAssertEqual(PillComposer.trailing(text: "Hi", hasVoice: false), .send(enabled: true))
    }

    func testMicAndVoiceAndAddShowOnlyWithAHandler() {
        XCTAssertEqual(PillComposer.controls(text: "", hasAdd: false, hasMic: false, hasVoice: false), [.send])
        XCTAssertEqual(PillComposer.controls(text: "", hasAdd: true, hasMic: true, hasVoice: true),
                       [.add, .mic, .voice])
        XCTAssertEqual(PillComposer.controls(text: "Hi", hasAdd: true, hasMic: true, hasVoice: true),
                       [.add, .mic, .send])

        let text = Box("")
        let bare = PillComposer(text: text.binding) { _ in }
        XCTAssertFalse(bare.controls.contains(.mic))
        XCTAssertFalse(bare.controls.contains(.voice))
        let full = PillComposer(text: text.binding, onAdd: {}, onMic: {}, onVoice: {}) { _ in }
        XCTAssertTrue(full.controls.contains(.mic))
        XCTAssertEqual(full.trailing, .voice)
        text.value = "Hello"
        XCTAssertEqual(full.trailing, .send(enabled: true))
    }

    func testSubmitSendsTrimmedTextAndClearsTheField() {
        let text = Box("  Run the tests \n")
        var sent: [String] = []
        let composer = PillComposer(text: text.binding) { sent.append($0) }
        composer.submit()
        XCTAssertEqual(sent, ["Run the tests"])
        XCTAssertEqual(text.value, "")
        composer.submit()
        XCTAssertEqual(sent.count, 1, "an empty field sends nothing")
    }

    func testEveryComposerControlHasALabel() {
        for control in [PillComposer.Control.add, .mic, .voice, .send] {
            XCTAssertFalse(control.accessibilityLabel.isEmpty)
            XCTAssertFalse(control.systemImage.isEmpty)
        }
    }

    // MARK: Tab bar

    private let tabs = [
        PillTab("chat", label: "Chat", systemImage: "bubble.left"),
        PillTab("tasks", label: "Tasks", systemImage: "checklist", badge: .count(3)),
        PillTab("work", label: "Work", systemImage: "tray.full"),
    ]

    func testSelectPicksATabAndIgnoresAnUnknownOne() {
        let selection = Box("chat")
        let bar = PillTabBar(tabs: tabs, selection: selection.binding)
        bar.select("tasks")
        XCTAssertEqual(selection.value, "tasks")
        bar.select("remote")
        XCTAssertEqual(selection.value, "tasks")
    }

    func testResolveFallsBackToTheFirstTab() {
        XCTAssertEqual(PillTabBar<String, EmptyView>.resolve("work", in: tabs), "work")
        XCTAssertEqual(PillTabBar<String, EmptyView>.resolve("remote", in: tabs), "chat")
        XCTAssertNil(PillTabBar<String, EmptyView>.resolve("chat", in: []))
    }

    func testTabBadgeData() {
        XCTAssertEqual(tabs[1].badge, .count(3))
        XCTAssertEqual(tabs[1].badge?.text, "3")
        XCTAssertEqual(tabs[1].badge?.accessibilityText, "3 new")
        XCTAssertNil(tabs[0].badge)
        XCTAssertEqual(FloatingBadge.count(250).text, "99+")
        XCTAssertNil(FloatingBadge.dot.text)
        XCTAssertNil(FloatingBadge.from(count: 0))
        XCTAssertEqual(FloatingBadge.from(count: 2), .count(2))
    }

    func testTabBarIsIconOnlyWithBigTargets() {
        XCTAssertGreaterThanOrEqual(PillTabBar<String, EmptyView>.minTarget, 44)
        for tab in tabs {
            XCTAssertFalse(tab.label.isEmpty, "the label stays for VoiceOver")
            XCTAssertFalse(tab.systemImage.isEmpty, "the icon is the only visible mark")
        }
    }

    // MARK: Drawer

    func testDrawerOpensAndClosesByState() {
        let open = Box(true)
        var picked: [String] = []
        let drawer = Drawer(isOpen: open.binding, places: [
            DrawerPlace("remote", label: "Remote", systemImage: "av.remote"),
        ], onSelect: { picked.append($0) })
        XCTAssertFalse(drawer.hasFirstSection)
        drawer.close()
        XCTAssertFalse(open.value)
        open.value = true
        drawer.select("remote")
        XCTAssertFalse(open.value, "a pick closes the drawer")
        XCTAssertEqual(picked, ["remote"])
    }

    func testDrawerSwipeClosesPastAThird() {
        typealias D = Drawer<String, EmptyView>
        XCTAssertTrue(D.closes(translation: -120, predictedEnd: -120, width: 300))
        XCTAssertTrue(D.closes(translation: -40, predictedEnd: -200, width: 300), "a fling closes it")
        XCTAssertFalse(D.closes(translation: -40, predictedEnd: -60, width: 300))
        XCTAssertFalse(D.closes(translation: 200, predictedEnd: 400, width: 300))
        XCTAssertTrue(D.isHorizontal(CGSize(width: -80, height: 20)))
        XCTAssertFalse(D.isHorizontal(CGSize(width: -20, height: 120)), "a scroll is not a close swipe")
        XCTAssertEqual(D.width(in: 402), 320)
        XCTAssertEqual(D.width(in: 320), 320 * 0.84, accuracy: 0.01)
    }

    func testDrawerFollowsTheFingerAndSettlesByPrediction() {
        typealias D = Drawer<String, EmptyView>
        XCTAssertEqual(D.fraction(start: 0, translation: 150, width: 300), 0.5, accuracy: 0.001)
        XCTAssertEqual(D.fraction(start: 0, translation: -40, width: 300), 0, "never under closed")
        XCTAssertEqual(D.fraction(start: 1, translation: 90, width: 300), 1, "never over open")
        XCTAssertEqual(D.fraction(start: 1, translation: -150, width: 300), 0.5, accuracy: 0.001)
        XCTAssertTrue(D.settlesOpen(start: 0, predictedEnd: 200, width: 300), "an edge fling opens it")
        XCTAssertFalse(D.settlesOpen(start: 0, predictedEnd: 100, width: 300))
        XCTAssertFalse(D.settlesOpen(start: 1, predictedEnd: -200, width: 300), "a fling to the left closes it")
        XCTAssertTrue(D.settlesOpen(start: 1, predictedEnd: -40, width: 300))
    }

    func testDrawerDepthScalesThePageUnlessReduceMotion() {
        typealias D = Drawer<String, EmptyView>
        XCTAssertEqual(D.pageScale(progress: 0, reduceMotion: false), 1)
        XCTAssertEqual(D.pageScale(progress: 1, reduceMotion: false), 0.97, accuracy: 0.0001)
        XCTAssertEqual(D.pageScale(progress: 0.5, reduceMotion: false), 0.985, accuracy: 0.0001)
        XCTAssertEqual(D.pageScale(progress: 1, reduceMotion: true), 1, "no scale with Reduce Motion")
        XCTAssertEqual(D.edgeWidth, 20)
    }

    func testDrawerWithChannelsHasAFirstSection() {
        let open = Box(false)
        let drawer = Drawer(isOpen: open.binding, places: [DrawerPlace(1, label: "Drafts", systemImage: "doc")],
                            onSelect: { _ in }) { SectionLabel("Channels") }
        XCTAssertTrue(drawer.hasFirstSection)
    }

    // MARK: Round button

    func testFloatingButtonCarriesItsLabelAndBadge() {
        let button = FloatingButton(systemImage: "line.3.horizontal", accessibilityLabel: "Open the menu",
                                    badge: .dot) {}
        XCTAssertEqual(button.accessibilityLabel, "Open the menu")
        XCTAssertEqual(button.badge, .dot)
        XCTAssertEqual(FloatingButtonMetrics.diameter(scaled: 30), 44, "never under 44 pt")
        XCTAssertEqual(FloatingButtonMetrics.diameter(scaled: 52), 52)
        XCTAssertEqual(FloatingButtonMetrics.diameter(scaled: 90), 60)
    }

    /// Each part takes its labels as data, so a label is checked where it is given: a round button
    /// cannot be made without one, and tabs and drawer places carry theirs. A walk of the rendered
    /// accessibility tree finds no elements in a test host with no assistive tool running, so it
    /// cannot prove this.
    func testEveryPartCarriesALabelForEachButton() {
        let places = [DrawerPlace("remote", label: "Remote", systemImage: "av.remote")]
        for place in places { XCTAssertFalse(place.label.isEmpty) }
        for tab in tabs { XCTAssertFalse(tab.label.isEmpty) }
        let text = Box("")
        let composer = PillComposer(text: text.binding, onAdd: {}, onMic: {}, onVoice: {}) { _ in }
        for control in composer.controls { XCTAssertFalse(control.accessibilityLabel.isEmpty) }
    }

    // MARK: Renders

    func testEachPartRendersAtDefaultAndAX5() throws {
        for (name, view) in gallery() {
            for (label, size) in [("default", DynamicTypeSize.large), ("ax5", .accessibility5)] {
                let host = try show(view, size: size, fixedHeight: name == "drawer" ? 874 : nil)
                let window = try XCTUnwrap(host.view.window)
                let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
                    _ = window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
                }
                hide(host)
                XCTAssertGreaterThan(image.size.height, 20, "\(name) \(label)")
                if let dir = ProcessInfo.processInfo.environment["KESSIK_SHOT_DIR"], !dir.isEmpty {
                    let url = URL(fileURLWithPath: dir).appendingPathComponent("chrome-\(name)-\(label).png")
                    try image.pngData()?.write(to: url)
                }
            }
        }
    }

    private func gallery() -> [(String, AnyView)] {
        let empty = Box("")
        let typed = Box("Look at the failing test in the sessions list and tell me what broke")
        let tab = Box("chat")
        let open = Box(true)
        return [
            ("buttons", AnyView(HStack(spacing: Theme.Space.m) {
                FloatingButton(systemImage: "line.3.horizontal", accessibilityLabel: "Open the menu") {}
                Spacer()
                FloatingButton(systemImage: "circle.hexagongrid", accessibilityLabel: "Status",
                               tint: Theme.online) {}
                Spacer()
                FloatingCapsule {
                    FloatingButton(systemImage: "desktopcomputer", accessibilityLabel: "Macs",
                                   badge: .count(2), inCapsule: true) {}
                    FloatingButton(systemImage: "person.crop.circle", accessibilityLabel: "Settings",
                                   inCapsule: true) {}
                }
            }.padding(.horizontal, Theme.Space.l))),
            ("tab-bar", AnyView(VStack(spacing: Theme.Space.xl) {
                PillTabBar(tabs: tabs, selection: tab.binding) {
                    FloatingButton(systemImage: "terminal", accessibilityLabel: "Sessions", badge: .dot) {}
                }
                PillTabBar(tabs: [
                    PillTab("chat", label: "Sessions", systemImage: "terminal"),
                    PillTab("remote", label: "Remote", systemImage: "av.remote"),
                ], selection: tab.binding)
            }.padding(.horizontal, Theme.Space.l))),
            ("composer", AnyView(VStack(spacing: Theme.Space.l) {
                PillComposer(text: empty.binding, onAdd: {}, onMic: {}, onVoice: {}) { _ in }
                PillComposer(text: typed.binding, onAdd: {}, onMic: {}, onVoice: {}) { _ in }
                PillComposer(text: empty.binding) { _ in }
            }.padding(.horizontal, Theme.Space.l))),
            ("drawer", AnyView(Theme.background.overlay {
                Drawer(isOpen: open.binding, title: "Kessik Home", places: [
                    DrawerPlace("remote", label: "Remote", systemImage: "av.remote"),
                    DrawerPlace("drafts", label: "Drafts", systemImage: "doc.text", badge: .count(2)),
                    DrawerPlace("archived", label: "Archived sessions", systemImage: "archivebox"),
                ], onSelect: { _ in }) {
                    SectionLabel("Channels")
                    Text("Channels show here.")
                        .font(.appBody)
                        .foregroundStyle(Theme.textSecondary)
                }
            })),
        ]
    }

    // MARK: Helpers

    /// Shows `view` in a real window of the app, dark, at `width` points and the given text size.
    private func show(_ view: AnyView, size: DynamicTypeSize, fixedHeight: CGFloat?) throws
        -> UIHostingController<AnyView> {
        let root = AnyView(view
            .padding(.vertical, fixedHeight == nil ? Theme.Space.l : 0)
            .frame(width: width)
            .frame(height: fixedHeight)
            .background(Theme.background)
            .environment(\.dynamicTypeSize, size)
            .preferredColorScheme(.dark))
        let host = UIHostingController(rootView: root)
        host.safeAreaRegions = []
        let fit = host.sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude))
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.overrideUserInterfaceStyle = .dark
        window.frame = CGRect(x: 0, y: 0, width: width, height: max(fixedHeight ?? fit.height, 1))
        window.rootViewController = host
        window.isHidden = false
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.4))
        return host
    }

    private func hide(_ host: UIHostingController<AnyView>) {
        host.view.window?.isHidden = true
        host.view.window?.rootViewController = nil
    }
}
