import AppKit

extension Checks {
    static func localQuestions() throws {
        let desk = Desk()
        desk.install(Source(app: .terminal, title: "Local checks", lines: ["PASS Sunset", "FAIL Tile packing"]))
        desk.install(Source(app: .browser, title: "Workshop guide", lines: ["Tile packing", "Measure the west seam."]))
        desk.submit("Which chek falied in my termnal?")
        check(desk.turn.answer?.failure == "FAIL Tile packing", "typed failure request")
        desk.submit("How does the documentation suggest fixing it?")
        check(desk.turn.answer?.detail == "Measure the west seam.", "follow-up reference")
        desk.install(Source(app: .terminal, title: "Local checks", lines: ["PASS Tile packing", "[FAIL] Font audit"]))
        check(desk.turn.answer == nil, "old result invalidated")
        desk.submit("What does the guide recommend for the failing check?")
        check(desk.turn.answer == nil && desk.turn.status.contains("Chrome"), "missing reference")
        desk.install(Source(app: .browser, title: "Workshop guide", lines: ["Font audit", "Confirm the glyph count."]))
        desk.submit("What does the guide recommend for the failing check?")
        check(desk.turn.answer?.body == "Harbor | [FAIL] Font audit\nFont audit - Confirm the glyph count.", "replaced sources")
        let bitmap = render(desk, width: 780)
        try save(bitmap, "local-question")
        guard let image = bitmap.cgImage else { check(false, "no rendered answer"); return }
        let visible = try Reading.decode(image).rows.map(\.text).joined(separator: " ").key
        check(visible.contains("font audit") && visible.contains("glyph count") && !visible.contains("west seam"),
              "wrong visible reference")
    }
}
