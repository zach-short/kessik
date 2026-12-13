import XCTest

/// The walk: a picture of every named state of the edition, for a reader of screens. For each state
/// it writes the full screen and its top and bottom parts at native scale, and one line in
/// `index.tsv`. It runs only from `UITests/walk.sh`, which gives the folder to write to.
@MainActor
final class WalkTests: XCTestCase {
    /// The share of the screen height that each crop holds.
    private static let crop = 0.15

    func testWalk() throws {
        guard let path = ProcessInfo.processInfo.environment["KESSIK_WALK_OUT"] else {
            throw XCTSkip("Run by UITests/walk.sh")
        }
        let folder = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var index = ["state\tloaded\tat_rest\tseconds"]
        for state in StateTests.states {
            let start = Date()
            let app = XCUIApplication.kessik(["-KessikFixture", state.name])
            app.launch()
            defer { app.terminate() }
            let rest = try waitForState(state, in: app).still
            let loaded = holds(state.shows, in: app)
            XCTAssertTrue(loaded, "\(state.name): no element holds \"\(state.shows)\"")
            try write(XCUIScreen.main.screenshot(), name: state.name, to: folder)
            index.append([state.name, loaded ? "yes" : "no", state.moves == nil ? (rest ? "yes" : "no") : "moves",
                          String(format: "%.1f", Date().timeIntervalSince(start))].joined(separator: "\t"))
            try (index.joined(separator: "\n") + "\n")
                .write(to: folder.appendingPathComponent("index.tsv"), atomically: true, encoding: .utf8)
        }
    }

    private func write(_ screenshot: XCUIScreenshot, name: String, to folder: URL) throws {
        try screenshot.pngRepresentation.write(to: folder.appendingPathComponent("\(name).png"))
        let image = try XCTUnwrap(screenshot.image.cgImage)
        let height = Int((Double(image.height) * Self.crop).rounded())
        for (part, y) in [("top", 0), ("bottom", image.height - height)] {
            let cut = try XCTUnwrap(image.cropping(to: CGRect(x: 0, y: y, width: image.width, height: height)))
            let data = try XCTUnwrap(UIImage(cgImage: cut).pngData())
            try data.write(to: folder.appendingPathComponent("\(name)-\(part).png"))
        }
    }
}
