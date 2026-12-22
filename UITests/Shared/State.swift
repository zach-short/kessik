import XCTest

struct UIState {
    var name: String
    var shows: String
    var moves: String?
    var varies: String?
    var wait: TimeInterval

    init(_ name: String, shows: String, moves: String? = nil, varies: String? = nil, wait: TimeInterval = 2) {
        self.name = name
        self.shows = shows
        self.moves = moves
        self.varies = varies
        self.wait = wait
    }
}

let pictureLimit = 0.00005

struct StateEntry {
    var debug: [String: Any]
    var shows: Bool
    var tree: [Element]
    var picture: Picture
}

struct Picture {
    var width: Int
    var height: Int
    var bytes: [UInt8]

    static let statusBar: CGFloat = 62

    init(_ screenshot: XCUIScreenshot) {
        let image = screenshot.image
        let full = image.cgImage!
        let top = Int(Self.statusBar * image.scale)
        let cut = full.cropping(to: CGRect(x: 0, y: top, width: full.width, height: full.height - top))!
        width = cut.width
        height = cut.height
        bytes = [UInt8](repeating: 0, count: cut.width * cut.height * 4)
        bytes.withUnsafeMutableBytes { buffer in
            let context = CGContext(data: buffer.baseAddress, width: cut.width, height: cut.height,
                                    bitsPerComponent: 8, bytesPerRow: cut.width * 4,
                                    space: CGColorSpaceCreateDeviceRGB(),
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.draw(cut, in: CGRect(x: 0, y: 0, width: cut.width, height: cut.height))
        }
    }

    func difference(_ other: Picture) -> Double {
        guard width == other.width, height == other.height else { return 1 }
        var differ = 0
        bytes.withUnsafeBufferPointer { a in
            other.bytes.withUnsafeBufferPointer { b in
                var i = 0
                while i < a.count {
                    if abs(Int(a[i]) - Int(b[i])) > 8 || abs(Int(a[i + 1]) - Int(b[i + 1])) > 8
                        || abs(Int(a[i + 2]) - Int(b[i + 2])) > 8 { differ += 1 }
                    i += 4
                }
            }
        }
        return Double(differ) / Double(width * height)
    }
}

/// The parts of `debug.state` that two entries of a state must share. The offset is left out: a
/// lazy list counts it from estimated row heights, so it differs while the screen is the same.
private let steadyKeys = ["fixture", "keyboardUp", "minimized", "scrollToCount", "selection", "sheet"]

struct Element {
    var text: String
    var frame: [Double]

    var line: String { "\(text) \(frame.map { String($0) }.joined(separator: " "))" }

    func matches(_ other: Element) -> Bool {
        text == other.text && frame.count == other.frame.count
            && zip(frame, other.frame).allSatisfy { abs($0 - $1) <= 1 }
    }
}

/// The elements on screen. They come from `debugDescription`: `snapshot()` returns only the closed
/// drawer of Kessik Home and none of the page behind it. A long label is cut short there, so the
/// picture is what covers its end.
///
/// Left out: the addresses, which are new on each launch; the window of `debug.state`, which is
/// compared by its parts; scroll indicators, which fade; and elements wholly off the screen, which
/// a lazy list makes or drops as it likes. An element taller than the screen keeps no frame,
/// because a lazy list guesses its height.
@MainActor
func elements(of app: XCUIApplication) -> [Element] {
    let screen = app.frame.size
    let all = app.debugDescription
    let body = all.components(separatedBy: "Element subtree:").dropFirst().first ?? ""
    let listed = body.components(separatedBy: "Path to element:").first ?? ""
    let frames = /\{\{(-?[0-9.]+), (-?[0-9.]+)\}, \{([0-9.]+), ([0-9.]+)\}\}/
    return listed.split(separator: "\n").compactMap { raw in
        var line = String(raw)
            .replacingOccurrences(of: ", 0x[0-9a-f]+", with: "", options: .regularExpression)
            .replacingOccurrences(of: "pid: [0-9]+, ", with: "", options: .regularExpression)
        if line.contains("{{0.0, 200.0}, {1.0, 1.0}}") || line.contains("scroll bar") { return nil }
        guard let found = line.firstMatch(of: frames) else { return Element(text: line, frame: []) }
        let frame = [found.1, found.2, found.3, found.4].map { Double($0) ?? 0 }
        if frame[2] == 3 { return nil }
        if frame[0] + frame[2] <= 0 || frame[0] >= screen.width
            || frame[1] + frame[3] <= 0 || frame[1] >= screen.height { return nil }
        line.replaceSubrange(found.range, with: "")
        return Element(text: line, frame: frame[3] > screen.height ? [] : frame)
    }
}

extension XCTestCase {
    @MainActor
    func debugState(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) throws -> [String: Any] {
        let element = app.otherElements["debug.state"]
        XCTAssertTrue(element.waitForExistence(timeout: 20), "No debug.state element", file: file, line: line)
        let value = try XCTUnwrap(element.value as? String, file: file, line: line)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(value.utf8)) as? [String: Any],
                             "debug.state is not JSON: \(value)", file: file, line: line)
    }

    @MainActor
    func waitForState(_ state: UIState, in app: XCUIApplication) throws -> (picture: Picture, still: Bool) {
        _ = try debugState(app)
        Thread.sleep(forTimeInterval: state.wait)
        var picture = Picture(XCUIScreen.main.screenshot())
        let end = Date().addingTimeInterval(state.moves == nil ? 10 : 0)
        var still = false
        while !still, Date() < end {
            Thread.sleep(forTimeInterval: 0.7)
            let next = Picture(XCUIScreen.main.screenshot())
            still = next.difference(picture) <= pictureLimit
            picture = next
        }
        return (picture, still)
    }

    @MainActor
    func holds(_ words: String, in app: XCUIApplication) -> Bool {
        let match = NSPredicate(format: "label CONTAINS[c] %@ OR value CONTAINS[c] %@", words, words)
        return app.descendants(matching: .any).matching(match).firstMatch.exists
    }

    @MainActor
    func enter(_ state: UIState) throws -> StateEntry {
        let app = XCUIApplication.kessik(["-KessikFixture", state.name])
        app.launch()
        defer { app.terminate() }
        let (picture, still) = try waitForState(state, in: app)
        if state.moves == nil { XCTAssertTrue(still, "\(state.name) did not come to rest") }
        let shows = holds(state.shows, in: app)
        let tree = elements(of: app)
        keepScreenshot("state-\(state.name)")
        let kept = XCTAttachment(string: tree.map(\.line).joined(separator: "\n"))
        kept.name = "tree-\(state.name)"
        kept.lifetime = .keepAlways
        add(kept)
        return StateEntry(debug: try debugState(app), shows: shows, tree: tree, picture: picture)
    }

    @MainActor
    func checkStates(_ states: [UIState]) throws {
        for state in states {
            try XCTContext.runActivity(named: state.name) { _ in
                let first = try enter(state), second = try enter(state)
                XCTAssertEqual(first.debug["fixture"] as? String, state.name)
                for entry in [first, second] {
                    XCTAssertTrue(entry.shows, "\(state.name): no element holds \"\(state.shows)\"")
                    XCTAssertGreaterThan(entry.tree.count, 20, "\(state.name): an empty tree")
                }
                for key in steadyKeys {
                    XCTAssertEqual("\(first.debug[key] ?? "")", "\(second.debug[key] ?? "")", "\(state.name): \(key)")
                }
                let difference = first.picture.difference(second.picture)
                report(String(format: "STATE %@ picture difference %.5f%%", state.name, difference * 100)
                    + (state.moves.map { " (picture not compared: \($0))" } ?? "")
                    + (state.varies.map { " (not compared, it varies: \($0))" } ?? "")
                    + " debug.state \(second.debug)".replacingOccurrences(of: "\n", with: ""), in: self)
                guard state.varies == nil else { return }
                let same = first.tree.count == second.tree.count
                    && zip(first.tree, second.tree).allSatisfy { $0.matches($1) }
                if !same {
                    let changes = second.tree.map(\.line).difference(from: first.tree.map(\.line))
                    XCTFail("\(state.name): the accessibility tree changed\n"
                        + changes.prefix(8).map { "\($0)" }.joined(separator: "\n"))
                }
                if state.moves == nil {
                    XCTAssertLessThanOrEqual(difference, pictureLimit, "\(state.name): the picture changed")
                }
            }
        }
    }

    @MainActor
    func checkNames(_ states: [UIState]) throws {
        let app = XCUIApplication.kessik(["-KessikFixture", "list"])
        app.launch()
        let names = try XCTUnwrap(try debugState(app)["fixtures"] as? [String])
        XCTAssertEqual(names.sorted(), states.map(\.name).sorted())
    }
}
