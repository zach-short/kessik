import SwiftUI
import AppKit

@main
struct PreviewChecks {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        Task { @MainActor in
            do {
                try await check()
                print("Mac checks complete.")
                exit(0)
            } catch {
                fputs("Mac checks failed: \(error)\n", stderr)
                exit(1)
            }
        }
        app.run()
    }

    @MainActor static func check() async throws {
        let draft = { (text: String, local: Bool) in
            RunPlan.draft(ownerText: text, route: .managed, builder: .claude, localOnly: local)
        }
        precondition(draft("@agent", false) == nil)
        precondition(draft("  @agent  Sort notes", false)?.participants == ["Kessik", "Local agent"])
        precondition(draft("Explain @agent", false)?.participants == ["Kessik", "Gemini 4 Neon", "Claude"])
        precondition(draft("Private notes", true)?.participants == ["Kessik", "Local agent"])
        var task = PreviewRun.examples[0]
        task.paused = true
        task.answerOnce(task.choices[0])
        precondition(task.answer == nil)
        task.paused = false
        task.answerOnce("unexpected")
        precondition(task.answer == nil)
        task.answerOnce(task.choices[2])
        task.answerOnce(task.choices[0])
        precondition(task.answer == task.choices[2])
        print("Routing, local-only and answer checks passed.")
        try await FindChecks.run()
        let size = NSSize(width: 1090, height: 738)
        let view = NSHostingView(rootView: Desk().frame(width: size.width, height: size.height).environment(\.colorScheme, .dark))
        view.frame = NSRect(origin: .zero, size: size)
        view.appearance = NSAppearance(named: .darkAqua)
        view.layoutSubtreeIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { fatalError() }
        view.cacheDisplay(in: view.bounds, to: rep)
        try rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "build/kessik-mac.png"))
    }
}
