import SwiftUI
import UIKit
import XCTest
@testable import Kessik

/// The calm components (design 6.3). Logic tests for `PageState` and `CalmAction`, and a render
/// pass that draws each component in a window of the app at the default text size and at AX5.
/// Set `TEST_RUNNER_KESSIK_SHOT_DIR` on the `xcodebuild test` line to save each render as a PNG.
/// All text here is synthetic.
@MainActor
final class CalmComponentTests: XCTestCase {
    private let width: CGFloat = 402

    // MARK: PageState

    func testPickShowsOneStateInOrder() {
        func pick(offline: Bool = false, loading: Bool = false, failed: Bool = false,
                  isEmpty: Bool = false) -> PageState.Kind {
            PageState.pick(offline: offline, offlineText: "Off", loading: loading, loadingText: "Wait",
                           failed: failed, errorText: "Err", isEmpty: isEmpty, emptyText: "None",
                           readyText: "Ready").kind
        }
        XCTAssertEqual(pick(offline: true, loading: true, failed: true, isEmpty: true), .offline)
        XCTAssertEqual(pick(loading: true, failed: true, isEmpty: true), .loading)
        XCTAssertEqual(pick(failed: true, isEmpty: true), .error)
        XCTAssertEqual(pick(isEmpty: true), .empty)
        XCTAssertEqual(pick(), .ready)
    }

    func testPickUsesThePageSentenceNotTheRawError() {
        let state = PageState.pick(loading: false, loadingText: "", failed: true,
                                   errorText: "Could not list sessions. Pull to try again.",
                                   isEmpty: false, emptyText: "", readyText: "")
        XCTAssertEqual(state.sentence, "Could not list sessions. Pull to try again.")
    }

    func testReadyAndLoadingHaveNoAction() {
        XCTAssertNil(PageState.ready("2 jobs run now.").action)
        XCTAssertNil(PageState.loading("Connecting to Mac...").action)
    }

    func testStatesCarryTheirOneAction() {
        var ran = 0
        let retry = CalmAction("Try again") { ran += 1 }
        for state in [PageState.empty("No jobs yet.", retry), .offline("Jobs show when Mac is back.", retry),
                      .error("Mac did not answer.", retry)] {
            XCTAssertEqual(state.action?.title, "Try again")
            state.action?.run()
        }
        XCTAssertEqual(ran, 3)
    }

    func testCalmActionDefaultsToPrimary() {
        XCTAssertEqual(CalmAction("Connect") {}.role, .primary)
        XCTAssertEqual(CalmAction("Help", role: .plain) {}.role, .plain)
    }

    func testSheetScaffoldHasOnePrimaryAndOnePlainButton() {
        let sheet = SheetScaffold(title: "New fact", primary: CalmAction("Save", role: .plain) {},
                                  secondary: CalmAction("Cancel") {}) { EmptyView() }
        XCTAssertEqual(sheet.primary.role, .primary)
        XCTAssertEqual(sheet.secondary?.role, .plain)
    }

    // MARK: Wrapping at AX5

    func testListRowSubtitleWrapsAtAccessibilitySizes() {
        let long = "Works on the task and waits for the gate to finish before it reports back"
        let short = ListRow("Job in app", subtitle: "Done", icon: "hammer")
        let wrapped = ListRow("Job in app", subtitle: long, icon: "hammer")
        XCTAssertGreaterThan(height(wrapped, .accessibility5), height(short, .accessibility5) + 40)
        XCTAssertEqual(height(wrapped, .large), height(short, .large), accuracy: 1)
    }

    func testPrimaryButtonLabelWrapsAtAccessibilitySizes() {
        let button = Button("Start a new Claude session on this Mac") {}.buttonStyle(.calmPrimary)
        let one = Button("Go") {}.buttonStyle(.calmPrimary)
        XCTAssertGreaterThan(height(button, .accessibility5), height(one, .accessibility5) + 40)
    }

    // MARK: Renders

    func testEachComponentRendersAtDefaultAndAX5() throws {
        for (name, view) in gallery() {
            for (label, size) in [("default", DynamicTypeSize.large), ("ax5", .accessibility5)] {
                let image = try render(view, size: size, fixedHeight: name == "sheet-scaffold" ? 874 : nil)
                XCTAssertGreaterThan(image.size.height, 20, "\(name) \(label)")
                if let dir = ProcessInfo.processInfo.environment["KESSIK_SHOT_DIR"], !dir.isEmpty {
                    let url = URL(fileURLWithPath: dir).appendingPathComponent("\(name)-\(label).png")
                    try image.pngData()?.write(to: url)
                }
            }
        }
    }

    private func gallery() -> [(String, AnyView)] {
        let retry = CalmAction("Try again") {}
        let empty = ListPlaceholder.Message(symbol: "folder", title: "No matching folders",
                                            detail: "Try another name or type a full path.")
        return [
            ("list-loading", AnyView(ListPlaceholder(loading: true, name: "folders", empty: empty)
                .padding(.horizontal, Theme.Space.l))),
            ("list-empty", AnyView(ListPlaceholder(loading: false, name: "folders", empty: empty)
                .padding(.horizontal, Theme.Space.l))),
            ("page-header", AnyView(VStack(alignment: .leading, spacing: Theme.Space.l) {
                PageHeader(title: "Jobs", state: .ready("2 jobs run now. 5 are done."))
                PageHeader(title: "Sessions", state: .ready("3 sessions on Mac. 1 waits for you.")) {
                    Image(systemName: "ellipsis.circle").foregroundStyle(Theme.textSecondary)
                }
            })),
            ("status-sentence", AnyView(StatusSentence(.offline("Jobs show when Mac is back.", nil))
                .padding(.horizontal, Theme.Space.l))),
            ("calm-state", AnyView(VStack(spacing: 0) {
                CalmState(.loading("Connecting to Mac..."))
                CalmState(.empty("No jobs yet. Ask the assistant for code work and approve the card.", nil))
                CalmState(.error("Mac did not answer. It can be asleep or off the network.", retry))
            })),
            ("calm-card", AnyView(CalmCard(header: CardHeaderRow(icon: "hammer", title: "Now",
                                                                subtitle: "2 jobs run", chevron: true) {}) {
                ListRow("Job in app", subtitle: "Works on the task", icon: "hammer")
                ListRow("Job in site", subtitle: "Waits for you to answer a question", icon: "hammer")
                ListRow("Job in docs", subtitle: "Done. Tests pass.", icon: "checkmark")
            }.padding(.horizontal, Theme.Space.l))),
            ("list-row", AnyView(CalmCard {
                ListRow("Model", subtitle: "Ready on Mac", icon: "cpu")
                ListRow("Mail replies", subtitle: "3 drafts wait for review before they are sent",
                        icon: "envelope") {
                    Image(systemName: "chevron.right").foregroundStyle(Theme.textTertiary)
                }
            }.padding(.horizontal, Theme.Space.l))),
            ("skeleton-rows", AnyView(SkeletonRows(count: 3).padding(.horizontal, Theme.Space.l))),
            ("calm-buttons", AnyView(VStack(spacing: Theme.Space.s) {
                CalmActionButton(CalmAction("New Claude session") {})
                CalmActionButton(CalmAction("Connection help", role: .plain) {})
                Button("Save") {}.buttonStyle(.calmPrimary).disabled(true)
            }.padding(.horizontal, Theme.Space.l))),
            ("inset-quote", AnyView(VStack(spacing: Theme.Space.m) {
                InsetQuote(text: "Add a dark mode switch to the settings page and keep the tests green.")
                InsetQuote(text: "make test", mono: true)
            }.padding(.horizontal, Theme.Space.l))),
            ("choice-card", AnyView(VStack(spacing: Theme.Space.m) {
                ChoiceCard(title: "Quick", subtitle: "A small fix in one file", icon: "hare",
                           selected: true) {}
                ChoiceCard(title: "Careful", subtitle: "A change that needs a plan first",
                           icon: "tortoise", selected: false) {}
            }.padding(.horizontal, Theme.Space.l))),
            ("sheet-scaffold", AnyView(SheetScaffold(
                title: "New fact", context: "Only the model on your Mac reads it.",
                primary: CalmAction("Save") {}, secondary: CalmAction("Cancel", role: .plain) {}) {
                    Text("My gym closes at 10 pm")
                        .foregroundStyle(Theme.textTertiary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(Theme.Space.m)
                        .card()
                })),
        ]
    }

    // MARK: Helpers

    private func height<V: View>(_ view: V, _ size: DynamicTypeSize) -> CGFloat {
        let host = UIHostingController(rootView: view.environment(\.dynamicTypeSize, size))
        return host.sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude)).height
    }

    /// Draws `view` in a real window of the app, dark, at `width` points and the given text size.
    private func render(_ view: AnyView, size: DynamicTypeSize, fixedHeight: CGFloat?) throws -> UIImage {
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
        window.frame = CGRect(x: 0, y: 0, width: width, height: max(fit.height, 1))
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
}
