import AppKit

// A complete search starts with new pixels, followed by two questions about the same window.
// The next image moves the old target, replaces a row and changes the color scheme.
struct Lookup {
    let question: String
    let rows: [Int]
}

struct Board {
    let snapshot: WindowSnapshot
    let labels: [String]
    let queries: [Lookup]
    static let width = 1800
    static let height = 1200
    static var canvas: CGRect { CGRect(x: 0, y: 0, width: width, height: height) }
    static func surface() -> CGContext {
        CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    }

    static func make(dark: Bool) -> Board {
        var labels = ["Review calendar changes", "Check project settings", "Open build report",
                      "Compare branches", "Resume preview", "Review weekly notes",
                      "Inspect test results", "Update project settings", "Search sessions", "Check for updates"]
        if dark {
            labels.swapAt(0, 4)
            labels[2] = "Export summary"
        }
        let context = surface()
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        NSColor(white: dark ? 0.10 : 0.94, alpha: 1).setFill()
        Board.canvas.fill()
        func label(_ text: String, _ x: Int, _ y: Int, _ size: CGFloat, _ faint: Bool = false) {
            let gray: CGFloat = dark ? (faint ? 0.72 : 0.99) : (faint ? 0.35 : 0.08)
            (text as NSString).draw(at: NSPoint(x: x, y: y), withAttributes: [
                .font: NSFont.systemFont(ofSize: size), .foregroundColor: NSColor(white: gray, alpha: 1)])
        }
        label("Tasks", 80, 1080, 52)
        for (i, name) in labels.enumerated() {
            let y = 966 - 98 * i
            NSColor(white: dark ? 0.17 : 1, alpha: 1).setFill()
            NSBezierPath(roundedRect: NSRect(x: 68, y: y - 22, width: 1664, height: 86),
                         xRadius: 14, yRadius: 14).fill()
            label(name, 120, y, 32)
            label(["Personal", "Workspace", "Design"][i % 3], 924, y, 28, true)
            label(["Needs input", "Paused", "Ready", "Draft"][i % 4], 1390, y, 28, true)
        }
        NSGraphicsContext.restoreGraphicsState()
        let queries = dark
            ? [Lookup(question: "Where is resume preview?", rows: [0]),
               Lookup(question: "open build report", rows: []),
               Lookup(question: "SHOW ME EXPORT", rows: [2])]
            : [Lookup(question: "find resume preview", rows: [4]),
               Lookup(question: "project settings", rows: [1,7]),
               Lookup(question: "Show me check project", rows: [1])]
        return Board(snapshot: WindowSnapshot(context.makeImage()!), labels: labels, queries: queries)
    }

    func verify(_ hits: [WindowLine], for query: Lookup) -> Bool {
        hits.count == query.rows.count && zip(hits, query.rows).allSatisfy { hit, i in
            let box = hit.rect(in: Self.canvas)
            return hit.text == labels[i] && abs(box.minX - 120) < 12 &&
                abs(box.midY - CGFloat(986 - 98 * i)) < 15 && box.width > 130 && box.height < 60
        }
    }
}

@main
struct WindowBenchmark {
    static func main() throws {
        let boards = [Board.make(dark: false), Board.make(dark: true)]
        let context = Board.surface()
        print("round,frame,query,microseconds,correct")
        var failures = 0
        for round in 0...7 {
            for (i, board) in boards.enumerated() {
                let snapshot = WindowSnapshot(board.snapshot.image)
                for (index, query) in board.queries.enumerated() {
                    let start = DispatchTime.now().uptimeNanoseconds
                    let hits = WindowSearch.matches(query.question, in: try WindowSearch.read(snapshot))
                    context.draw(snapshot.image, in: Board.canvas)
                    for (j, hit) in hits.enumerated() { hit.mark(in: context, canvas: Board.canvas, current: j == 0) }
                    context.flush()
                    let elapsed = (DispatchTime.now().uptimeNanoseconds - start) / 1000
                    let correct = board.verify(hits, for: query)
                    if !correct {
                        failures += 1
                        if round == 0 { fputs("Unexpected results: \(hits)\n", stderr) }
                    }
                    print("\(round),\(i),\(index),\(elapsed),\(correct)")
                }
            }
        }
        if failures > 0 { exit(1) }
    }
}
