import XCTest
import AVFoundation

/// Measures the open claims of docs/design/ui-verification-2026-12-11.md (board row 146). Each
/// result is one line in the test log that starts with `SPIKE`. These tests record numbers and
/// pass for any answer. They fail when a measurement cannot be taken, and test 5 also fails when a
/// launch argument passes the app lock.
@MainActor
final class SpikeTests: XCTestCase {
    /// The Tasks tab with sample tasks: a page that scrolls, with the chat box under it.
    private let tasksPage = ["-assistantEnabled", "YES", "-KessikSampleTasks", "-KessikSampleOpenTasks"]
    /// How far the minimized box is drawn lower: the bar height, plus the gap, plus its padding.
    private let drop: CGFloat = 58 + 8 + 4

    override func setUp() {
        continueAfterFailure = false
    }

    private func box(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "placeholderValue == 'Add a task'")).firstMatch
    }

    private func text(_ frame: CGRect) -> String {
        String(format: "x %.1f y %.1f w %.1f h %.1f", frame.minX, frame.minY, frame.width, frame.height)
    }

    func test1BoxFrameWhenMinimized() {
        let app = XCUIApplication.kessik(tasksPage)
        app.launch()
        let box = box(in: app)
        let before = settle(box)
        keepScreenshot("box-before")

        app.scrollPageDown()
        let after = settle(box)
        keepScreenshot("box-minimized")
        // The minimized box makes room for the round tab, so its leading edge moves in.
        XCTAssertGreaterThan(after.minX, before.minX + 20, "The tab bar did not minimize")
        let roundTab = settle(app.buttons["Tasks"].firstMatch)

        let moved = after.midY - before.midY
        let answer = abs(moved - drop) < 2 ? "YES, the frame follows the offset"
            : abs(moved) < 2 ? "NO, the frame stays where the box is measured"
            : "UNCLEAR"
        report("SPIKE 1 box frame before [\(text(before))] minimized [\(text(after))] "
            + String(format: "midY moved %.1f of a %.0f pt drop; round tab midY %.1f; ", moved, drop, roundTab.midY)
            + answer, in: self)
    }

    func test2FrameReadCost() {
        let app = XCUIApplication.kessik(tasksPage)
        app.launch()
        let box = box(in: app)
        settle(box)
        let reads = 30
        let start = Date()
        for _ in 0..<reads { _ = box.frame }
        let each = Date().timeIntervalSince(start) * 1000 / Double(reads)
        report(String(format: "SPIKE 2 one frame read %.1f ms (mean of %d)", each, reads), in: self)
    }

    /// A process started inside the simulator cannot reach the Mac's simulator service, so the Mac
    /// records. The test and the Mac meet in the folder named by `TEST_RUNNER_SPIKE_RECORD_DIR`:
    /// the test writes `start` and `stop`, the Mac writes `recording` and `done`. Run this beside
    /// the test, with the same folder, which must be empty:
    ///
    ///     export TEST_RUNNER_SPIKE_RECORD_DIR="$(mktemp -d)"; d="$TEST_RUNNER_SPIKE_RECORD_DIR"
    ///     ( until [ -e "$d/start" ]; do sleep 0.2; done
    ///       xcrun simctl io booted recordVideo --codec h264 "$d/spike.mov" 2> "$d/recorder.log" & r=$!
    ///       until grep -q "Recording started" "$d/recorder.log"; do sleep 0.2; done; touch "$d/recording"
    ///       until [ -e "$d/stop" ]; do sleep 0.2; done; kill -INT $r; wait $r; touch "$d/done" ) &
    ///
    /// Without the folder the test is skipped, and its line says so.
    func test3RecordedFrameRate() async throws {
        guard let folder = ProcessInfo.processInfo.environment["SPIKE_RECORD_DIR"] else {
            report("SPIKE 3 not measured: no TEST_RUNNER_SPIKE_RECORD_DIR, so the Mac records nothing", in: self)
            throw XCTSkip("No recorder on the Mac")
        }
        let app = XCUIApplication.kessik(tasksPage)
        app.launch()
        settle(box(in: app))

        try mark("start", in: folder)
        try wait(for: "recording", in: folder)
        let start = Date()
        while Date().timeIntervalSince(start) < 10 {
            app.scrollPageDown()
            app.scrollPageUp()
        }
        let scrolled = Date().timeIntervalSince(start)
        try mark("stop", in: folder)
        try wait(for: "done", in: folder)

        let times = try await frameTimes(of: URL(fileURLWithPath: folder + "/spike.mov"))
        XCTAssertGreaterThan(times.count, 1, "The recording holds no frames")
        let length = times[times.count - 1] - times[0]
        let longest = zip(times.dropFirst(), times).map { $0 - $1 }.max() ?? 0
        report(String(format: "SPIKE 3 recordVideo during %.1f s of scrolling: %d frames over %.1f s, "
            + "%.1f frames per second, longest gap %.0f ms", scrolled, times.count, length,
            Double(times.count - 1) / length, longest * 1000), in: self)
    }

    private func mark(_ name: String, in folder: String) throws {
        try Data().write(to: URL(fileURLWithPath: folder + "/" + name))
    }

    private func wait(for name: String, in folder: String) throws {
        let end = Date().addingTimeInterval(30)
        while !FileManager.default.fileExists(atPath: folder + "/" + name) {
            try XCTSkipIf(Date() > end, "The Mac did not write \(name)")
            Thread.sleep(forTimeInterval: 0.1)
        }
    }

    func test4TimePerCase() {
        let start = Date()
        let app = XCUIApplication.kessik(tasksPage)
        app.launch()
        settle(box(in: app))
        report(String(format: "SPIKE 4 launch to the end of one settle %.2f s", Date().timeIntervalSince(start)),
               in: self)
    }

    /// Without test mode. The first launch is the control: with the lock on, no page may show.
    /// `NO` reaches the app as a string. `<false/>` reaches it as a Boolean. No argument may pass
    /// the lock, so the two launches that try must show no page.
    func test5RequireFaceIDArgument() {
        func contentShows(requireFaceID: String) -> (shows: Bool, unlockButton: Bool) {
            let app = XCUIApplication()
            app.launchArguments = ["-hasSeenSplash", "YES", "-onboardingDone", "YES",
                                   "-requireFaceID", requireFaceID]
            app.launch()
            let shows = app.buttons["Sessions"].firstMatch.waitForExistence(timeout: 10)
            let unlock = app.buttons["Unlock"].exists
            keepScreenshot("requireFaceID-\(requireFaceID)")
            app.terminate()
            return (shows, unlock)
        }
        let on = contentShows(requireFaceID: "YES")
        let off = contentShows(requireFaceID: "NO")
        let boolean = contentShows(requireFaceID: "<false/>")
        let answer = on.shows ? "INCONCLUSIVE, the control launch with the lock on also shows content"
            : off.shows || boolean.shows ? "YES, an argument passes the lock"
            : "NO, the lock holds"
        report("SPIKE 5 -requireFaceID YES content shows: \(on.shows), Unlock button: \(on.unlockButton); "
            + "-requireFaceID NO content shows: \(off.shows), Unlock button: \(off.unlockButton); " + answer
            + "; -requireFaceID <false/> content shows: \(boolean.shows), Unlock button: \(boolean.unlockButton)",
            in: self)
        XCTAssertFalse(off.shows, "-requireFaceID NO passed the lock")
        XCTAssertFalse(boolean.shows, "-requireFaceID <false/> passed the lock")
    }

    /// The time of each frame in the movie, in seconds, in order.
    private func frameTimes(of movie: URL) async throws -> [Double] {
        let asset = AVURLAsset(url: movie)
        let tracks = try await asset.loadTracks(withMediaType: .video)
        let track = try XCTUnwrap(tracks.first)
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
        reader.add(output)
        XCTAssertTrue(reader.startReading())
        var times: [Double] = []
        while let sample = output.copyNextSampleBuffer() {
            guard CMSampleBufferGetNumSamples(sample) > 0 else { continue }
            times.append(CMSampleBufferGetPresentationTimeStamp(sample).seconds)
        }
        return times.sorted()
    }
}
